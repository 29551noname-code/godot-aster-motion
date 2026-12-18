extends RefCounted
## Optional articulated fingers for a standing skeleton. Each explicit chain
## contains the three rotation joints of one digit, proximal to distal.
## Bind once. The supplied palm frame points +Y to the middle knuckle, +Z in.
const Sweep=preload("swept_guard.gd")
var ids:=PackedInt32Array()
var local:Array[Quaternion]=[]
var reference:Array[Quaternion]=[]
var direction:=PackedVector3Array()
var error:=""
var _written:=false

## Godot may keep global poses cached while a skeleton has no SceneTree.
## A detached export must see edits to ancestor rotations in the same tick.
static func joint_frame(s:Skeleton3D,id:int)->Transform3D:
	if s.is_inside_tree():return s.get_bone_global_pose(id)
	var t:=s.get_bone_pose(id)
	var p:=s.get_bone_parent(id)
	while p>=0:
		t=s.get_bone_pose(p)*t
		p=s.get_bone_parent(p)
	return t

func _fail(key:String)->bool:
	error=key
	return false

func bind(s:Skeleton3D,wrist:int,palm:Basis,chains:Variant)->bool:
	ids.clear()
	local.clear()
	reference.clear()
	direction.clear()
	_written=false
	if not is_instance_valid(s) or wrist<0 or wrist>=s.get_bone_count() or not palm.is_finite() or absf(palm.determinant()-1.)>.0001:return _fail("frame")
	if not chains is Array or chains.size()!=5:return _fail("five_chains")
	for chain in chains:
		if not (chain is Array or chain is PackedStringArray) or chain.size()!=3:return _fail("three_joints")
		var parent:=wrist
		for key in chain:
			if not (key is String or key is StringName):return _fail("name")
			var id:=s.find_bone(key)
			if id<0 or id in ids or id==wrist:return _fail("joint")
			var p:=s.get_bone_parent(id)
			while p>=0 and p!=parent:
				if p in ids:return _fail("branch")
				p=s.get_bone_parent(p)
			if p!=parent:return _fail("order")
			var g:=joint_frame(s,id)
			if not g.is_finite() or g.basis.determinant()<=0. or not g.basis.get_scale().is_equal_approx(Vector3.ONE):return _fail("transform")
			ids.append(id)
			local.append(s.get_bone_pose_rotation(id))
			reference.append((palm.transposed()*g.basis).orthonormalized().get_rotation_quaternion())
			parent=id
		var index:=ids.size()-3
		for j in 2:
			var shaft:=joint_frame(s,ids[index+j+1]).origin-joint_frame(s,ids[index+j]).origin
			if shaft.length()<.0001:return _fail("length")
			direction.append(palm.transposed()*shaft.normalized())
		# No end-site is required. Align the last phalanx to its parent axis.
		direction.append(direction[direction.size()-1])
	error=""
	return true

# Build the wrist, palm and phalanges for the supplied wrist transform.
# At bind this samples neutral fingers. Diagnostics use the live bones.
func shapes(s:Skeleton3D,wrist:int,pose:Basis,shaft:Vector3,origin:Vector3,size:float,radii:Vector2)->Array:
	var base:=joint_frame(s,wrist)
	var out:=[[origin,origin,radii.x]]
	var rest:=Transform3D(pose,origin)*base.affine_inverse()
	var palm:=rest*joint_frame(s,ids[6]).origin if ids.size()==15 else origin+shaft*size
	out.append([origin,palm,radii.y])
	for k in ids.size():
		var a:=rest*joint_frame(s,ids[k]).origin
		var b:Vector3
		if k%3==2:
			var axis:=a-rest*joint_frame(s,ids[k-1]).origin
			b=a+axis.normalized()*(.184*size)
		else:
			b=rest*joint_frame(s,ids[k+1]).origin
		out.append([a,b,(.40 if k<3 else .32)*radii.y])
	return out

