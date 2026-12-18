# SPDX-License-Identifier: MIT
extends SceneTree
## Two generated linkages with reordered names, helpers and skin slots.
const Support=preload("res://addons/aster_motion/sole_support.gd")
const DT=1./60.
const FLAT=Vector2.ZERO
const HIP=Vector2(0.,1.)
var checks:=0
var failures:=0

func check(ok:bool,why:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(why)

func link(rig:Skeleton3D,parent:int,name:String,origin:Vector3) -> int:
	var id:=rig.get_bone_count()
	rig.add_bone(name)
	if parent>=0:rig.set_bone_parent(id,parent)
	rig.set_bone_rest(id,Transform3D(Basis.IDENTITY,origin))
	rig.reset_bone_pose(id)
	return id

func fixture(reverse:=false,named:=false,digits:=true,pads:=true) -> Dictionary:
	var rig:=Skeleton3D.new()
	root.add_child(rig)
	var skin:=Skin.new()
	var top:=link(rig,-1,"base",Vector3.ZERO)
	var rows:=[{},{}]
	for side in [1,0] if reverse else [0,1]:
		var text:=("blue" if reverse else "green")+str(side)
		var ankle:=link(rig,top,text+"joint",Vector3(.15 if side==0 else -.15,.12,0.))
		var bridge:=link(rig,ankle,text+"link",Vector3(0.,0.,.03))
		var front:=link(rig,bridge,text+"cross",Vector3(0.,-.08,.1))
		var row:Dictionary=rows[side]
		row.ankle=ankle
		row.forefoot=front
		if digits:
			row.toes=[]
			for k in [3,0,2,4,1]:
				row.toes.append(link(rig,front,text+"digit"+str(k),Vector3(.01*k,0.,.035)))
		if pads:
			var ball:=link(rig,front,text+"front",Vector3.DOWN*.02)
			var heel:=link(rig,ankle,text+"back",Vector3.DOWN*.1)
			var arch:=link(rig,bridge,text+"middle",Vector3.DOWN*.08)
			row.pads=[heel,arch,ball]
	for i in rig.get_bone_count():
		var id:=rig.get_bone_count()-i-1 if reverse else i
		var pose:=rig.get_bone_global_rest(id).affine_inverse()
		if named:skin.add_named_bind(rig.get_bone_name(id),pose)
		else:skin.add_bind(id,pose)
	var profile:=rows.duplicate(true)
	if named:
		for row in profile:
			row.ankle=rig.get_bone_name(row.ankle)
			row.forefoot=String(rig.get_bone_name(row.forefoot))
			if digits:
				for k in 5:row.toes[k]=rig.get_bone_name(row.toes[k])
			if pads:
				for k in 3:row.pads[k]=rig.get_bone_name(row.pads[k])
	return {"rig":rig,"skin":skin,"rows":rows,"profile":profile}

func animate(reverse:bool,named:bool) -> void:
	var f:=fixture(reverse,named)
	var s:=Support.new()
	var rig:Skeleton3D=f.rig
	check(s.bind(rig,f.skin,f.profile),"bind independent of order and names: "+s.error)
	if not s.valid():
		rig.free()
		return
	check(not s.bind(rig,f.skin,f.profile),"reject rebinding")
	for i in 2:
		check(s.ankle(i)==f.rows[i].ankle and s.forefoot(i)==f.rows[i].forefoot,"carrier identity")
		for j in 5:check(s.toe(i,j)==f.rows[i].toes[j],"digit order follows the supplied map")
		for j in 3:check(s.pad(i,j)==f.rows[i].pads[j],"pad order follows the supplied map")
	check(s.toe(1,5)==-1 and s.toe(-1,1)==-1 and s.pad(0,3)==-1,"out-of-range lookups")
	var input:=Vector2(.5,1.)
	var strokes:=PackedVector3Array()
	strokes.resize(6)
	strokes.fill(Vector3.DOWN*.002)
	check(not s.apply_pads(strokes),"require an input frame")
	var ok:=true
	for t in 30:ok=ok and s.advance(DT,FLAT,HIP,input)
	var expected:=1.-exp(-2.16*.5)
	check(ok and absf(s.compression[0]-expected)<.00001,"saturated response at half load")
	check(s.compression[3]>s.compression[0] and s.compression[3]<2.*s.compression[0],"sublinear compression")
	check(s.apply_pads(strokes),"drive translation handles")
	var id:=s.pad(0,Support.HEEL)
	var origin:=rig.get_bone_rest(id).origin
	var now:=rig.get_bone_pose_position(id)
	check(absf((origin-now).y-.002*expected)<.000001,"stroke has the expected magnitude")
	strokes[0]=Vector3.RIGHT*.002
	strokes[5]=Vector3.INF
	check(not s.apply_pads(strokes) and rig.get_bone_pose_position(id)==now,"reject invalid final stroke before writing")
	strokes.fill(Vector3.DOWN*.002)
	check(s.advance(DT,Vector2(.04,.04),HIP,input) and s.load_cue==FLAT and s.compression[0]>0.,"release retains inertia")
	for t in 24:ok=ok and s.advance(DT,Vector2(.04,.04),HIP,input)
	check(ok and s.compression.count(0.)==6 and s.apply_pads(strokes) and rig.get_bone_pose_position(id)==origin,
		"no residual displacement after release")
	s.reset()
	rig.set_bone_pose_rotation(s.ankle(1),Quaternion(Vector3.RIGHT,.35))
	for t in 30:ok=ok and s.advance(DT,FLAT,HIP)
	check(ok and absf(s.pitch(1)-.35)<1.e-5 and s.compression[3]==0. and s.compression[5]>.4,"load rolls onto the ball")
	check(s.carrier(0).is_equal_approx(Transform3D.IDENTITY) and s.carrier(1,true).basis.z.y<-.3,"carrier transforms use inverse binds")
	check(s.apply_pads(strokes),"write at a tilted pose")
	s.reset()
	check(s.load_cue==FLAT and s.compression.count(0.)==6 and rig.get_bone_pose_position(id)==origin,"reset releases owned pads")
	rig.free()
	check(not s.valid() and not s.advance(DT,FLAT,HIP),"detached skeleton")

func grouped() -> void:
	var f:=fixture(true,true,false,false)
	var s:=Support.new()
	check(s.bind(f.rig,f.skin,f.profile),"single hinge with no separate digits")
	check(s.toe(0,0)==-1 and s.pad(0,0)==-1 and s.forefoot(0)>=0,"omitted slots stay absent")
	check(s.advance(DT,Vector2(0.,.1),HIP) and s.load_cue==Vector2(1.,0.),"one supporting foot")
	var v:=PackedVector3Array()
	v.resize(6)
	check(not s.apply_pads(v),"signal-only rigs have no writable handles")
	var old:=s.compression.duplicate()
	for dt in [-.1,0.,NAN,INF,.101]:
		check(not s.advance(dt,FLAT,HIP),"invalid timestep")
	check(not s.advance(DT,Vector2(-.1,0.),HIP) and not s.advance(DT,Vector2.INF,HIP),"invalid clearance")
	check(not s.advance(DT,FLAT,Vector2.INF) and not s.advance(DT,FLAT,HIP,Vector2.INF),"non-finite sample")
	check(s.compression==old,"invalid updates do not advance the response")
	check(s.advance(.1,FLAT,HIP),"resume at the timestep boundary")
	f.rig.free()

func invalid_binding() -> void:
	var f:=fixture()
	var s:=Support.new()
	check(not s.bind(null,null,[]),"invalid host")
	check(not s.bind(f.rig,f.skin,[{}]),"expected a pair")
	for entry in [["toes",[0]],["pads",[1,2]],["toes",null],["ankle",.5],["ankle",NAN],
			["ankle","absent"],["forefoot",f.rows[0].ankle],["forefoot",f.rows[1].forefoot]]:
		var rows:Array=f.rows.duplicate(true)
		rows[0][entry[0]]=entry[1]
		check(not s.bind(f.rig,f.skin,rows),"invalid or repeated role")
	var wrong:Array=f.rows.duplicate(true)
	wrong[0].toes[3]=9999
	check(not s.bind(f.rig,f.skin,wrong),"explicit missing digit fails instead of being remapped")
	var digit:int=f.rows[1].toes[0]
	f.rig.set_bone_parent(digit,f.rows[0].forefoot)
	check(not s.bind(f.rig,f.skin,f.rows) and s.error=="ancestor","digit under the other foot")
	f.rig.set_bone_parent(digit,f.rows[1].forefoot)
	var ball:int=f.rows[1].pads[Support.BALL]
	f.rig.set_bone_parent(ball,f.rows[1].ankle)
	check(not s.bind(f.rig,f.skin,f.rows) and s.error=="ancestor","ball handle requires a forefoot ancestor")
	f.rig.set_bone_parent(ball,f.rows[1].forefoot)
	var inverse:Transform3D=f.skin.get_bind_pose(ball)
	f.skin.set_bind_pose(ball,Transform3D.IDENTITY)
	check(not s.bind(f.rig,f.skin,f.rows) and s.error=="inverse_bind","wrong inverse bind")
	f.skin.set_bind_pose(ball,inverse)
	f.skin.set_bind_bone(ball,-1)
	check(not s.bind(f.rig,f.skin,f.rows) and s.error=="missing_bind","missing skin slot")
	f.skin.set_bind_bone(ball,ball)
	check(s.bind(f.rig,f.skin,f.rows) and s.advance(DT,FLAT,HIP),"retry a corrected mapping")
	var original:Transform3D=f.rig.get_bone_rest(ball)
	f.rig.set_bone_rest(ball,Transform3D.IDENTITY)
	check(not s.advance(DT,FLAT,HIP),"detect a changed rest transform")
	f.rig.set_bone_rest(ball,original)
	check(s.advance(DT,FLAT,HIP),"recover after the rest is restored")
	var next:=link(f.rig,0,"new_link",Vector3.UP)
	f.skin.add_bind(next,f.rig.get_bone_global_rest(next).affine_inverse())
	check(s.advance(DT,FLAT,HIP),"unrelated appended chain")
	f.skin.set_bind_pose(ball,Transform3D.IDENTITY)
	check(not s.advance(DT,FLAT,HIP),"reject a stale inverse bind")
	f.skin.set_bind_pose(ball,inverse)
	check(s.advance(DT,FLAT,HIP),"resume after restoring bind")
	f.rig.set_bone_parent(digit,f.rows[0].forefoot)
	check(not s.advance(DT,FLAT,HIP),"detect live reparenting")
	f.rig.free()

func channels() -> void:
	var f:=fixture(true,false)
	var s:=Support.new()
	var rig:Skeleton3D=f.rig
	f.profile[0].ankle=rig.get_bone_name(f.rows[0].ankle)
	f.profile[0].pads=PackedInt32Array(f.rows[0].pads)
	f.profile[1].erase("pads")
	f.profile[1].erase("toes")
	check(s.bind(rig,f.skin,f.profile),"mixed name and index map with one grouped side")
	check(s.pad(1,0)==-1 and s.toe(0,4)>=0 and s.toe(1,4)==-1,"asymmetric roles")
	var target:=s.toe(0,2)
	var neighbour:=s.toe(0,1)
	var before:=rig.get_bone_global_pose(neighbour)
	var prior:=rig.get_bone_global_pose(target)
	rig.set_bone_pose_rotation(target,Quaternion(Vector3.RIGHT,.25))
	check(rig.get_bone_global_pose(neighbour)==before and not rig.get_bone_global_pose(target).is_equal_approx(prior),
		"one selected digit moves independently")
	var ok:=true
	var value:=0.
	for hz in [120,60,30,10]:
		s.reset()
		for tick in hz/10:ok=ok and s.advance(1./hz,FLAT,HIP)
		if hz==120:value=s.compression[0]
		else:check(ok and absf(s.compression[0]-value)<1.e-6,"same response duration at %d Hz"%hz)
	rig.set_bone_pose_scale(s.ankle(0),Vector3(1.,1.5,1.))
	check(not s.advance(DT,FLAT,HIP) and s.error=="frame","reject scaled carriers")
	rig.set_bone_pose_scale(s.ankle(0),Vector3.ONE)
	check(s.advance(DT,FLAT,Vector2(.03,1.)) and s.load_cue.x>s.load_cue.y,"lateral weight transfer")
	f.skin.add_bind(target,rig.get_bone_global_rest(target).affine_inverse())
	check(not s.valid() and s.error=="duplicate_bind","reject ambiguous skin bindings")
	rig.free()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	animate(false,false)
	animate(true,true)
	grouped()
	invalid_binding()
	channels()
	print("SOLE_SUPPORT_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
