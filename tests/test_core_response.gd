extends SceneTree
## Test a symmetric eight-channel response without any character assets.
const Response = preload("res://addons/aster_motion/core_response.gd")
var checks:=0
var failures:=0

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func peak(r:Response) -> float:
	var m:=0.
	for value in r.offsets:
		if not value.is_finite():return INF
		m=maxf(m,value.length())
	return m

func cleared(r:Response) -> bool:
	return r.phase==0. and r.effort==0. and r.air==0. and r.brace==0. and r.loaded==0. and \
			peak(r)==0. and r.drive.count(0.)==Response.OUTPUTS and r.pressure.count(0.)==Response.OUTPUTS

func settle(r:Response,contact:Vector2,air:float,tone:float=0.) -> bool:
	for tick in 60:
		if not r.advance(1./60.,.0,.0,.0,tone,Vector3.ZERO,contact,air):return false
	return true

func breathing() -> void:
	var r:=Response.new()
	check(r.offsets.size()==Response.OUTPUTS and Response.OUTPUTS==2*Response.PAIRS and cleared(r),"empty bilateral state")
	check(settle(r,Vector2.ZERO,0.) and peak(r)==0.,"neutral input")
	check(settle(r,Vector2.ZERO,1.) and r.air==1.,"fixed full breath")
	# Equilibrium under a sustained unit breath follows the neutral gains.
	check(r.offsets[0].distance_to(Vector3(.0013,-.0016,.0067))<.00001,"lower equilibrium, metres")
	check(r.offsets[2].distance_to(Vector3(.00095,-.0025,.0081))<.00001,"central equilibrium, metres")
	for i in Response.PAIRS:
		var other:=r.offsets[2*i+1]*Vector3(-1.,1.,1.)
		check(r.offsets[2*i].distance_to(other)<1.e-6,"symmetric breath")
	r.reset()
	var lo:=1.
	var hi:=0.
	var wrapped:=false
	for j in 270:
		var previous:=r.phase
		if not r.advance(1./60.,0.,0.,0.,0.,Vector3.ZERO):break
		wrapped=wrapped or r.phase<previous
		lo=minf(lo,r.air)
		hi=maxf(hi,r.air)
	check(wrapped and lo<.001 and hi>.999,"autonomous phase wraps and fills its range")
	var still:=Response.new()
	var active:=Response.new()
	for j in 60:
		still.advance(1./60.,0.,0.,0.,0.,Vector3.ZERO)
		active.advance(1./60.,1.,0.,0.,0.,Vector3.ZERO)
	check(absf(active.effort-(1.-exp(-2.15)))<.00001,"one second effort response")
	check(active.frequency>still.frequency and peak(active)>0.,"effort increases frequency")
	check(cleared(Response.new()),"instances have no shared state")

func contact_and_unload() -> void:
	var r:=Response.new()
	check(settle(r,Vector2(.8,0.),0.),"left pressure")
	check(absf(r.pressure[0]-.8)<1.e-6 and absf(r.pressure[2]-.576)<1.e-6 and r.pressure[1]==0.,"pressure channels")
	check(r.offsets[0].z<-.003 and r.offsets[0].z<r.offsets[1].z,"loaded side indents")
	check(r.advance(1./60.,0.,0.,0.,0.,Vector3.ZERO,Vector2.ZERO,0.),"release")
	check(r.pressure[0]==0. and peak(r)>.0001,"pressure releases before the surface")
	check(settle(r,Vector2.ZERO,.0) and peak(r)<1.e-6,"return to rest")
	var left:=Response.new()
	var right:=Response.new()
	var valid:=true
	for tick in 40:
		valid=valid and left.advance(1./60.,.4,.6,.7,.45,Vector3(7.,-2.,4.),Vector2(.8,.2),.35)
		valid=valid and right.advance(1./60.,.4,.6,-.7,.45,Vector3(-7.,-2.,4.),Vector2(.2,.8),.35)
	check(valid,"mirrored controls")
	for i in Response.OUTPUTS:
		var reflected:=right.offsets[i^1]*Vector3(-1.,1.,1.)
		check(left.offsets[i].distance_to(reflected)<1.e-6,"turn, inertia and contact mirror together")
	check(left.drive[4]>left.drive[5] and right.drive[4]<right.drive[5],"directional flank response")
	left.reset()
	check(cleared(left) and peak(right)>.0001,"reset is local")

func partition() -> void:
	var a:=Response.new()
	var b:=Response.new()
	var valid:=true
	var largest:=.0
	for interval in 20:
		var w:=.7 if interval<10 else .1
		var squeeze:=-.4 if interval<4 else .6
		var pressure:=Vector2(.9,.1) if interval in [3,4,5] else Vector2.ZERO
		valid=valid and a.advance(.1,w,squeeze,.4,.3,Vector3(1.,3.,6.),pressure)
		for j in 12:valid=valid and b.advance(1./120.,w,squeeze,.4,.3,Vector3(1.,3.,6.),pressure)
		for j in Response.OUTPUTS:
			largest=maxf(largest,a.offsets[j].distance_to(b.offsets[j]))
	check(valid and largest<1.e-6 and absf(a.phase-b.phase)<1.e-6,"equal time at 10 Hz and 120 Hz")
	for j in 100:
		var sign_x:=1. if j%2==0 else -1.
		valid=valid and a.advance(.05,3.,4.*sign_x,-9.*sign_x,3.,Vector3(130.,-90.,45.)*sign_x,Vector2(-2.,3.),2.)
		valid=valid and peak(a)<=.016001 and a.loaded<=1. and a.brace<=1. and a.effort<=1.
	check(valid and a.air==1. and a.pressure[0]==0. and a.pressure[1]==1.,"bounded response to out-of-range finite controls")

func invalid() -> void:
	var s:=Response.new()
	for i in 8:
		var inputs:=[1./60.,.8,.3,.5,.1,Vector3.ZERO,Vector2(.2,.3),.7]
		check(s.advance(.1,.8,.3,.5,.1,Vector3.UP) and peak(s)>0.,"warm state")
		if i==5:inputs[i]=Vector3(NAN,.0,.0)
		elif i==6:inputs[i]=Vector2(.0,INF)
		else:inputs[i]=INF if i%2==0 else NAN
		check(not s.callv("advance",inputs) and cleared(s),"non-finite input resets channel %d"%i)
	for dt in [-.01,.0,.1001]:
		check(not s.advance(dt,0.,0.,0.,0.,Vector3.ZERO) and cleared(s),"invalid timestep")
	var clean:=Response.new()
	check(s.advance(.05,1.,0.,.2,.3,Vector3.UP) and clean.advance(.05,1.,0.,.2,.3,Vector3.UP) and s.offsets==clean.offsets,
			"recovery matches a fresh instance")

func _initialize() -> void:
	breathing()
	contact_and_unload()
	partition()
	invalid()
	print("CORE_RESPONSE_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
