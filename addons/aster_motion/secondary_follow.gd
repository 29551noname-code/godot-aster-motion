extends RefCounted
## Bounded secondary motion for a lock, a ribbon or a layer of cloth.
## One independent instance per group of similar lengths. Use the same
## local frame for all three channels. Positions in m or unwrapped tilt in
## radians work equally well. Sample once per tick, then share the result
## across the group's bones. No skeleton, asset or render dependencies.
##
## The driver follows the previous-to-current straight line within the tick.
## The response solves y'' + 2*z*w*y' + w²*y = w²*driver exactly on that
## line until a travel limit is reached. Lower frequency gives more lag,
## lower damping gives more rebound. A ratio of 1 is critically damped.
var value := Vector3.ZERO
var velocity := Vector3.ZERO
var lag := Vector3.ZERO
var ready := false
var _last := Vector3.ZERO
var _omega := TAU * 2.0
var _ratio := 0.75
var _jump := 0.0
var _range := 0.0

## Distance limits use the same units as the driver. Zero disables a limit.
## Invalid configuration leaves the existing coefficients and state intact.
func configure(hz: float, damping: float, teleport: float = 0.0, travel: float = 0.0) -> bool:
	if not is_finite(hz) or hz < 0.01 or hz > 250.0:
		return false
	if not is_finite(damping) or damping <= 0.0 or damping > 1.0:
		return false
	if not is_finite(teleport) or teleport < 0.0 or not is_finite(travel) or travel < 0.0:
		return false
	_omega = TAU * hz
	_ratio = damping
	_jump = teleport
	_range = travel
	return true

func reset() -> void:
	value = Vector3.ZERO
	velocity = Vector3.ZERO
	lag = Vector3.ZERO
	_last = Vector3.ZERO
	ready = false

## Outputs an absolute value. Use lag instead for an additive correction.
## A cut, long pause or teleport starts at the current driver with no kick.
func advance(dt: float, driver: Vector3, cut := false) -> Vector3:
	if not driver.is_finite():
		reset()
		return value
	if cut or not ready or not is_finite(dt) or dt < 0.000001 or dt > 0.1 or (_jump > 0.0 and driver.distance_squared_to(_last) > _jump * _jump):
		return _snap(driver)
	var alpha := _ratio * _omega
	var beta := _omega * sqrt(1.0 - _ratio * _ratio)
	var fade := exp(-alpha * dt)
	var s := fade * (sin(beta * dt) / beta if beta > 0.0 else dt)
	var c := fade * cos(beta * dt)
	var a := c + alpha * s
	var b := c - alpha * s
	var slope := (driver - _last) / dt
	var error := value - _last
	# Closed-form propagation, including the ramp contribution to velocity.
	lag = a * error + s * velocity + ((a - 1.0) * 2.0 * _ratio / _omega - s) * slope
	velocity = (-_omega * _omega * s) * error + b * velocity + (1.0 - a) * slope
	if _range > 0.0 and lag.length_squared() > _range * _range:
		var n := lag.normalized()
		lag = n * _range
		# Reject outward velocity relative to the driver, preserve sliding.
		velocity -= n * maxf(0.0, (velocity - slope).dot(n))
	value = driver + lag
	_last = driver
	if not value.is_finite() or not velocity.is_finite() or not lag.is_finite():
		return _snap(driver)
	return value

func _snap(driver: Vector3) -> Vector3:
	value = driver
	_last = driver
	velocity = Vector3.ZERO
	lag = Vector3.ZERO
	ready = true
	return value
