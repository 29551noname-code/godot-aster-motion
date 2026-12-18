extends RefCounted
## Per-actor broad phase in metres. Keep sample indices stable and call reset()
## when changing rigs or teleporting. A nearby pair only wakes narrow phase.
const HORIZON := 0.045
const GUARD := 0.0025
const RELEASE := 0.075
const RESYNC := 0.110
const MAX_LEAD := 0.32
const WAKE_SPEED := 0.12
const REST_SPEED := 0.055

var _past := PackedVector3Array()
var _now := PackedVector3Array()
var _velocity := PackedVector3Array()
var _lead := PackedVector3Array()
var _turn := PackedVector3Array()
var _size := PackedFloat32Array()
var _padding := PackedFloat32Array()
var _awake_until := PackedFloat64Array()
var _pairs := {}
var _clock := 0.0

func reset() -> void:
	for a in [_past, _now, _velocity, _lead, _turn, _size, _padding, _awake_until]:
		a.clear()
	_pairs.clear()
	_clock = 0.0

func update(dt: float, samples: PackedVector3Array, radii: PackedFloat32Array) -> bool:
	var count := samples.size()
	if not is_finite(dt) or dt <= 0.0 or count != radii.size() or count == 0:
		reset()
		return false
	var fresh := _now.size() != count or dt > RESYNC
	if fresh:
		reset()
		for a in [_past, _now, _velocity, _lead, _turn, _size, _padding, _awake_until]:
			a.resize(count)
	_clock += dt
	var blend := 1.0 - exp(-dt / 0.012)
	var decay := exp(-dt / 0.026)
	var crossed := false
	for i in count:
		var pos := samples[i]
		var radius := radii[i]
		if not is_finite(pos.length_squared()) or not is_finite(radius) or radius < 0.0:
			reset()
			return false
		var last := _now[i]
		_now[i] = pos
		_size[i] = radius
		var step := pos - last
		var length := step.length()
		if fresh or length > maxf(0.42, 11.0 * dt):
			# Drop the discontinuous segment. Still allow contact at the new pose.
			_past[i] = pos
			_velocity[i] = Vector3.ZERO
			_lead[i] = Vector3.ZERO
			_turn[i] = Vector3.ZERO
			_padding[i] = 0.0
			_awake_until[i] = 0.0
			crossed = true
			continue
		_past[i] = last
		var raw := step / maxf(dt, 0.0001)
		var prev := _velocity[i]
		var speed := raw.length()
		# Change direction immediately on reversal or abrupt braking.
		var v := raw if raw.dot(prev) <= 0.0 or speed * speed < prev.length_squared() * 0.25 else prev.lerp(raw, blend)
		_velocity[i] = v
		_lead[i] = (v * HORIZON).limit_length(MAX_LEAD)
		_turn[i] = (raw - prev) * (0.125 * dt)
		var reach := maxf(length, _lead[i].length()) + minf(0.012, _turn[i].length())
		var extra := maxf(reach, _padding[i] * decay)
		_padding[i] = extra if extra > 0.0001 else 0.0
		if speed >= WAKE_SPEED or (_awake_until[i] > _clock and speed >= REST_SPEED):
			_awake_until[i] = _clock + RELEASE
	if crossed:_pairs.clear()
	return true

func moving(i: int) -> bool:
	return i >= 0 and i < _now.size() and _awake_until[i] > _clock

func padding(i: int) -> float:
	return _padding[i] if i >= 0 and i < _now.size() else 0.0

static func _swept(a: Vector3, delta: Vector3, r2: float) -> bool:
	var d := delta.length_squared()
	if d < 1.0e-12:return false
	var t := clampf(-a.dot(delta) / d, 0.0, 1.0)
	return (a + t * delta).length_squared() <= r2

func nearby(i: int, j: int) -> bool:
	if i == j or i < 0 or j < 0 or maxi(i, j) >= _now.size():return false
	var key := (mini(i, j) << 32) | maxi(i, j)
	var r := _size[i] + _size[j] + GUARD
	var now := _now[i] - _now[j]
	var dist2 := now.length_squared()
	var bound := r + _padding[i] + _padding[j]
	if dist2 <= bound * bound:
		# Relative trajectories cancel common translation. Their difference in
		# acceleration gives a small curvature allowance on rotating limbs.
		r += minf(0.012, (_turn[i] - _turn[j]).length())
		var r2 := r * r
		if dist2 <= r2 or _swept(now, (_past[i] - _past[j]) - now, r2) or _swept(now, _lead[i] - _lead[j], r2):
			_pairs[key] = _clock + RELEASE
			return true
	if not _pairs.has(key):return false
	if _clock < _pairs[key]:return true
	_pairs.erase(key)
	return false
