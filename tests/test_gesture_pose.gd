extends SceneTree
const Score = preload("res://addons/aster_motion/motion_score.gd")
const Pose = preload("res://addons/aster_motion/gesture_pose.gd")
var checks:=0
var failures:=0
func check(ok:bool, msg: String):
	checks+=1
	if not ok:
		if failures<4: push_error(msg)
		failures+=1

func _initialize():
	var s:=Score.new()
	var p:=Pose.new()
	var last:=Vector3.ZERO
	for id in Score.LENGTH:
		var q={"id":id,"count":2,"speed":1.2,"amount":1.19}
		if id=="look": q.side=-1
		if id=="wave": q.parallel="nod"
		check(s.build([q]),"build "+id)
		for n in 151:
			s.seek(s.duration*n/150.)
			p.sample(s)
			check(p.head.is_finite() and p.shift.is_finite() and p.eyes.is_finite(),"finite")
			check(p.blink>=-.001 and p.blink<=1.001 and p.grip>=-.001 and p.grip<=1.001,"bounds")
			if n==0 or n==150:
				check(p.head.length()<.0001 and p.shift.length()<.0001 and p.chest.length()<.0001 and p.smile<.001 and p.weight<.001,"rest "+id)
			if n>0: check(last.distance_to(p.head)<.32,"neck "+id)
			last=p.head
			for i in 2:
				var h=p.hands[i]
				if h.weight<=0.:continue
				check(h.weight<=1.00001 and absf(h.axis.dot(h.inside))<.0001 and h.pole.is_normalized(),"frame")
				for length in [.31,.46,.72]:
					var x=length*(.3 if i==0 else -.3)
					var a=Vector3(x,1.,0.)
					var target=h.position(a,Vector3(0,1,0),a+Vector3(x,-.7*length,.3*length),length)
					check(h.solve(a,target,length*.521,length*.479),"solve")
					check(absf(h.elbow.distance_to(a)-length*.521)<.00001 and absf(h.elbow.distance_to(h.wrist)-length*.479)<.00001,"length")
	s.build([{"id":"reach","side":-1,"seconds":2.5}])
	check(s.duration>4. and s.seek(2.) and s.holding,"explicit pause")
	p.sample(s)
	check(p.hands[0].weight>.99 and p.hands[1].weight==0.,"actor left")
	check(not p.hands[0].solve(Vector3.ZERO,Vector3.INF,.3,.4),"bad target")
	check(not p.hands[0].solve(Vector3.ZERO,Vector3.UP,.0,.2),"bad lengths")
	print("GESTURE ",checks-failures,"/",checks," failed ",failures)
	quit(int(failures>0))
