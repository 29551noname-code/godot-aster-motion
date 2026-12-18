extends SceneTree
## Synthetic topology only. No imported assets, renderer or desktop input.
const Rig=preload("res://addons/aster_motion/motion_rig.gd")
const Player=preload("res://addons/aster_motion/motion_player.gd")
const Baker=preload("res://addons/aster_motion/motion_baker.gd")
const CUE="向左看，边走三步边笑着挥手，向右转九十度，鼓掌两次，双手提裙行礼，蹲下再站起"
var total:=0
var failed:=0
func check(ok:bool,label:String):
	total+=1
	if not ok:
		if failed<4:push_error(label)
		failed+=1

func bone(s:Skeleton3D,name_:String,parent:int,at:Vector3)->int:
	var k:=s.add_bone(name_)
	s.set_bone_parent(k,parent)
	s.set_bone_rest(k,Transform3D(Basis.IDENTITY,at))
	s.set_bone_pose_position(k,at)
	return k

func fixture(size:float,yaw:float,map:Dictionary,fingers:bool)->Skeleton3D:
	var s=Skeleton3D.new()
	var base:=bone(s,"pivot",-1,Vector3.ZERO)
	s.set_bone_pose_rotation(base,Quaternion(Vector3.UP,yaw))
	var root_bone:=bone(s,"hips",base,Vector3(0,.90,.02)*size)
	var spine:=bone(s,"spine",root_bone,Vector3.UP*.14*size)
	var chest:=bone(s,"chest",spine,Vector3.UP*.165*size)
	bone(s,"head",chest,Vector3.UP*.26*size)
	for sig in [-1.,1.]:
		var pre:="left_" if sig>0. else "right_"
		var shoulder:=bone(s,pre+"upper_arm",chest,Vector3(.155*sig,.134,.0)*size)
		var elbow:=bone(s,pre+"forearm",shoulder,Vector3(.07*sig,-.27,-.048)*size)
		var twist:=bone(s,pre+"twist",elbow,Vector3(.018*sig,-.09,.022)*size)
		var wrist:=bone(s,pre+"wrist",twist,Vector3(.022*sig,-.13,.055)*size)
		map[pre+"hand"]=pre+"wrist"
		var thigh:=bone(s,pre+"thigh",root_bone,Vector3(.089*sig,0,0)*size)
		var shin:=bone(s,pre+"shin",thigh,Vector3(.007*sig,-.383,.071)*size)
		bone(s,pre+"foot",shin,Vector3(-.014*sig,-.431,-.084)*size)
		if not fingers:continue
		var full:=[]
		for digit in 5:
			var joint:=wrist
			var chain:=[]
			for unit in 3:
				var key:=pre+"d%d_%d"%[digit,unit]
				var offset:=Vector3(.005*sig,-.083,(2.-digit)*.021) if unit==0 else Vector3(-.014*sig,-.021,.002)
				joint=bone(s,key,joint,offset*size)
				chain.append(key)
			full.append(chain)
		map[pre+"middle"]=full[2][0]
		map[pre+"fingers"]=full
	return s

# Independent FK via a root-to-tip walk. Compare tree-driven and detached poses.
func composed(s:Skeleton3D,id:int)->Transform3D:
	var path:=[]
	while id>=0:
		path.push_front(id)
		id=s.get_bone_parent(id)
	var result:=Transform3D.IDENTITY
	for k in path:result=result*s.get_bone_pose(k)
	if s.is_inside_tree():check(s.get_bone_global_pose(path[-1]).origin.distance_to(result.origin)<.00002,"global and local agree")
	return result

