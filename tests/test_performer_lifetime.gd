extends "res://tests/test_performer.gd"
## Lifecycle tests use the same synthetic standing rig as the binding tests.
var velocity:=.0
var depth:=.0
var requests:=0
var errors:=[]

func observe(forward,_running,_turn,jump,load):
	requests+=1
	velocity=forward
	depth=load
	if jump:jumps+=1

func release_test(s,stage,item,hz):
	var dt=1./hz
	verify(stage.say(item[0]),"start "+item[0])
	for frame in int(item[1]*hz):stage.step(dt)
	var before=stage.player.crouch
	var old=s.get_bone_pose_position(0)
	var prior_jumps=jumps
	var prior_ends=ends.size()
	stage.stop(.36)
	verify(stage.player.crouch==before,"pose retained at stop")
	var frame=0
	while stage.player.active and frame<hz:
		stage.step(dt)
		var pos=s.get_bone_pose_position(0)
		verify(pos.distance_to(old)<(.006 if frame==0 else .08),"hip discontinuity "+item[0])
		verify(stage.player.crouch<=before+.000001,"squat release monotone")
		old=pos
		before=stage.player.crouch
		frame+=1
	verify(ends.size()==prior_ends+1 and ends[-1] and not stage.player.active,"one interruption")
	verify(jumps==prior_jumps and velocity==.0 and depth==.0,"no stale motor events")
	verify(old.is_equal_approx(s.get_bone_rest(0).origin),"hips restored")

func interrupted_wave(s,stage,hz):
	var dt:=1./float(hz)
	var joint=s.find_bone("RightHand")
	var finger=s.find_bone("RightMiddleProximal")
	for cut in [.25,.48,.82,1.07,1.25]:
		verify(stage.say("挥手"),"start wave")
		for i in roundi(cut*hz):stage.step(dt)
		var angle=s.get_bone_pose_rotation(joint)
		var pos=s.get_bone_global_pose(finger).origin
		var peak:=.0
		var speed:=.0
		verify(stage.say("点头"),"queue nod")
		for i in hz:
			if stage.current_text=="点头":break
			stage.step(dt)
			var next=s.get_bone_pose_rotation(joint)
			var spot=s.get_bone_global_pose(finger).origin
			peak=maxf(peak,rad_to_deg(angle.angle_to(next))/dt)
			speed=maxf(speed,spot.distance_to(pos)/dt)
			angle=next
			pos=spot
		verify(stage.current_text=="点头" and peak<690. and speed<4.2,"no wrist reversal")
		stage.stop(.0)

