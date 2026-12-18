extends SceneTree
const Driver = preload("res://addons/aster_motion/performance_body.gd")
const RigDriver = preload("res://addons/aster_motion/performance_rig.gd")
var count := 0
var failed := 0
func expect(ok: bool, label: String):
	count += 1
	if not ok:
		failed += 1
		push_error(label)
func _initialize():
	var driver := RigDriver.new()
	var d = driver.body
	var l := Vector3(.17,0.,0.)
	var r := Vector3(-.17,0.,0.)
	var dt := 1./60.
	for n in [30,60,120]:
		dt = 1./n
		for size in [.56,1.,1.7]:
			d.reset()
			for side in [0,1]:
				for j in n:
					d.configure(Driver.Body.STANDING,j%2 == 1,Driver.Hand.HOLD,Driver.Hand.FOLLOW)
					var h := Vector2.ZERO
					h[side] = .028 * size
					d.contacts(h,Vector2.ONE,size)
					expect(d.support(dt,Vector3(.06,.9,0.)*size,l*size,r*size),"single support")
					expect(d.share[side] == 0. and d.share[1-side] == 1.,"raised foot cannot bear load")
				d.contacts(Vector2(.004,.004)*size,Vector2.ONE,size)
				expect(d.planted[side] == .0,"no chatter on descent")
				for j in n:
					d.contacts(Vector2.ZERO,Vector2.ONE,size)
					var x := .11 if side == 0 else -.11
					expect(d.support(dt,Vector3(x,1.,0.)*size,l*size,r*size),"mass shift")
				expect(d.share[side] > .76 and absf(d.share.x+d.share.y-1.) < .001,"share follows mass")
			d.contacts(Vector2(.06,.06)*size,Vector2.ONE,size)
			expect(not d.support(dt,Vector3.UP,l,r) and d.share == Vector2.ZERO,"flight")
			d.contacts(Vector2.ZERO,Vector2.ONE,size)
			expect(not d.support(dt,Vector3.INF,l,r),"invalid mass")
	d.configure(Driver.Body.LOCKED,true,Driver.Hand.HOLD,Driver.Hand.FREE)
	expect(d.contacts(Vector2.ZERO,Vector2.ONE)==Vector2.ZERO,"manual lock")
	expect(Driver.stabilize(-.03,.3,.05) == -.05,"neck budget")
	print("PERFORMANCE_BODY ",count-failed,"/",count)
	quit(int(failed>0))