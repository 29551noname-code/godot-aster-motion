extends SceneTree
const Driver = preload("res://addons/aster_motion/performance_rig.gd")
const Intent = preload("res://addons/aster_motion/performance_body.gd")
const ROLES = {"left_shoulder":"collar_L", "right_shoulder":"collar_R"}
const SIDES = ["left_", "right_"]
const EPS = 2.0e-6
var checks := 0
var failed := 0

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed < 10:
			push_error(reason)

func joint(s: Skeleton3D, label: String, parent: int, offset: Vector3) -> int:
	var id := s.add_bone(label)
	if parent >= 0:
		s.set_bone_parent(id, parent)
	var t := Transform3D(Basis.IDENTITY, offset)
	s.set_bone_rest(id, t)
	s.set_bone_pose(id, t)
	return id

func fixture(size: float) -> Skeleton3D:
	var s := Skeleton3D.new()
	root.add_child(s)
	# Rotated parent catches accidental writes in global rather than local axes.
	var base := joint(s, "base", -1, Vector3(.2, .0, -.1))
	s.set_bone_pose_rotation(base, Quaternion(Vector3.UP, .37))
	var hips := joint(s, "hips", base, Vector3.UP * .82 * size)
	var back := joint(s, "back", hips, Vector3.UP * .16 * size)
	var chest := joint(s, "chest", back, Vector3.UP * .24 * size)
	for side in 2:
		var prefix: String = SIDES[side]
		var sign_x := 1.0 if side == 0 else -1.0
		var lateral := Vector3.RIGHT * sign_x * size
		var thigh := joint(s, prefix+"thigh", hips, lateral*.13)
		var shin := joint(s, prefix+"shin", thigh, Vector3(.0,-.41,.065)*size)
		joint(s, prefix+"foot", shin, Vector3(.0,-.41,-.065)*size)
		var collar := joint(s, ROLES[prefix+"shoulder"], chest, lateral*.12)
		var upper := joint(s, prefix+"upper_arm", collar, lateral*.055)
		var twist := joint(s, prefix+"twist", upper, lateral*.12)
		var elbow := joint(s, prefix+"forearm", twist, lateral*.14)
		var hand := joint(s, prefix+"hand", elbow, lateral*.23)
		s.set_bone_pose_rotation(elbow, Quaternion(Vector3.UP, -.96 * sign_x))
		s.set_bone_pose_rotation(hand, Quaternion(Vector3.RIGHT, -.23))
		var target := s.get_bone_global_pose(hand).origin + s.get_bone_global_pose(base).basis.z * (.003 * size)
		joint(s, prefix+"patch", hips, s.get_bone_global_pose(hips).affine_inverse() * target)
	return s

func start_frame(d: Driver, s: Skeleton3D, size: float, dt: float, expression: bool) -> bool:
	d.body.configure(Intent.Body.STANDING, expression, Intent.Hand.HOLD, Intent.Hand.FOLLOW)
	d.body.contacts(Vector2.ZERO, Vector2.ONE, size)
	var l := s.get_bone_global_pose(s.find_bone("left_foot")).origin
	var r := s.get_bone_global_pose(s.find_bone("right_foot")).origin
	var hand_l := s.get_bone_global_pose(s.find_bone("left_hand")).origin
	var hand_r := s.get_bone_global_pose(s.find_bone("right_hand")).origin
	var center := l.lerp(r,.5) + Vector3.UP * size
	return d.body.support(dt,center,l,r) and d.place(s,l,r,hand_l,hand_r,1.0)

func settle_pair(d: Driver, s: Skeleton3D, ctrl: Array, side: int, size: float, dt: float) -> bool:
	var prefix: String = SIDES[side]
	var patch := s.find_bone(prefix+"patch")
	var wrist := s.find_bone(prefix+"hand")
	var elbow := s.find_bone(prefix+"forearm")
	var shoulder := s.find_bone(ROLES[prefix+"shoulder"])
	var normal := s.get_bone_global_pose(0).basis.z
	var before := s.get_bone_global_pose(wrist)
	var surface := s.get_bone_global_pose(patch).origin
	var hinge := s.get_bone_global_pose(elbow).origin
	var old_shoulder: Quaternion = ctrl[shoulder]
	var old_hinge: Quaternion = ctrl[elbow]
	var influence := .5
	var limit := size * .00065
	var gap := .001 * size
	if not d.settle(s,ctrl,side,dt,patch,before.origin,surface,normal,gap,1.0,patch,influence,limit):
		return false
	var after := s.get_bone_global_pose(wrist)
	var offset := s.get_bone_global_pose(patch).origin - surface
	var tip := surface + offset * influence
	var result := (after.origin - tip).dot(normal)
	return absf(result-gap) < .0002 * size and offset.dot(normal) < -.0005 * size \
			and offset.length() <= limit + EPS and d.motion[side] <= limit + EPS \
			and (after.origin-before.origin).dot(normal) > .003*size \
			and after.basis.is_equal_approx(before.basis) \
			and hinge.distance_to(s.get_bone_global_pose(elbow).origin) > .0001*size \
			and old_shoulder != ctrl[shoulder] and old_hinge != ctrl[elbow] \
			and d.ik.peak <= .06501 and d.pairs[side].pressure > 0.0

