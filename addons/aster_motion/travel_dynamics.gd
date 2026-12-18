extends RefCounted
## One state per character. All translations use meters, angles use radians.
## Body axes are +Z forward, +X to the actor's left. Supply the moving root
## before the animation (never feed a bone influenced by these offsets).
## Add chest and hips in root space; neck is relative to chest, eyes to head.
## Does not change gameplay velocity, phase, skeleton or input state.
enum Landing { NONE, BRUSH, SETTLE, BRACE }

var shift := Vector3.ZERO
var hips := Vector3.ZERO
var chest := Vector3.ZERO
var neck := Vector3.ZERO
var gaze := Vector2.ZERO
var sector := -1 # 0 forward, 1 diagonal left, 2 left, ... 7 diagonal right
var launch := 0.0
var braking := 0.0
var landing := Landing.NONE
var impact := 0.0
var landing_age := 10.0
var drop := 0.0
var speed := 0.0
var _position := Vector3.INF
var _yaw := 0.0
var _pace := 0.0
var _was_air := false
var _apex := 0.0
var _sink_speed := 0.0
var _push := Vector2.ZERO
var _stance := 0.0
var _drive := 0.0
var _launch_t := 10.0
var _pursuit := Vector4.ZERO
var _brake_load := 0.0
var _running := false
var _fall_look := 0.0
var _scale := 1.0
var _launch_side := 0.0

func reset() -> void:
	_position = Vector3.INF
	_yaw = 0.0
	_pace = 0.0
	_was_air = false
	_apex = 0.0
	_sink_speed = 0.0
	_push = Vector2.ZERO
	_stance = 0.0
	_drive = 0.0
	_launch_t = 10.0
	_pursuit = Vector4.ZERO
	_brake_load = 0.0
	_running = false
	_fall_look = 0.0
	_scale = 1.0
	_launch_side = 0.0
	shift = Vector3.ZERO
	hips = Vector3.ZERO
	chest = Vector3.ZERO
	neck = Vector3.ZERO
	gaze = Vector2.ZERO
	sector = -1
	launch = 0.0
	braking = 0.0
	landing = Landing.NONE
	impact = 0.0
	landing_age = 10.0
	drop = 0.0
	speed = 0.0

static func _envelope(time: float, peak: float, end: float) -> float:
	return smoothstep(0.0, peak, time) * (1.0 - smoothstep(peak, end, time))

## Course is the desired horizontal heading in world space; velocity is
## measured from root displacement. support is left minus right in [-1,1].
## scale is a uniform world-space scale; output shift is in unscaled meters.
## A discontinuity returns false and primes the next tick at zero amplitude.
func advance(dt: float, position: Vector3, yaw: float, course: Vector3,
		airborne: bool, vertical: float, support := 0.0, scale := 1.0) -> bool:
	if not is_finite(dt) or dt <= 0.0 or dt > 0.11 or not position.is_finite() \
			or not is_finite(yaw) or not course.is_finite() or not is_finite(vertical) \
			or not is_finite(support) or not is_finite(scale) or scale < 0.01:
		reset()
		return false
	var arc := wrapf(yaw - _yaw, -PI, PI)
	var delta := (position - _position) / scale
	var planar := Vector3(delta.x, 0, delta.z)
	if not _position.is_finite() or absf(scale - _scale) > 0.001 * scale \
			or absf(arc) > 18.0 * dt or absf(delta.y) > maxf(0.5, dt * 22.0) \
			or planar.length_squared() > pow(13.0 * dt, 2.0):
		reset()
		_position = position
		_scale = scale
		_yaw = yaw
		_was_air = airborne
		_apex = position.y
		_sink_speed = maxf(0.0, -vertical / scale) if airborne else 0.0
		return false
	var prev_yaw := _yaw
	_position = position
	_yaw = yaw
	course.y = 0.0
	var traveling := course.length_squared() > 0.001
	var old_speed := speed
	speed = planar.length() / dt
	_landing(dt, airborne, vertical / scale, position.y)
	# Slope of the speed envelope, not per-frame acceleration. A sprint to
	# walk transition has a clear brake response even if the key stays down.
	var load := clampf((_pace - speed) / 3.5, 0.0, 1.0)
	_pace = maxf(speed, (_pace + 1.12) * exp(-dt * 3.35) - 1.12)
	if airborne or _was_air:
		_pace = speed
		load = 0.0
	_brake_load = lerpf(_brake_load, load, 1.0 - exp(-dt * (28.0 if load > _brake_load else 11.5)))
	braking = 0.0 if airborne else _brake_load
	if braking < 0.0001: braking = 0.0
	_stance = lerpf(_stance, clampf(support, -1.0, 1.0), 1.0 - exp(-dt * 22.0))
	if airborne:
		_running = false
		_launch_t = 10.0
	elif not _running and not _was_air and speed > 0.16 and traveling and old_speed < 0.17:
		var desired := course.normalized().rotated(Vector3.UP, -prev_yaw)
		_push = Vector2(desired.x, desired.z)
		sector = posmod(roundi(atan2(_push.x, _push.y) * 4.0 / PI), 8)
		_launch_side = _stance
		_launch_t = 0.0
		_drive = 0.0
		_running = true
	elif speed < 0.055 or _was_air:
		_running = speed > 0.16
	_launch_t += dt
	if _launch_t < 0.36:
		_drive = maxf(_drive, smoothstep(0.08, 3.8, speed))
	launch = _envelope(_launch_t, 0.107, 0.36) * (0.64 + 0.36 * _drive)
	if launch == 0.0: sector = -1
	launch *= 1.0 - 0.88 * braking
	# The eyes acquire a changing course first. The hips wait for the
	# support transfer. A pivot at +/-PI follows the actual direction.
	var gap := wrapf(atan2(course.x, course.z) - yaw, -PI, PI) if traveling else 0.0
	if absf(gap) > 2.4 and absf(arc) > 0.0001: gap = signf(arc) * absf(gap)
	var turn := signf(gap) * smoothstep(0.035, 1.19, absf(gap))
	turn *= smoothstep(0.025, 0.52, maxf(speed, absf(arc / dt) * 0.21))
	if airborne: turn *= 0.42
	var rates := Vector4(65.0, 25.0, 14.0, 8.0)
	for i in 4:
		var value := lerpf(_pursuit[i], turn, 1.0 - exp(-dt * rates[i]))
		_pursuit[i] = 0.0 if absf(value) < 0.00005 else value
	var descend := smoothstep(1.7, 5.8, -vertical / scale) if airborne else 0.0
	_fall_look = lerpf(_fall_look, descend, 1.0 - exp(-dt * (22.0 if airborne else 9.0)))
	if _fall_look < 0.00005: _fall_look = 0.0
	_shape()
	_was_air = airborne
	return true

