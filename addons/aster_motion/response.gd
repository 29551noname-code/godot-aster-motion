extends RefCounted
## A single actor's regional surface response. SI units, +Y up, +Z forward.
## These are bounded animation controls, not measurements of biological force.

const COUNT := 16
const SOURCE := [2, 0, 0, 1, 2, 7, 5, 5]
const TARGET := [2, 3, 4, 4, 3, 7, 7, 6]
const LAG := [0.043, 0.051, 0.040, 0.039, 0.032, 0.046, 0.048, 0.037]

# Tuning is per instance. Order: shoulder, back, biceps, triceps, forearm,
# quadriceps, hamstrings and calf. Even output channels are on the left.
var bulge := PackedFloat32Array([0.003, 0.002, 0.004, 0.003, 0.002, 0.004, 0.003, 0.002])
var slip_range := PackedFloat32Array([0.0008, 0.001, 0.001, 0.0007, 0.0009, 0.0014, 0.001, 0.0008])
var muscle := PackedFloat32Array()
var slide := PackedFloat32Array()
var compression := PackedFloat32Array()
var inertia := PackedVector3Array()
var drive := PackedFloat32Array()
var _near := PackedFloat32Array()
var _far := PackedFloat32Array()
var _anchors := PackedVector3Array()
var _speed := PackedVector3Array()
var _angles := PackedVector2Array()
var _rate := PackedVector2Array()
var _primed := false
var _dt := 0.0
var _blend := 0.0
var _fresh := true
var simulate_inertia := true

func _init() -> void:
	for band in [muscle, slide, compression, inertia, drive, _near, _far, _anchors, _speed]:
		band.resize(COUNT)
	_angles.resize(4)
	_rate.resize(4)
	reset()

func reset() -> void:
	for band in [muscle, slide, compression, drive, _near, _far]:
		band.fill(0.0)
	inertia.fill(Vector3.ZERO)
	_anchors.fill(Vector3.ZERO)
	_speed.fill(Vector3.ZERO)
	_angles.fill(Vector2.ZERO)
	_rate.fill(Vector2.ZERO)
	_primed = false

func begin(delta: float) -> void:
	_fresh = not _primed or delta > 0.108
	_dt = maxf(delta, 0.0001)
	_blend = 1.0 if _fresh else 1.0 - exp(-_dt / 0.019)
	_primed = true

func _velocity(chain: int, pose: Vector2) -> Vector2:
	var v := Vector2.ZERO
	if not _fresh:
		v = _rate[chain].lerp((pose - _angles[chain]) / _dt, 1.0 - exp(-28.0 * _dt))
	_rate[chain] = v
	_angles[chain] = pose
	return v

func _recruit(index: int, value: float) -> void:
	var goal := value / pow(1.0 + pow(value / 1.05, 4.0), 0.25)
	drive[index] = lerpf(drive[index], goal, _blend)

func _surface(group: int, side: int, fit: float, load: float, pos: Vector3) -> void:
	var i := 2 * group + side
	var a := drive[i]
	# Two delayed neighbours let a surface fold slide over a flexing joint.
	var root := lerpf(a, drive[2 * SOURCE[group] + side], 0.32)
	var tip := lerpf(a, drive[2 * TARGET[group] + side], 0.32)
	var lag: float = LAG[group]
	_near[i] = lerpf(_near[i], root, 1.0 if _fresh else 1.0 - exp(-_dt / (lag * 0.64)))
	_far[i] = lerpf(_far[i], tip, 1.0 if _fresh else 1.0 - exp(-_dt / (lag * 1.38)))
	muscle[i] = a * bulge[group] * fit
	var drag := tanh((_far[i] - a) * 2.15) + 0.53 * (_near[i] - _far[i])
	slide[i] = clampf(drag, -1.0, 1.0) * slip_range[group] * fit
	compression[i] = lerpf(compression[i], fit * load * 0.0018, _blend)
	if not simulate_inertia:
		inertia[i] = Vector3.ZERO
		return
	# Remove constant velocity. Large discontinuities and rebinds seed a
	# new reference instead of injecting an impulse from the last pose.
	var jump := pos - _anchors[i]
	_anchors[i] = pos
	if _fresh or jump.length_squared() > 0.25 * fit * fit:
		_speed[i] = Vector3.ZERO
		inertia[i] = Vector3.ZERO
		return
	var v := jump / _dt
	_speed[i] = _speed[i].lerp(v, 1.0 - exp(-_dt / lag))
	var correction := ((_speed[i] - v) * 0.006).limit_length(0.004 * fit)
	inertia[i] = inertia[i].lerp(correction, 1.0 - exp(-_dt * 42.0))

