extends RefCounted
## Short, event-driven transition for a selected set of local rotations.
## Capture pre-constraint poses. Apply the output before anchors and collisions.
var remaining := 0.0
var _time := 0.0
var _previous: Array[Quaternion] = []
var _velocity := PackedVector3Array()
var _start: Array[Quaternion] = []
var _launch := PackedVector3Array()
var output: Array[Quaternion] = []

func reset() -> void:
	remaining = 0.0
	_previous.clear()
	_velocity.clear()
	_start.clear()
	_launch.clear()
	output.clear()

## Smoothstep with vanishing speed and acceleration at both ends.
static func smootherstep(t: float) -> float:
	var u := clampf(t, 0.0, 1.0)
	return u*u*u * (10.0 + u * (-15.0 + 6.0*u))

func step(target: Array[Quaternion], dt: float, begin: bool, duration := 0.22) -> bool:
	if target.is_empty() or not is_finite(dt) or dt <= 0.0 or dt > 0.1 \
			or not is_finite(duration) or duration <= 0.0:
		reset()
		return false
	for q in target:
		if not q.is_finite() or not q.is_normalized():
			reset()
			return false
	if _previous.size() != target.size():
		reset()
		_previous.assign(target)
		output.assign(target)
		_velocity.resize(target.size())
		return false
	if begin:
		_time = maxf(dt, duration)
		remaining = _time
		_start.assign(_previous)
		_launch = _velocity.duplicate()
	remaining = maxf(0.0, remaining - dt)
	var phase := 1.0 - remaining / maxf(_time, dt)
	var blend := smootherstep(phase)
	# Decay outgoing velocity before tracking the destination at full weight.
	var lead := (_time - remaining) * (1.0 - phase) * (1.0 - phase)
	for i in target.size():
		var value := target[i]
		if remaining > 0.0:
			var spin := _launch[i] * lead
			var from := _start[i]
			if spin.length_squared() > 1.0e-12:
				from = Quaternion(spin.normalized(), spin.length()) * from
			value = from.slerp(value, blend).normalized()
		output[i] = value
		var delta := (value * _previous[i].inverse()).normalized()
		if delta.w < 0.0:
			delta = -delta
		var xyz := Vector3(delta.x, delta.y, delta.z)
		var length := xyz.length()
		_velocity[i] = xyz * minf(6.0, 2.0 * atan2(length, delta.w) / dt) / length if length > 1.0e-7 else Vector3.ZERO
		_previous[i] = value
	return remaining > 0.0