# Find the first palm/finger contact as the relaxed hands approach each
# other. Sweep once per binding so runtime playback and baking agree.
static func separation(left:Array,right:Array,span:float)->float:
	var scan:=Sweep.new()
	var start:=Vector3.BACK*span
	var depth:=0.
	var margin:=.0025*span
	for a in left:
		for b in right:
			var radius:float=a[2]+b[2]+margin
			if maxf(minf(a[0].x,a[1].x),minf(b[0].x,b[1].x))>minf(maxf(a[0].x,a[1].x),maxf(b[0].x,b[1].x))+radius:continue
			if maxf(b[0].z,b[1].z)+radius-minf(a[0].z,a[1].z)<depth:continue
			if scan.cast(a[0]+start,a[1]+start,a[0],a[1],a[2],b[0],b[1],b[0],b[1],b[2],margin):
				depth=maxf(depth,span*(1.-scan.safe_fraction))
	return depth

func restore(s:Skeleton3D)->void:
	if _written:
		for k in ids.size():s.set_bone_pose_rotation(ids[k],local[k])
	_written=false

func pose(s:Skeleton3D,weight:float,sign_x:float,curl:float,fan:float,contact:float,tilt:float=.0)->void:
	if weight<=.00001 or ids.size()!=15:return
	_written=true
	for i in 5:
		var parent:=Quaternion.IDENTITY
		for j in 3:
			var k:=3*i+j
			var spread:=sign_x*(i-2)*fan
			var flex:=curl*(1.+.67*j+.09*(i-2))
			if i==0:
				spread=-sign_x*(.85 if j==0 else .31)
				# Keep an extended thumb outside the opposing hand's plane.
				flex=lerpf(.26+curl,-.028-tan(tilt),contact)
			else:
				# Flatten the fingers as the wrist opens outward. With a broad
				# wrist and a short palm, failing to counter this inclination
				# lets the fingertips meet before the palm has made contact.
				flex=lerpf(flex,.007+.004*j-tan(maxf(.0,tilt-.126)),contact)
			var aim:=Vector3(spread,1.,flex).normalized()
			var swing:=Quaternion(direction[k],aim)
			var target:=local[k]*reference[k].inverse()*parent.inverse()*swing*reference[k]
			s.set_bone_pose_rotation(ids[k],local[k].slerp(target.normalized(),weight))
			parent=swing

# Measured in the palm frame, not a per-joint repeated Euler rotation.
# The middle phalanx carries most of the change in the relaxed cascade.
# Authored contacts, a held hem, both music tracks and scripted gestures win.
const LOOSE:=[Vector3(.34,.47,.55),Vector3(.119,.345,.446),Vector3(.161,.465,.608),Vector3(.218,.566,.751),Vector3(.244,.629,.844)]
const REST_SPREAD:=[-.705,-.086,-.021,.043,.095]
func relax(rig:Skeleton3D,sign_x:float,amount:float,hold:float=.0,balance:float=.0,follow:float=.0)->bool:
	if ids.size()!=15 or not is_instance_valid(rig) or not is_finite(sign_x+amount+hold+balance+follow) or absf(sign_x)!=1.:return false
	if amount<=.00001:return true
	amount=minf(1.,amount)
	_written=true
	var s:=sign_x
	var soften:=clampf(1.-hold*.49+.024*balance+.057*follow,.43,1.06)
	for j in 5:
		var previous:=Quaternion.IDENTITY
		for k in 3:
			var n:=3*j+k
			var arc:float=LOOSE[j][k]*soften
			var fan:float=s*REST_SPREAD[j]
			if j==0:
				arc=LOOSE[0][k]*(.87+.1*soften)
				fan=s*[-.76,-.454,-.412][k]
			else:fan*=1.-.087*k+.035*balance
			var desired:=Vector3(fan,cos(arc),sin(arc)).normalized()
			var swing:=Quaternion(direction[n],desired)
			var target:Quaternion=(local[n]*reference[n].inverse()*previous.inverse()*swing*reference[n]).normalized()
			var bone:int=ids[n]
			rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(target,amount))
			previous=swing
	return true
