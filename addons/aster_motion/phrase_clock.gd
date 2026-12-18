extends RefCounted
## Time in seconds. Alternating beats share a continuous phase and velocity
## at every reversal. Each cycle spans one trough and one crest.
static func phase(seconds: float, period: float, skew: float = 0.0) -> float:
	if not is_finite(seconds) or not is_finite(period) or not is_finite(skew) or period <= 0.0:
		return 0.0
	var theta := TAU * seconds / period
	return theta + clampf(skew, -0.35, 0.35) * (1.0 - cos(theta))

static func envelope(t: float, start: float, attack: float, release: float, end: float) -> float:
	if not is_finite(t) or not (start < attack and attack <= release and release < end):
		return 0.0
	return smoothstep(start, attack, t) * (1.0 - smoothstep(release, end, t))

## A foot shifts to a new support point, dwells and returns to its own
## animated target. The vertical arc has zero velocity at both landings.
static func plant_offset(amount: float, travel: Vector3, height: float) -> Vector3:
	var v := clampf(amount, 0.0, 1.0)
	var arc := 4.0 * v * (1.0 - v)
	return travel * v + Vector3.UP * maxf(0.0, height) * arc * arc
