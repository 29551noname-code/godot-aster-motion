extends RefCounted
## Reversible local translations for upper chest, neck and optional clavicles.
## Feed a fresh base pose: restore(), run the animation, then apply(). The caller
## owns its transforms outside that interval. Never cache a breathing pose as rest.
const Cycle=preload("breath_cycle.gd")
var error:=""
var _rig:Skeleton3D
var _version:=-1
var _ids:=PackedInt32Array()
var _basis:=Basis.IDENTITY
var _scale:=1.
var _prior:=PackedVector3Array()
var _active:=false

func _fail(why:String)->bool:
	error=why
	return false

func bind(skeleton:Skeleton3D,chest:int,neck:int=-1,left:int=-1,right:int=-1,
		frame:=Basis.IDENTITY,unit_scale:=1.)->bool:
	if _active:return _fail("restore_first")
	if not is_instance_valid(skeleton) or not is_finite(unit_scale) or unit_scale<=0.:return _fail("rig")
	if not frame.is_finite() or frame.determinant()<=0. or not frame.is_equal_approx(frame.orthonormalized()):return _fail("frame")
	var ids:=PackedInt32Array([chest,neck,left,right])
	if chest<0 or (left<0)!=(right<0):return _fail("roles")
	for id in ids:
		if id == -1:continue
		if id<0 or id>=skeleton.get_bone_count() or ids.count(id)>1:return _fail("index")
		if id!=chest:
			var p:=skeleton.get_bone_parent(id)
			while p>=0 and p!=chest:p=skeleton.get_bone_parent(p)
			if p!=chest:return _fail("hierarchy")
	_rig=skeleton
	_ids=ids
	_version=skeleton.get_version()
	_basis=frame
	_scale=unit_scale
	_prior.resize(4)
	error=""
	return true

func valid()->bool:
	return is_instance_valid(_rig) and _rig.get_version()==_version

func restore()->bool:
	if not _active:return true
	if not valid():return _fail("rig_changed")
	for i in 4:
		if _ids[i]>=0:_rig.set_bone_pose_position(_ids[i],_prior[i])
	_active=false
	return true

func apply(cycle:Cycle,influence:float=1.)->bool:
	if not valid() or cycle==null:return _fail("rig")
	if _active:return _fail("restore_first")
	if not is_finite(influence) or influence<0. or influence>1.:return _fail("influence")
	if not cycle.chest.is_finite() or not cycle.collar.is_finite() or not cycle.neck.is_finite():return _fail("cycle")
	if influence==0.:return true
	var motion:=[cycle.chest,cycle.neck,cycle.collar,cycle.collar*Vector3(-1.,1.,1.)]
	for i in 4:
		var id:=_ids[i]
		if id<0:continue
		var p:=_rig.get_bone_parent(id)
		var frame:=_rig.get_bone_global_pose(p).basis if p>=0 else Basis.IDENTITY
		if not frame.is_finite() or absf(frame.determinant())<1.e-8:return _fail("singular")
		_prior[i]=_rig.get_bone_pose_position(id)
		motion[i]=_prior[i]+frame.inverse()*(_basis*motion[i])*(_scale*influence)
		if not motion[i].is_finite():return _fail("pose")
	for i in 4:
		if _ids[i]>=0:_rig.set_bone_pose_position(_ids[i],motion[i])
	_active=true
	error=""
	return true
