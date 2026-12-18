# SPDX-License-Identifier: MIT
extends SceneTree
## Synthetic six-joint trunk plus an unrelated joint. No rig asset required.
const Cycle := preload("res://addons/aster_motion/breath_cycle.gd")
const Mount := preload("res://addons/aster_motion/breath_mount.gd")
const Core := preload("res://addons/aster_motion/core_response.gd")
var checks := 0
var failed := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		if failed <= 8:
			push_error(label)

func outputs(c: Cycle) -> Array:
	return [c.clock,c.phase,c.frequency,c.effort,c.air,c.chest,c.collar,c.neck,
		c.lateral,c.extension,c.follow,c.balance,c.attention]

func test_clock() -> void:
	var c := Cycle.new()
	var replay := Cycle.new()
	c.reset(.42)
	replay.reset(.42)
	for i in 80:
		c.advance(1./60.,.37)
		replay.advance(1./60.,.37)
	var snapshot := outputs(c)
	for args in [[0.,0.,0.,0.],[-.01,0.,0.,0.],[.101,0.,0.,0.],[NAN,0.,0.,0.],
			[.01,INF,0.,0.],[.01,.5,NAN,0.],[.01,.5,.5,-INF]]:
		check(not c.advance(args[0],args[1],args[2],args[3]) and outputs(c)==snapshot,
			"invalid input must not change the clock or outputs")
	c.advance(.1)
	replay.advance(.1)
	check(outputs(c)==outputs(replay),"rejected input must not change hidden state")
	c.reset(NAN)
	replay.reset()
	check(outputs(c)==outputs(Cycle.new()),"reset clears a running cycle")
	c.advance(.1)
	replay.advance(.1)
	check(outputs(c)==outputs(replay),"nonfinite seed falls back to zero")
	replay.reset(.42)
	replay.advance(.1)
	check(replay.balance!=c.balance and replay.attention!=c.attention,"independent actor offsets")
	# At 10, 30, 60 and 120 Hz all control edges land on internal substeps.
	var reference := Cycle.new()
	for hz in [120,60,30,10]:
		var actor := Cycle.new()
		var valid := true
		for i in 7*hz:
			var work := 1. if i<3*hz else .0
			var hold := .58 if i>=2*hz and i<4*hz else -1.
			if not actor.advance(1./float(hz),work,hold,.2):
				valid = false
		check(valid and absf(actor.clock-7.)<1.e-8,"clock at %d Hz"%hz)
		if hz==120:
			reference=actor
		else:
			check(outputs(actor)==outputs(reference),"rate-independent playback at %d Hz"%hz)

func test_curve() -> void:
	var c := Cycle.new()
	var core := Core.new()
	var valid := true
	var peak := 0.
	var low := 1.
	var elapsed := 0.
	var rises := 0
	var falls := 0
	var wraps := 0
	var travel := 0.
	for i in 600:
		var previous := c.phase
		var air := c.air
		if not c.advance(1./60.) or not core.advance(1./60.,0.,0.,0.,0.,Vector3.ZERO,Vector2.ZERO,c.air):
			valid=false
			break
		if c.phase<previous:
			wraps+=1
		if wraps==1:
			if c.air>air:
				rises+=1
			else:
				falls+=1
			low=minf(low,c.air)
		peak=maxf(peak,c.air)
		travel=maxf(travel,core.offsets[6].y)
		elapsed+=1./60.
		valid=valid and c.air==core.air and c.phase>=0. and c.phase<1. and c.air>=0. and c.air<=1.
		valid=valid and c.balance.is_finite() and c.attention.is_finite() and c.chest.is_finite()
	check(valid and is_equal_approx(c.clock,elapsed),"single clock drives the torso and lower ribs")
	check(wraps>=2 and low<.04 and peak>.85 and travel>.002,"autonomous breathing has usable travel")
	check(rises>0 and rises<falls,"inspiration shorter than release")
	var plain := Cycle.new()
	var braced := Cycle.new()
	var busy := Cycle.new()
	plain.advance(1./60.,0.,1.)
	check(plain.air>0. and plain.air<1. and plain.air>plain.follow,"bounded onset and delayed follow")
	plain.reset()
	for i in 180:
		plain.advance(1./60.,0.,1.)
		braced.advance(1./60.,0.,1.,1.)
		busy.advance(1./60.,1.,1.)
	check(plain.air>.999 and plain.chest.y>0. and plain.chest.z>0. and plain.extension<0. and plain.lateral>0.,
		"forced inspiration raises and advances the chest")
	check(plain.collar.x>0. and plain.neck.y<0. and plain.neck.z<0. and (plain.chest+plain.neck).y>0.,
		"collar spreads and neck partially counters chest travel")
	check(plain.air==braced.air and braced.chest.length()<plain.chest.length(),"bracing reduces travel")
	check(busy.frequency>plain.frequency and busy.chest.length()>plain.chest.length(),"work increases rate and travel")
	var fast := busy.frequency
	for i in 300:
		busy.advance(1./60.)
	check(busy.frequency<fast and busy.effort<.15,"recovery after exertion")
	plain.advance(1./120.)
	check(plain.air>.7 and plain.air<1. and plain.follow>plain.air,"release blends into free running phase")

