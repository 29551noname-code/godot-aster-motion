extends RefCounted
## Supplemental lumbar pitch and roll for speed loss and curved travel.
## World-space horizontal vectors are (X,Z), forward is +Z at yaw 0.
## Speed is in m/s, yaw and authored pitch/roll are radians. Positive pitch
## leans forward, positive roll leans toward -X. Feed unmodified poses.
## Use one instance per body. This filter never writes bones or foot targets.

var tilt := Vector2.ZERO
var share_delta := 0.0  # shift in left load fraction while both feet support
var support := Vector2.ZERO  # instantaneous supported feet, left then right
var acceleration := Vector2.ZERO  # filtered longitudinal / lateral, m/s²
var _position := Vector2.ZERO
var _velocity := Vector2.ZERO
var _size := 0.0
var _pressure := 0.0

func reset() -> void:
	tilt = Vector2.ZERO
	share_delta = 0.0
	support = Vector2.ZERO
	acceleration = Vector2.ZERO
	_position = Vector2.ZERO
	_velocity = Vector2.ZERO
	_size = 0.0
	_pressure = 0.0

## Time response follows the square root of the relative linear size.
## Pass gain=0 to keep sampling and release the correction smoothly.
## A discontinuity reseeds velocity without simulating a braking impulse.
func advance(dt: float, position: Vector2, velocity: Vector2, yaw: float,
		contact: Vector2, size := 1.0, authored := Vector2.ZERO, gain := 1.0) -> bool:
	if not is_finite(dt) or dt <= 0.0 or not position.is_finite() or not velocity.is_finite() \
			or not is_finite(yaw) or not contact.is_finite() or not is_finite(size) or size <= 0.0 \
			or not authored.is_finite() or not is_finite(gain):
		reset()
		return false
	var factor := sqrt(clampf(size, 0.25, 4.0))
	var h := dt / factor
	var speed := velocity.length()
	var last := _velocity.length()
	var travel := position.distance_to(_position)
	if dt > 0.115 or not is_equal_approx(_size, size) or travel > 0.44 * factor + dt * minf(last, speed):
		reset()
		_size = size
		_velocity = velocity
		last = speed
	_position = position
	var feet := contact.clampf(0.0, 1.0)
	var total := feet.x + feet.y
	support = feet / total if total > 0.0001 else Vector2.ZERO
	# Distinguish slowing from turning. A change in heading without a
	# change in travel direction must not produce centrifugal acceleration.
	var loss := minf(speed - last, 0.0)
	var direction := _velocity.normalized()
	var lateral := Vector2.ZERO
	if minf(last, speed) > 0.05 * factor:
		var heading := velocity.normalized()
		lateral = (heading - direction) * minf(last, speed)
		# An instantaneous reversal can retain exactly the same speed.
		loss -= minf(last, speed) * maxf(0.0, -direction.dot(heading))
	var axis := Vector2(cos(yaw), -sin(yaw))
	var braking := loss * direction.dot(Vector2(-axis.y, axis.x))
	var event := Vector2(braking, lateral.dot(axis)) / maxf(dt, 0.0001)
	_velocity = velocity
	acceleration = acceleration.lerp(event, 1.0 - exp(-h * 16.0))
	var drive := clampf(gain, 0.0, 1.0) * clampf(total, 0.0, 1.0)
	var wanted := Vector2(0.036 * tanh(acceleration.x / 11.0), -0.064 * tanh(acceleration.y / 8.0))
	# Only add the residual after accounting for the pose already present.
	for i in 2:
		var present := maxf(0.0, signf(wanted[i]) * authored[i])
		wanted[i] = signf(wanted[i]) * maxf(0.0, absf(wanted[i]) - present)
	wanted = wanted.limit_length(0.066) * drive
	var blend := 1.0 - exp(-h * 17.0)
	tilt = tilt.move_toward(tilt.lerp(wanted, blend), h * 0.69)
	if tilt.length_squared() < 1e-12:
		tilt = Vector2.ZERO
	# Only redistribute bilateral load. Do not preload an airborne foot.
	var demand := 0.072 * tanh(acceleration.y / 8.0) * drive
	_pressure = lerpf(_pressure, demand, blend)
	if absf(_pressure) < 0.000001:
		_pressure = 0.0
	share_delta = _pressure * smoothstep(0.0, 0.65, minf(feet.x, feet.y))
	share_delta = clampf(share_delta, -support.x, support.y)
	support += Vector2(share_delta, -share_delta)
	return true
