# SPDX-License-Identifier: MIT
extends RefCounted
## Map two feet on a prebound skeleton and estimate six compression signals.
## Run after locomotion, the last leg IK pass and any toe animation. Supply
## ground clearance in metres and dt in seconds. No mesh access is required.
## Side 0 is left, side 1 is right. Each side has heel, arch and ball outputs.
## This is a visual response to kinematics, not a force measurement.
const HEEL := 0
const ARCH := 1
const BALL := 2

var error := ""
var load_cue := Vector2.ZERO
var compression := PackedFloat64Array()
var _rig:Skeleton3D
var _skin:Skin
var _version := -1
var _bind_count := 0
var _dirty := false
var _written := false
var _samples := 0
var _roles := PackedInt32Array()
var _names := PackedStringArray()
var _inverse:Array[Transform3D] = []
var _local:Array[Transform3D] = []
var _live:Array[Transform3D] = []
var _next:Array[Transform3D] = []
var _pitch := PackedFloat64Array()
var _state := PackedFloat32Array()
var _rate := PackedFloat32Array()
var _past := Vector2.ZERO
var _impact := Vector2.ZERO
var _prev_y := 0.
var _prev_v := 0.
var _prev_dt := 0.
var _offsets := PackedVector3Array()

# The flat table stores ankle, forefoot, up to five digits, then three pads.
const STRIDE := 10
const PARENT := [-1,0,1,1,1,1,1,0,0,1]

func _fail(code:String) -> bool:
	error=code
	return false

static func _id(rig:Skeleton3D,value:Variant) -> int:
	if value is String or value is StringName:
		return rig.find_bone(value) if not String(value).is_empty() else -1
	if (value is int or value is float) and is_finite(float(value)) and value>=0 and value<rig.get_bone_count() and floor(value)==value:
		return int(value)
	return -1

static func _list(value:Variant,count:int) -> bool:
	return (value is Array or value is PackedStringArray or value is PackedInt32Array) and (value.size()==0 or value.size()==count)

func _changed() -> void:
	_dirty=true

## Each row needs ankle and forefoot. Omit toes for a single forefoot hinge.
## The optional pads array names three translation handles. IDs and names can
## be mixed. Unmapped twist bones may lie between mapped bones.
func bind(rig:Skeleton3D,skin:Skin,feet:Array) -> bool:
	if _rig!=null:return _fail("bound")
	if not is_instance_valid(rig) or skin==null or feet.size()!=2:return _fail("input")
	var ids:=PackedInt32Array()
	var names:=PackedStringArray()
	for foot in feet:
		if not foot is Dictionary:return _fail("foot")
		var toes:Variant=foot.get("toes",[])
		var pads:Variant=foot.get("pads",[])
		if not _list(toes,5) or not _list(pads,3):return _fail("roles")
		for j in STRIDE:
			var value:Variant
			if j==0:value=foot.get("ankle")
			elif j==1:value=foot.get("forefoot")
			elif j<7 and not toes.is_empty():value=toes[j-2]
			elif j>=7 and not pads.is_empty():value=pads[j-7]
			else:
				ids.append(-1)
				names.append("")
				continue
			var bone:=_id(rig,value)
			if bone<0 or ids.has(bone):return _fail("bone")
			ids.append(bone)
			names.append(rig.get_bone_name(bone))
	_roles=ids
	_names=names
	if not _validate(rig,skin):
		_roles.clear()
		_names.clear()
		return false
	_rig=rig
	_skin=skin
	_skin.changed.connect(_changed)
	if rig.has_signal("rest_updated"):rig.connect("rest_updated",_changed)
	if rig.has_signal("bone_list_changed"):rig.connect("bone_list_changed",_changed)
	_live.resize(4)
	_next.resize(4)
	_pitch.resize(2)
	_offsets.resize(6)
	compression.resize(6)
	_state.resize(6)
	_rate.resize(6)
	reset()
	return true