func fixture() -> Skeleton3D:
	var rig := Skeleton3D.new()
	root.add_child(rig)
	var parents := [-1,0,1,2,1,1,0]
	for i in parents.size():
		rig.add_bone("branch_%d"%i)
		if i>0:
			rig.set_bone_parent(i,parents[i])
		var rotation := Basis.from_euler(Vector3(.08*float(i-1),.17,.04))
		rig.set_bone_rest(i,Transform3D(rotation,Vector3(.015*i,.105,.032)))
		rig.reset_bone_pose(i)
	rig.set_bone_pose_scale(0,Vector3(.8,1.2,1.1))
	return rig

func transforms(rig: Skeleton3D, global: bool=false) -> Array[Transform3D]:
	var out: Array[Transform3D]=[]
	for i in rig.get_bone_count():
		out.append(rig.get_bone_global_pose(i) if global else rig.get_bone_pose(i))
	return out

func test_mount() -> void:
	var rig := fixture()
	var m := Mount.new()
	var c := Cycle.new()
	var frame := Basis(Vector3.UP,.57)
	check(m.bind(rig,1,3,4,5,frame,2.) and m.valid(),"bind rotated trunk with indirect neck")
	for i in 10:
		c.advance(.1,0.,1.)
	# A host animation changes the base pose after binding.
	rig.set_bone_pose_position(1,Vector3(.02,.11,-.03))
	var original := transforms(rig)
	var world := transforms(rig,true)
	check(m.apply(c,.35),"apply fractional influence")
	var left := c.collar
	var right := left*Vector3(-1.,1.,1.)
	var step := [Vector3.ZERO,c.chest,c.chest,c.chest+c.neck,c.chest+left,c.chest+right,Vector3.ZERO]
	for i in step.size():
		var delta := rig.get_bone_global_pose(i).origin-world[i].origin
		check(delta.distance_to((frame*step[i])*.7)<1.e-6,"world travel at joint %d"%i)
		check(rig.get_bone_pose(i).basis==original[i].basis,"do not rotate or scale joint %d"%i)
	var held := transforms(rig)
	check(not m.apply(c) and m.error=="restore_first","reject duplicate offset")
	check(not m.bind(rig,1) and m.error=="restore_first" and transforms(rig)==held,"reject active rebind")
	check(m.restore() and m.restore() and transforms(rig)==original,"exact reversible pose")
	var valid := true
	for i in 180:
		rig.set_bone_pose_position(1,original[1].origin+Vector3.UP*.01*sin(float(i)*.05))
		var base := transforms(rig)
		if not c.advance(1./60.) or not m.apply(c) or not m.restore() or transforms(rig)!=base:
			valid=false
			break
	check(valid,"no accumulation over changing animation poses")
	var before := transforms(rig)
	check(m.apply(c,0.) and transforms(rig)==before and m.bind(rig,1),"zero influence is a no-op")
	check(m.apply(c) and m.restore() and transforms(rig)==before,"chest-only rig")
	rig.free()
	check(not m.valid() and not m.apply(c),"freed rig")

func test_rejection() -> void:
	var rig := fixture()
	var m := Mount.new()
	var c := Cycle.new()
	c.advance(.1,0.,1.)
	var base := transforms(rig)
	check(not m.apply(c) and not m.bind(null,1),"unbound rig")
	check(not m.bind(rig,-1) and not m.bind(rig,1,3,4),"missing chest or incomplete pair")
	check(not m.bind(rig,1,3,4,4) and not m.bind(rig,1,9),"duplicate or unknown bone")
	check(not m.bind(rig,1,6) and m.error=="hierarchy","reject unrelated neck")
	check(not m.bind(rig,1,-1,-1,-1,Basis.FLIP_X),"reflected frame")
	check(not m.bind(rig,1,-1,-1,-1,Basis.from_scale(Vector3.ONE*2.)),"non-unit frame")
	check(not m.bind(rig,1,-1,-1,-1,Basis.IDENTITY,0.),"invalid unit scale")
	check(m.bind(rig,1,3,4,5) and not m.apply(null),"null cycle")
	for weight in [-.1,1.1,NAN,INF]:
		check(not m.apply(c,weight) and m.error=="influence","invalid blend weight")
	c.neck.y=NAN
	check(not m.apply(c) and m.error=="cycle" and transforms(rig)==base,"invalid cycle is atomic")
	c.reset()
	c.advance(.1,0.,1.)
	rig.set_bone_pose_scale(2,Vector3(.000001,.000001,.000001))
	base=transforms(rig)
	check(not m.apply(c) and m.error=="singular" and transforms(rig)==base,
		"late inverse failure must not leave a partially translated chest")
	rig.set_bone_pose_scale(2,Vector3.ONE)
	check(m.apply(c),"recovery from rejected pose")
	rig.add_bone("new_branch")
	check(not m.valid() and not m.restore() and m.error=="rig_changed","stale topology during restore")
	rig.free()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	test_clock()
	test_curve()
	test_mount()
	test_rejection()
	print("BREATH ",checks-failed,"/",checks," failures ",failed)
	quit(int(failed>0))
