extends SceneTree
const Clock=preload("res://addons/aster_motion/combat_clock.gd")
const Moves=preload("res://addons/aster_motion/combat_pose.gd")
const Player=preload("res://addons/aster_motion/motion_player.gd")
var checks=0
var errors=[]
func check(b,k):
	checks+=1
	if not b and k not in errors:errors.append(k)
func _initialize():
	for fps in [24,30,60,120,165]:
		var sim=Clock.new()
		var dt=1./fps
		var run=[]
		var hits=0
		var power=0.
		var dist=0.
		sim.request("light")
		for i in 3*fps:
			if sim.id in ["slash","reverse"] and sim.age>.206 and sim.queued=="":sim.request("light")
			sim.tick(dt)
			dist+=sim.step_metres
			power=maxf(power,sim.sample().power)
			for a in sim.events:
				if a!="rest":run.append(a)
			if sim.striking and Moves.overlaps(sim.id,sim.sweep_from,sim.sweep_to,Vector3(.0,.0,1.72)):
				if sim.confirm():hits+=1
				check(not sim.confirm(),"double")
		check(hits==3 and run==["slash","reverse","finish"],"combo "+str(fps)+str(run))
		check(absf(dist-1.92)<.005 and power>.8,"travel")
		sim.reset()
		sim.request("guard")
		for k in maxi(1,int(.09*fps)):sim.tick(dt,true)
		check(sim.defend(true)=="parry","parry")
		sim.request("light")
		for k in int(.16*fps):sim.tick(dt)
		check(sim.id=="counter","counter")
		sim.reset()
		sim.request("guard")
		for k in int(.55*fps):sim.tick(dt,true)
		check(sim.defend(true)=="block" and sim.stamina<87.,"block")
		check(sim.defend(false)=="hurt" and sim.id=="hit","back")
		sim.reset()
		sim.request("dodge")
		for k in maxi(1,int(.09*fps)):sim.tick(dt)
		check(sim.defend(true)=="evade","dodge")
		sim.reset()
		sim.request("cast")
		var casts=0
		for k in fps:
			sim.tick(dt)
			if "release" in sim.events:casts+=1
		check(casts==1 and not sim.request("cast"),"cast gate")
		sim.reset()
		sim.request("cast");sim.tick(dt);sim.defend(false)
		for k in fps:
			sim.tick(dt)
			check("release" not in sim.events,"interruption")
		sim.reset()
		sim.stamina=1.
		sim.request("heavy");sim.tick(dt)
		check(sim.id=="idle","fatigue")
	for id in Clock.ATTACKS:
		check(Moves.overlaps(id,0.,1.,Vector3(0,0,1.91)),"capsule "+id)
		check(not Moves.overlaps(id,0.,1.,Vector3(0,.0,-.3)),"behind")
		check(not Moves.overlaps(id,0.,1.,Vector3(0,4.,.7)),"overhead")
		check(not Moves.overlaps(id,0.,1.,Vector3(.0,.0,4.)),"far")
	var p=Player.new()
	var ok=p.say("三连斩，重击，格挡两秒，反击，侧闪，施法，受击")
	check(ok,"text "+p.reason)
	var seen={}
	for i in 800:
		if not p.tick(1./60.):break
		var pose=p.pose
		if pose.weight>.5:seen[pose.id]=1
		for h in pose.hands:
			check(h.offset.length()<1.0 and h.offset.is_finite(),"arm")
			if h.weight>.1:check(absf(h.axis.dot(h.inside))<.0001,"hand")
	check(seen.size()==9,"all "+str(seen))
	print("COMBAT ",checks," checks, ",seen.keys()," failures ",errors)
	quit(0 if errors.is_empty() else 1)
