extends Node
## Bind to a standing Skeleton3D. Locomotion stays in place unless the host
## consumes motor_requested. No camera, keyboard, world position or file access.
## AsterMotion3D can read the resulting pose later in the same frame.
const Rig=preload("motion_rig.gd")
const Player=preload("motion_player.gd")
const Roles=preload("humanoid_roles.gd")
const Phrases=preload("motion_phrases.gd")
const Baker=preload("motion_baker.gd")
signal started(sentence:String)
signal cue_started(index:int,action:String)
signal motor_requested(forward:float,running:bool,turn_delta:float,jump:bool,crouch:float)
signal pose_sampled
signal finished(interrupted:bool)
signal rejected(reason:String)

@export_node_path("Skeleton3D") var skeleton_path:=NodePath("..")
@export var mapping:Dictionary={}
@export var detect_names:=true
@export var detect_fingers:=true
@export_multiline var autoplay:=""
@export var automatic:=true:
	set(value):
		automatic=value
		set_process(value and player.active)
@export var preview_turn:=true
@export_range(.6,1.4,.05) var speed:=1.
@export var look_angles:=Vector2.ZERO

var player:=Player.new()
var rig:=Rig.new()
var phrases:=Phrases.new()
var error:=""
var current_text:=""
var paused:=false:
	set(value):
		if value==paused:return
		paused=value
		if paused:_quiet_motor(true)
var _sent_motion:=false
var _sent_load:=.0
var _stop_revision:=0
var _leaving:=false
var _body:Skeleton3D
var _roles:={}
var _first_basis:=Quaternion.IDENTITY
var _index:=-1
var _waiting:=[]
var _next:=""
var _cancelled:=false
var _angle:=0.

func _ready()->void:
	process_priority=-20
	set_process(automatic and player.active)
	if not autoplay.is_empty() and not say(autoplay):push_warning("Aster Performer: "+error)

func _exit_tree()->void:
	_leaving=true
	_stop_revision+=1
	if player.active:stop(.0)
	else:_cancel()
	if preview_turn and is_instance_valid(_body):_body.quaternion=_first_basis
	_body=null
	_leaving=false

func _reject(why:String)->bool:
	error=why
	rejected.emit(why)
	return false

func _cancel()->void:
	_waiting.clear()
	_next=""
	player.stop(.0)
	rig.restore()
	paused=false
	current_text=""
	_cancelled=false
	_index=-1
	set_process(false)

## Rebind explicitly after importing a new skin or changing the neutral pose.
func bind(target:Skeleton3D)->bool:
	if player.active:return _reject("busy")
	if not is_instance_valid(target):return _reject("missing_skeleton")
	var roles:=Roles.resolve(target,mapping,detect_fingers) if detect_names else mapping.duplicate(true)
	var fresh:=Rig.new()
	if not fresh.bind(target,roles):return _reject(fresh.error)
	if is_instance_valid(_body) and preview_turn:_body.quaternion=_first_basis
	_body=target
	_first_basis=target.quaternion
	_roles=roles
	_angle=.0
	rig=fresh
	error=""
	return true

func _ensure_bound()->bool:
	if is_instance_valid(_body) and rig.bound():return true
	if player.active:return _abort("binding_changed")
	return bind(get_node_or_null(skeleton_path) as Skeleton3D)

func say(sentence:String)->bool:
	if _leaving:return false
	var parsed:=phrases.compile(sentence)
	if not parsed.ok:return _reject(parsed.error)
	if not _ensure_bound():return false
	if player.active:
		# Only replace after a successful full compile. A rejected instruction
		# never clears a valid performance, including its pending successor.
		error=""
		_waiting=parsed.steps
		_next=sentence
		_cancelled=true
		paused=false
		# An outstretched hand travels much farther than a nod. Keep the
		# response quick at rest, leaving enough time for the return arc.
		var lift:=maxf(player.pose.hands[0].weight,player.pose.hands[1].weight)
		var excursion:=maxf(lift,maxf(player.pose.gather,player.pose.grip))
		player.stop(lerpf(.36,.46,clampf(excursion,.0,1.)))
		_quiet_motor(true)
		return true
	return _start(sentence,parsed.steps)

