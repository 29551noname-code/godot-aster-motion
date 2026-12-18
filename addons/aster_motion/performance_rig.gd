extends RefCounted
## A two-pass adapter for a Y-up Skeleton3D. Restore in reverse write order.
## First coordinate reach and load. After animation and garment simulation,
## settle each persistent patch, then feed the reaction into the next step.
const Body = preload("performance_body.gd")
const Pair = preload("surface_constraint.gd")
const IK = preload("articulated_ik.gd")
var body := Body.new()
var pairs := [Pair.new(), Pair.new()]
var ik := IK.new()
var response := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var contact_key := PackedInt32Array([-1,-1])
var motion := Vector2.ZERO
var _surface_pose := {}
var _root := -1
var _back := -1
var _owner := 0
var _version := -1
var _old_root := Vector3.ZERO
var _old_back := Quaternion.IDENTITY
var _attached := false
var _joints := PackedVector3Array()
var _goals := PackedVector3Array()
var _base := PackedInt32Array()
var _bounds := PackedFloat32Array()
var _wrists := PackedInt32Array()

func bind(rig: Skeleton3D, roles: Dictionary, center: int, lumbar: int) -> bool:
	if not is_instance_valid(rig):return false
	if _owner != 0 and (not is_instance_id_valid(_owner) or (_owner == rig.get_instance_id() and _version != rig.get_version())):
		# A freed skeleton or changed hierarchy invalidates saved indices.
		ik = IK.new()
		_surface_pose.clear()
		_attached = false
	if _attached or not _surface_pose.is_empty() or ik.count > 0:
		return false
	_owner = 0
	if center < 0 or lumbar < 0 or maxi(center,lumbar) >= rig.get_bone_count() or not ik.bind(rig,roles):
		return false
	_root = center
	_back = lumbar
	_base.clear()
	_bounds.clear()
	_wrists.clear()
	for chain in [["thigh","shin","foot"],["upper_arm","forearm","hand"]]:
		for side in ["left_","right_"]:
			var ids := PackedInt32Array()
			for role in chain:
				var index := rig.find_bone(roles.get(side+role,side+role))
				if index < 0:
					return false
				ids.append(index)
			var a := rig.get_bone_global_rest(ids[0]).origin
			var b := rig.get_bone_global_rest(ids[1]).origin
			var c := rig.get_bone_global_rest(ids[2]).origin
			_base.append(ids[0])
			if chain[0] == "upper_arm":_wrists.append(ids[2])
			_bounds.append(a.distance_to(b)+b.distance_to(c))
	_owner = rig.get_instance_id()
	_version = rig.get_version()
	_joints.resize(4)
	_goals.resize(4)
	reset()
	return true

func valid(rig: Skeleton3D) -> bool:
	return is_instance_valid(rig) and rig.get_instance_id() == _owner and rig.get_version() == _version

func reset() -> void:
	body.reset()
	for i in 2:
		release(i)
	motion = Vector2.ZERO

func release(i: int) -> void:
	pairs[i].reset()
	response[i] = Vector3.ZERO
	contact_key[i] = -1

func restore_contact(rig: Skeleton3D, rotations) -> void:
	if not valid(rig):return
	ik.restore(rig,rotations)
	for index in _surface_pose:
		rig.set_bone_pose_position(index,_surface_pose[index])
	_surface_pose.clear()
	motion = Vector2.ZERO

func restore_base(rig: Skeleton3D) -> void:
	if not _attached or not valid(rig):return
	rig.set_bone_pose_position(_root,_old_root)
	rig.set_bone_pose_rotation(_back,_old_back)
	_attached = false

func _local(rig: Skeleton3D, id: int) -> Basis:
	var parent := rig.get_bone_parent(id)
	return rig.get_bone_global_pose(parent).basis.orthonormalized().transposed() if parent>=0 else Basis.IDENTITY

