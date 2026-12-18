extends RefCounted
## Scriptable controller. Feed an array of actions or a short sentence.
## Sample once per physics substep; the host applies requests through its own
## motor. No root transform, physics clock or input singleton is overwritten.
const Score=preload("motion_score.gd")
const Pose=preload("gesture_pose.gd")
const Text=preload("motion_text.gd")
var score:=Score.new()
var pose:=Pose.new()
var active:=false
var reason:=""
var release:=0.
var speed_scale:=1.
var token:=0
var request_jump:=false
var run:=false
var forward:=0.
var turn_delta:=0.
var toe_angle:=Vector2.ZERO
var toe_lift:=Vector2.ZERO
var crouch:=0.
var gain:=0.
var _turn:=0.
var _jump:=false
var _release_time:=0.
var _prior:=-1
var _stop_angles:=Vector2.ZERO
var _stop_lifts:=Vector2.ZERO
var _stop_shift:=Vector3.ZERO
var _stop_load:=.0
var _first_foot:=0
var _turn_rate:=.0

func say(text:String)->bool:
	var item:=Text.parse(text)
	if not item.ok:
		reason=item.error
		return false
	return play(item.steps)

func play(data:Array)->bool:
	if not score.build(data):
		reason=score.error
		return false
	_reset()
	active=true
	reason=""
	token+=1
	gain=1.
	score.seek(0.)
	pose.sample(score)
	return true

func _reset()->void:
	active=false
	release=0.
	_release_time=0.
	_stop_load=.0
	_prior=-1
	_turn=0.
	_turn_rate=.0
	_jump=false
	gain=0.
	_motor_reset()
	pose.clear()

func _motor_reset()->void:
	request_jump=false
	forward=0.
	turn_delta=0.
	run=false
	toe_angle=Vector2.ZERO
	toe_lift=Vector2.ZERO
	crouch=0.

func stop(fade_seconds:float=.22)->void:
	if not active:return
	if not is_finite(fade_seconds) or fade_seconds<=.0:
		_reset()
	elif release<=.0:
		if pose.id=="turn":_start_settle()
		# Crouch is a continuous pose, unlike the jump and turn events.
		_stop_load=crouch
		_motor_reset()
		crouch=_stop_load
		release=clampf(fade_seconds,.025,.5)
		_release_time=release
		if pose.id=="turn":_settle()

# Smooth integrated speed over the whole turn. A separate foot clock is
# needed: the torso must not stop every time a pair of steps finishes.
func _ramp(phase:float,span:float,edge:float)->float:
	var from_end:=minf(phase,span-phase)
	var v:=minf(1.,from_end/edge)
	var integrated:=edge*v*v*v*(1.-.5*v)+maxf(.0,from_end-edge)
	var path:=integrated*span/(span-edge)
	return path if phase<.5*span else span-path

# The sole lifts before rotating, then stops rotating before contact.
# A broad velocity peak limits the sweep speed at the tips of long shoes.
func _step_yaw(f:float)->float:
	return _ramp(clampf((f-.078)/.844,.0,1.),1.,.22)

func _pivot(s:Dictionary,u:float)->void:
	var turn:float=deg_to_rad(s.degrees)*(1. if s.side==-1 else -1.)
	var segments:=maxi(1,ceili(s.degrees/64.))
	var phase:=clampf((u-.073)/.854,0.,1.)*segments
	var cycle:=mini(segments-1,floori(phase))
	var x:=phase-cycle
	var sector:=turn/segments
	var offset:=sector*_ramp(phase,segments,minf(.35,.18*segments))
	var step_seconds:float=.854*s.span/(2.*segments)
	var height:=lerpf(.51,.72,smoothstep(.19,.305,step_seconds))
	turn_delta=offset-_turn
	_turn=offset
	for i in 2:
		var lead:bool=(i==0)==(turn>0.)
		var v:=clampf(2.*x-(0. if lead else 1.),0.,1.)
		toe_angle[i]=sector*(cycle+_step_yaw(v))-offset
		var arc:=sin(PI*v)
		toe_lift[i]=height*arc*arc if v>0. and v<1. else .0
	var edge:=sin(TAU*minf(.25,minf(phase,segments-phase)))
	pose.shift.x-=signf(turn)*.019*edge*sin(TAU*phase)
	pose.shift.y-=.009*(toe_lift.x+toe_lift.y)

