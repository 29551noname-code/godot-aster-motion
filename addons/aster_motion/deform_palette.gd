extends RefCounted
## Append-only pose-space detail for a prebound Skeleton3D and its Skin.
## All axes, displacements and pivots in the profile are in skeleton REST
## space (metres). A child inherits its parent exactly at zero activation.
## The authoring step splits each donor weight across that parent and its
## children. No vertex reads, bone searches or rebinding during updates.
##
## Bind once before use, tick after the ordinary pose and all IK. When an
## actor is cloned, pass its copied skeleton and its already extended Skin.
## One instance per actor. Clear on teleport, action cuts or LOD sleep.
var error := ""
var base_count := 0
var helper_count := 0
var tick_us := 0
var active := false
var peak_offset := 0.
var _rig:Skeleton3D
var _anchors := PackedInt32Array()
var _rest_inv:Array[Basis] = []
var _rotation:Array[Basis] = []
var _a := PackedInt32Array()
var _b := PackedInt32Array()
var _axes := PackedVector3Array()
var _gain := PackedFloat32Array()
var _input := PackedVector2Array()
var _targets := PackedInt32Array()
var _pivot := PackedVector3Array()
var _flex := PackedVector3Array()
var _slip := PackedVector3Array()
var _roll := PackedFloat32Array()
var _response := PackedFloat32Array()
var _filtered := PackedVector2Array()
var _rest_q:Array[Quaternion] = []
var _neutral := true
var _expected := 0
var _bound_names := PackedStringArray()
var _bound_parents := PackedInt32Array()
var _bound_rest:Array[Transform3D]=[]
var _bound_skin:Array[Transform3D]=[]
var _bound_ids:=PackedInt32Array()

