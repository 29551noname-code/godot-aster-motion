# SPDX-License-Identifier: MIT
extends SceneTree

const Motion = preload("res://addons/aster_motion/aster_motion_3d.gd")

const FRAME_SECONDS := 1.0 / 60.0
const RESPONSE_METRES := 0.000001
const REPLAY_TOLERANCE_METRES := 0.0000001
const REGION_COUNT := 16
const ARM_ROLES := ["upper_arm", "forearm", "hand"]
const LEG_ROLES := ["thigh", "shin", "foot"]
const LEFT_ELBOW := [4, 6, 8]
const RIGHT_ELBOW := [5, 7, 9]
const LEFT_LEG := [10, 12, 14]
const RIGHT_LEG := [11, 13, 15]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var standard := _make_rig({}, 1.0, 1.0)
	var custom_names := _custom_names()
	var custom := _make_rig(custom_names, 0.78, 1.27)
	_test_binding(standard, custom, custom_names)
	_test_elbow_and_independence(standard, custom, custom_names)
	_test_knee_and_contact(standard)
	if _failures == 0:
		print("Aster Motion binding and response checks passed.")
	else:
		printerr("Aster Motion checks failed: %d" % _failures)
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _custom_names() -> Dictionary:
	var names := {}
	for side in ["left", "right"]:
		for role in ARM_ROLES + LEG_ROLES:
			names[side + "_" + role] = "joint_%02d" % names.size()
	return names


func _make_rig(names: Dictionary, arm_scale: float, leg_scale: float) -> Skeleton3D:
	var rig := Skeleton3D.new()
	root.add_child(rig)
	_add_bone(rig, "root", -1, Vector3.ZERO)
	for side in ["left", "right"]:
		var direction := -1.0 if side == "left" else 1.0
		var upper_arm := _add_bone(
			rig, names.get(side + "_upper_arm", side + "_upper_arm"), 0,
			Vector3(direction * 0.17, 1.32, 0.0))
		var forearm := _add_bone(
			rig, names.get(side + "_forearm", side + "_forearm"), upper_arm,
			Vector3(direction * 0.26, -0.07, 0.01) * arm_scale)
		_add_bone(rig, names.get(side + "_hand", side + "_hand"), forearm,
			Vector3(direction * 0.23, -0.04, 0.02) * arm_scale)
		var thigh := _add_bone(
			rig, names.get(side + "_thigh", side + "_thigh"), 0,
			Vector3(direction * 0.09, 0.97, 0.0))
		var shin := _add_bone(
			rig, names.get(side + "_shin", side + "_shin"), thigh,
			Vector3(direction * 0.01, -0.38, 0.035) * leg_scale)
		_add_bone(rig, names.get(side + "_foot", side + "_foot"), shin,
			Vector3(0.0, -0.36, -0.01) * leg_scale)
	rig.reset_bone_poses()
	rig.force_update_all_bone_transforms()
	return rig


func _add_bone(rig: Skeleton3D, bone_name: String, parent: int, offset: Vector3) -> int:
	var index := rig.get_bone_count()
	rig.add_bone(bone_name)
	rig.set_bone_parent(index, parent)
	rig.set_bone_rest(index, Transform3D(Basis.IDENTITY, offset))
	return index


func _driver():
	var driver = Motion.new()
	driver.automatic = false
	root.add_child(driver)
	return driver