func _start_settle()->void:
	_stop_angles=toe_angle
	_stop_lifts=toe_lift
	_stop_shift=pose.shift
	_first_foot=toe_lift.max_axis_index() if toe_lift.length_squared()>.0 else toe_angle.abs().max_axis_index()

# Keep the root still when cancelling. Lower the moving foot, then pick up
# the other to restore its neutral heading. Never rotate both planted feet.
func _settle()->void:
	var p:=1.-release/_release_time
	for i in 2:
		var v:=clampf(2.*p-(0. if i==_first_foot else 1.),.0,1.)
		var arc:=sin(PI*v) if v>0. and v<1. else .0
		var rise:=minf(.412,36.*absf(_stop_angles[i]))
		var old:=_stop_lifts[i]*(1.-Score.smooth5(v))
		toe_lift[i]=old+(1.-old)*rise*arc*arc
		toe_angle[i]=_stop_angles[i]*(1.-_step_yaw(v))
	var transfer:=toe_lift.y-toe_lift.x
	# Absorb residual rotation through the torso, without a root command.
	var lead:=clampf(_turn_rate,-3.4,3.4)*_release_time*p*(1.-p)*(1.-p)*(1.-p)
	pose.chest.y+=lead
	pose.hips.y+=.42*lead
	pose.shift=_stop_shift*gain
	pose.shift.x+=.023*(transfer-(_stop_lifts.y-_stop_lifts.x)*gain)

func _motor()->void:
	var s:Dictionary=score.current
	var u:float=score.u
	if _prior!=score.index:
		_prior=score.index
		_turn=0.
		_jump=false
	match pose.id:
		"walk","run":
			run=pose.id=="run"
			var impulse:float=s.count*(.27 if run else .38)/s.speed
			var edge:=.138 if run else .098
			var age:float=score.local
			# The rest of the cue is reserved for braking and gathering feet.
			var speed:float=clampf(s.speed*(.94 if run else .86),.4,1.)
			forward=speed*Score.bell(age,.0,edge,impulse,impulse+edge)
		"turn":
			_pivot(s,u)
		"jump":
			if score.local>=.219/s.speed and not _jump:
				request_jump=true
				_jump=true
		"crouch":
			crouch=Score.bell(u,.023,.383,.595,.941)*minf(1.,s.amount)

## Callers use <=100 ms substeps. Very long gaps are discontinuities,
## never permission to launch a queued jump or to rotate across obstacles.
func tick(dt:float, camera:Vector2=Vector2.ZERO)->bool:
	_motor_reset()
	if not active:return false
	if dt<0. or not is_finite(dt) or dt>.10001 or not is_finite(speed_scale):
		_reset()
		reason="clock"
		return false
	if release>0.:
		release=maxf(0.,release-dt)
		if release<=.0:
			_reset()
			return false
		# On long reaches the wrist and fingertips trace a large arc. Keep a
		# broader peak velocity without introducing a step at either end.
		if pose.id in ["wave","clap"]:
			gain=_ramp(release/_release_time,1.,.394)
		else:
			gain=Score.smooth5(release/_release_time)
		crouch=_stop_load*gain
		pose.sample(score,camera,gain)
		if pose.id=="turn":_settle()
		return true
	if not score.advance(dt*clampf(speed_scale,.6,1.4)):
		_reset()
		return false
	pose.sample(score,camera,gain)
	_motor()
	_turn_rate=turn_delta/dt if dt>.000001 else .0
	return true
