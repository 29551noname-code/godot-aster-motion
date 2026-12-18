extends SceneTree
const Posture = preload("res://addons/aster_motion/performance_body.gd")
var n := 0
var fail := 0
func check(valid:bool,msg:String):
	n+=1
	if not valid:
		fail+=1
		if fail<6:push_error(msg)
func _initialize():
	for hz in [30,60,120]:
		for size in [.62,1.,1.65]:
			var a=Posture.new()
			var b=Posture.new()
			var mass:=Vector3.UP*float(size)
			var foot:=Vector3(.16,0.,0.)*float(size)
			var prev:=Vector2.ZERO
			for i in range(-hz/2,hz):
				var dt:=1./float(hz)
				var t:=i*dt
				var h:=.032 if t>=0. and t<.29 else 0.
				var lead:=.032 if t>=-.087 and t<.206 else 0.
				for s in [a,b]:
					s.configure(Posture.Body.STANDING,false,Posture.Hand.FREE,Posture.Hand.FREE)
					s.contacts(Vector2(h,0.)*size,Vector2.ONE,size)
					check(s.support(dt,mass,foot,-foot,Vector2(lead,0.)*size if s==a else Vector2.ZERO),"load")
				check(a.share.is_equal_approx(b.share) and (h==0. or a.share.x==0.),"no fake support")
				check(a.postural_shift.distance_to(prev)<.47*dt*size,"speed")
				if i==-1:check(a.postural_shift.x<-.010*size and b.postural_shift==Vector2.ZERO,"preparation")
				if t>.18 and t<.26:check(a.postural_shift.x<-.044*size,"midstep")
				if t>.72:check(a.postural_shift.length()<.0001*size,"no drift")
				prev=a.postural_shift
			check(not a.support(.4,mass,foot,-foot) and a.postural_shift==Vector2.ZERO,"long step reset")
	print("SUPPORT_TRANSITION ",n-fail,"/",n)
	quit(int(fail>0))
