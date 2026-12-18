extends RefCounted
## One continuous clock for the trunk and the shoulder girdle. Positions are
## metres in character axes (+Y up, +Z forward), rotations are radians.
## This is an animation controller. Its outputs are not medical measurements.
## Feed air to CoreResponse as air_override. Do not add a second pelvis sine.
const HZ := 120.
var clock := 0.
var phase := 0.
var frequency := .226
var effort := 0.
var air := 0.
var chest := Vector3.ZERO
var collar := Vector3.ZERO
var neck := Vector3.ZERO
var lateral := 0.
var extension := 0.
var follow := 0.
var balance := Vector2.ZERO
var attention := Vector2.ZERO
var _rib := 0.
var _scapula := 0.
var _fatigue := 0.
var _intent := 0.
var _seed := 0.
var _depth := 1.

func reset(offset:float=0.) -> void:
	clock=0.
	phase=0.
	frequency=.226
	effort=0.
	air=0.
	chest=Vector3.ZERO
	collar=Vector3.ZERO
	neck=Vector3.ZERO
	lateral=0.
	extension=0.
	follow=0.
	balance=Vector2.ZERO
	attention=Vector2.ZERO
	_rib=0.
	_scapula=0.
	_fatigue=0.
	_intent=0.
	_seed=fposmod(offset,TAU) if is_finite(offset) else 0.
	_depth=1.

## A negative control chooses autonomous breathing. A positive control is a
## desired inflation fraction. A blend avoids a step on release. Advance once
## per actor, even when an animation masks the upper body. No global RNG.
func advance(dt:float,work:float=0.,control:float=-1.,tension:float=0.) -> bool:
	if not is_finite(dt+work+control+tension) or dt<=0. or dt>.1:
		return false
	var n:=clampi(ceili(dt*HZ-.00001),1,12)
	var h:=dt/n
	work=clampf(work,0.,1.)
	tension=clampf(tension,0.,1.)
	for i in n:
		clock+=h
		var t:=clock+_seed
		effort=lerpf(effort,work,1.-exp(-h*(2.65 if work>effort else .53)))
		_fatigue=lerpf(_fatigue,effort,1.-exp(-h*(.72 if effort>_fatigue else .21)))
		frequency=.226+.125*effort+.071*_fatigue+.011*sin(.71*t)+.007*sin(.349*t+.52)
		phase=fposmod(phase+h*frequency,1.)
		# Shorter inspiration, passive release and a rounded end-expiratory dwell.
		var fraction:=.389+.046*effort+.018*sin(.473*t)
		var exhaling:=phase>fraction
		var u:=(phase-fraction)/(1.-fraction) if exhaling else phase/fraction
		var auto:=.5-.5*cos(PI*(u+.13*sin(PI*u)))
		if exhaling:auto=1.-auto
		_depth=.938+.049*sin(.311*t+.85)+.013*sin(.793*t)
		var target:=clampf(control,.0,1.) if control>=0. else auto*_depth
		air=lerpf(air,target,1.-exp(-h*24.))
		var fill:=air*(1.+.27*effort+.17*_fatigue)*(1.-.46*tension)
		_rib=lerpf(_rib,fill,1.-exp(-h*19.))
		_scapula=lerpf(_scapula,_rib,1.-exp(-h*8.3))
		follow=lerpf(follow,_scapula,1.-exp(-h*6.3))
		_intent=lerpf(_intent,sin(t*.842-.61)+.34*sin(t*1.57),1.-exp(-h*3.7))
	var time:=clock+_seed
	# Sternum rises and advances. A little counter-travel at the neck and
	# clavicles prevents head bob and the impression of shrugging each cycle.
	chest=Vector3(.0,.00338,.00435)*_rib
	extension=-.0061*_rib
	lateral=.00173*_rib
	collar=Vector3(.00118*_scapula,-.00145*_rib+.00075*_scapula,-.00163*_scapula)
	neck=Vector3(.0,-.00178*_rib,-.00210*_rib)
	# Postural sway and looking are not synchronized to the respiratory cycle.
	balance=Vector2(.68*sin(.697*time)+.32*sin(1.041*time-.47),.61*sin(.831*time+.28)+.39*sin(.487*time))
	attention=Vector2(_intent,.64*sin(.612*time+.14)+.36*sin(1.34*time-.75))
	return true
