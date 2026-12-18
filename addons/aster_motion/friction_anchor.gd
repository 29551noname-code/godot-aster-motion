extends RefCounted
## Static friction for a persistent pair of material points, in metres.
## Supply their uncorrected relative position in a common local frame.
## The normal solve remains with ContactPair. Do not add its old shear.
const Pair = preload("contact_pair.gd")

var latched := false
var sliding := false
var slip := 0.0
var shear := Vector3.ZERO
## Normal / tangential stiffness ratio for a compliant patch.
var stiffness_ratio := 20.0
var kinetic_ratio := 0.82
var max_shear := 0.0035
var _previous := Vector3.ZERO
var _normal := Vector3.ZERO
var _scale := 0.0

func reset() -> void:
	latched = false
	sliding = false
	slip = 0.0
	shear = Vector3.ZERO
	_previous = Vector3.ZERO
	_normal = Vector3.ZERO
	_scale = 0.0

## pressure is the normal compression depth from a unit-scale pair.
## A caller with scaled geometry supplies actual offsets and its scale.
func solve(dt: float, offset: Vector3, normal: Vector3, pair: Pair, scale: float = 1.0) -> Vector3:
	if pair == null or not pair.latched or not is_finite(dt) or dt <= 0.0 or dt > 0.108 \
			or not offset.is_finite() or not normal.is_finite() or normal.is_zero_approx() \
			or not is_finite(scale) or scale <= 0.0 or not is_finite(pair.pressure) \
			or not is_finite(pair.friction) or pair.pressure <= 0.0 or pair.friction <= 0.0:
		reset()
		return Vector3.ZERO
	var n := normal.normalized()
	var step := offset - _previous
	var restart := not latched or not is_equal_approx(scale, _scale) or n.dot(_normal) < 0.5 \
			or step.length_squared() > 0.025 * 0.025 * scale * scale
	_previous = offset
	_scale = scale
	_normal = n
	latched = true
	if restart:
		shear = Vector3.ZERO
		sliding = false
		slip = 0.0
		return shear
	var trial := (shear - step).slide(n)
	var radius := maxf(0.0, minf(max_shear, stiffness_ratio * pair.pressure * pair.friction)) * scale
	var sliding_radius := clampf(kinetic_ratio, 0.0, 1.0) * radius
	# A reversal unloads the patch. Continuous slip returns to the smaller
	# kinetic cone, with re-sticking as soon as the trial fits inside it.
	sliding = trial.length() > (sliding_radius if sliding else radius) + 1.0e-8 * scale
	shear = trial.limit_length(sliding_radius) if sliding else trial
	slip = (trial - shear).length()
	return shear
