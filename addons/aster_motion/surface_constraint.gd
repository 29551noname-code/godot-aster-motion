extends RefCounted
## One persistent material point pair. Input positions are in metres in the
## same co-moving local frame, before applying this constraint's correction.
## Feed a matched point on the patch, not a newly projected point every tick.
## Use a different instance per pair. Reset on patch/actor changes.
const Anchor = preload("friction_anchor.gd")
const Pair = preload("contact_pair.gd")

var capture_distance := 0.012
var patch_radius := 0.030
var max_pull := 0.006
var max_push := 0.018
var friction := 0.56
var preload_depth := 0.00023
var full_pressure_depth := 0.004
var teleport_distance := 0.25

var active := false
var hand_delta := Vector3.ZERO
var surface_delta := Vector3.ZERO
var pressure := 0.0 # Normalised compression signal, not a force in newtons.
var slip := 0.0 # Unabsorbed tangential motion in metres this step.
var sliding := false

var _pair := Pair.new()
var _anchor := Anchor.new()
var _last_hand := Vector3.ZERO
var _last_surface := Vector3.ZERO

func reset() -> void:
	active = false
	hand_delta = Vector3.ZERO
	surface_delta = Vector3.ZERO
	pressure = 0.0
	slip = 0.0
	sliding = false
	_pair.reset()
	_anchor.reset()

func _sleep() -> bool:
	if active:
		reset()
	return false

## Outward surface normal. Gap is the requested rest distance. Hold permits
## bounded approach inside the capture range. A free point only pushes out.
## A zero mobility pins that side. Apply both deltas once to this frame's
## inputs. They are total offsets, not increments for integrating over time.
func step(dt: float, hand: Vector3, surface: Vector3, normal: Vector3,
		gap: float, hold: bool, weight: float = 1.0,
		hand_mobility: float = 1.0, surface_mobility: float = 0.35) -> bool:
	if not is_finite(dt) or dt <= 0.0 or dt > 0.108 or not is_finite(weight) or weight <= 0.0 \
			or not hand.is_finite() or not surface.is_finite() or not normal.is_finite() \
			or not is_finite(gap) or gap < 0.0 or not is_finite(hand_mobility) \
			or not is_finite(surface_mobility) or hand_mobility < 0.0 or surface_mobility < 0.0:
		return _sleep()
	var total := hand_mobility + surface_mobility
	var norm2 := normal.length_squared()
	if total <= 0.0 or not is_finite(total) or norm2 <= 1.0e-12 or not is_finite(norm2) \
			or not is_finite(patch_radius) or patch_radius <= 0.0 or not is_finite(capture_distance) \
			or not is_finite(max_push) or not is_finite(max_pull) or not is_finite(friction) \
			or not is_finite(full_pressure_depth) or full_pressure_depth <= 0.0 \
			or not is_finite(preload_depth) or not is_finite(teleport_distance):
		return _sleep()
	var n := normal / sqrt(norm2)
	var offset := hand - surface
	var error := offset.dot(n) - gap
	if not is_finite(error) or (error >= 0.0 and not hold) or error >= capture_distance \
			or offset.slide(n).length_squared() > patch_radius * patch_radius:
		return _sleep()
	# A world teleport can preserve the pair's relative vector exactly.
	# Discard stored tangential strain even for that case.
	if active and (hand.distance_squared_to(_last_hand) > teleport_distance * teleport_distance \
			or surface.distance_squared_to(_last_surface) > teleport_distance * teleport_distance):
		reset()
	active = true
	_last_hand = hand
	_last_surface = surface
	var blend := minf(1.0, weight)
	var correction := clampf(-error, -maxf(0.0, max_pull), maxf(0.0, max_push))
	if error > 0.0:
		# Unload before losing the patch instead of dropping a full pull.
		correction *= 1.0 - smoothstep(capture_distance * 0.6, capture_distance, error)
	correction *= blend
	# Friction consumes compression only. Reaching through an open gap
	# cannot drag the patch sideways. Keep the unilateral stop immediate.
	var compression := maxf(0.0, correction)
	if hold:
		compression += blend * maxf(0.0, preload_depth) * (1.0 - smoothstep(0.0, 0.0005, error + correction))
	_pair.latched = compression > 0.0
	_pair.pressure = compression
	_pair.friction = maxf(0.0, friction)
	pressure = minf(1.0, compression / full_pressure_depth)
	var shear := _anchor.solve(dt, offset, n, _pair)
	sliding = _anchor.sliding
	slip = _anchor.slip
	var delta := correction * n + shear * blend
	hand_delta = delta * (hand_mobility / total)
	surface_delta = -delta * (surface_mobility / total)
	return true
