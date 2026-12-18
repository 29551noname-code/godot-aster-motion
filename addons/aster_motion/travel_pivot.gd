extends RefCounted
## Supplemental support through a contact handoff. Feed the world-space
## pivot with the shoe roll subtracted. The original controller still owns
## contact flags, yaw, vertical placement, and toe roll. One instance per foot.
var offset := Vector3.ZERO
var _point := Vector3.INF

func reset() -> void:
	offset = Vector3.ZERO
	_point = Vector3.INF

## Cut a new anchor on a riser or large target change; never drag one
## tread onto another. The small residual is paid back *during swing*.
func correction(dt: float, pivot: Vector3, planted: bool, scale := 1.0) -> Vector3:
	if not is_finite(dt) or dt <= 0.0 or dt > 0.1 or not pivot.is_finite() \
			or not is_finite(scale) or scale <= 0.0:
		reset()
		return offset
	if not planted:
		_point = Vector3.INF
		offset = offset.move_toward(Vector3.ZERO, 1.35 * dt * scale)
		return offset
	if _point.is_finite() and absf(_point.y - pivot.y) < 0.022 * scale:
		var required := _point - pivot
		required.y = 0.0
		if required.length_squared() < (0.128 * scale) * (0.128 * scale):
			offset = required
			return offset
	_point = pivot
	offset = Vector3.ZERO
	return offset

## Re-enter a running cycle inside support instead of touching down at
## toe-off. Give the supporting shoe a remaining distance it can reach.
## The returned phase is BEFORE advancing the first grounded tick.
static func touchdown_phase(initial: float, speed: float, stride: float,
		contact_length: float, dt: float) -> float:
	if not is_finite(initial) or not is_finite(speed) or not is_finite(stride) \
			or not is_finite(contact_length) or not is_finite(dt) or speed <= 0.0 \
			or stride <= 0.0 or contact_length <= 0.0 or dt <= 0.0 or dt > 0.1:
		return initial
	var travel := clampf(contact_length, 0.0, stride)
	var phase := (travel * 0.47 - speed * dt) / stride
	return minf(initial, maxf(0.0, phase))


## A short first recovery after touchdown covers a large distance. Integrate
## an eased-in, level, eased-out velocity instead of easing the same step
## twice. The first derivative is zero at both ends and peaks at 4/3.
static func recovery(fraction: float) -> float:
	if not is_finite(fraction): return 0.0
	var u := clampf(fraction, 0.0, 1.0)
	var t := minf(u, 1.0 - u)
	var ramp := 0.25
	var x := t / ramp
	var area := ramp * x * x * x * (1.0 - 0.5 * x) if t < ramp else t - 0.5 * ramp
	var offset := area / (1.0 - ramp)
	return offset if u <= 0.5 else 1.0 - offset
