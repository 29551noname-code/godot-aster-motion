extends RefCounted
## Swept capsule forecast for sparse animated characters. All coordinates are
## metres in one moving rig frame. Commit the final accepted pose with remember()
## after the host's contact solve. A warning is not a compression impulse.
const Sweep = preload("swept_guard.gd")
var lookahead := 0.038
var horizon := 0.081
var skin := 0.00065
var speed_gate := 0.115
var teleport := 0.38
var n := 0
var pairs := PackedInt32Array()
var radius := PackedFloat32Array()
var owner := PackedInt32Array()
var valid := false
var history := false
var moving := 0
var candidates := 0
var forecasts := 0
var crossings := 0
var uncertain := 0
var risk := PackedFloat32Array()
var time_to_contact := PackedFloat32Array()
var point := PackedVector3Array()
var correction := PackedVector3Array()
var obstacle := PackedInt32Array()
var from_a := PackedVector3Array()
var from_b := PackedVector3Array()
var next_a := PackedVector3Array()
var next_b := PackedVector3Array()
var _low := PackedVector3Array()
var _high := PackedVector3Array()
var _scale := PackedFloat32Array()
var _active := PackedByteArray()
var _sweep := Sweep.new()

func configure(radii: PackedFloat32Array, owners: PackedInt32Array, links: PackedInt32Array) -> bool:
	if radii.size() < 2 or radii.size() != owners.size() or links.is_empty() or links.size() % 2 != 0:
		return false
	for i in radii.size():
		if not is_finite(radii[i]) or radii[i] <= 0.0 or owners[i] < -1:
			return false
	for k in range(0, links.size(), 2):
		var i := links[k]
		var j := links[k + 1]
		if mini(i, j) < 0 or maxi(i, j) >= radii.size() or owners[i] == owners[j]:
			return false
	n = radii.size()
	pairs = links.duplicate()
	owner = owners.duplicate()
	radius = radii.duplicate()
	for a in [point, correction, risk, time_to_contact, obstacle, from_a, from_b, next_a, next_b, _low, _high, _scale, _active]:
		a.resize(n)
	reset()
	return true

func _clear() -> void:
	moving = 0
	candidates = 0
	forecasts = 0
	crossings = 0
	uncertain = 0
	risk.fill(0.)
	time_to_contact.fill(INF)
	obstacle.fill(-1)
	correction.fill(Vector3.ZERO)
	point.fill(Vector3.ZERO)

func reset() -> void:
	_clear()
	history = false
	valid = false