func restored(s: Skeleton3D, poses: Array, ctrl: Array, saved: Array) -> bool:
	if ctrl != saved:
		return false
	for i in poses.size():
		if not s.get_bone_global_pose(i).is_equal_approx(poses[i]):
			return false
	return true

func cycle(size: float, hz: int) -> void:
	var dt := 1.0 / hz
	var s := fixture(size)
	var other := fixture(size * 1.05)
	var hips := s.find_bone("hips")
	var back := s.find_bone("back")
	var d := Driver.new()
	check(d.bind(s, ROLES, hips, back) and d.valid(s), "Bind custom shoulders and twist rig")
	var ctrl := []
	var poses := []
	for i in s.get_bone_count():
		ctrl.append(s.get_bone_pose_rotation(i))
		poses.append(s.get_bone_global_pose(i))
	var saved := ctrl.duplicate()
	for frame in 24:
		var face := frame % 2 == 1
		check(start_frame(d,s,size,dt,face) and d.body.face_active == face, "Expression independent of support")
		check(not d.bind(other, ROLES, hips, back), "Restore pending base before rebind")
		check(not start_frame(d,s,size,dt,face), "No duplicate pre-pass")
		if frame == 0:
			check(d.body.pelvis.length() < EPS and d.body.spine.length() < EPS, "Neutral support")
		else:
			var hip_delta: Vector3 = s.get_bone_global_pose(hips).origin - poses[hips].origin
			var back_delta: Vector3 = s.get_bone_global_pose(back).basis.y - poses[back].basis.y
			var direction := s.get_bone_global_pose(0).basis.z
			check(hip_delta.dot(direction) > .0001*size and hip_delta.distance_to(d.body.pelvis) < EPS, "Next frame pelvic reaction")
			check(back_delta.dot(direction) < -.0002 and d.body.spine.length() <= .06801, "Next frame lumbar rotation")
		check(settle_pair(d,s,ctrl,0,size,dt), "Left arm and dynamic material point")
		check(settle_pair(d,s,ctrl,1,size,dt), "Right arm and dynamic material point")
		var root_now := s.get_bone_global_pose(hips)
		d.finish(dt)
		check(s.get_bone_global_pose(hips).is_equal_approx(root_now), "Reaction deferred")
		d.restore_contact(s,ctrl)
		d.restore_base(s)
		check(restored(s,poses,ctrl,saved) and d.motion == Vector2.ZERO, "Restores body, helpers and controls without drift")
	d.release(0)
	d.release(1)
	check(d.response[0] == Vector3.ZERO and d.response[1] == Vector3.ZERO and not d.pairs[0].active, "Release both patches")
	for i in hz:
		d.finish(dt)
	check(start_frame(d,s,size,dt,true) and d.body.pelvis.length() < EPS and d.body.spine.length() < EPS, "Relax to neutral")
	d.restore_base(s)
	d.body.configure(Intent.Body.LOCKED,true,Intent.Hand.HOLD,Intent.Hand.HOLD)
	check(not d.settle(s,ctrl,0,dt,1,Vector3.ZERO,Vector3.ZERO,Vector3.UP,.002,1.0), "Explicit body lock")
	check(d.bind(other,ROLES,hips,back) and not d.valid(s), "Rebind")
	check(start_frame(d,other,size*1.05,dt,false), "New skeleton takes ownership")
	d.restore_base(other)
	other.add_bone("changed")
	check(not d.valid(other), "Changed geometry invalidates binding")
	check(d.bind(other,ROLES,hips,back), "Rebind a changed hierarchy")
	var other_ctrl := []
	for i in other.get_bone_count():
		other_ctrl.append(other.get_bone_pose_rotation(i))
	check(start_frame(d,other,size*1.05,dt,true), "New pending base")
	check(settle_pair(d,other,other_ctrl,0,size*1.05,dt), "Pending shoulder and surface writes")
	d.finish(dt)
	check(not d.bind(s,ROLES,hips,back), "Do not steal a live pending skeleton")
	other.free()
	check(d.bind(s,ROLES,hips,back) and d.valid(s), "Rebind after pending skeleton freed")
	check(d.motion == Vector2.ZERO and d.contact_key == PackedInt32Array([-1,-1]) and d.body.reaction == Vector3.ZERO, "No stale offsets after freeing owner")
	check(start_frame(d,s,size,dt,true) and d.body.pelvis.length() < EPS and d.body.spine.length() < EPS, "Rebound base neutral")
	check(settle_pair(d,s,ctrl,1,size,dt), "Fresh arm after pending rebind")
	d.restore_contact(s,ctrl)
	d.restore_base(s)
	check(restored(s,poses,ctrl,saved), "Original skeleton still unchanged")
	s.free()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for size: float in [.62, 1.0, 1.65]:
		for hz in [30, 60, 120]:
			cycle(size,hz)
	print("PERFORMANCE_RIG ", checks-failed,"/",checks)
	quit(int(failed > 0))
