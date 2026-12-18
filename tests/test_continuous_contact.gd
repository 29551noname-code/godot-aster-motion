extends SceneTree
const Contact = preload("res://addons/aster_motion/continuous_contact.gd")
var checks := 0
var failed := 0
const GAP := 0.0015

func expect(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed<10:push_error(label)

func test(hz:int) -> void:
	var dt := 1./hz
	var c := Contact.new()
	var p := Vector3.UP * .002
	var before := Vector3.ZERO
	for i in hz:
		var theta := .87 if i>=hz/2. else -.87
		var n := Vector3(sin(theta),cos(theta),.0)
		var s := p - n*(GAP+.005)
		if i==int(hz*.5):
			c.handoff()
			expect(not c.active and c.pressure == 0 and c.slip == 0,"Released old anchor")
		expect(c.step(dt,p,s,n,GAP,true),"Active surface")
		var move := c.hand_delta-c.surface_delta
		expect((p-s+move).dot(n) >= GAP-.000001,"No inward overshoot")
		if i>0:expect(before.distance_to(move)<c.speed*dt+1.e-6,"Continuous change at a corner")
		if i>hz*.8:expect((move+n*.005).length()<.00001,"No lingering offset")
		before = move
	c.handoff()
	expect(c.step(dt,p,p+Vector3.UP*.006,Vector3.UP,GAP,true),"Compressed")
	expect((c.hand_delta-c.surface_delta).y>.00749,"Immediate projection")
	expect(c.surface_delta.y<.0 and c.hand_delta.y>.0,"Two-sided impact")
	c.handoff()
	expect(not c.step(dt,p,p-Vector3.RIGHT*.05,Vector3.RIGHT,GAP,true),"Release on miss")
	expect(c.step(dt,p,p-Vector3.RIGHT*.005,Vector3.RIGHT,GAP,true),"Recapture after break")
	expect((c.hand_delta-c.surface_delta+Vector3.RIGHT*.0035).length()<1.e-6,"Fresh patch")
	c.handoff()
	expect(c.step(dt,p+Vector3.ONE,p+Vector3.ONE-Vector3.UP*.004,Vector3.UP,GAP,true),"Teleport")
	expect((c.hand_delta-c.surface_delta+Vector3.UP*.0025).length()<1.e-6,"No old bias")
	expect(not c.step(dt,p,p-Vector3.UP*.003,Vector3.UP,GAP,false),"Free release")
	expect(not c.step(.3,p,p,Vector3.UP,GAP,true),"Reject stale step")
	expect(not c.step(dt,p,p,Vector3.INF,GAP,true),"Reject bad normal")
	expect(c.step(dt,p,p,Vector3.UP,GAP,true,1.,1.,.0) and c.surface_delta==Vector3.ZERO,"Rigid target")
	for i in range(1,10):
		var w := 1.-i*.1
		expect(c.step(dt,p,p,Vector3.UP,GAP,true,w),"Faded contact")
		expect(absf(c.hand_delta.y-c.surface_delta.y-GAP*w)<1.e-6,"No release tail")
	expect(not c.step(dt,p,p,Vector3.UP,GAP,true,.0),"Release on zero")
	c.reset()
	expect(c.hand_delta==Vector3.ZERO and c.surface_delta==Vector3.ZERO and not c.active,"Reset")

func _initialize() -> void:
	for hz:int in [30,60,120]:test(hz)
	print("CONTINUOUS_CONTACT ",checks-failed,"/",checks)
	quit(int(failed>0))