func place(rig: Skeleton3D, left_foot: Vector3, right_foot: Vector3, left_hand: Vector3,
		right_hand: Vector3, weight: float, relative := true) -> bool:
	if not valid(rig) or _attached or body.mode != Body.Body.STANDING:
		return false
	for i in 4:_joints[i] = rig.get_bone_global_pose(_base[i]).origin
	_goals[0] = left_foot
	_goals[1] = right_foot
	_goals[2] = left_hand + body.shoulder[0]
	_goals[3] = right_hand + body.shoulder[1]
	if not body.coordinate(_joints,_goals,_bounds,rig.get_bone_global_pose(_back).origin,weight,relative):
		return false
	_old_root = rig.get_bone_pose_position(_root)
	_old_back = rig.get_bone_pose_rotation(_back)
	_attached = true
	if body.pelvis.length_squared() > 1e-12:
		rig.set_bone_pose_position(_root,_old_root + _local(rig,_root)*body.pelvis)
	if body.spine.length_squared() > 1e-12:
		var omega := _local(rig,_back)*body.spine
		rig.set_bone_pose_rotation(_back,(Quaternion(omega.normalized(),omega.length())*_old_back).normalized())
	return true

## patch identifies a material point pair. A rigid surface uses bone=-1.
## max_travel bounds the actual local displacement of a driven helper.
func settle(rig: Skeleton3D, rotations, side: int, dt: float, patch: int,
		point: Vector3, surface: Vector3, normal: Vector3, gap: float, weight: float,
		bone := -1, influence := 1.0, max_travel := .002) -> bool:
	if side < 0 or side > 1:return false
	if not valid(rig) or body.mode != Body.Body.STANDING or body.hands[side] == Body.Hand.FREE or weight <= 0.0:
		release(side)
		return false
	if contact_key[side] != patch:
		release(side)
		contact_key[side] = patch
	response[side] = Vector3.ZERO
	var moving := bone >= 0 and bone < rig.get_bone_count() and influence >= .1 and is_finite(influence) and max_travel > .0 and is_finite(max_travel)
	var solver = pairs[side]
	var mobility := .30 if moving else 0.0
	if not solver.step(dt,point,surface,normal,gap,body.hands[side] == Body.Hand.HOLD,weight,1.,mobility):
		return false
	var cloth := Vector3.ZERO
	if moving:
		cloth = solver.surface_delta.limit_length(max_travel*influence)
	var delta: Vector3 = solver.hand_delta + cloth - solver.surface_delta
	# solve_limb restores wrist orientation. Use the wrist pivot for the
	# Jacobian, since the whole hand receives the same translation.
	var arm_ok := delta.length_squared() < 1.0e-10 or ik.solve_limb(rig,rotations,side,rig.get_bone_global_pose(_wrists[side]).origin,delta,true,false,.065)
	if not arm_ok:
		release(side)
		return false
	if moving and cloth.length_squared() > 1.0e-12:
		if not _surface_pose.has(bone):_surface_pose[bone] = rig.get_bone_pose_position(bone)
		var pose := rig.get_bone_pose_position(bone)
		var origin: Vector3 = _surface_pose[bone]
		var offset := (pose-origin+_local(rig,bone)*cloth/influence).limit_length(max_travel)
		rig.set_bone_pose_position(bone,origin+offset)
		motion[side] = offset.length()
	response[side] = delta
	return true

func finish(dt: float) -> void:
	body.feedback(dt,response[0],response[1])

## Recheck the actual posed mesh once the contact normals or nearest
## features have changed. Separation only, never extend the capture range.
func separate(rig: Skeleton3D, rotations, side: int, normal: Vector3, depth: float) -> bool:
	if not valid(rig) or side < 0 or side > 1 or body.mode != Body.Body.STANDING or body.hands[side] == Body.Hand.FREE or not normal.is_finite() or not is_finite(depth) or depth <= .00005:
		return false
	var delta := normal.normalized()*minf(.006,depth)
	if not ik.solve_limb(rig,rotations,side,rig.get_bone_global_pose(_wrists[side]).origin,delta,true,false,.048):
		return false
	response[side] += delta
	return true
