extends RefCounted
## A small carrier-space membrane for a garment or limb. Three compliant
## translation modes, a swept-volume constraint and an optional soft stop.
## Positions, acceleration and contact travel are in m, m/s² and m.
## See docs/retarget.md for the profile and calls. No scene dependencies.
const Volume=preload("patch_volume.gd")
const Support=preload("patch_support.gd")
const Layers=preload("kinetic_layers.gd")
const STRESS_SHAPE:=[.52,1.,.65]
const TRAVEL:=[.010,.019,.018]
const OMEGA:=[37.,22.5,21.]
const LOSS:=[.24,.32,.39]
const FOLLOW:=[.48,1.,.91]
var volume:=Volume.new()
var pad:=Support.new()
var layers:=Layers.new()
var normal:=Vector3.ZERO
var origin:=Vector3.ZERO
var offsets:=PackedVector3Array()
var velocity:=PackedVector3Array()
var error:=""
var raw:=.0
var residual:=.0
var peak:=.0
var compress:=.0
var ready:=false
var _pivots:=PackedVector3Array()
var _lengths:=PackedFloat32Array()
var _input:=PackedFloat32Array()
var _stress:=PackedFloat32Array()
var _next:=PackedVector3Array()
var _state:=PackedVector3Array()
var _targets:=PackedVector3Array()
var _reaction:=Vector3.ZERO

func _fail(message:String)->bool:
	error=message
	return false

func configure(definition:Dictionary,centres:PackedVector3Array)->bool:
	if ready:return _fail("already_configured")
	for key in ["linear","triples","coeff","support","normal","origin"]:
		if not definition.get(key) is Array:return _fail("profile:"+str(key))
	if centres.size()!=3 or definition.linear.size()!=12 or definition.triples.size()!=3*definition.coeff.size():return _fail("size")
	if not Volume._triple(definition.origin) or not Volume._triple(definition.normal):return _fail("frame")
	origin=Vector3(definition.origin[0],definition.origin[1],definition.origin[2])
	normal=Vector3(definition.normal[0],definition.normal[1],definition.normal[2])
	if not normal.is_normalized() or not origin.is_finite():return _fail("normal")
	var lengths:=PackedFloat32Array()
	for i in 3:
		if not centres[i].is_finite():return _fail("centres")
		if i>0:
			var d:=centres[i-1].distance_to(centres[i])
			if d<.00001:return _fail("spacing")
			lengths.append(d)
	# The full offline profile also contains rotation and scale modes.
	# Validate it first, then discard terms with an identically zero factor.
	var validation:=Volume.new()
	if not validation.configure(15,definition.linear,definition.triples,definition.coeff):return _fail("volume:"+validation.error)
	var indices:=[]
	var coeff:=[]
	for i in validation.coeff.size():
		var a:=validation.ijk[i*3]
		var b:=validation.ijk[i*3+1]
		var c:=validation.ijk[i*3+2]
		if a%4==0 and (b>=12 or b%4==0) and (c>=12 or c%4==0):
			indices.append_array([a,b,c])
			coeff.append(validation.coeff[i])
	volume=Volume.new()
	if not volume.configure(15,definition.linear,indices,coeff):return _fail(volume.error)
	var mass:=.0
	for i in 3:
		var mobile:=Vector3(.0045,.0025,.0045)*float([.58,1.,.91][i])
		if not volume.mobility(i,mobile,Vector3.ZERO):return _fail("mobility")
		mass+=volume.lin[4*i].length_squared()
	if mass<1.e-10:return _fail("empty_region")
	# Explicit opt-in only after the profile was reduced to translation
	# modes and all scale mobilities were successfully locked.
	volume.enable_translation_profile()
	pad=Support.new()
	if not pad.configure(volume,origin,normal,definition.support):return _fail("support:"+pad.error)
	if not layers.configure(3,PackedInt32Array([0,1,1,2]),PackedFloat32Array([.62,.73])):return _fail("layers")
	_pivots=centres.duplicate()
	_lengths=lengths
	for field in [offsets,velocity,_next,_input,_stress,_state,_targets]:field.resize(3)
	ready=true
	reset()
	return true