func _validate(rig:Skeleton3D,skin:Skin) -> bool:
	# Look up actual skin slots. Imported skins can have named bindings
	# and need not store slots in the same order as the skeleton.
	var slots:={}
	for slot in skin.get_bind_count():
		var name:=skin.get_bind_name(slot)
		var id:=rig.find_bone(name) if name!=&"" else skin.get_bind_bone(slot)
		if id<0 or not _roles.has(id):continue
		if slots.has(id):return _fail("duplicate_bind")
		slots[id]=slot
	var inverse:Array[Transform3D]=[]
	var local:Array[Transform3D]=[]
	for k in _roles.size():
		var id:=_roles[k]
		if id<0:
			inverse.append(Transform3D.IDENTITY)
			local.append(Transform3D.IDENTITY)
			continue
		if id>=rig.get_bone_count() or rig.get_bone_name(id)!=_names[k]:return _fail("identity")
		var parent:=rig.get_bone_parent(id)
		var depth:=0
		while parent>=0 and not _roles.has(parent):
			depth+=1
			if depth>rig.get_bone_count():return _fail("cycle")
			parent=rig.get_bone_parent(parent)
		var role:int=PARENT[k%STRIDE]
		var required:=-1 if role<0 else _roles[k-k%STRIDE+role]
		if parent!=required:return _fail("ancestor")
		if not slots.has(id):return _fail("missing_bind")
		var pose:=skin.get_bind_pose(slots[id])
		var rest:=rig.get_bone_global_rest(id)
		var product:=rest*pose
		if not product.is_finite() or not product.basis.is_equal_approx(Basis.IDENTITY) or product.origin.length_squared()>1.e-9:
			return _fail("inverse_bind")
		if not _inverse.is_empty() and (not pose.is_equal_approx(_inverse[k]) or not rig.get_bone_rest(id).is_equal_approx(_local[k])):
			return _fail("rest_changed")
		inverse.append(pose)
		local.append(rig.get_bone_rest(id))
	_inverse=inverse
	_local=local
	_version=rig.get_version()
	_bind_count=skin.get_bind_count()
	_dirty=false
	error=""
	return true

## Revalidate after a skin edit or an append-only extension. Ordinary pose
## changes do not search the skeleton or scan the skin.
func valid() -> bool:
	if not is_instance_valid(_rig) or _skin==null:return _fail("detached")
	# Some hosts update global rests lazily after a hierarchy edit.
	if _rig.get_bone_count()>0:_rig.get_bone_global_rest(0)
	if _dirty or _version!=_rig.get_version() or _bind_count!=_skin.get_bind_count():
		return _validate(_rig,_skin)
	return true

func _bone(side:int,slot:int) -> int:
	return _roles[side*STRIDE+slot] if not _roles.is_empty() and side>=0 and side<2 else -1

func ankle(side:int) -> int:return _bone(side,0)
func forefoot(side:int) -> int:return _bone(side,1)
func toe(side:int,digit:int) -> int:return _bone(side,digit+2) if digit>=0 and digit<5 else -1
func pad(side:int,zone:int) -> int:return _bone(side,zone+7) if zone>=0 and zone<3 else -1

## Skin-space carrier transforms from the most recent successful tick.
func carrier(side:int,front:bool=false) -> Transform3D:
	if _samples==0 or side<0 or side>1:return Transform3D.IDENTITY
	return _live[2*side+int(front)]

func pitch(side:int) -> float:
	return _pitch[side] if _samples>0 and side>=0 and side<2 else 0.

func reset() -> void:
	if _written and valid():
		for k in 6:
			var id:=pad(k/3,k%3)
			if id>=0:_rig.set_bone_pose_position(id,_local[(k/3)*STRIDE+7+k%3].origin)
	_written=false
	_samples=0
	_prev_y=0.
	_prev_v=0.
	_prev_dt=0.
	_past=Vector2.ZERO
	_impact=Vector2.ZERO
	load_cue=Vector2.ZERO
	compression.fill(0.)
	_state.fill(0.)
	_rate.fill(0.)
	error=""

