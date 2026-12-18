extends SceneTree
const IK = preload("res://addons/aster_motion/articulated_ik.gd")
var checks := 0
var fails := 0

func verify(ok: bool, label: String):
	checks += 1
	if not ok:
		fails += 1
		push_error(label)

func fixture(lengths: Vector2) -> Skeleton3D:
	var s := Skeleton3D.new()
	root.add_child(s)
	var steps := [Vector3(1,2,-1), Vector3(0.1,0,0), Vector3.ZERO,
		Vector3(lengths.x*0.4,0,0), Vector3(lengths.x*0.6,0,0), Vector3(lengths.y,0,0)]
	for i in steps.size():
		s.add_bone("joint_%d" % i)
		if i:
			s.set_bone_parent(i, i-1)
		var t := Transform3D(Basis.IDENTITY, steps[i])
		s.set_bone_rest(i,t)
		s.set_bone_pose(i,t)
	s.set_bone_pose_rotation(0, Quaternion(Vector3.UP, 0.54))
	s.set_bone_pose_rotation(4, Quaternion(Vector3.BACK, 1.1))
	s.set_bone_pose_rotation(5, Quaternion(Vector3.RIGHT,-0.23))
	return s

func _initialize():
	call_deferred("run")

func run():
	for lengths in [Vector2(0.16,0.18), Vector2(0.41,0.30)]:
		var s := fixture(lengths)
		var other := fixture(lengths)
		var solver := IK.new()
		var ctrl := []
		var initial := []
		for i in s.get_bone_count():
			ctrl.append(s.get_bone_pose_rotation(i))
			initial.append(s.get_bone_global_pose(i))
		var saved := ctrl.duplicate()
		var end: Transform3D = initial[5]
		var arm: Vector3 = initial[2].origin
		var elbow: Vector3 = initial[4].origin
		var p := elbow.lerp(end.origin,0.3)
		var n := (elbow-arm).cross(end.origin-elbow).normalized()
		var direction := (n+0.3*(end.origin-elbow).normalized().cross(n)).normalized()
		for pin in [false,true]:
			for pass_id in 4:
				verify(solver.solve(s,ctrl,1,2,4,5,p,direction*0.004,true,pin,0.08),"valid solve")
				verify(solver.peak <= 0.08001,"angular budget")
				var tip := s.get_bone_global_pose(5)
				var mid := s.get_bone_global_pose(4)
				var q := mid.origin.lerp(tip.origin,0.3)
				verify((q-p).dot(direction)>0.0033,"contact progress")
				verify(absf(mid.origin.distance_to(tip.origin)-lengths.y)<0.00001,"length")
				verify(tip.basis.is_equal_approx(end.basis),"tip orientation")
				if pin:
					verify(tip.origin.distance_to(end.origin)<0.00001,"fixed terminal")
				else:
					verify(ctrl[1]!=saved[1] and ctrl[4]!=saved[4],"both auxiliary joints contribute")
				verify(not solver.solve(other,ctrl,1,2,4,5,p,n*0.004,true,pin,0.08),"single owner")
				solver.restore(s,ctrl)
				verify(ctrl==saved and solver.count==0,"restores control buffer")
				for i in 6:
					verify(s.get_bone_global_pose(i).is_equal_approx(initial[i]),"restores skeleton")
		verify(not solver.solve(s,ctrl,1,4,2,5,p,n,true,false,0.2),"bad chain")
		verify(not solver.solve(s,ctrl,-1,2,4,5,p,Vector3.INF,true,false,0.2),"bad delta")
		verify(not solver.solve(s,ctrl,-1,2,4,5,p,Vector3.ZERO,true,false,0.2),"zero delta")
		verify(solver.solve(s,ctrl,-1,2,4,5,p,n*0.01,false,false,0.05),"optional base")
		verify(ctrl[4]==saved[4] and ctrl[1]==saved[1],"proximal point")
		solver.restore(s,ctrl)
		var roles := {"right_shoulder":"joint_1", "right_upper_arm":"joint_2",
			"right_forearm":"joint_4", "right_hand":"joint_5"}
		verify(solver.bind(s,roles),"reusable map")
		verify(not solver.solve_limb(other,ctrl,IK.Limb.RIGHT_ARM,p,n*0.005,true,false,0.09),"rig identity")
		verify(not solver.solve_limb(s,ctrl,IK.Limb.LEFT_ARM,p,n*0.005,true,false,0.09),"absent chain")
		verify(solver.solve_limb(s,ctrl,IK.Limb.RIGHT_ARM,p,n*0.005,true,false,0.09),"mapped solve")
		verify(not solver.bind(other,roles),"pending restore")
		solver.restore(s,ctrl)
		verify(solver.bind(other,roles),"rebind")
		other.add_bone("extra")
		verify(not solver.solve_limb(other,ctrl,IK.Limb.RIGHT_ARM,p,n*0.005,true,false,0.09),"rig changed")
		roles.right_hand = "no_such_bone"
		verify(not solver.bind(s,roles) and not solver.binding_error.is_empty(),"reject unknown name")
		s.free()
		other.free()
	print("ArticulatedIK ", checks-fails, "/", checks)
	quit(int(fails>0))
