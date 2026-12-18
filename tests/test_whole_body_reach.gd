extends SceneTree
const Reach = preload("res://addons/aster_motion/whole_body_reach.gd")
const Blend = preload("res://addons/aster_motion/pose_transition.gd")
var checks := 0
var failed := 0
func check(value: bool, label: String):
	checks += 1
	if not value:
		failed += 1
		push_error(label)

func _initialize():
	for factor: float in [0.64,1.0,1.8]:
		var solver := Reach.new()
		var joints := PackedVector3Array([Vector3(.1,.8,0),Vector3(-.1,.8,0),Vector3(.2,1.4,0),Vector3(-.2,1.4,0)])
		var goals := PackedVector3Array([Vector3(.1,0,0),Vector3(-.1,0,0),Vector3(.2,1.4,.52),Vector3(-.2,1.4,.52)])
		var lengths := PackedFloat32Array([.8,.8,.5,.5])
		for i in 4:
			joints[i] *= factor
			goals[i] *= factor
			lengths[i] *= factor
		var spine := Vector3.UP * factor
		for relative in [false,true]:
			check(solver.solve(joints,goals,lengths,Vector4.ONE,spine,Vector3.ZERO,.09*factor,.16,relative),"solve")
			check(solver.foot_residual<.00001 and solver.hand_residual<.00005,"reachable")
			check(solver.lean.x>0.0 and absf(solver.lean.z)<.00001,"symmetric")
			check(absf(solver.offset.z)<.00001 if relative else solver.offset.z>.0001,"moving target")
		solver.solve(joints,goals,lengths,Vector4(1,1,0,0),spine,Vector3.UP,.06*factor,.12)
		check(solver.foot_residual<.00001 and solver.offset.length()<.00001,"foot priority")
		goals[3].z = 100.
		solver.solve(joints,goals,lengths,Vector4.ONE,spine,Vector3.RIGHT,.03,.08)
		check(solver.hand_residual>90. and solver.lean.length()<.08001 and solver.offset.length()<.03001,"unreachable")
		check(not solver.solve(joints,goals,lengths,Vector4.ZERO,spine,Vector3.ZERO,.08,.1),"flight")
		check(solver.offset==Vector3.ZERO and solver.lean==Vector3.ZERO,"reset")
		goals[1] = Vector3.INF
		check(not solver.solve(joints,goals,lengths,Vector4.ONE,spine,Vector3.ZERO,.08,.1),"invalid")
	var end := Transform3D(Basis(Vector3.UP,0.16),Vector3(.2,0,0))
	var start := Transform3D.IDENTITY
	for hz in [30,60,120]:
		var was := start
		for j in hz:
			var t: float = float(j) / hz
			var p := Reach.plant(start,end,t,.21,.25,.04)
			check(p.is_equal_approx(start) if t <= .21 else p.is_equal_approx(end) if t>=.46 else p.origin.y>0.,"step timing")
			check(p.origin.x >= was.origin.x-1.0e-5 and p.origin.distance_to(was.origin)<1.7/hz,"bounded step")
			was = p
		var flow := Blend.new()
		var dt: float = 1.0 / hz
		var a: Array[Quaternion] = [Quaternion.IDENTITY]
		var b: Array[Quaternion] = [Quaternion(Vector3.UP,1.2)]
		check(not flow.step(a,dt,true),"prime")
		var last := 0.0
		for i in roundi(.5*hz):
			flow.step(b,dt,i==0,.25)
			var angle := flow.output[0].get_angle()
			check(angle>=last-0.0001 and angle-last<8.95*dt+.001,"paced")
			last = angle
		check(flow.output[0].is_equal_approx(b[0]),"end")
		check(flow.step(a,dt,true),"reverse")
		check(flow.step(b,dt,true),"interrupt")
		check(not flow.step(a,.35,true) and flow.output.is_empty(),"stale history")
	# Swing path and a planted sole at different scales.
	for scale: float in [0.5,1.0,2.0]:
		var forward := Vector3.BACK*scale
		var support := Vector3(.01,.0,.5)*scale
		var arc := Reach.swing_clearance(Vector3.ZERO,forward,support,.16*scale,.11*scale,.04*scale)
		check(arc.x<0.0 and absf(arc.y-0.04*scale)<1.0e-6,"away from support")
		check(Reach.swing_clearance(Vector3.ZERO,forward,forward*2.,.16,.11,.04)==Vector3.ZERO,"out of path")
		check(Reach.swing_clearance(Vector3.ZERO,forward,Vector3.RIGHT,.16,.11,.04)==Vector3.ZERO,"safe path")
		var local := Vector3(0,0,.09*scale)
		var yaw := Quaternion(Vector3.UP,.12)
		var correction := Reach.keep_pivot(Quaternion.IDENTITY,yaw,local,.02*scale)
		check(local.distance_to(yaw*local+correction)<.000001,"foot pivot")
	print("REACH_FLOW ",checks-failed,"/",checks)
	quit(int(failed>0))