## Pelvis X measures lateral displacement from the stance centre, positive
## toward the left foot. Y is height above the floor. A negative load override
## selects automatic loading. Zero clearance means full geometric support.
func advance(dt:float,clearance:Vector2,pelvis:Vector2,manual:Vector2=Vector2(-1.,-1.)) -> bool:
	if not valid():return false
	if not is_finite(dt) or dt<1.e-6 or dt>.1 or not clearance.is_finite() or clearance.x<0. or clearance.y<0. or not pelvis.is_finite() or not manual.is_finite():
		return _fail("input")
	for k in 4:
		var role:=(k/2)*STRIDE+k%2
		var t:=_rig.get_bone_global_pose(_roles[role])*_inverse[role]
		var basis:=t.basis
		if not t.is_finite() or not (basis.transposed()*basis).is_equal_approx(Basis.IDENTITY) or basis.determinant()<0.:
			return _fail("frame")
		_next[k]=t
	var prev:=_live
	_live=_next
	_next=prev
	var v:=(pelvis.y-_prev_y)/dt if _samples>0 else 0.
	var acc:=(v-_prev_v)*2./(dt+_prev_dt) if _samples>1 else 0.
	_prev_v=v
	_prev_y=pelvis.y
	_prev_dt=dt
	var reach:=Vector2.ONE
	for i in 2:reach[i]=1.-smoothstep(.0002,.0055,clearance[i])
	var decay:=exp(-63.*dt)
	var co:=cos(42.*dt)*decay
	var sn:=sin(42.*dt)*decay/42.
	for i in 2:
		var close:=clampf((_past[i]-clearance[i])/dt,0.,3.) if _samples>0 else 0.
		_impact[i]=maxf(_impact[i]*exp(-dt*17.),reach[i]*.42*close)
		var side:=1. if i==0 else -1.
		var bias:=clampf(side*pelvis.x*3.,-.17,.17)
		var ratio:=1.-reach[1-i]*(.5-bias)
		var estimate:=ratio*clampf(1.+acc*.053,.52,1.47)+_impact[i]
		load_cue[i]=reach[i]*clampf(manual[i] if manual[i]>=0. else estimate,0.,2.5)
		var angle:=asin(clampf(-_live[2*i].basis.z.y,-1.,1.))
		_pitch[i]=angle
		var heel:=1.-smoothstep(.014,.114,angle)
		var ball:=smoothstep(-.126,.008,angle)
		var strength:=Vector3(heel,(.36+.64*heel)*(.43+.57*ball),ball)
		# Saturating load curve and an exact damped update for a fixed target.
		for j in 3:
			var k:=3*i+j
			var target:=1.-exp(-2.16*strength[j]*load_cue[i])
			var delta:=_state[k]-target
			var speed:=_rate[k]
			var q:=clampf(target+co*delta+sn*(speed+63.*delta),.0,1.)
			_rate[k]=speed*co-sn*(5733.*delta+63.*speed)
			if target<=.0 and q<.00001:
				q=0.
				_rate[k]=0.
			_state[k]=q
			compression[k]=q
	_past=clearance
	_samples=mini(2,_samples+1)
	error=""
	return true

## Optional translation-only driver. Strokes are full-load vectors in each
## pad's neutral local frame, ordered left then right, heel to ball.
func apply_pads(strokes:PackedVector3Array) -> bool:
	if not valid():return false
	if _samples==0 or strokes.size()!=6 or (pad(0,0)<0 and pad(1,0)<0):return _fail("pads")
	for k in 6:
		if not strokes[k].is_finite():return _fail("stroke")
		if pad(k/3,k%3)<0:continue
		var t:=_local[(k/3)*STRIDE+7+k%3]
		_offsets[k]=t.origin+t.basis*(strokes[k]*compression[k])
		if not _offsets[k].is_finite():return _fail("range")
	for k in 6:
		var id:=pad(k/3,k%3)
		if id>=0:_rig.set_bone_pose_position(id,_offsets[k])
	_written=true
	error=""
	return true
