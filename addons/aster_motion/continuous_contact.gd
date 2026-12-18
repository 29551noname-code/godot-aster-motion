extends "surface_constraint.gd"
## Rate-limit changes of *correction*, never the hand's animated trajectory.
## One instance per contact. Corrections are in metres in a common pose frame.
## The outward half-space is mandatory, including on the first step of impact.
var speed := 0.104
var response_rate := 34.0
var _prior := Vector3.ZERO
var _authority := 0.0
var _point := Vector3.ZERO

func reset() -> void:
	super.reset()
	_prior = Vector3.ZERO
	_authority = 0.0
	_point = Vector3.ZERO

## Adjacent features on the same pair of bodies can inherit the correction,
## but must never reuse friction, pressure or the previous material anchor.
## Call reset() instead for separation, a new object or a discontinuity.
func handoff() -> void:
	super.reset()

func step(dt: float, hand: Vector3, surface: Vector3, normal: Vector3,
		gap: float, hold: bool, weight: float = 1.0,
		hand_mobility: float = 1.0, surface_mobility: float = 0.35) -> bool:
	if not super.step(dt,hand,surface,normal,gap,hold,weight,hand_mobility,surface_mobility):
		reset()
		return false
	var alpha := minf(1.0, weight)
	var goal := hand_delta - surface_delta
	var n := normal.normalized()
	if _authority > 0. and speed > 0. and response_rate > 0. and is_finite(speed) and is_finite(response_rate) \
			and hand.distance_squared_to(_point) < teleport_distance * teleport_distance:
		# Lowering authority releases the constraint without a trailing pull.
		var start := _prior * minf(1., alpha/_authority)
		var step_size := speed * dt
		var change := ((goal - start) * (1.0 - exp(-response_rate * dt))).limit_length(step_size)
		var accepted := start + change
		# Anticipatory pull may close progressively. Outward projection must
		# be applied immediately even when the system cannot meet both limits.
		accepted += n * maxf(.0, (goal-accepted).dot(n))
		if not hold:
			accepted = accepted.slide(n) + n * goal.dot(n)
		hand_delta = accepted * (hand_mobility/(hand_mobility+surface_mobility))
		surface_delta = -accepted * (surface_mobility/(hand_mobility+surface_mobility))
		if (accepted-goal).dot(n) > .0005:
			pressure = 0.
			slip = 0.
			sliding = false
			_anchor.reset()
	_prior = hand_delta - surface_delta
	_authority = alpha
	_point = hand
	return true
