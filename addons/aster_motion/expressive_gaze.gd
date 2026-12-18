extends RefCounted
## Rig-independent fixation and facial cues for an authored performance.
## Inputs are absolute time (seconds), viewer-relative angles (radians, +right
## and +up), and normalised expression weights. Write outputs to the rig once.
## No frame history or shared RNG. Replays and timeline seeks are deterministic.

var gaze := Vector2.ZERO # Eye angles relative to the head, in radians.
var brow := 0.0 # Positive frown, negative brow lift.
var lids := 0.0 # Positive wider, negative narrower, before blink masking.
var pupil := 0.0 # Pupil contraction.
var corner := 0.0 # Mouth corner lift.
var cheek := 0.0 # Lower lid lift from smiling.

## Eye travel with zero speed and acceleration at either end.
static func ramp(time: float, start: float, duration: float) -> float:
	if not is_finite(time) or not is_finite(start) or not is_finite(duration) or duration <= 0.0:
		return 0.0
	var x := clampf((time - start) / duration, 0.0, 1.0)
	return x * x * x * (10.0 + x * (6.0 * x - 15.0))

## Schedule these in actor time, independently of the head animation.
## The recovery may be slower than the outward saccade.
static func glance(time: float, start: float, rise: float, dwell: float, fall: float) -> float:
	if not is_finite(dwell) or dwell < 0.0 or not is_finite(fall) or fall <= 0.0:
		return 0.0
	return ramp(time, start, rise) * (1.0 - ramp(time, start + rise + dwell, fall))

## Small held changes of fixation instead of per-frame white noise.
## A slot begins at the preceding target so the slot boundary is continuous.
static func _point(slot: float) -> Vector2:
	return Vector2(sin(2.21 * slot + 1.7), cos(1.43 * slot - 0.4)) * Vector2(0.0082, 0.0045)

static func drift(time: float) -> Vector2:
	if not is_finite(time):return Vector2.ZERO
	var phase := time / 0.73
	var slot := floorf(phase)
	var start := 0.27 + 0.21 * sin(4.1 * slot)
	var blend := ramp(phase - slot, start, 0.15)
	return _point(slot - 1.0).lerp(_point(slot), blend)

func reset() -> void:
	gaze = Vector2.ZERO
	brow = 0.0
	lids = 0.0
	pupil = 0.0
	corner = 0.0
	cheek = 0.0

## target and head must share an angular frame. Pass a scaled head angle
## to leave some tracking to the neck. The host applies the actual blink.
## Setting micro to zero keeps a precise fixation for close interaction.
func sample(time: float, target: Vector2, head: Vector2, tension: float,
		alert: float, amusement: float, blink := 0.0, micro := 1.0) -> bool:
	if not target.is_finite() or not head.is_finite() or not is_finite(time) \
			or not is_finite(tension) or not is_finite(alert) or not is_finite(amusement) \
			or not is_finite(blink) or not is_finite(micro):
		reset()
		return false
	var focus := clampf(tension, 0.0, 1.0)
	var interest := clampf(alert, 0.0, 1.0)
	var smile := clampf(amusement, 0.0, 1.0)
	var quiet := (1.0 - 0.46 * focus) * (1.0 - clampf(blink, 0.0, 1.0))
	var offset := drift(time) * (quiet * clampf(micro, 0.0, 1.0))
	gaze = (target - head + offset).clamp(Vector2(-0.20, -0.15), Vector2(0.20, 0.15))
	brow = clampf(focus * (1.0 - 0.35 * smile) - 0.17 * interest, -1.0, 1.0)
	# Opening the upper lid reveals the gaze on an upward look.
	lids = clampf(interest * 0.84 + gaze.y * 0.70 - focus * (0.19 + 0.46 * focus) - 0.20 * smile, -1.0, 1.0)
	pupil = clampf(0.17 * focus + 0.19 * interest - 0.09 * smile, 0.0, 1.0)
	corner = smile * (1.0 - 0.23 * focus)
	cheek = 0.16 * smoothstep(0.05, 0.68, smile)
	return true
