extends RefCounted
## Per-actor performance state. Coordinates are skeleton metres with Y up.
## Facial control never selects a body mode or a contact policy.
const Support = preload("support_balance.gd")
const Reach = preload("whole_body_reach.gd")
enum Body { FREE, STANDING, LOCKED }
enum Hand { FREE, FOLLOW, HOLD }
var mode := Body.FREE
var face_active := false
var hands := Vector2i.ZERO
var balance := Support.new()
var reach := Reach.new()
var planted := Vector2.ZERO
var share := Vector2.ZERO
var pelvis := Vector3.ZERO
var spine := Vector3.ZERO
var shoulder := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var reaction := Vector3.ZERO
var _moment := Vector3.ZERO
var _swing := Vector2i.ZERO
var _last := Vector3.INF
var _radius := 1.0
var _ready := false
var postural_shift := Vector2.ZERO
var _shift_velocity := Vector2.ZERO

func reset() -> void:
	balance.reset()
	postural_shift = Vector2.ZERO
	_shift_velocity = Vector2.ZERO
	reach.reset()
	planted = Vector2.ZERO
	share = Vector2.ZERO
	pelvis = Vector3.ZERO
	spine = Vector3.ZERO
	shoulder.fill(Vector3.ZERO)
	reaction = Vector3.ZERO
	_moment = Vector3.ZERO
	_last = Vector3.INF
	_swing = Vector2i.ZERO
	_ready = false

func configure(body_mode: Body, face: bool, left: Hand, right: Hand) -> void:
	if mode != body_mode:
		reset()
	mode = body_mode
	face_active = face
	hands = Vector2i(left, right)

## Signed clearance above each foot's ground target. Crossing the lift
## threshold immediately unloads a foot. Only a lower threshold can replant.
func contacts(clearance: Vector2, available: Vector2, size := 1.0) -> Vector2:
	if mode != Body.STANDING or not clearance.is_finite() or not available.is_finite() or not is_finite(size) or size <= 0.0:
		reset()
		return Vector2.ZERO
	_radius = clampf(size, .2, 6.)
	for side in 2:
		var h := clearance[side] / _radius
		if h >= .0045:
			_swing[side] = 1
		elif h <= .002:
			_swing[side] = 0
		planted[side] = 0.0 if _swing[side] else clampf(available[side], 0., 1.) * (1.0 - smoothstep(.002,.0045,h))
	return planted

## Estimate load from the current pose rather than the idle oscillator.
## A two-foot pressure split is a normalized animation weight, not a force.
## upcoming_clearance is optional animation lookahead, one value per foot.
## It biases *only* the continuous pose, never the instantaneous foot loads.
func support(dt: float, mass: Vector3, left: Vector3, right: Vector3,
		upcoming_clearance := Vector2.ZERO) -> bool:
	if mode != Body.STANDING or not is_finite(dt) or dt <= 0.0 or dt > .115 or not mass.is_finite():
		reset()
		return false
	if _last.is_finite() and mass.distance_squared_to(_last) > .25 * _radius * _radius:
		reset()
		return false
	if not balance.advance(dt,mass,left,right,planted,Vector2(.046,.104)*_radius,.60,.055):
		reset()
		return false
	_last = mass
	var scaled := balance.share * planted
	var sum := scaled.x + scaled.y
	share = scaled / sum if sum > 0.0001 else Vector2.ZERO
	_ready = sum > 0.0001
	if not _ready:
		return false
	var goal := balance.inset_goal.limit_length(.048*_radius)
	if planted.x > .01 and planted.y > .01 and upcoming_clearance.is_finite():
		var bias := smoothstep(.00015,.014,upcoming_clearance.y/_radius) - smoothstep(.00015,.014,upcoming_clearance.x/_radius)
		if absf(bias) > .0001:
			var foot := left if bias > .0 else right
			var step := Vector2(foot.x-mass.x,foot.z-mass.z).limit_length(.048*_radius)
			goal = goal.lerp(step,.86*absf(bias))
	# Exact critical damping for a piecewise constant target. A foot mask
	# change resets the force calculation, but not position or velocity.
	const RATE := 26.0
	var e := exp(-RATE*dt)
	var delta := postural_shift-goal
	var slope := _shift_velocity+delta*RATE
	postural_shift = goal+(delta+slope*dt)*e
	_shift_velocity = (_shift_velocity-slope*RATE*dt)*e
	return true

## Filter the contact reactions for the *next* pre-IK pass. In the current
## frame use articulated IK on the residual. Never reapply the full delta.
func feedback(dt: float, left: Vector3, right: Vector3) -> void:
	if not _ready or not left.is_finite() or not right.is_finite() or not is_finite(dt) or dt <= 0. or dt > .115:
		reaction = Vector3.ZERO
		_moment = Vector3.ZERO
		shoulder.fill(Vector3.ZERO)
		return
	var gain := 1.0 - exp(-dt * 25.0)
	var a := left.limit_length(.024*_radius)
	var b := right.limit_length(.024*_radius)
	reaction = reaction.lerp((a+b)*.20,gain)
	_moment = _moment.lerp(Vector3(-(a.z+b.z),b.z-a.z,a.y-b.y)*(.36/_radius),gain)
	shoulder[0] = shoulder[0].lerp(a*.27,gain)
	shoulder[1] = shoulder[1].lerp(b*.27,gain)

## Order: left hip, right hip, left shoulder, right shoulder. Translation
## is solved before leg IK. Hands on a belt move with their support.
func coordinate(joints: PackedVector3Array, goals: PackedVector3Array,
		lengths: PackedFloat32Array, lumbar: Vector3, amount := 1.0, relative := true) -> bool:
	pelvis = Vector3.ZERO
	spine = Vector3.ZERO
	if not _ready or not is_finite(amount):
		return false
	var mix := clampf(amount,0.,1.)
	var load := Vector4(planted.x,planted.y,float(hands.x == Hand.HOLD),float(hands.y == Hand.HOLD))
	var shift := postural_shift.limit_length(.048*_radius)
	var request := (Vector3(shift.x,0.,shift.y)*.34 + reaction)*mix
	if not reach.solve(joints,goals,lengths,load,lumbar,request,.022*_radius,.052,relative):
		return false
	if reach.foot_residual > .0007*_radius:
		return false
	pelvis = reach.offset
	var tilt := (Vector2(shift.y,-shift.x)*(.72/_radius)).limit_length(.036)
	spine = (reach.lean + _moment + Vector3(tilt.x,0.,tilt.y)).limit_length(.068)*mix
	return true

## A bounded roll correction for an animated chest. The neck may counter
## this roll to preserve the authored head attitude, without moving a camera.
static func stabilize(delta_x: float, pivot_height: float, maximum: float) -> float:
	if not is_finite(delta_x) or not is_finite(pivot_height) or not is_finite(maximum) or pivot_height < .001 or maximum <= 0.:
		return 0.0
	return clampf(atan2(delta_x,pivot_height),-maximum,maximum)