func _test_binding(standard: Skeleton3D, custom: Skeleton3D, names: Dictionary) -> void:
	var driver = _driver()
	_expect(driver.bind(standard), "Default binding should find standard bone names.")
	_expect(driver.bind(custom, names), "Explicit binding should resolve renamed bones.")
	var one_chain := {
		"right_upper_arm": names["right_upper_arm"],
		"right_forearm": names["right_forearm"],
		"right_hand": names["right_hand"],
	}
	_expect(driver.bind(custom, one_chain), "A single complete chain should bind.")
	_expect(not driver.bind(custom, {}), "Default binding should fail without standard bone names.")
	var incomplete := one_chain.duplicate()
	incomplete["left_thigh"] = names["left_thigh"]
	_expect(not driver.bind(custom, incomplete), "A partially supplied chain should fail binding.")
	var missing_bone := one_chain.duplicate()
	missing_bone["right_hand"] = "missing_joint"
	_expect(not driver.bind(custom, missing_bone), "A mapping to a missing bone should fail binding.")
	_expect(driver.bind(standard), "Binding should recover after an invalid mapping.")
	_expect(driver.step(NAN).is_empty() and driver.step(0.0).is_empty(), "Invalid time step")
	_expect(driver.step(FRAME_SECONDS, Vector2(INF, 0.0)).is_empty(), "Nonfinite input")
	_expect(not driver.step(FRAME_SECONDS).is_empty(), "Recovery after invalid input")
	driver.free()


func _test_elbow_and_independence(
		standard: Skeleton3D, custom: Skeleton3D, names: Dictionary) -> void:
	var left = _driver()
	var right = _driver()
	var bound: bool = left.bind(standard) and right.bind(custom, names)
	_expect(bound, "Both rigs must bind before testing elbow motion.")
	if not bound:
		return

	var left_neutral := _settle(left)
	var right_neutral := _settle(right)
	var left_peak := 0.0
	var slide_peak := 0.0
	var other_change := 0.0
	var trace: Array[Dictionary] = []
	for frame in range(48):
		var bend := deg_to_rad(70.0) * smoothstep(0.0, 20.0, float(frame))
		_rotate(standard, "left_forearm", Vector3.UP, bend)
		var driven := _sample(left)
		trace.append(driven)
		left_peak = maxf(left_peak, _region_difference(driven, left_neutral, "muscle", LEFT_ELBOW))
		slide_peak = maxf(slide_peak, _region_difference(driven, left_neutral, "slide", LEFT_ELBOW))
		var other := _sample(right)
		other_change = maxf(other_change, _difference(other, right_neutral))
	_expect(left_peak > RESPONSE_METRES, "Flexing the left elbow should change its muscle channels.")
	_expect(slide_peak > RESPONSE_METRES, "Flexing the left elbow should also change its slide channels.")
	_expect(other_change <= REPLAY_TOLERANCE_METRES, "Driving one rig should leave the other rig's output unchanged.")

	_rotate(standard, "left_forearm", Vector3.UP, 0.0)
	left.reset()
	_settle(left)
	var replay_error := 0.0
	for frame in range(trace.size()):
		var bend := deg_to_rad(70.0) * smoothstep(0.0, 20.0, float(frame))
		_rotate(standard, "left_forearm", Vector3.UP, bend)
		replay_error = maxf(replay_error, _difference(_sample(left), trace[frame]))
	_expect(replay_error <= REPLAY_TOLERANCE_METRES, "Reset should reproduce the same full response to the same input.")

	var right_peak := 0.0
	for frame in range(48):
		var bend := deg_to_rad(-60.0) * smoothstep(0.0, 20.0, float(frame))
		_rotate(custom, names["right_forearm"], Vector3.UP, bend)
		var driven := _sample(right)
		right_peak = maxf(right_peak, _region_difference(driven, right_neutral, "muscle", RIGHT_ELBOW))
	_expect(right_peak > RESPONSE_METRES, "Flexing the renamed right elbow should change its muscle channels.")

	_rotate(standard, "left_forearm", Vector3.UP, 0.0)
	var recovered := _settle(left, 180)
	_expect(
		_region_difference(recovered, left_neutral, "muscle", LEFT_ELBOW) < left_peak * 0.25,
		"The elbow response should settle toward neutral after motion stops.")
	left.free()
	right.free()


