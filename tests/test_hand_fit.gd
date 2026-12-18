extends "res://tests/test_motion_rig.gd"
## All geometry is synthetic. Rebuild the diagnostic segments from FK,
## independently of the reach targets and the bind-time calibration.
const Sweep=preload("res://addons/aster_motion/swept_guard.gd")

func segments(s:Skeleton3D,pre:String,profile:Vector2,span:float)->Array:
	var wrist:=composed(s,s.find_bone(pre+"wrist")).origin
	var elbow:=composed(s,s.find_bone(pre+"forearm")).origin
	var middle:=composed(s,s.find_bone(pre+"d2_0")).origin
	var out:=[[elbow,wrist,profile.x],[wrist,middle,profile.y]]
	for i in 5:
		var a:=composed(s,s.find_bone(pre+"d%d_0"%i)).origin
		var b:=composed(s,s.find_bone(pre+"d%d_1"%i)).origin
		var c:=composed(s,s.find_bone(pre+"d%d_2"%i)).origin
		var tip:=c+(c-b).normalized()*(.184*span)
		var rad:float=profile.y*(.4 if i==0 else .32)
		out.append_array([[a,b,rad],[b,c,rad],[c,tip,rad]])
	return out

func measure(s:Skeleton3D,map:Dictionary,profile:Array,span:Vector2)->void:
	var r:=Rig.new()
	var p:=Player.new()
	check(r.bind(s,map),"hand bind")
	if not r.bound():return
	check(p.say("鼓掌两次，双手交叠在身前"),"hand cues")
	var best:=[1.,1.]
	var worst:=[[],[]]
	var n:=0
	var peak:=.0
	var prev:=Vector3.INF
	while p.tick(1./60.):
		check(r.apply(p),"pose")
		var mode:=0 if p.pose.id=="clap" else 1
		var l:=segments(s,"left_",profile[0],span.x)
		var h:=segments(s,"right_",profile[1],span.y)
		if prev.is_finite():peak=maxf(peak,prev.distance_to(h[1][1]))
		prev=h[1][1]
		n+=1
		if l[1][0].distance_to(h[1][0])>3.*maxf(span.x,span.y):continue
		var nearest:=INF
		for a in l.size():
			for b in h.size():
				var g:=Sweep.gap(l[a][0],l[a][1],l[a][2],h[b][0],h[b][1],h[b][2])
				nearest=minf(nearest,g)
				if g<best[mode]:
					best[mode]=g
					worst[mode]=[a,b,n]
		var observed:=r.measure_hands()
		check(not observed.is_empty() and absf(observed.gap-nearest)<.000002,"hand diagnostic agrees with FK")
	print("HAND FIT ",span," gap mm ",best[0]*1000.," / ",best[1]*1000.," at ",worst," max hand step mm ",peak*1000.)
	for v in best:check(v>=-.000005 and v<.0015,"clearance %.6f"%v)
	check(peak<.095,"hand motion")
	r.restore()

func across_chest():
	for width in [.90,1.0,1.10]:
		var map:={"torso_contact":Vector2(.114,.032)}
		var s:=fixture(1.,.0,map,false)
		for prefix in ["left_","right_"]:
			var joint=s.find_bone(prefix+"upper_arm")
			var offset=s.get_bone_pose_position(joint)
			offset.x*=width
			s.set_bone_pose_position(joint,offset)
		root.add_child(s)
		var rig:=Rig.new()
		var p:=Player.new()
		check(rig.bind(s,map) and p.say("左手向右伸，右手向左伸"),"cross-body bind")
		var worst:=INF
		var travel:=.0
		while p.tick(1./60.):
			check(rig.apply(p),"cross-body pose")
			var chest:=composed(s,s.find_bone("chest"))
			var b:Vector3=chest.origin+Vector3(0.,.108,.005)*(.565/.575)
			for pre in ["left_","right_"]:
				var a:=composed(s,s.find_bone(pre+"upper_arm")).origin
				var e:=composed(s,s.find_bone(pre+"forearm")).origin
				var hand:=composed(s,s.find_bone(pre+"wrist")).origin
				worst=minf(worst,Sweep.gap(a.lerp(e,.37),e,.032,chest.origin,b,.114))
				travel=maxf(travel,a.distance_to(hand))
		print("REACH FIT ",width," gap mm ",worst*1000.," reach m ",travel)
		check(worst>.0002 and travel>.40,"elbow bends around chest")
		rig.restore()
		map.torso_contact=Vector2(NAN,0.)
		check(not rig.bind(s,map) and rig.error=="torso_contact","bad torso")
		s.free()

func run():
	across_chest()
	for set_ in [Vector3(1,1,1),Vector3(1,.8,1.18),Vector3(.83,1.2,1.2),Vector3(1.17,.84,.84),Vector3(1.13,.9,1.05)]:
		var map:={}
		var s:=fixture(1.,-.74,map,true)
		for pre in ["left_","right_"]:
			for part in ["shin","foot"]:
				var id:=s.find_bone(pre+part)
				s.set_bone_pose_position(id,s.get_bone_pose_position(id)*set_.x)
			var factor:float=set_.y if pre=="left_" else set_.z
			for chain in map[pre+"fingers"]:
				for label in chain:
					var joint:=s.find_bone(label)
					s.set_bone_pose_position(joint,s.get_bone_pose_position(joint)*factor)
		var lengths:=Vector2(set_.y,set_.z)*Vector3(.005,-.083,.0).length()
		var profile:=[]
		for i in 2:
			var pre:="left_" if i==0 else "right_"
			var radii:=Vector2(.032,.242*lengths[i])
			map[pre+"contact"]=radii
			profile.append(radii)
		if set_.x<1.:root.add_child(s)
		measure(s,map,profile,lengths)
		for bad in [Vector2.INF,"oops",Vector2(-1.,.03),Vector2(.70,.03)]:
			map.left_contact=bad
			var r:=Rig.new()
			check(not r.bind(s,map) and r.error=="left_contact","invalid contact")
		s.free()
	print("HAND FIT ",total-failed,"/",total," failures ",failed)
	quit(int(failed>0))