func _check(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if n < 2 or a.size() != n or b.size() != n:
		return false
	for i in n:
		if not (a[i].is_finite() and b[i].is_finite()):
			return false
	return true

func remember(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if not _check(a, b):
		reset()
		return false
	for i in n:
		from_a[i] = a[i]
		from_b[i] = b[i]
	history = true
	return true

func _mark(i: int, j: int, at: Vector3, force: Vector3, fraction: float) -> void:
	risk[i] = maxf(risk[i], 1.0 - fraction)
	time_to_contact[i] = minf(time_to_contact[i], fraction * lookahead)
	if owner[i] < 0 or correction[i].length_squared() >= force.length_squared():
		return
	point[i] = at
	correction[i] = force
	obstacle[i] = j

## Returns false on invalid arguments. On a discontinuity the next pose
## starts a new trajectory. Only rapid approaches request motion damping.
## Static overlaps and the final resolution are left to the host solver.
func evaluate(dt: float, a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if not _check(a, b) or not is_finite(dt + lookahead + horizon + speed_gate + skin + teleport) or dt <= 0.0 \
			or minf(lookahead, horizon) <= 0.0 or minf(skin, speed_gate) < 0.0 or teleport <= 0.0:
		reset()
		return false
	_clear()
	valid = true
	if not history or dt > 0.108:
		remember(a, b)
	var stretch := lookahead / dt
	var gate := speed_gate * speed_gate * dt * dt
	for i in n:
		var da := a[i] - from_a[i]
		var db := b[i] - from_b[i]
		var travel := maxf(da.length_squared(), db.length_squared())
		if travel > teleport * teleport:
			# Per-chain animation cuts also invalidate this lane's sweep.
			from_a[i] = a[i]
			from_b[i] = b[i]
			da = Vector3.ZERO
			db = Vector3.ZERO
			travel = 0.0
		_active[i] = int(travel > gate)
		moving += _active[i]
		_scale[i] = minf(1.0, horizon / (sqrt(travel) * stretch)) if travel > 1.e-12 else 1.0
		var factor := _scale[i] * stretch
		next_a[i] = a[i] + da * factor
		next_b[i] = b[i] + db * factor
	if moving == 0:
		return true
	for i in n:
		var pad := Vector3.ONE * (radius[i] + skin * 0.5)
		_low[i] = from_a[i].min(from_b[i]).min(next_a[i]).min(next_b[i]) - pad
		_high[i] = from_a[i].max(from_b[i]).max(next_a[i]).max(next_b[i]) + pad
	for k in range(0, pairs.size(), 2):
		var i := pairs[k]
		var j := pairs[k + 1]
		if _active[i] + _active[j] == 0:
			continue
		var gap := (_low[i] - _high[j]).max(_low[j] - _high[i])
		if maxf(gap.x, maxf(gap.y, gap.z)) > 0.0:
			continue
		candidates += 1
		var mi := float(owner[i] >= 0)
		var mj := float(owner[j] >= 0)
		# Only an actual cross-through warrants a second inter-frame test.
		# Ordinary penetrations and slopes remain the discrete solver's job.
		var rel := (a[i]-from_a[i]) - (a[j]-from_a[j])
		var rel_end := (b[i]-from_b[i]) - (b[j]-from_b[j])
		var radius_sum := radius[i] + radius[j]
		var relative := maxf(rel.length_squared(), rel_end.length_squared())
		relative = maxf(relative, ((a[i]-from_a[i]) - (b[j]-from_b[j])).length_squared())
		relative = maxf(relative, ((b[i]-from_b[i]) - (a[j]-from_a[j])).length_squared())
		if relative > 0.3 * radius_sum * radius_sum:
			if _sweep.cast(from_a[i], from_b[i], a[i], b[i], radius[i], from_a[j], from_b[j], a[j], b[j], radius[j], skin, mi, mj):
				if not _sweep.valid:
					reset()
					return false
				if _sweep.exhausted:
					uncertain += 1
				elif _sweep.start_gap >= -skin and _sweep.end_gap > 0.0:
					crossings += 1
					_mark(i, j, _sweep.point_a, _sweep.delta_a, 0.0)
					_mark(j, i, _sweep.point_b, _sweep.delta_b, 0.0)
					continue
		# Clamp to the shorter prediction interval on BOTH limbs to keep
		# relative speed invariant when one segment saturates its budget.
		var scale := minf(_scale[i], _scale[j])
		var ai := a[i].lerp(next_a[i], scale / _scale[i])
		var bi := b[i].lerp(next_b[i], scale / _scale[i])
		var aj := a[j].lerp(next_a[j], scale / _scale[j])
		var bj := b[j].lerp(next_b[j], scale / _scale[j])
		if not _sweep.cast(a[i], b[i], ai, bi, radius[i], a[j], b[j], aj, bj, radius[j], skin, mi, mj):
			continue
		if not _sweep.valid:
			reset()
			return false
		if _sweep.exhausted:
			uncertain += 1
			risk[i] = 1.0
			risk[j] = 1.0
			continue
		if _sweep.start_gap < 0.0:
			continue
		forecasts += 1
		var frac := _sweep.safe_fraction * scale
		# As velocity falls the pre-contact damping vanishes. Never feed
		# prediction into contact pressure or expand the rest surface.
		var brake := 0.26 * (1.0 - frac) * smoothstep(0.18, 0.85, sqrt(relative) / dt)
		_mark(i, j, _sweep.point_a, _sweep.delta_a * brake, frac)
		_mark(j, i, _sweep.point_b, _sweep.delta_b * brake, frac)
	return true
