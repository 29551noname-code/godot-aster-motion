extends SceneTree
const Detail=preload("res://addons/aster_motion/deform_palette.gd")
var total:=0
var failures:=0
func check(ok:bool,msg:String):
	total+=1
	if not ok:
		failures+=1
		push_error(msg)
func fixture() -> Skeleton3D:
	var rig:=Skeleton3D.new()
	root.add_child(rig)
	rig.add_bone("root")
	rig.add_bone("upper")
	rig.add_bone("lower")
	rig.set_bone_parent(1,0)
	rig.set_bone_parent(2,1)
	rig.set_bone_rest(0,Transform3D(Basis(Vector3.UP,.17),Vector3.UP))
	rig.set_bone_rest(1,Transform3D(Basis(Vector3.RIGHT,.2),Vector3.LEFT*.22))
	rig.set_bone_rest(2,Transform3D(Basis.IDENTITY,Vector3.DOWN*.27))
	rig.reset_bone_poses()
	return rig
func palette(rig:Skeleton3D)->Skin:
	var skin:=Skin.new()
	for i in rig.get_bone_count():skin.add_bind(i,rig.get_bone_global_rest(i).affine_inverse())
	return skin
func spec0(rig:Skeleton3D)->Dictionary:
	var rest:=rig.get_bone_global_rest(2)
	return {"version":1,"base":3,"links":[{"a":1,"b":2,"axis":rest.basis.y,"angle":1.}],
		"joints":[{"name":"Extensor","parent":1,"driver":0,"pivot":rest.origin,"flex":[.0,.0,-.005],"slip":[.001,.0,.0],"roll":.1,"lag":.025}]}
func _initialize():call_deferred("run")
func run():
	var rig:=fixture()
	var skin:=palette(rig)
	var spec:=spec0(rig)
	for prop in ["driver","parent","name","pivot","flex","lag","slip","roll"]:
		var damaged:=spec.duplicate(true)
		damaged.joints.append(damaged.joints[0].duplicate(true))
		damaged.joints[-1].name="Extra"
		damaged.joints[-1][prop]=null
		check(not Detail.new().bind(rig,skin,damaged),"invalid "+prop)
		check(rig.get_bone_count()==3 and skin.get_bind_count()==3,"preflight")
	for value in [0.,1.2,NAN,Vector3.ZERO,Vector3.INF,Vector3(NAN,1.,.0)]:
		var damaged:=spec.duplicate(true)
		damaged.links[0].axis=value
		check(not Detail.new().bind(rig,skin,damaged),"invalid link")
	var driver:=Detail.new()
	var offset:=rig.get_bone_global_rest(2).origin
	check(driver.bind(rig,skin,spec),driver.error)
	check(driver.helper_count==1 and rig.get_bone_count()==4 and skin.get_bind_count()==4,"auxiliary")
	check(driver.step(1./60.),"first")
	var diagonal:=rig.get_bone_global_pose(3)*skin.get_bind_pose(3)
	check(diagonal.is_equal_approx(Transform3D.IDENTITY),"bind must preserve rest")
	rig.set_bone_pose_rotation(0,Quaternion(Vector3.UP,1.1))
	rig.set_bone_pose_rotation(1,Quaternion(Vector3.FORWARD,.55))
	driver.step(1./60.)
	check(driver.load_at(0).length()<.00001 and driver.peak_offset<.00001,"no root leakage")
	rig.set_bone_pose_rotation(2,Quaternion(Vector3.RIGHT,1.))
	driver.step(1./60.)
	check(driver.load_at(0).x>.999 and driver.peak_offset>.001 and driver.peak_offset<.005,"smooth step")
	driver.step(.25)
	check(absf(driver.peak_offset-.005)<.00001,"hitch snap")
	var source:=rig.get_bone_global_pose(1)*skin.get_bind_pose(1)
	var child:=rig.get_bone_global_pose(3)*skin.get_bind_pose(3)
	var before:Vector3=source*offset
	var after:=before*.65+(child*offset)*.35
	check(absf(after.distance_to(before)-.00175)<.00001,"skin contribution")
	rig.set_bone_pose_rotation(2,Quaternion(Vector3.UP,.9))
	driver.step(.25)
	check(absf(driver.load_at(0).y-sin(.9))<.00001 and driver.load_at(0).x<.00001,"axial response")
	var other:=fixture()
	var shared:=Detail.new()
	check(shared.bind(other,skin,spec) and shared.helper_count==1 and skin.get_bind_count()==4,"reuse skin")
	check(shared.step(1./60.) and shared.peak_offset<.00001,"independent state")
	driver.step(0.,0.)
	check((rig.get_bone_global_pose(3)*skin.get_bind_pose(3)).is_equal_approx(source) and not driver.active,"sleep")
	check(not driver.step(NAN) and not driver.active,"guard")
	check(Detail.new().bind(other,skin,spec),"reuse copy")
	rig.free()
	other.free()
	check(not driver.step(1./60.) and not driver.valid(),"release")
	var second:=fixture()
	var another:=palette(second)
	var later:=spec0(second)
	later.joints[0].flex=[.018,0.,0.]
	check(not driver.bind(second,another,later) and driver.error=="already_bound","do not revive released palette")
	check(second.get_bone_count()==3 and another.get_bind_count()==3,"failed reuse is atomic")
	var fresh:=Detail.new()
	check(fresh.bind(second,another,later),"fresh instance after release")
	second.set_bone_pose_rotation(2,Quaternion(Vector3.RIGHT,1.))
	check(fresh.step(.25) and absf(fresh.peak_offset-.018)<.00001,"fresh coefficients")
	second.free()
	print("DEFORM_TEST ",total-failures,"/",total)
	quit(0 if failures==0 else 1)
