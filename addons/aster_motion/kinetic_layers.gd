extends RefCounted
## Contact co-contraction on a sparse anatomical graph. Each lane is a
## surface region. Inputs are unitless animation drives in [0,1]. The skin
## channel models contact indentation, not velocity-based body inertia.
## Existing volume or cloth dynamics remain sole owners of inertial motion.
var n := 0
var edges := PackedInt32Array()
var muscle := PackedFloat32Array()
var fascia := PackedFloat32Array()
var shear := PackedFloat32Array()
var skin := PackedFloat32Array()
var envelope := PackedFloat32Array()
var live_count := 0
var _rate := PackedFloat32Array()
var _coupled := PackedFloat32Array()
var _degree := PackedFloat32Array()
var _wake := PackedByteArray()
var _weights := PackedFloat32Array()
var _decay := 0.0

func configure(count: int, links: PackedInt32Array, weights := PackedFloat32Array()) -> bool:
	if count < 1 or count > 512 or links.size() % 2 != 0 or (weights.size() > 0 and 2 * weights.size() != links.size()):
		return false
	var seen := {}
	for e in range(0, links.size(), 2):
		var i := links[e]
		var j := links[e + 1]
		var key := mini(i, j) * count + maxi(i, j)
		if mini(i, j) < 0 or maxi(i, j) >= count or i == j or seen.has(key):
			return false
		if weights.size() and (not is_finite(weights[e >> 1]) or weights[e >> 1] <= 0.):
			return false
		seen[key] = true
	n = count
	edges = links.duplicate()
	_weights = weights.duplicate()
	if _weights.is_empty():
		_weights.resize(edges.size() >> 1)
		_weights.fill(1.0)
	_degree.resize(n)
	_degree.fill(0.0)
	for e in range(0, edges.size(), 2):
		_degree[edges[e]] += _weights[e >> 1]
		_degree[edges[e+1]] += _weights[e >> 1]
	for a in [muscle, fascia, shear, skin, envelope, _rate, _coupled, _wake]:
		a.resize(n)
	reset()
	return true

func reset() -> void:
	for a in [muscle, fascia, shear, skin, envelope, _rate, _coupled, _wake]:
		a.fill(0)
	live_count = 0
	_decay = 0.

## No impulse or compression on mere approach. Inactive regions are
## woken by the immediate neighbour graph, never by a global mass-spring.
func advance(dt: float, drive: PackedFloat32Array, pressure: PackedFloat32Array) -> bool:
	if not is_finite(dt) or dt <= 0.0 or n == 0 or drive.size() != n or pressure.size() != n:
		reset()
		return false
	var peak := 0.0
	for i in n:
		if not is_finite(drive[i]) or not is_finite(pressure[i]):
			reset()
			return false
		peak = maxf(peak, maxf(drive[i], pressure[i]))
	if dt > 0.108:
		reset()
		return true
	if peak <= 0.0001 and _decay <= 0.0:
		return true
	_decay = 0.75 if peak > 0.0001 else maxf(0., _decay - dt)
	if _decay == 0.0:
		reset()
		return true
	_wake.fill(0)
	_coupled.fill(0.)
	var attack := 1.0 - exp(-dt * 46.0)
	var release := 1.0 - exp(-dt * 19.0)
	var lag := 1.0 - exp(-dt * 25.0)
	for i in n:
		var src := clampf(maxf(drive[i], pressure[i] * 0.65), 0.0, 1.0)
		muscle[i] = lerpf(muscle[i], src, attack if src > muscle[i] else release)
		if muscle[i] + src + absf(skin[i]) + absf(_rate[i]) * 0.02 + fascia[i] >= 0.0001:
			_wake[i] = 1
	# Exchange a bounded fraction of each side's activation simultaneously.
	# Edge order cannot propagate a signal down multiple links in one step.
	for e in range(0, edges.size(), 2):
		var i := edges[e]
		var j := edges[e+1]
		if _wake[i] != 1 and _wake[j] != 1:
			continue
		if _wake[i] == 0:
			_wake[i] = 2
		if _wake[j] == 0:
			_wake[j] = 2
		var sent := (muscle[i] - muscle[j]) * (0.32 * _weights[e >> 1] / maxf(_degree[i], _degree[j]))
		_coupled[i] -= sent
		_coupled[j] += sent
	live_count = 0
	# Exact underdamped step for a piecewise constant pressure, stable
	# without iterating at the rendering rate. Release can overshoot a bit.
	var decay := exp(-33.0 * dt)
	var co := cos(39.0 * dt) * decay
	var si := sin(39.0 * dt) * decay / 39.0
	for i in n:
		if _wake[i] == 0:
			muscle[i] = 0.0
			fascia[i] = 0.0
			shear[i] = 0.0
			skin[i] = 0.0
			_rate[i] = 0.0
			envelope[i] = 0.0
			continue
		var propagated := muscle[i] + _coupled[i]
		fascia[i] = lerpf(fascia[i], propagated, lag)
		shear[i] = clampf((fascia[i] - muscle[i]) * 1.65, -1., 1.)
		var target := clampf(pressure[i], 0., 1.)
		var z := skin[i] - target
		var v := _rate[i]
		skin[i] = clampf(target + z * co + (v + 33. * z) * si, -0.12, 1.12)
		_rate[i] = v * co - (2610. * z + 33. * v) * si
		envelope[i] = maxf(maxf(muscle[i], fascia[i]), absf(skin[i]))
		if envelope[i] > 0.0001:
			live_count += 1
	return true

## Apply bounded co-contraction by replacing available headroom rather
## than summing two muscle profiles or a second body acceleration term.
func compose(patch: PackedVector4Array, bulge: PackedFloat32Array, slip: PackedFloat32Array, gain: float = 1.) -> bool:
	if patch.size() * 2 != n or patch.size() != bulge.size() or patch.size() != slip.size() or not is_finite(gain):
		return false
	for j in patch.size():
		if not patch[j].is_finite() or not is_finite(bulge[j] + slip[j]) or minf(bulge[j], slip[j]) < 0.:
			return false
	if live_count == 0 or gain <= 0.0:
		return true
	gain = minf(1.0, gain)
	for i in n:
		if envelope[i] < 0.0001:
			continue
		var k := i >> 1
		var side := i % 2
		var current := patch[k]
		var target := bulge[k] * clampf(1.0 - 0.42 * skin[i], 0.0, 1.0)
		var weight := maxf(muscle[i], fascia[i] * 0.47)
		current[side] = lerpf(current[side], target, gain * weight)
		current[side+2] = lerpf(current[side+2], shear[i] * slip[k], gain * minf(1., envelope[i]))
		patch[k] = current
	return true
