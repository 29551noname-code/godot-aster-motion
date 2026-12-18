extends SceneTree
const Contact = preload("res://addons/aster_motion/seam_contact.gd")
var passed := 0
var failed := 0

func check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		push_error(reason)
		failed += 1

func _initialize() -> void:
	var tool := Contact.new()
	for s: float in [0.6, 1.0, 1.85]:
		for sign_x: float in [-1.0, 1.0]:
			var pivot := Vector3(0.004 * sign_x, 0.034, 0.0) * s
			var pad := Vector3(0.004 * sign_x, 0.0, 0.0) * s
			for step in 41:
				var a := Vector3(0.0009 * sin(0.15 * step), 0.0, -0.008) * s
				var b := a + Vector3(0.0, 0.0, 0.019) * s
				var q := tool.solve(pivot, pad, a, b, 1.0, s)
				var end := pivot + q * (pad - pivot)
				var closest := Geometry3D.get_closest_point_to_segment(end, a, b)
				check(q.is_normalized() and tool.engaged, "bounded reachable edge")
				check(absf(end.distance_to(closest) / s - tool.clearance) < 0.00002, "gap")
				check(absf(end.distance_to(pivot) - pad.distance_to(pivot)) < 1e-6 and (end.x-a.x)*sign_x > 0.0, "same side")
				check(closest.is_equal_approx(tool.contact), "edge point")
				var half := tool.solve(pivot, pad, a, b, 0.5, s)
				check((half * (pad - pivot)).distance_to(pad - pivot) < (end - pad).length(), "partial release")
	var tip := Vector3(0.003, 0.0, 0.0)
	var root_pos := tip + Vector3.UP * 0.03
	var a0 := Vector3.FORWARD * 0.01
	var b0 := -a0
	for invalid in [0.0, -1.0, INF, NAN]:
		check(tool.solve(root_pos, tip, a0, b0, invalid) == Quaternion.IDENTITY and not tool.engaged, "invalid weight")
		check(tool.solve(root_pos, tip, a0, b0, 1.0, invalid) == Quaternion.IDENTITY, "invalid scale")
	check(tool.solve(root_pos, tip, b0, b0, 1.0) == Quaternion.IDENTITY, "degenerate edge")
	check(tool.solve(root_pos, tip, Vector3.INF, b0, 1.0) == Quaternion.IDENTITY, "nonfinite")
	check(tool.solve(root_pos, Vector3.ONE, a0, b0, 1.0) == Quaternion.IDENTITY, "no remote attraction")
	tool.max_rotation = 0.01
	var q0 := tool.solve(root_pos, tip, a0, b0, 1.0)
	check(q0.get_angle() <= 0.0101 and not tool.engaged, "angle cap")
	var other := Contact.new()
	other.solve(root_pos, tip, a0, b0, 1.0)
	tool.reset()
	check(other.engaged and not tool.engaged, "isolation")
	# Coupled pad approach, including singular parallel normals.
	var one := Vector3(0.003, 0.0, 0.002)
	var two := Vector3(0.0, 0.004, -0.005)
	var margin := Vector2(0.001, 0.0015)
	var shift := Contact.wrist_offset(one,two,a0,b0,margin,0.005,0.007)
	check(shift.distance_to(Vector3(-0.002,-0.0025,0.0)) < 0.0001, "two goals")
	check(Contact.wrist_offset(two,one,b0,a0,Vector2(margin.y,margin.x),0.005,0.007).is_equal_approx(shift), "swap")
	check(Contact.wrist_offset(one,one,a0,b0,margin,0.005,0.007).x < -0.001, "parallel")
	check(Contact.wrist_offset(one,-one,a0,b0,Vector2.ONE*0.001,0.005,0.007).is_zero_approx(), "opposed")
	check(Contact.wrist_offset(one,two,a0,b0,margin,0.0005,0.007).length() <= 0.000501, "cap")
	check(Contact.wrist_offset(one,two,a0,b0,margin,0.005,0.003).is_zero_approx(), "remote")
	check(Contact.wrist_offset(one,two,a0,a0,margin,0.005,0.007).is_zero_approx(), "zero seam")
	check(Contact.wrist_offset(one,two,a0,b0,Vector2.INF,0.005,0.007).is_zero_approx(), "bad margin")
	for i in 24:
		var basis := Basis(Vector3(1.0,0.3,0.7).normalized(), i * 0.25)
		var offset := Vector3(0.1, 0.3, 0.02)
		var delta := Contact.wrist_offset(basis*one+offset,basis*two+offset,
				basis*a0+offset,basis*b0+offset,margin,0.005,0.007)
		check(delta.distance_to(basis*shift) < 1e-6, "rotate and translate")
	print("SEAM_TEST ", passed, "/", passed + failed)
	quit(int(failed > 0))