func exercise(size:float,yaw:float,fingers:bool):
	var map:={}
	var s:=fixture(size,yaw,map,fingers)
	if size<1.:root.add_child(s)
	var actor:=Rig.new()
	var player:=Player.new()
	check(actor.bind(s,map),actor.error)
	if not actor.bound():s.free();return
	var saved:Array[Transform3D]=[]
	for i in s.get_bone_count():saved.append(s.get_bone_pose(i))
	var controls:=45 if fingers else 15
	check(actor.animated_bones().size()==controls,"driven channels")
	check(player.say(CUE),player.reason)
	var pieces:=player.score.steps.size()
	var count:=0
	var hand:=s.find_bone("right_wrist")
	var at:=composed(s,hand).origin
	var travel:=.0
	var curl:=0.
	while player.tick(1./60.):
		check(actor.apply(player),actor.error)
		for i in actor.animated_bones():
			var pose:=s.get_bone_pose(i)
			check(pose.is_finite() and absf(pose.basis.determinant()-1.)<.00001,"finite rigid pose")
			if i!=s.find_bone("hips"):check(saved[i].origin.is_equal_approx(pose.origin),"no bone stretching")
		if fingers:curl=maxf(curl,s.get_bone_pose_rotation(s.find_bone("right_d2_0")).angle_to(Quaternion.IDENTITY))
		travel=maxf(travel,at.distance_to(composed(s,hand).origin))
		count+=1
	print("MEASURE ",size," ",travel," ",count," ",pieces," ",curl)
	check(travel>.39*size and count>600,"authored motion")
	if fingers:check(curl>.14,"open fingers")
	check(actor.apply(player) and actor.reach_error==0.,"inactive returns neutral")
	for i in saved.size():check(s.get_bone_pose(i).is_equal_approx(saved[i]),"restore after play")
	check(player.say("伸出右手") and player.tick(.07) and actor.apply(player),"valid pose")
	var kept:=composed(s,hand)
	check(not actor.apply(player,PackedVector3Array([Vector3.ZERO])),"one foot only")
	check(not actor.apply(player,PackedVector3Array([Vector3.ZERO,Vector3.INF])),"bad target")
	player.pose.hands[0].curl=INF
	check(not actor.apply(player) and composed(s,hand).is_equal_approx(kept),"invalid pose atomically rejected")
	actor.restore()
	var importer:=Baker.new()
	check(importer.bake(s,map,"胡乱翻滚然后招手")==null,"no partial clip")
	check(importer.bake(s,map,"招手",0)==null and importer.error=="sampling","invalid fps")
	check(importer.bake(s,map,"招手",60,^"../Outside")==null and importer.error=="path","outside path")
	var sample:=importer.bake(s,map,CUE,30,^"Model/Body")
	check(sample!=null and importer.frames>300 and sample.get_track_count()==controls+2,"baked tracks")
	if sample:
		check(sample.get_marker_names().size()==pieces and pieces>=6,"cue markers")
		for k in sample.get_track_count():
			check(sample.track_get_key_count(k)==importer.frames,"same key count")
			check(String(sample.track_get_path(k)).begins_with("Model/Body"),"mapped path")
			check(sample.track_get_type(k) in [Animation.TYPE_ROTATION_3D,Animation.TYPE_POSITION_3D],"passive clip")
			check(absf(sample.track_get_key_time(k,importer.frames-1)-sample.length)<.00001,"exact endpoint")
			if sample.track_get_type(k)==Animation.TYPE_ROTATION_3D:
				var prior:Quaternion=sample.track_get_key_value(k,0)
				for j in range(1,importer.frames):
					var q:Quaternion=sample.track_get_key_value(k,j)
					check(q.is_normalized() and q.dot(prior)>=.0,"short arc")
					prior=q
		var turn:Quaternion=sample.track_get_key_value(controls+1,importer.frames-1)
		check(turn.angle_to(Quaternion(Vector3.UP,-PI*.5))<.001,"baked yaw")
	var no_root:=importer.bake(s,map,"抚胸礼",60,^"Skeleton3D",Vector2.ZERO,false)
	check(no_root!=null and no_root.get_track_count()==controls+1,"host handles rotation")
	for i in saved.size():check(s.get_bone_pose(i).is_equal_approx(saved[i]),"bake restores pose")
	var wrong:=map.duplicate(true)
	wrong.right_hand="head"
	check(not actor.bind(s,wrong) and not actor.bound(),"duplicate")
	wrong.right_hand="left_twist"
	check(not actor.bind(s,wrong),"wrong side")
	if fingers:
		wrong=map.duplicate(true)
		wrong.left_fingers[1].reverse()
		check(not actor.bind(s,wrong),"digit order")
		wrong=map.duplicate(true)
		wrong.right_fingers.resize(4)
		check(not actor.bind(s,wrong),"incomplete hand")
	check(actor.bind(s,map),"rebind")
	bone(s,"added_later",0,Vector3.ZERO)
	check(not actor.bound() and not actor.apply(player),"invalidate after skeleton change")
	s.free()

func _initialize():call_deferred("run")

func run():
	for set_ in [[1.,.0,false],[.73,1.2,true],[1.37,-.91,true]]:exercise(set_[0],set_[1],set_[2])
	print("MOTION RIG ",total-failed,"/",total," failures ",failed)
	quit(int(failed>0))
