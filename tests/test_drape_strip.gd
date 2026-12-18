extends SceneTree
## A freely hanging ribbon. No render mesh or imported animation is required.
const Strip = preload("res://addons/aster_motion/drape_strip.gd")
const PIN = Vector3.UP
const DOWN = Vector3.DOWN
const SIDE = Vector3.RIGHT
const STILL = Vector3.ZERO
const DT = 1./60.
var checks := 0
var failures := 0

func check(ok:bool, message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func ribbon(n:int=12) -> Strip:
	var s:=Strip.new()
	s.configure(n,.6,.04)
	return s

func regular(s:Strip,anchor:Vector3) -> bool:
	if not s.points[0].is_equal_approx(anchor) or s.velocity[0]!=STILL:return false
	var strain:=0.
	for i in s.n+1:
		var p:=s.points[i]
		var tangent:=s.points[mini(i+1,s.n)]-s.points[maxi(i-1,0)]
		var w:=s.across[i]
		var v:=s.velocity[i]
		if not p.is_finite() or not w.is_normalized() or not v.is_finite() or v.length()>6.0001:return false
		if tangent.length()<1.e-6 or absf(w.dot(tangent.normalized()))>.0001:return false
		if i>0:strain=maxf(strain,absf(p.distance_to(s.points[i-1])*s.n/s.length-1.))
	return is_finite(s.strain) and absf(s.strain-strain)<.00001

func equilibrium() -> void:
	var s:=ribbon()
	check(s.points.size()==s.n+1 and s.half_width(0)<s.half_width(s.n),"one more point than sections, tapered end")
	check(s.half_width(-1)==s.half_width(0) and absf(s.half_width(100)-.02)<1.e-7,"clamped width queries")
	s.gravity=STILL
	var ok:=s.advance(DT,PIN,DOWN,SIDE,STILL)
	for i in s.n+1:
		var rest:=PIN+DOWN*(s.length*i/s.n)
		ok=ok and s.points[i].distance_to(rest)<1.e-6
	check(ok and regular(s,PIN) and s.strain<.00001 and s.contacts==0,"zero load leaves a straight rest curve")
	s.reset()
	check(s.contacts==0 and s.strain==0. and s.points[s.n]==STILL,"clear the curve on reset")
	s.gravity=9.81*DOWN
	for i in 80:
		ok=ok and s.advance(DT,PIN,DOWN,SIDE,STILL) and regular(s,PIN) and s.strain<=.0391
	check(ok and s.points[s.n].y<.4 and s.points[s.n].y>.37,"bounded extension under gravity")

func trajectory(hz:int) -> Strip:
	var s:=ribbon()
	for j in hz/2:
		if not s.advance(1./hz,PIN,DOWN,SIDE,Vector3(3.,0.,2.)):return null
	return s

func timing() -> void:
	var fine:=trajectory(120)
	for hz in [10,30,60]:
		var s:=trajectory(hz)
		var ok:=s!=null and fine!=null
		if ok:
			for i in s.n+1:ok=ok and s.points[i].distance_to(fine.points[i])<.00002
		check(ok,"fixed load over half a second at %d Hz"%hz)
	var jump:=Vector3(2.,1.2,-.8)
	var fresh:=ribbon()
	check(fine!=null and fine.advance(DT,jump,DOWN,SIDE,STILL) and fresh.advance(DT,jump,DOWN,SIDE,STILL),
		"teleport across several ribbon lengths")
	check(regular(fine,jump) and fine.points==fresh.points and fine.velocity==fresh.velocity,
		"teleport discards previous inertia")

func floor_contact(lower_pin:bool, twist:=0.) -> void:
	# The vertical configuration offers no preferred sliding direction.
	var s:=ribbon()
	var ok:=true
	var hits:=0
	for i in 120:
		var y:=.7-.3*minf(1.,i/90.) if lower_pin else .4
		var anchor:=PIN*y
		if not s.advance(DT,anchor,DOWN,SIDE,STILL,0.,twist) or not regular(s,anchor):
			ok=false
			break
		hits+=s.contacts
		for j in range(1,s.n+1):
			# Check the lower of the two rendered edges against the floor.
			var lower:=s.points[j].y-absf(s.across[j].y)*s.half_width(j)
			ok=ok and lower+1.e-6>=s.thickness
	check(ok and hits>0,"floor clearance with moving pin = %s and twist = %s"%[lower_pin,twist])
	if twist>0.:
		check(absf(s.across[s.n/3].z)>.2,"a free row still twists above the floor")
	check(s.points[s.n].slide(PIN).length()>.03,"excess length slides along the floor")
	check(s.strain<.1,"floor contact settles without collapsed links")

func capsule(centered:bool) -> void:
	var s:=ribbon(20 if centered else 12)
	var a:=Vector3(0.,.7,-.1) if centered else Vector3(.015,.7,0.)
	var b:=Vector3(0.,.7,.1) if centered else a
	check(s.set_colliders(PIN,PackedVector3Array([a]),PackedVector3Array([b]),PackedFloat32Array([.07])),
		"install a capsule or a sphere")
	# A bad replacement must never install its valid prefix.
	check(not s.set_colliders(PIN,PackedVector3Array([PIN,Vector3.INF]),PackedVector3Array([PIN,b]),
		PackedFloat32Array([.015,.07])),"reject malformed collider batch")
	var hits:=0
	var ok:=true
	var clear:=true
	for i in 90:
		if not s.advance(DT,PIN,DOWN,SIDE,STILL) or not regular(s,PIN):
			ok=false
			break
		hits+=s.contacts
		for j in range(1,s.n+1):
			var p:=s.points[j]
			var nearest:=Geometry3D.get_closest_point_to_segment(p,a,b)
			clear=clear and p.distance_to(nearest)+1.e-5>=.07+s.thickness
	check(ok and hits>0 and clear,"contact stays outside the active collider, centred = %s"%centered)
	check(s.points[s.n/2].slide(PIN).length()>.045 and s.strain<.12,"curve deflects around the collider")
	check(s.set_colliders(PIN,PackedVector3Array(),PackedVector3Array(),PackedFloat32Array()),"remove all colliders")
	for i in 120:
		ok=ok and s.advance(DT,PIN,DOWN,SIDE,STILL) and s.contacts==0
	check(ok and s.points[s.n/2].slide(PIN).length()<.005 and s.points[s.n].y<.41,"settle after release")

func invalid() -> void:
	var s:=Strip.new()
	check(not s.advance(DT,PIN,DOWN,SIDE,STILL),"configure before use")
	for args in [[2,.6,.1],[65,.6,.1],[3,.011,.01],[3,20.1,.02],[3,.6,0.],[3,.6,.7],[3,NAN,.1],[3,.6,INF]]:
		check(not s.configure(args[0],args[1],args[2]),"reject invalid dimensions")
	check(s.configure(3,.012,.012) and s.configure(64,20.,.1) and s.configure(12,.6,.04),"inclusive size limits")
	check(s.advance(DT,PIN,DOWN,SIDE,STILL),"initial pose")
	var before:=s.points.duplicate()
	for dt in [0.,-.01,.101,NAN,INF]:
		check(not s.advance(dt,PIN,DOWN,SIDE,STILL),"reject invalid timestep")
	for args in [[Vector3.INF,DOWN,SIDE,STILL],[PIN,STILL,SIDE,STILL],[PIN,Vector3.INF,SIDE,STILL],
			[PIN,DOWN,DOWN,STILL],[PIN,DOWN,Vector3.INF,STILL],[PIN,DOWN,SIDE,Vector3.INF]]:
		check(not s.advance(DT,args[0],args[1],args[2],args[3]),"reject non-finite or singular frames")
	check(not s.advance(DT,PIN,DOWN,SIDE,STILL,NAN) and not s.advance(DT,PIN,DOWN,SIDE,STILL,0.,INF),"floor and twist")
	for field in ["thickness","turn_rate","compliance","drag"]:
		var saved:float=s.get(field)
		s.set(field,NAN)
		check(not s.advance(DT,PIN,DOWN,SIDE,STILL),"finite "+field)
		s.set(field,saved)
	for r in [-.1,NAN,INF,20.1]:
		check(not s.set_colliders(PIN,PackedVector3Array([PIN]),PackedVector3Array([PIN]),PackedFloat32Array([r])),
			"finite bounded radius")
	check(s.points==before,"invalid inputs leave the current curve intact")
	check(s.advance(DT,PIN,DOWN,SIDE,STILL) and regular(s,PIN),"valid retry")

func _initialize() -> void:
	equilibrium()
	timing()
	floor_contact(false)
	floor_contact(true)
	floor_contact(false,PI*.5)
	capsule(false)
	capsule(true)
	invalid()
	print("DRAPE_STRIP_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