func _start(sentence:String,steps:Array)->bool:
	if not player.play(steps):return _reject(player.reason)
	error=""
	current_text=sentence
	_index=-1
	_cancelled=false
	paused=false
	set_process(automatic)
	started.emit(sentence)
	return true

# Hosts may latch the last velocity. A pause freezes the squat depth but
# never leaves a velocity, jump edge or angular increment live.
func _quiet_motor(hold:=false)->void:
	if not _sent_motion and (hold or _sent_load==.0):return
	_sent_motion=false
	if not hold:_sent_load=.0
	motor_requested.emit(.0,false,.0,false,_sent_load)

func stop(fade_seconds:float=.32)->void:
	_stop_revision+=1
	_waiting.clear()
	_next=""
	if not player.active:return
	_cancelled=true
	paused=false
	player.stop(fade_seconds)
	if not player.active:_finish()
	else:_quiet_motor(true)

# End the failed performance before callbacks may start its replacement.
func _abort(why:String)->bool:
	error=why
	_waiting.clear()
	_cancelled=true
	_finish()
	rejected.emit(why)
	return false

func _finish()->void:
	var revision:=_stop_revision
	var token:=player.token
	var interrupted:=_cancelled
	var queued:=_waiting
	var text:=_next
	_waiting=[]
	_cancel()
	_quiet_motor()
	finished.emit(interrupted)
	# An explicit stop or restart from either signal takes precedence.
	if revision==_stop_revision and token==player.token and not player.active and not queued.is_empty():
		_start(text,queued)

## In manual mode call after base animation, before deformation. Supply both
## ankle targets, in skeleton space, or leave feet empty for in-place steps.
func step(dt:float,feet:PackedVector3Array=PackedVector3Array())->bool:
	if not player.active:return false
	if not rig.bound():return _abort("binding_changed")
	if paused:return false
	if not is_finite(dt) or dt<.0 or dt>.25 or not is_finite(speed):
		return _abort("clock")
	if feet.size() not in [0,2]:return _reject("ankles")
	for v in feet:
		if not v.is_finite():return _reject("ankles")
	player.speed_scale=clampf(speed,.6,1.4)
	var n:=maxi(1,ceili(dt*60.*maxf(player.speed_scale,1.)-.000001))
	var token:=player.token
	for i in n:
		var aim:=look_angles
		if preview_turn:aim.x=wrapf(aim.x-_angle,-PI,PI)
		if not player.tick(dt/n,aim):
			_finish()
			return player.active
		if _index!=player.score.index:
			_index=player.score.index
			cue_started.emit(_index,player.pose.id)
			if not player.active or player.token!=token:return player.active
			if paused:break
			if not rig.bound():return _abort("binding_changed")
		if preview_turn:
			_angle=wrapf(_angle+player.turn_delta,-PI,PI)
			_body.quaternion=_first_basis*Quaternion(Vector3.UP,_angle)
		var delta:=.0 if preview_turn else player.turn_delta
		_sent_motion=player.forward!=.0 or player.run or delta!=.0 or player.request_jump
		_sent_load=player.crouch
		motor_requested.emit(player.forward,player.run,delta,player.request_jump,player.crouch)
		if not player.active or player.token!=token:return player.active
		if not rig.bound():return _abort("binding_changed")
		if paused:break
	if not rig.apply(player,feet):
		return _abort(rig.error)
	pose_sampled.emit()
	return true

func _process(delta:float)->void:
	step(delta)

## Frame rate is stored on the Animation. Preview speed doesn't retime exports.
func bake(sentence:String,fps:int=60,path:NodePath=^"Skeleton3D")->Animation:
	if player.active:
		_reject("busy")
		return null
	var parsed:=phrases.compile(sentence)
	if not parsed.ok:
		_reject(parsed.error)
		return null
	if not _ensure_bound():return null
	var baker:=Baker.new()
	baker.world_camera=preview_turn
	# The baking origin includes the yaw already previewed on this skeleton.
	var view:=look_angles
	if preview_turn and view.is_finite():view.x=wrapf(view.x-_angle,-PI,PI)
	var clip:=baker.bake(_body,_roles,parsed.get("expanded",sentence),fps,path,view,preview_turn)
	if not clip:_reject(baker.error)
	else:error=""
	return clip