func _test_knee_and_contact(rig: Skeleton3D) -> void:
	var driver = _driver()
	if not driver.bind(rig):
		_expect(false, "The standard rig must bind before testing knee and contact.")
		driver.free()
		return

	var neutral := _settle(driver)
	var unloaded := _knee_trace(driver, rig, Vector2.ZERO)
	var knee_response := 0.0
	for values in unloaded:
		knee_response = maxf(knee_response, _region_difference(values, neutral, "muscle", LEFT_LEG))
	_expect(knee_response > RESPONSE_METRES, "Flexing the knee without contact should change its muscle channels.")

	_rotate(rig, "left_shin", Vector3.RIGHT, 0.0)
	driver.reset()
	_settle(driver)
	var loaded := _knee_trace(driver, rig, Vector2(1.0, 0.0))
	var left_contact_change := 0.0
	var right_contact_change := 0.0
	for frame in range(loaded.size()):
		left_contact_change = maxf(left_contact_change, _region_difference(
			loaded[frame], unloaded[frame], "compression", LEFT_LEG))
		right_contact_change = maxf(right_contact_change, _region_difference(
			loaded[frame], unloaded[frame], "compression", RIGHT_LEG))
	_expect(left_contact_change > RESPONSE_METRES, "Left foot contact should change left leg compression.")
	_expect(left_contact_change > right_contact_change, "Left foot contact should primarily affect the left leg.")
	driver.free()


func _knee_trace(driver, rig: Skeleton3D, contact: Vector2) -> Array[Dictionary]:
	var trace: Array[Dictionary] = []
	for frame in range(60):
		var bend := deg_to_rad(65.0) * smoothstep(0.0, 20.0, float(frame))
		_rotate(rig, "left_shin", Vector3.RIGHT, bend)
		trace.append(_sample(driver, contact))
	return trace


func _rotate(rig: Skeleton3D, bone_name: String, axis: Vector3, angle: float) -> void:
	rig.set_bone_pose_rotation(rig.find_bone(bone_name), Quaternion(axis, angle))
	rig.force_update_all_bone_transforms()


func _settle(driver, frames: int = 48) -> Dictionary:
	var last := {}
	for _frame in range(frames):
		last = _sample(driver)
	return last


func _sample(driver, contact: Vector2 = Vector2.ZERO) -> Dictionary:
	var values: Dictionary = driver.step(FRAME_SECONDS, contact)
	var snapshot := {}
	for channel in ["muscle", "slide", "compression"]:
		var data = values.get(channel)
		if not (data is PackedFloat32Array and data.size() == REGION_COUNT):
			_expect(false, "%s should contain 16 packed floats." % channel)
			return {}
		for value in data:
			if not is_finite(value):
				_expect(false, "%s contains a non-finite value." % channel)
				return {}
		snapshot[channel] = data.duplicate()
	var inertia = values.get("inertia")
	if not (inertia is PackedVector3Array and inertia.size() == REGION_COUNT):
		_expect(false, "Inertia should contain 16 packed vectors.")
		return {}
	for value in inertia:
		if not value.is_finite():
			_expect(false, "Inertia contains a non-finite value.")
			return {}
	snapshot["inertia"] = inertia.duplicate()
	return snapshot


func _region_difference(first: Dictionary, second: Dictionary, channel: String, regions: Array) -> float:
	if first.is_empty() or second.is_empty():
		return 0.0
	var difference := 0.0
	for index in regions:
		difference = maxf(difference, absf(first[channel][index] - second[channel][index]))
	return difference


func _difference(first: Dictionary, second: Dictionary) -> float:
	if first.is_empty() or second.is_empty():
		return INF
	var difference := 0.0
	for index in range(REGION_COUNT):
		for channel in ["muscle", "slide", "compression"]:
			difference = maxf(difference, absf(first[channel][index] - second[channel][index]))
		difference = maxf(difference, first["inertia"][index].distance_to(second["inertia"][index]))
	return difference