func arm(side: int, bend: float, forward: float, lift: float, clavicle: Vector2,
		wrist: float, grip: float, fit: float, top: Vector3, elbow: Vector3, hand: Vector3) -> void:
	var speed := _velocity(side, Vector2(bend, forward))
	var curl := smoothstep(0.04, 1.92, bend)
	var reach := smoothstep(0.025, 0.83, lift)
	var rate := tanh(speed.x / 2.7)
	var raise := tanh(clavicle.y / 0.019)
	var across := tanh(clavicle.x / 0.020)
	_recruit(side, 0.46 * reach + 0.48 * maxf(0.0, tanh(forward / 0.46)) + 0.29 * grip
		+ 0.31 * maxf(0.0, tanh(speed.y / 2.1)) + 0.18 * maxf(0.0, tanh(raise / 0.65)))
	_recruit(2 + side, 0.44 * maxf(0.0, tanh(-forward / 0.37)) + 0.30 * maxf(0.0, tanh(-speed.y / 1.8))
		+ 0.25 * maxf(0.0, tanh(-across / 0.60)) + 0.31 * grip + 0.23 * reach)
	_recruit(4 + side, 0.71 * curl + 0.40 * maxf(0.0, rate) + 0.15 * grip + 0.11 * maxf(0.0, tanh(speed.y / 1.9)))
	_recruit(6 + side, 0.71 * grip + 0.42 * maxf(0.0, -rate) + 0.26 * maxf(0.0, tanh(-forward / 0.36)) + 0.10 * curl)
	_recruit(8 + side, 0.50 * grip + 0.32 * wrist + 0.19 * curl + 0.25 * absf(tanh(speed.x / 3.6)))
	_surface(0, side, fit, 0.12 * grip, top)
	_surface(1, side, fit, 0.05 * grip, top)
	_surface(2, side, fit, 0.10 * grip, top.lerp(elbow, 0.53))
	_surface(3, side, fit, 0.09 * grip, top.lerp(elbow, 0.45))
	_surface(4, side, fit, 0.49 * grip, elbow.lerp(hand, 0.48))

func leg(side: int, bend: float, swing: float, plantar: float, load: float,
		fit: float, hip: Vector3, knee: Vector3, foot: Vector3) -> void:
	var speed := _velocity(2 + side, Vector2(bend, swing))
	var flex := smoothstep(0.015, 1.25, bend)
	var folded := smoothstep(0.025, 1.68, bend)
	var extending := maxf(0.0, tanh(-speed.x / 3.5))
	var drawing := maxf(0.0, tanh(speed.x / 4.0))
	var sweep := maxf(0.0, tanh(-speed.y / 2.5))
	# Knee extension against a planted foot and unloaded knee flexion
	# recruit opposing regions. Ankle motion adds a separate push-off cue.
	_recruit(10 + side, (0.14 + 0.58 * load) * flex + (0.22 + 0.38 * load) * extending + 0.06 * load)
	_recruit(12 + side, (0.66 - 0.32 * load) * folded + 0.36 * drawing + 0.24 * sweep * load)
	_recruit(14 + side, 0.40 * plantar + load * (0.19 + 0.28 * flex + 0.22 * extending))
	_surface(5, side, fit, load * (0.13 + 0.32 * flex), hip.lerp(knee, 0.48))
	_surface(6, side, fit, load * (0.09 + 0.29 * folded), hip.lerp(knee, 0.54))
	_surface(7, side, fit, load * (0.33 + 0.21 * plantar), knee.lerp(foot, 0.42))

func snapshot() -> Dictionary:
	return {
		"muscle": muscle.duplicate(), "slide": slide.duplicate(),
		"inertia": inertia.duplicate(), "compression": compression.duplicate()
	}
