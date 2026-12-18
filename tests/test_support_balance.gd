extends SceneTree
const Balance = preload("res://addons/aster_motion/support_balance.gd")
var checks := 0
var failed := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failed += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_rig(0.55, 0.14, 0.62, 0.46)
	_rig(1.00, 0.12, 0.50, 0.50)
	_rig(1.65, 0.10, 0.44, 0.58)
	var solver := Balance.new()
	var a := Vector3(-0.12, 0, -0.04)
	var b := -a
	var sole := Vector2(0.04, 0.10)
	var p := Vector3(0, 1, 0)
	var dt := 1.0 / 60
	check(solver.advance(dt, p, a, b, Vector2.ONE, sole), "double support")
	check(solver.share.is_equal_approx(Vector2(0.5, 0.5)), "initial symmetry")
	var d := Vector3(3, 2, 4)
	solver.advance(dt, p+d, a+d, b+d, Vector2.ONE, sole)
	check(solver.velocity.length() < 0.001, "translation invariance")
	solver.advance(dt, p, a, b, Vector2.RIGHT, sole)
	check(solver.share == Vector2.RIGHT and solver.error.x < 0, "left only")
	solver.advance(dt, p, a, b, Vector2.DOWN, sole)
	check(solver.share == Vector2.DOWN and solver.error.x > 0, "right only")
	solver.advance(dt, p, a, a, Vector2.ONE, sole)
	check(solver.share.is_equal_approx(Vector2(0.5, 0.5)), "coincident feet")
	check(not solver.advance(dt, p, a, b, Vector2.ZERO, sole), "flight")
	check(solver.share == Vector2.ZERO and solver.shift == Vector2.ZERO, "clear on release")
	for x in [0.0, -1.0, NAN, INF]:
		check(not solver.advance(x, p, a, b, Vector2.ONE, sole), "bad delta")
		check(not solver.advance(dt, p, a, b, Vector2.ONE, Vector2(x, 0.1)), "bad footprint")
	for bad in [Balance.center([], []), Balance.center([p], []), Balance.center([p], [-1.0]),
			Balance.center([p], [NAN]), Balance.center([Vector3.INF], [1.0])]:
		check(not solver.advance(dt, bad, a, b, Vector2.ONE, sole), "invalid mass")
	print("SUPPORT_BALANCE ", checks - failed, "/", checks)
	quit(1 if failed else 0)

func _rig(scale_factor: float, half_width: float, torso: float, upper_mass: float) -> void:
	var sk := Skeleton3D.new()
	root.add_child(sk)
	for i in 4:
		sk.add_bone("joint_%d" % i)
		if i > 0:
			sk.set_bone_parent(i, 0)
	sk.set_bone_pose_position(0, Vector3.UP * scale_factor)
	sk.set_bone_pose_position(1, Vector3(0, torso, 0) * scale_factor)
	sk.set_bone_pose_position(2, Vector3(-half_width, -1.0, 0.0) * scale_factor)
	sk.set_bone_pose_position(3, Vector3(half_width, -1.0, 0.0) * scale_factor)
	var a := sk.get_bone_global_pose(2).origin
	var b := sk.get_bone_global_pose(3).origin
	var sole := Vector2(0.04, 0.1) * scale_factor
	var pelvis := sk.get_bone_global_pose(0).origin
	var solver := Balance.new()
	var dt := 1.0 / 60.0
	for k in 31:
		var t := float(k) / 30.0
		sk.set_bone_pose_position(1, Vector3(-0.12 * t, torso, 0.35 * t) * scale_factor)
		var com := Balance.center([pelvis, sk.get_bone_global_pose(1).origin], [1.0 - upper_mass, upper_mass])
		check(solver.advance(dt, com, a, b, Vector2.ONE, sole), "moving segment")
		if k == 12:
			check(solver.projection.y > com.z and solver.shift.y < 0, "predict forward motion")
		if k == 30:
			check(solver.error.y < 0 and solver.share.x > 0.65, "load transfer")
			solver.advance(0.4, com, a, b, Vector2.ONE, sole)
			check(solver.velocity == Vector2.ZERO, "long frame")
			check(is_equal_approx(solver.error.y / scale_factor, 0.1 - 0.35 * upper_mass), "footprint projection")
			check(is_equal_approx(solver.share.x, 0.5 + 0.06 * upper_mass / half_width), "mass projection")
	check(a == sk.get_bone_global_pose(2).origin and b == sk.get_bone_global_pose(3).origin, "no writes")
	sk.free()