func _landing(dt: float, airborne: bool, vertical: float, height: float) -> void:
	if airborne:
		if not _was_air:
			_apex = height
			_sink_speed = 0.0
		_apex = maxf(_apex, height)
		_sink_speed = maxf(_sink_speed, -vertical)
		landing = Landing.NONE
		landing_age = 10.0
		drop = 0.0
		impact = 0.0
	elif _was_air:
		drop = maxf(0.0, (_apex - height) / _scale)
		landing_age = 0.0
		# Position and approach speed are both sampled before the game
		# resets vertical velocity. Blend through the two style boundaries.
		if drop > 1.36 or _sink_speed > 7.15:
			landing = Landing.BRACE
		elif drop > 0.32 or _sink_speed > 3.6:
			landing = Landing.SETTLE
		else:
			landing = Landing.BRUSH
		impact = clampf(maxf(sqrt(drop * 0.5), _sink_speed / 8.5), 0.0, 1.0)
	else:
		landing_age += dt
		if landing_age > 0.84:
			landing = Landing.NONE
			impact = 0.0
			drop = 0.0

func _shape() -> void:
	var glance := _pursuit.x
	var follow := _pursuit.y
	var trunk := _pursuit.z
	var settle := _pursuit.w
	var push_x := _push.x * launch
	var push_z := _push.y * launch
	var sink := 0.0
	var catch_up := 0.0
	var release := 0.0
	if landing != Landing.NONE:
		var time := landing_age / (0.235 + 0.409 * impact)
		sink = _envelope(time, 0.235, 0.86) * impact
		catch_up = _envelope(time, 0.315, 0.97) * impact
		release = _envelope(time - 0.58, 0.25, 0.53) * impact
	var heel := _launch_side * launch
	shift = Vector3(0.014 * push_x + 0.012 * heel + 0.006 * trunk,
			-0.015 * launch - 0.019 * braking - 0.032 * sink + 0.006 * release,
			0.011 * push_z - 0.019 * braking - 0.013 * sink)
	hips = Vector3(0.029 * push_z - 0.052 * braking + 0.041 * sink,
			0.058 * settle - 0.031 * push_x, 0.018 * heel - 0.026 * push_x)
	chest = Vector3(0.077 * push_z - 0.123 * braking + 0.087 * catch_up - 0.032 * release,
			0.109 * trunk + 0.029 * push_x, -0.043 * push_x - 0.029 * trunk - 0.012 * heel)
	neck = Vector3(-0.63 * chest.x + 0.069 * _fall_look + 0.038 * catch_up,
			0.196 * follow - chest.y, -0.44 * chest.z + 0.021 * (follow - trunk))
	gaze = Vector2(0.148 * glance - 0.058 * follow, 0.084 * _fall_look - 0.031 * catch_up)
