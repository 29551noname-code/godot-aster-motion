extends SceneTree
const Performer=preload("res://addons/aster_motion/aster_performer_3d.gd")
const Roles=preload("res://addons/aster_motion/humanoid_roles.gd")
var count:=0
var failed:=0
var starts:=[]
var cues:=[]
var ends:=[]
var jumps:=0
var yaw:=0.
var samples:=0
func verify(ok:bool,tag:String):
	count+=1
	if not ok:
		if failed<4:push_error(tag)
		failed+=1

func joint(s:Skeleton3D,label:String,parent:int,t:Vector3)->int:
	var id:=s.add_bone(label)
	s.set_bone_parent(id,parent)
	s.set_bone_rest(id,Transform3D(Basis.IDENTITY,t))
	s.set_bone_pose_position(id,t)
	return id

func profile()->Skeleton3D:
	var s=Skeleton3D.new()
	var hip:=joint(s,"Hips",-1,Vector3(0,.9,0))
	var chest:=joint(s,"Chest",hip,Vector3(0,.34,0))
	joint(s,"Head",chest,Vector3.UP*.26)
	for prefix in ["Right","Left"]:
		var side:=1. if prefix=="Left" else -1.
		var arm:=joint(s,prefix+"UpperArm",chest,Vector3(.15*side,.086,0))
		var elbow:=joint(s,prefix+"LowerArm",arm,Vector3(.064*side,-.234,-.046))
		var wrist:=joint(s,prefix+"Hand",elbow,Vector3(.024*side,-.218,.058))
		var thigh:=joint(s,prefix+"UpperLeg",hip,Vector3(.081*side,0,0))
		var knee:=joint(s,prefix+"LowerLeg",thigh,Vector3(0,-.39,.053))
		joint(s,prefix+"Foot",knee,Vector3(0,-.414,-.059))
		# An incomplete hand is a direction hint only.
		joint(s,prefix+"MiddleProximal",wrist,Vector3(0,-.081,0))
	return s

func motor(_forward,running,turn,jump,_crouch):
	if jump:jumps+=1
	yaw+=turn

func _initialize():call_deferred("run")
func run():
	var s:=profile()
	var names:=Roles.resolve(s)
	verify(names.size()==17 and names["left_middle"]=="LeftMiddleProximal","optional incomplete hand")
	verify(Roles.resolve(s,{"hips":"other"}).hips=="other","manual mapping takes priority")
	root.add_child(s)
	var stage:=Performer.new()
	stage.automatic=false
	stage.preview_turn=false
	stage.started.connect(func(t):starts.append(t))
	stage.cue_started.connect(func(_i,k):cues.append(k))
	stage.finished.connect(func(c):ends.append(c))
	stage.motor_requested.connect(motor)
	stage.pose_sampled.connect(func():samples+=1)
	s.add_child(stage)
	verify(not stage.say("不要鼓掌"),"no partial commands")
	verify(stage.say("点头，右转半圈，向前走两步，跳一次"),"automatic bind")
	verify(not stage.is_processing(),"manual")
	stage.paused=true
	verify(not stage.step(.02) and stage.player.score.time==0.,"pause")
	stage.paused=false
	verify(stage.step(.14) and samples==1,"substeps sample once")
	verify(stage.bake("挥手")==null and stage.error=="busy","no bake while running")
	verify(not stage.step(.06,PackedVector3Array([Vector3.ZERO])),"ankle validation")
	verify(stage.player.active and not stage.say("不要跑"),"old instruction intact")
	for i in 1500:
		if not stage.player.active:break
		stage.step(.013 if i%3==0 else .039)
	verify(cues==["nod","turn","walk","jump"] and jumps==1,"events")
	verify(absf(yaw+PI)<.0001 and s.quaternion.is_equal_approx(Quaternion.IDENTITY),"turn handed to motor")
	verify(ends==[false],"complete")
	verify(stage.phrases.remember("早安礼","向前伸手，停半秒，鞠躬"),"store")
	verify(stage.say("早安礼"),"alias")
	stage.step(.084)
	verify(stage.say("展开双臂") and not stage.say("请不要跑"),"validate before replacement")
	for i in 80:stage.step(.012)
	verify(stage.current_text=="展开双臂" and ends==[false,true] and starts.size()==3,"queue and release")
	stage.stop(.0)
	verify(not stage.player.active and ends==[false,true,true],"stop")
	var clip:=stage.bake("点头，早安礼")
	verify(clip!=null and clip.get_track_count()==16 and clip.get_marker_names().size()==3,"bake alias")
	stage.preview_turn=true
	verify(stage.say("向左转一圈") and not stage.bind(s),"busy bind")
	for i in 39:stage.step(.023)
	verify(not s.quaternion.is_equal_approx(Quaternion.IDENTITY),"in-place pivot")
	verify(not stage.step(.9) and not stage.player.active and stage.error=="clock","clock interruption")
	s.remove_child(stage)
	verify(s.quaternion.is_equal_approx(Quaternion.IDENTITY),"restore heading on exit")
	stage.free()
	var autostart:=Performer.new()
	autostart.autoplay="挥手"
	s.add_child(autostart)
	verify(autostart.is_processing() and autostart.player.active,"auto-play")
	await process_frame
	await process_frame
	verify(autostart.player.score.time>.0,"real process callback")
	autostart.stop(.0)
	verify(not autostart.is_processing(),"sleep at rest")
	s.free()
	print("PERFORMER ",count-failed,"/",count)
	quit(int(failed>0))
