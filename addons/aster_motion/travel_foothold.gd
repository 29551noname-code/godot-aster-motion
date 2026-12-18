extends RefCounted
## A stopped landing should not snap directly to the idle foot marks.
## Supply the original ankle target in world space once per foot and frame.
## Only the horizontal coordinates of an eligible landing are pinned.
## Pressure, slopes, stairs, stepping out and support flags are caller-owned.
var planted := false
var active := false
var _last_air := Vector3.INF
var _anchor := Vector3.INF
var _duration := 0.0
var _start := 0.0
var _previous_age := -1.0

func reset() -> void:
	active = false
	planted = false
	_last_air = Vector3.INF
	_anchor = Vector3.INF
	_previous_age = -1.0

## Optional feedback from the last solved airborne pose. Leg IK may be
## damping a few centimeters behind its target. Never sample a new pose
## after taking load, or the anchor itself would become a feedback loop.
func observe_before_load(ankle: Vector3, scale: float) -> bool:
	if not _last_air.is_finite() or not ankle.is_finite() or not is_finite(scale) or scale <= 0.0:
		return false
	if ankle.distance_squared_to(_last_air) > 0.0036 * scale * scale:
		return false
	_last_air = ankle
	return true

func solve(target: Vector3, is_grounded: bool, airborne: bool, may_hold: bool,
		age: float, impact: float, scale: float, second: bool, root_drop := 0.0) -> Vector3:
	if not target.is_finite() or not is_finite(age) or not is_finite(impact) \
			or not is_finite(scale) or scale <= 0.0 or age < 0.0 or not is_finite(root_drop):
		reset()
		return target
	if airborne:
		reset()
		_last_air = target
		return target
	if not is_grounded or not may_hold or age < _previous_age:
		reset()
		planted = is_grounded
		return target
	_previous_age = age
	planted = is_grounded
	if _last_air.is_finite():
		var offset := (_last_air - target) / scale
		_last_air = Vector3.INF
		# Never lock an arbitrary swing, teleport or reentry.
		# A slow render tick can span a large vertical root displacement.
		# Compare the relative pose change before rejecting that sample.
		var fall := clampf(root_drop / scale, 0.0, 0.56)
		if age > 0.005 or absf(offset.y - fall) > 0.36:
			return target
		offset.y = 0.0
		if offset.length_squared() > 0.14 * 0.14 or offset.length_squared() < 0.002 * 0.002:
			return target
		_anchor = target + offset.limit_length(0.066) * scale
		var strength := clampf(impact, 0.0, 1.0)
		_duration = 0.123 + 0.054 * strength
		_start = 0.09 + 0.195 * strength + (_duration + 0.028) * int(second)
		active = true
	if not active: return target
	var d := (_anchor - target) / scale
	d.y = 0.0
	if d.length_squared() > 0.09 * 0.09 or age >= _start + _duration:
		active = false
		return target
	var t := clampf((age - _start) / _duration, 0.0, 1.0)
	var arch := 16.0 * t * t * (1.0 - t) * (1.0 - t)
	var ease := t * t * t * (10.0 - 15.0 * t + 6.0 * t * t)
	planted = t <= 0.0
	var lift := minf(0.022, 0.40 * d.length()) * arch
	return target + (d * (1.0 - ease) + Vector3.UP * lift) * scale


## Preparation weight and signed stance depth in meters. Solve the remaining
## time to ground from the downward speed and the caller's gravity. Clamping
## the travel time rather than height gives low steps time to settle, too.
static func approach(clearance: float, vertical: float, gravity: float) -> Vector2:
	if not is_finite(clearance) or not is_finite(vertical) or not is_finite(gravity) \
			or clearance < 0.0 or vertical > 0.0 or gravity <= 0.0: return Vector2.ZERO
	var speed := sqrt(vertical * vertical + 2.0 * gravity * clearance)
	var seconds := 2.0 * clearance / maxf(0.0001, speed - vertical)
	return Vector2(1.0 - smoothstep(0.078, 0.195, seconds),
			0.014 + 0.032 * smoothstep(2.1, 7.45, speed))