func run():
	var s=profile()
	root.add_child(s)
	var stage=Performer.new()
	stage.automatic=false
	stage.preview_turn=false
	s.add_child(stage)
	stage.finished.connect(func(interrupted):ends.append(interrupted))
	stage.rejected.connect(func(reason):errors.append(reason))
	stage.motor_requested.connect(observe)
	for hz in [30,60,120]:
		for item in [["蹲下",.95],["跳起来",.457],["向前走三步",.616],["向前跑三步",.484],["跳舞",3.45],["转一圈",.997]]:
			release_test(s,stage,item,hz)
		interrupted_wave(s,stage,hz)
	verify(jumps==3,"one jump edge per jump")
	stage.say("向前跑三步")
	stage.step(.2)
	var frozen=stage.player.score.time
	verify(velocity>.5,"moving")
	stage.paused=true
	verify(velocity==.0 and not stage.step(.2) and stage.player.score.time==frozen,"pause and brake")
	stage.paused=false
	stage.step(.04)
	stage.stop(.0)
	verify(velocity==.0,"immediate stop brakes")
	stage.say("向前走两步")
	stage.step(.2)
	verify(velocity>.5 and stage.say("微笑") and velocity==.0,"replacement brakes immediately")
	stage.stop(.0)
	stage.say("蹲下")
	for i in 9:stage.step(.1)
	verify(depth>.99,"squatting")
	verify(stage.say("挥手") and stage.say("点头") and not stage.say("别点头"),"replace on valid input")
	stage.step(.016)
	verify(depth>.99,"replacement keeps squat through first frame")
	for i in 4:stage.step(.1)
	verify(stage.current_text=="点头","last valid pending cue wins")
	stage.stop(.0)
	stage.say("点头")
	stage.say("眨眼")
	stage.finished.connect(func(_cut):stage.stop(.0),CONNECT_ONE_SHOT)
	for i in 4:stage.step(.1)
	verify(not stage.player.active,"finish callback can clear queue")
	stage.say("微笑")
	stage.cue_started.connect(func(_i,_action):stage.paused=true,CONNECT_ONE_SHOT)
	stage.step(.2)
	verify(stage.paused and stage.player.score.time<.02,"pause during substeps")
	stage.stop(.0)
	stage.say("微笑")
	stage.cue_started.connect(func(_i,_action):
		stage.stop(.0)
		stage.say("鞠躬"),CONNECT_ONE_SHOT)
	stage.step(.2)
	verify(stage.current_text=="鞠躬" and stage.player.score.time==.0,"do not advance replacement with old dt")
	stage.stop(.0)
	stage.say("点头")
	stage.speed=5000.
	var sent=requests
	stage.step(.2)
	verify(requests-sent==17 and is_equal_approx(stage.player.score.time,.28),"clamp before subdivision")
	stage.speed=.001
	stage.step(.1)
	verify(is_equal_approx(stage.player.score.time,.34),"clamped minimum")
	var n=ends.size()
	stage.speed=NAN
	verify(not stage.step(.1) and ends.size()==n+1 and ends[-1] and errors[-1]=="clock","invalid speed")
	stage.speed=1.
	stage.say("走两步")
	stage.step(.2)
	stage.say("微笑")
	n=ends.size()
	stage.rejected.connect(func(_why):stage.say("点头"),CONNECT_ONE_SHOT)
	verify(not stage.step(.9),"bad clock")
	verify(ends.size()==n+1 and ends[-1] and stage.current_text=="点头" and stage.player.active and stage.error=="","rejection callback survives")
	stage.stop(.0)
	stage.say("鞠躬")
	n=ends.size()
	s.add_bone("Extra")
	verify(not stage.step(.01) and not stage.player.active and ends.size()==n+1 and ends[-1] and errors[-1]=="binding_changed","unbound")
	stage.say("点头")
	n=ends.size()
	s.add_bone("Another")
	verify(not stage.say("挥手") and not stage.player.active and ends.size()==n+1 and errors[-1]=="binding_changed","reject stale binding before replacement")
	verify(stage.bind(s) and stage.bake("鞠躬")!=null,"rebind and export")
	stage.preview_turn=true
	stage.look_angles=Vector2(.15,-.03)
	stage.say("向左转九十度")
	for i in 150:
		if not stage.player.active:break
		stage.step(1./60.)
	var clip=stage.bake("看向镜头")
	var track=clip.find_track(^"Skeleton3D:Head",Animation.TYPE_ROTATION_3D)
	var baked=clip.rotation_track_interpolate(track,clip.length*.5)
	stage.say("看向镜头")
	for i in 10:stage.step(clip.length*.05)
	verify(s.get_bone_pose_rotation(2).angle_to(baked)<.004,"camera after prior turn matches export")
	stage.stop(.0)
	var other=profile()
	root.add_child(other)
	stage.bind(other)
	stage.say("点头")
	stage.motor_requested.connect(func(_a,_b,_c,_d,_e):other.free(),CONNECT_ONE_SHOT)
	n=ends.size()
	verify(not stage.step(.12) and ends.size()==n+1 and errors[-1]=="binding_changed","target freed during substep")
	stage.say("跑两步")
	stage.step(.2)
	n=ends.size()
	s.remove_child(stage)
	verify(velocity==.0 and ends.size()==n+1 and ends[-1],"tree exit")
	stage.free()
	s.free()
	print("PERFORMER_LIFETIME ",count-failed,"/",count)
	quit(int(failed>0))
