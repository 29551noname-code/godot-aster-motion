extends RefCounted
## Additive yaw for a driven turn, in radians. Supply measured root yaw and
## remaining desired heading in the same frame. Use one instance per actor.
## The eyes turn within the head. Head and thorax are relative to the root,
## so subtract thorax from head once when applying neck rotations.
## The pelvis retains its authored support motion. No transforms are written.

var eyes := 0.0
var head := 0.0
var thorax := 0.0
var arm_brake := 0.0
var wrist_lag := 0.0
var _last_yaw := INF

func reset() -> void:
	wrist_lag = 0.0
	_last_yaw = INF
	eyes = 0.0
	head = 0.0
	thorax = 0.0
	arm_brake = 0.0

func advance(dt: float, yaw: float, remaining: float, free: float = 1.0) -> void:
	if dt <= 0.0 or dt > 0.1 or not is_finite(dt) or not is_finite(yaw) or not is_finite(remaining) or not is_finite(free):
		reset()
		return
	var old := _last_yaw
	_last_yaw = yaw
	if not is_finite(old):
		return
	var arc := wrapf(yaw - old, -PI, PI)
	var rate := arc / dt
	if absf(rate) > 16.0 or absf(arc) > 1.25:
		reset()
		return
	# A close reversal at +/-pi must follow the chosen physical pivot.
	var gap := wrapf(remaining, -PI, PI)
	if absf(gap) > 2.35:
		gap = signf(arc) * absf(gap)
	var effort := smoothstep(0.6, 5.5, absf(rate))
	var lead := signf(arc) * effort * smoothstep(0.035, 0.82, signf(arc) * gap)
	var freedom := clampf(free, 0.0, 1.0)
	eyes = _ease(eyes, lead * 0.157, dt, 96.0)
	head = _ease(head, lead * 0.251, dt, 52.0)
	thorax = _ease(thorax, lead * 0.028 * freedom, dt, 13.0)
	# Small inertial lag of free palms about the vertical axis, in root space.
	wrist_lag = _ease(wrist_lag, -signf(arc) * effort * 0.124, dt, 34.0) * freedom
	# Ease into the speed limit. Avoid braking the hand abruptly on the first frame.
	arm_brake = _ease(arm_brake, effort, dt, 35.0 if effort > arm_brake else 14.0) * freedom
	if arm_brake < 0.0001:
		arm_brake = 0.0

static func _ease(value: float, target: float, dt: float, rate: float) -> float:
	var next := lerpf(value, target, 1.0 - exp(-dt * rate))
	return 0.0 if absf(next) < 0.00001 else next
