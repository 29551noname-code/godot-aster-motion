extends RefCounted
## Resolve bilateral contact, weight transfer and short landing transients.
## Input velocities are metres per second. All outputs are unitless.
var demand := Vector2.ZERO
var support := Vector2.ZERO
var strain := Vector4.ZERO
var _vertical := 0.0
var _speed := 0.0
var _primed := false

func reset() -> void:
	demand = Vector2.ZERO
	support = Vector2.ZERO
	strain = Vector4.ZERO
	_vertical = 0.0
	_speed = 0.0
	_primed = false

## Use left_share only during double support. A negative value lets the input
## contact ratio drive balance. Downward movement has negative velocity_y.
func advance(delta: float, feet: Vector2, left_share := -1.0, velocity_y := 0.0,
		speed := 0.0, squat_rate := 0.0) -> bool:
	if not is_finite(delta) or delta <= 0.0 or not feet.is_finite() or not is_finite(left_share) \
			or not is_finite(velocity_y) or not is_finite(speed) or not is_finite(squat_rate):
		reset()
		return false
	if delta > 0.115:
		reset()
	var active := feet.clampf(0.0, 1.0)
	var total := active.x + active.y
	demand = active / total if total > 0.0001 else Vector2.ZERO
	if minf(active.x, active.y) > 0.01 and left_share >= 0.0:
		var share := clampf(left_share, 0.0, 1.0)
		demand = Vector2(share, 1.0 - share)
	var current := clampf(velocity_y, -8.0, 8.0)
	var horizontal := maxf(0.0, speed)
	if not _primed:
		_vertical = current
		_speed = horizontal
		support = demand
		_primed = true
		return true
	support = support.lerp(demand, 1.0 - exp(-delta * 29.0))
	# Compare the change over a 60 Hz reference interval. A long frame
	# must not turn a normal landing into a larger impulse.
	var landing := clampf((current - _vertical) * (1.0 - exp(-25.0 / 60.0)) * 0.17, 0.0, 0.67)
	_vertical = lerpf(_vertical, current, 1.0 - exp(-delta * 25.0))
	var braking := clampf((_speed - horizontal) / maxf(delta, 0.001) / 14.0, 0.0, 1.0)
	_speed = horizontal
	var impulse := landing + 0.46 * braking + 0.049 * maxf(0.0, squat_rate)
	# Only a planted foot receives new load. Old motion can decay in flight.
	for side in 2:
		var target := clampf(impulse * demand[side], 0.0, 1.0)
		strain[side] = maxf(strain[side] * exp(-delta * 12.7), target)
		strain[side + 2] = lerpf(strain[side + 2], strain[side], 1.0 - exp(-delta * 21.0))
	return true
