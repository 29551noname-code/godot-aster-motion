# SPDX-License-Identifier: MIT
extends SceneTree
## Analytic swatch and instrumented target. No imported meshes or game data.
const Field=preload("res://addons/aster_motion/fitted_patch.gd")
const Pad=preload("res://addons/aster_motion/practice_pad.gd")
const Cues=preload("res://addons/aster_motion/practice_cues.gd")
const Rig=preload("res://addons/aster_motion/motion_rig.gd")
const Contract=preload("res://addons/aster_motion/skeleton_contract.gd")
const Fixture=preload("action_catalog/rig_fixture.gd")
var checks:=0
var failures:=0
var loaded:=.0
var last:=.0
var maximum:=.0
var hits:=0
const Queue=preload("res://addons/aster_motion/motion_queue.gd")
const Player=preload("res://addons/aster_motion/motion_player.gd")

func check(ok:bool,condition:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		if failures<=8:printerr("FITTED_PATCH failed ",condition)
	return ok

func points()->PackedVector3Array:
	return PackedVector3Array([Vector3(-.04,0.,.0),Vector3.ZERO,Vector3(.04,0.,.0)])

func swatch()->Dictionary:
	var linear:=[]
	for i in 3:
		linear.append([.0,1.,.0])
		for j in 3:linear.append([.0,.0,.0])
	return {"origin":[.0,.0,.0],"normal":[.0,1.,.0],"linear":linear,
		"support":[[17,[.0,.0,.0],[4],[1.]]],
		"triples":[0,4,8,1,2,3],"coeff":[.012,.003]}

func fitted()->void:
	var s:=Field.new()
	if not check(s.configure(swatch(),points()),s.error):return
	check(s.volume.coeff.size()==1,"reject any term multiplied by a locked axis")
	check(not s.configure(swatch(),points()),"no accidental rebind")
	for hz in [30,60,120]:
		s.reset()
		var peak:=.0
		var contact:=.0
		var initial:=.0
		var remainder:=.0
		for i in range(3*hz):
			var t:float=float(i)/hz
			var active:=t>=.35 and t<1.18
			var stop:float=.007 if active else -.05
			var curl:float=.77 if active else .0
			if not check(s.advance(1./hz,curl,Vector3(.001,-.003,.0),Vector3.ZERO,Vector3.ZERO,stop),s.error):return
			peak=maxf(peak,s.peak)
			contact=maxf(contact,s.compress)
			initial+=absf(s.raw)
			remainder+=absf(s.residual)
			check(s.peak<.025 and is_finite(s.peak+s.residual+s.compress),"bounded output")
		check(peak>.0001 and contact>.0001,"applied pressure")
		check(initial>1.e-6 and remainder<.15*initial,"swept volume reduction")
		check(s.compress<.00001 and s.peak<.0001,"released")
		check(s.pad.sleeping(),"unloaded pad sleeps")
		loaded=maxf(loaded,contact)
		last=maxf(last,s.peak)
		maximum=maxf(maximum,peak)
	check(not s.advance(NAN,.0,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO) and s.peak==.0,"bad input clears history")
	var m:=swatch()
	m.normal=[1.,1.,.0]
	check(not Field.new().configure(m,points()),"reject non-unit normal")
	m=swatch()
	m.support[0][2][0]=15
	check(not Field.new().configure(m,points()),"reject invalid witness")
	check(not Field.new().configure(swatch(),PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.UP])),"reject zero spans")
	m=swatch()
	m.triples[0]=9
	check(not Field.new().configure(m,points()),"reject unordered triples before pruning")

