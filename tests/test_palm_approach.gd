extends SceneTree
const Plan=preload("res://addons/aster_motion/palm_approach.gd")
const Gesture=preload("res://addons/aster_motion/gesture_pose.gd")
var checks=0
var failures=0
func ok(v:bool):
	checks+=1
	if not v:failures+=1
func _initialize():
	var p=Plan.new()
	for x in [0.,NAN,INF,-1.]:
		ok(not p.plan(Vector3.ZERO,Vector3.BACK,Vector3.BACK*.61,Vector3.FORWARD,1.,x))
	ok(not p.plan(Vector3.ZERO,Vector3.UP,Vector3.UP*.3,Vector3.DOWN,1.,1.))
	ok(not p.plan(Vector3.ZERO,Vector3.RIGHT*.51,Vector3.RIGHT*.65,Vector3.LEFT,1.,1.))
	for length in [.27,.43782,.69]:
		for side in [-1.,1.]:
			var shoulder=Vector3(side*.24,.37,-.11)*length
			for i in 10:
				var ray=Vector3.BACK.rotated(Vector3.UP,side*i*PI/18.)
				for fraction in [.31,.55,.75,.89,1.02]:
					var plane=shoulder+ray*length*fraction
					var hand=Gesture.Hand.new()
					ok(p.plan(shoulder,shoulder+ray*length*1.31,plane,-ray,side,length))
					ok(absf(p.axis.dot(p.palm))<.00001 and p.axis.y>.85)
					ok((p.wrist-plane).dot(ray)<.00001)
					hand.pole=p.pole
					ok(hand.solve(shoulder,p.wrist,.545*length,.455*length))
					ok(hand.error<.00001 and (hand.elbow-plane).dot(ray)<.00001)
	print("PALM_APPROACH ",checks-failures,"/",checks)
	quit(1 if failures else 0)