func reset()->void:
	if not ready:return
	volume.reset()
	volume.basis[12]=Vector3.RIGHT
	volume.basis[13]=Vector3.UP
	volume.basis[14]=Vector3.BACK
	pad.reset()
	layers.reset()
	for field in [offsets,velocity,_next,_state,_targets]:field.fill(Vector3.ZERO)
	for field in [_input,_stress]:field.fill(.0)
	_reaction=Vector3.ZERO
	error=""
	raw=.0
	residual=.0
	peak=.0
	compress=.0

## contraction is the local displacement at maximum effort. A negative
## clearance command retracts the stop. -0.05 is the free-flight default.
func advance(dt:float,activation:float,contraction:Vector3,gravity_delta:Vector3,
		acceleration:Vector3,contact:float=-.05,conserve:float=.985)->bool:
	if not ready:return _fail("unbound")
	if not is_finite(dt+activation+contact+conserve) or dt<=0. or dt>.1 or not contraction.is_finite() or not acceleration.is_finite() or not gravity_delta.is_finite() or absf(contact)>.1:
		reset()
		return _fail("input")
	var n:=clampi(ceili(dt*120.-.00001),1,12)
	var h:=dt/n
	var active:=clampf(activation,0.,1.)
	var load:=clampf(contact/.011,.0,1.)
	for i in 3:
		_input[i]=active*float(FOLLOW[i])
		_stress[i]=load*float(STRESS_SHAPE[i])
	var accel:=acceleration.limit_length(49.)
	var gain:=1.-exp(-h/.023)
	var push:=contraction.limit_length(.021)
	var gravity:=gravity_delta.limit_length(2.)
	for k in n:
		if not layers.advance(h,_input,_stress):return _fail("layers")
		_reaction=_reaction.lerp(accel,gain)
		_solve(h,push,gravity)
	for i in 3:
		volume.basis[i*4]=_state[i]
	if not volume.project(clampf(conserve,.0,1.),1,.008,.0):return _fail(volume.error)
	raw=volume.initial
	if contact>-.026 or not pad.sleeping():
		if not pad.advance(dt,contact,.00155):return _fail(pad.error)
		compress=pad.compression
	else:compress=.0
	residual=volume.evaluate(false)
	peak=.0
	for i in 3:
		offsets[i]=volume.basis[4*i]
		peak=maxf(peak,offsets[i].length())
	if not is_finite(peak+residual) or peak>.055:
		reset()
		return _fail("unstable")
	error=""
	return true

func _solve(h:float,contraction:Vector3,down:Vector3)->void:
	for i in 3:
		var tone:=layers.muscle[i]
		var w:=float(OMEGA[i])*(1.+.12*tone)
		var damp:=2.*w*(float(LOSS[i])+.13*layers.fascia[i])
		var flow:=contraction*(.74*tone+.26*layers.fascia[i])+Vector3.UP*(.00095*layers.shear[i])
		var inertia:=_reaction*Vector3(.64,.9,.62)*(-.69/(w*w))
		var goal:=(flow+down*.0054+inertia.limit_length(.011))*float(FOLLOW[i])
		goal-=normal*(.0027*layers.skin[i])
		_targets[i]=goal
		var v:=(velocity[i]+(goal-_state[i])*(w*w*h))/(1.+damp*h+w*w*h*h)
		_next[i]=_state[i]+v*h
	var compliance:=1./(1.+.00045/(h*h))
	for i in 2:
		var delta:=_next[i+1]-_next[i]
		var edge:=_pivots[i+1]-_pivots[i]+delta
		var axis:=edge.normalized()
		var c:=(axis*(edge.length()-_lengths[i])+.16*delta.slide(axis))*compliance
		var share:=.21 if i==0 else .5
		_next[i]+=c*share
		_next[i+1]-=c*(1.-share)
	for i in 3:
		var value:=_next[i].limit_length(float(TRAVEL[i]))
		velocity[i]=((value-_state[i])/h).limit_length(.85)
		_state[i]=value