func target()->void:
	var p:=Pad.new()
	for hz in [30,60,120]:
		for miss in [false,true]:
			p.reset()
			for i in range(7*hz):
				var cmd:={}
				check(Cues.sample("boxing",float(i)/hz,cmd),"boxing cues")
				var gap:=.13 if miss else .064
				var overtravel:=Vector2(cmd.jab,cmd.cross_punch+cmd.heavy_punch)*.091-Vector2.ONE*gap
				check(p.advance(1./hz,overtravel),"foam substeps")
				check(p.compression>=.0 and p.displacement>=-.01201 and p.compression<=.03801,"guide limits")
			if miss:
				check(p.hit_count==0 and p.peak_motion==.0 and p.impulse_ns==.0,"distant target")
			else:
				hits+=p.hit_count
				check(p.hit_count==3 and p.last_hit==1 and p.impulse_ns>.0,"three separate impacts")
				check(absf(p.displacement)<.0001 and p.force_n<.1,"pad returns")
	check(not p.advance(.2,Vector2.ZERO) and not p.advance(.016,Vector2(NAN,.0)),"invalid time or support")
	var cmd:={}
	check(not Cues.sample("missing",.0,cmd) and cmd.is_empty(),"unknown track")
	for id in Cues.MODES:
		cmd={}
		check(Cues.sample(id,1.4,cmd) and cmd.practice==id and Cues.BASE.has(id),"practice "+id)
	for i in 10:
		cmd={}
		Cues.sample("toes",.14+.55*(i+.5),cmd)
		check(cmd.toe_flex[i]>.999 and cmd.toe_flex.count(0.)==9,"one input per toe")

func relaxed()->void:
	for renamed in [false,true]:
		var f:=Fixture.new()
		var bones:=f.make(renamed)
		var map:=Contract.new()
		var rig:=Rig.new()
		if check(map.bind(bones,f.aliases) and rig.bind_contract(map),"relaxed bind"):
			for i in 2:
				var hand=rig._digits[i]
				var side:=1.-2.*i
				check(hand.relax(bones,side,1.),"relax")
				var result:=[]
				for k in hand.ids:
					result.append(bones.get_bone_pose_rotation(k))
					check(bones.get_bone_pose_rotation(k).is_normalized(),"unit finger frame")
				check(hand.relax(bones,side,1.),"relax again")
				for k in 15:check(result[k].is_equal_approx(bones.get_bone_pose_rotation(hand.ids[k])),"idempotent")
				check(not hand.relax(bones,.0,1.),"reject unknown side")
		bones.free()

func queue()->void:
	for name in ["run","jump","wave","clap","turn","sway"]:
		var p:=Player.new()
		var q:=Queue.new()
		var score:=[{"id":name,"count":4}] if name=="run" else [{"id":name}]
		if not check(p.play(score),"source "+name):continue
		for i in 15:p.tick(1./60.)
		var prior=p.token
		check(q.request(p,[{"id":"bow"}]),"valid incoming "+name)
		check(not q.request(p,"missing") and q.pending,"preserve valid request")
		check(q.request(p,"digits"),"replace without second brake")
		var updates:=0
		for i in 1000:
			if not q.pending:break
			check(q.before_tick(p,1./60.,i>15),"before tick")
			if q.started:
				check(i>15 and q.started_study=="digits","grounded start")
			p.tick(1./60.)
			updates+=1
		check(updates<1000 and p.token==prior+1 and q.start_count==1 and p.active,"exactly one start "+name)
		check(q.before_tick(p,1./60.) and not q.started and q.start_count==1,"one frame start marker")
		if name=="run":check(score[0].count==4,"caller data preserved")
	var p:=Player.new()
	var q:=Queue.new()
	check(p.play([{"id":"run","count":4}]),"stride")
	p.tick(.05)
	var origin=p.score
	check(q.request(p,"digits"),"queue stride")
	q.cancel()
	check(p.score==origin and not q.pending,"cancel restores duration")
	check(q.request(p,"toes") and p.play([{"id":"wave"}]),"new direct play")
	check(not q.before_tick(p,.01) and not q.pending and p.pose.id=="wave","do not replace newer play")

func _initialize()->void:
	fitted()
	target()
	relaxed()
	queue()
	var report:={"ok":failures==0,"checks":checks,"failures":failures,"hit_count":hits,"peak_m":maximum,"released_m":last,"compression_m":loaded}
	print("FITTED_PATCH ",JSON.stringify(report))
	quit(0 if failures==0 else 1)