static func _finite(value:Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

static func _index(value:Variant,count:int) -> bool:
	return _finite(value) and value>=0 and value<count and floor(value)==value

static func _vector(item:Variant) -> Vector3:
	if item is Vector3:return item
	if item is Array and item.size()==3 and _finite(item[0]) and _finite(item[1]) and _finite(item[2]):
		return Vector3(item[0],item[1],item[2])
	return Vector3.INF

func _fail(key:String) -> bool:
	error=key
	return false

func _anchor(rig:Skeleton3D,i:int) -> int:
	var k:=_anchors.find(i)
	if k!=-1:return k
	_rest_inv.append(rig.get_bone_global_rest(i).basis.inverse())
	_rotation.append(Basis.IDENTITY)
	_anchors.append(i)
	return _anchors.size()-1

static func _rigid(b:Basis) -> bool:
	return b.is_finite() and b.determinant()>.999 and b.determinant()<1.001 and b.is_equal_approx(b.orthonormalized())

## The base can be a parent prefix of an already extended skeleton. In that
## case verify every existing helper; never rewrite another instance's skin.
func bind(rig:Skeleton3D,skin:Skin,spec:Dictionary) -> bool:
	# One palette per actor, even after its Skeleton3D has been freed.
	if base_count != 0:return _fail("already_bound")
	if not is_instance_valid(rig) or skin==null or spec.get("version")!=1:return _fail("profile")
	if not spec.get("links") is Array or not spec.get("joints") is Array or not _index(spec.get("base"),65536):return _fail("arrays")
	var base:=int(spec.base)
	var length:int=spec.joints.size()
	var nlinks:int=spec.links.size()
	if base<=0 or length<=0 or nlinks<=0 or length>1024 or nlinks>256 or base+length>65535:return _fail("dimensions")
	var copied:=rig.get_bone_count()==base+length
	if not copied and rig.get_bone_count()!=base:return _fail("skeleton_size")
	var inherited:=skin.get_bind_count()==base+length
	if not inherited and skin.get_bind_count()!=base:return _fail("skin_size")
	for i in base:
		var rest:=rig.get_bone_global_rest(i)
		if not rest.is_finite() or not _rigid(rest.basis):return _fail("rest")
		# This format deliberately disallows a reordered palette.
		if skin.get_bind_bone(i)!=i or not skin.get_bind_pose(i).is_equal_approx(rest.affine_inverse()):return _fail("bind_order")
	for link in spec.links:
		if not link is Dictionary or not _index(link.get("a"),base) or not _index(link.get("b"),base) or link.a==link.b:return _fail("link")
		if not _finite(link.get("angle")) or link.angle<=.001 or link.angle>PI:return _fail("angle")
		var axis:=_vector(link.get("axis"))
		if not axis.is_finite() or absf(axis.length_squared()-1.)>.0002:return _fail("axis")
	var taken:={}
	var local:Array[Transform3D]=[]
	for i in length:
		var row:Variant=spec.joints[i]
		if not row is Dictionary or not _index(row.get("driver"),nlinks) or not _index(row.get("parent"),base):return _fail("joint")
		if not row.get("name") is String or row.name.is_empty() or ":" in row.name or "/" in row.name or taken.has(row.name):return _fail("name")
		if rig.find_bone(row.name)!=(base+i if copied else -1):return _fail("collision")
		taken[row.name]=true
		if not _finite(row.get("roll")) or absf(row.roll)>PI or not _finite(row.get("lag")) or row.lag<0. or row.lag>2.:return _fail("coefficient")
		var pivot:=_vector(row.get("pivot"))
		if not pivot.is_finite() or not _vector(row.get("flex")).is_finite() or not _vector(row.get("slip")).is_finite():return _fail("offset")
		var bind_at:=Transform3D(Basis.IDENTITY,pivot)
		var parent:int=int(row.parent)
		local.append(rig.get_bone_global_rest(parent).affine_inverse()*bind_at)
		if copied and (rig.get_bone_parent(base+i)!=parent or not rig.get_bone_rest(base+i).is_equal_approx(local[i])):return _fail("copy")
		if inherited and (skin.get_bind_bone(base+i)!=base+i or not skin.get_bind_pose(base+i).is_equal_approx(bind_at.affine_inverse())):return _fail("shared_skin")
	# The entire specification has been checked. Only now append to the rig.
	for link in spec.links:
		_a.append(_anchor(rig,int(link.a)))
		_b.append(_anchor(rig,int(link.b)))
		_axes.append(_vector(link.axis).normalized())
		_gain.append(1./sin(float(link.angle)*.5))
		_input.append(Vector2.ZERO)
	for i in length:
		var row:Dictionary=spec.joints[i]
		var id:=base+i
		if not copied:
			rig.add_bone(row.name)
			rig.set_bone_parent(id,int(row.parent))
			rig.set_bone_rest(id,local[i])
		rig.reset_bone_pose(id)
		if not inherited:skin.add_bind(id,Transform3D(Basis.IDENTITY,-_vector(row.pivot)))
		_targets.append(int(row.driver))
		_pivot.append(local[i].origin)
		_rest_q.append(local[i].basis.get_rotation_quaternion().normalized())
		_flex.append(local[i].basis*_vector(row.flex))
		_slip.append(local[i].basis*_vector(row.slip))
		_roll.append(row.roll)
		_response.append(1./maxf(float(row.lag),.00001))
		_filtered.append(Vector2.ZERO)
	_rig=rig
	base_count=base
	helper_count=length
	_expected=rig.get_bone_count()
	for i in _expected:
		_bound_names.append(rig.get_bone_name(i))
		_bound_parents.append(rig.get_bone_parent(i))
		_bound_rest.append(rig.get_bone_rest(i))
		_bound_skin.append(skin.get_bind_pose(i))
		_bound_ids.append(skin.get_bind_bone(i))
	error=""
	return true

## Opt in to additional tail chains after mounting them. All existing
## indices, rests and bind poses must still match the original actor.
## Call only at setup, never as recovery for a broken binding.
func accept_appended(skin:Skin) -> bool:
	if not is_instance_valid(_rig) or skin==null:return _fail("detached")
	var n:=_rig.get_bone_count()
	if n<_expected or n!=skin.get_bind_count():return _fail("append_size")
	for i in _bound_names.size():
		if _rig.get_bone_name(i)!=_bound_names[i] or _rig.get_bone_parent(i)!=_bound_parents[i] or not _rig.get_bone_rest(i).is_equal_approx(_bound_rest[i]):
			return _fail("prefix_joint")
		if skin.get_bind_bone(i)!=_bound_ids[i] or not skin.get_bind_pose(i).is_equal_approx(_bound_skin[i]):
			return _fail("prefix_skin")
	for i in range(_bound_names.size(),n):
		var parent:=_rig.get_bone_parent(i)
		if parent<0 or parent>=i or skin.get_bind_bone(i)!=i:return _fail("append_index")
		var t:=_rig.get_bone_global_rest(i)*skin.get_bind_pose(i)
		if not t.is_finite() or t.origin.length_squared()>.000000001 or not t.basis.is_equal_approx(Basis.IDENTITY):return _fail("append_bind")
	for i in range(_bound_names.size(),n):
		_bound_names.append(_rig.get_bone_name(i))
		_bound_parents.append(_rig.get_bone_parent(i))
		_bound_rest.append(_rig.get_bone_rest(i))
		_bound_skin.append(skin.get_bind_pose(i))
		_bound_ids.append(skin.get_bind_bone(i))
	_expected=n
	error=""
	return true

func valid() -> bool:
	return is_instance_valid(_rig) and _rig.get_bone_count()==_expected

func reset() -> void:
	if valid() and not _neutral:
		for i in helper_count:_rig.reset_bone_pose(base_count+i)
	_filtered.fill(Vector2.ZERO)
	_neutral=true
	peak_offset=0.
	active=false
	tick_us=0

## Normalized bend and signed axial twist at a given measurement site.
func load_at(i:int) -> Vector2:
	return _input[i] if active and i>=0 and i<_input.size() else Vector2.ZERO

func step(dt:float,strength:float=1.) -> bool:
	if not valid():
		reset()
		return _fail("detached")
	if not is_finite(dt) or dt<.0 or not is_finite(strength):
		reset()
		return _fail("time")
	if strength<=.0:
		if active:reset()
		return true
	var t0:=Time.get_ticks_usec()
	var snap:=_neutral or dt>.12
	strength=minf(1.,strength)
	# Complete all reads before mutating children so pose propagation is
	# amortized even when the parent rig has several hundred channels.
	for k in _anchors.size():
		var b:=_rig.get_bone_global_pose(_anchors[k]).basis
		if not b.is_finite() or b.determinant()<=.00001:
			reset()
			return _fail("transform")
		_rotation[k]=b.orthonormalized()*_rest_inv[k]
	for i in _axes.size():
		var rel:=_rotation[_a[i]].transposed()*_rotation[_b[i]]
		var q:=rel.orthonormalized().get_rotation_quaternion()
		var v:=Vector3(q.x,q.y,q.z)
		var twist:=v.dot(_axes[i])
		var bend:=sqrt(maxf(.0,v.length_squared()-twist*twist))
		var easing:=clampf(bend*_gain[i],.0,1.)
		# Smooth across 180 degrees and carry no twist through a pure fold.
		_input[i]=Vector2(easing*easing*(3.-2.*easing),clampf(2.*twist*q.w,-1.,1.))*strength
	var peak:=.0
	for j in helper_count:
		var track:=_targets[j]
		var value:=_input[track]
		if not snap:value=_filtered[j].lerp(value,1.-exp(-dt*_response[j]))
		_filtered[j]=value
		var delta:=_flex[j]*value.x+_slip[j]*value.y
		var id:=base_count+j
		peak=maxf(peak,delta.length_squared())
		_rig.set_bone_pose_position(id,_pivot[j]+delta)
		if _roll[j]!=0.:
			_rig.set_bone_pose_rotation(id,_rest_q[j]*Quaternion(_axes[track],_roll[j]*value.y))
	peak_offset=sqrt(peak)
	_neutral=false
	active=true
	tick_us=Time.get_ticks_usec()-t0
	return true
