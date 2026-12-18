extends SceneTree
## Synthetic two-piston patch. The second piston moves opposite to the first
## to preserve volume. A moving support shares the imposed displacement.
const Volume = preload("res://addons/aster_motion/patch_volume.gd")
const Pad = preload("res://addons/aster_motion/patch_support.gd")
const ORIGIN = Vector3(.1,.2,-.3)
var checks := 0
var failures := 0

func check(ok:bool, message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func linear(count:int) -> Array:
	var rows:=[]
	for i in count:
		rows.append([0.,1.,0.])
		for j in 3:rows.append([0.,0.,0.])
	return rows

func patch(count:int=2) -> Volume:
	var s:=Volume.new()
	s.configure(9,linear(count),[],[])
	for i in count:s.mobility(i,Vector3.UP*.004,Vector3.ZERO)
	return s

func row(vertex:int=0,column:int=0) -> Array:
	return [vertex,[.1,.2,-.3],[column],[1.]]

func free_pose(s:Volume) -> bool:
	# Each tick starts from fresh input. Contact modifies the solver in place.
	for i in s.count:s.basis[i*4]=Vector3.ZERO
	return s.project()

func envelope() -> void:
	var s:=patch()
	var pad:=Pad.new()
	var entries:=[row(11),[19,[.1,.2,-.3],[4,8],[.75,1.]],row(27,4)]
	check(pad.configure(s,ORIGIN,Vector3.UP,entries),"configure sample rows")
	check(pad.sleeping() and absf(pad.nominal-.2)<1.e-7,"initial plane")
	s.basis[0]=Vector3(.6,.002,.7)
	s.basis[4]=Vector3.UP*.004
	s.basis[8]=Vector3.UP*.003
	check(absf(pad.evaluate()-.206)<1.e-7 and pad.witness==19,"carrier and weighted control determine support")
	s.basis[0].y=.011
	check(absf(pad.evaluate()-.211)<1.e-7 and pad.witness==11,"witness switches to outermost point")
	s.basis[0].y=.004
	s.basis[8]=Vector3.ZERO
	check(absf(pad.evaluate()-.204)<1.e-7 and pad.witness==11,"tie resolves to first entry")
	pad.reset()
	check(pad.witness==-1 and pad.plane==pad.nominal and pad.depth==0.,"reset measurements")

func load_and_release() -> void:
	var s:=patch()
	var pad:=Pad.new()
	check(pad.configure(s,ORIGIN,Vector3.UP,[row()]),"configure contact")
	check(free_pose(s) and pad.advance(1./60.,-.005) and pad.sleeping(),"no force at separation")
	check(pad.compression==0. and pad.deflection==0. and absf(pad.plane-.205)<1.e-7,"open gap")
	var peak:=0.
	var residual:=0.
	var ordering:=true
	var valid:=true
	for tick in 90:
		valid=valid and free_pose(s) and pad.advance(1./60.,.009,.002)
		peak=maxf(peak,pad.compression)
		residual=maxf(residual,absf(s.evaluate(false)))
		ordering=ordering and pad.plane>=pad.support and pad.deflection>=0.
	check(valid and ordering,"one-sided plane remains outside the skin")
	check(residual<1.e-7,"null-space pressure preserves volume")
	# q = .004^2. Null-space mobility is q/2. Compression is
	# .009 * (q/2)/(q/2 + .002^2) = .006 m. The pad absorbs .003 m.
	check(absf(pad.compression-.006)<1.e-6 and absf(pad.deflection-.003)<1.e-6,"analytical displacement sharing")
	check(absf(s.basis[0].y+.006)<1.e-6 and absf(s.basis[4].y-.006)<1.e-6,"opposite translations")
	check(peak>.006 and peak<.008,"bounded elastic overshoot")
	check(free_pose(s) and pad.advance(1./60.,-.02) and pad.compression>.0,"unloading retains a transient")
	for i in 75:
		valid=valid and free_pose(s) and pad.advance(1./60.,-.02)
	check(valid and pad.sleeping() and pad.applied==0. and absf(pad.compression)<1.e-7,"released patch sleeps")
	check(s.basis[0]==Vector3.ZERO and s.basis[4]==Vector3.ZERO,"no residual displacement")
	check(free_pose(s) and pad.advance(.125,.10,0.),"inclusive upper timestep and command")
	check(pad.applied<=.012 and pad.deflection>.08,"overload remains bounded")
	pad.reset()
	check(pad.sleeping() and pad.compression==0. and pad.applied==0.,"reset loaded pad")

func locked() -> void:
	var s:=patch(1)
	var pad:=Pad.new()
	check(pad.configure(s,ORIGIN,Vector3.UP,[row()]),"configure single piston")
	check(free_pose(s) and pad.advance(.02,.007,0.),"incompressible motion remains finite")
	check(absf(pad.deflection-.007)<1.e-7 and pad.compression==0. and pad.sleeping(),"no pressure motion outside the volume null space")

func response(hz:int) -> float:
	var s:=patch()
	var pad:=Pad.new()
	if not pad.configure(s,ORIGIN,Vector3.UP,[row()]):return NAN
	for i in hz/15:
		if not free_pose(s) or not pad.advance(1./hz,.008,.002):return NAN
	return pad.compression

func failed_contact() -> void:
	# V = xy + xz + yz + cxyz has zero gradient at the origin and
	# again at x=y=z=-2/c. A saturated diagonal push reaches the second
	# stationary point with a nonzero volume error. The free pose must
	# remain available when the final constrained projection fails.
	var s:=Volume.new()
	var rows:=[]
	for k in 12:rows.append([0.,0.,0.])
	var coefficient:=2.*sqrt(3.)/.012
	check(s.configure(15,rows,[0,4,14,0,8,13,4,8,12,0,4,8],[1.,-1.,1.,coefficient]),"stationary support profile")
	for k in 3:
		var axis:=Vector3.ZERO
		axis[k]=1.
		s.basis[12+k]=axis
		s.mobility(k,axis*.01,Vector3.ZERO)
	var pad:=Pad.new()
	check(pad.configure(s,Vector3.ZERO,Vector3.ONE.normalized(),[[0,[0.,0.,0.],[0,4,8],[1.,1.,1.]]]),"diagonal support")
	check(s.project(),"free pose at the origin")
	var original:=s.basis.duplicate()
	check(not pad.advance(.08,.02,.0),"reject an unsatisfiable projected contact")
	check(s.basis==original,"failed contact preserves the free solver pose")
	check(pad.sleeping() and pad.applied==0. and absf(s.estimated)<1.e-7,"clear invalid response after rollback")
	check(s.project() and pad.advance(1./60.,-.01),"free motion resumes after a rejected contact")

func invalid() -> void:
	var s:=patch()
	var p:=Pad.new()
	check(is_nan(p.evaluate()) and not p.advance(.01,.0),"unbound contact")
	check(not p.configure(null,ORIGIN,Vector3.UP,[row()]),"missing volume")
	check(not p.configure(s,Vector3.INF,Vector3.UP,[row()]),"invalid origin")
	for n in [Vector3.ZERO,2.*Vector3.UP,Vector3.INF]:
		check(not p.configure(s,ORIGIN,n,[row()]),"require a finite unit normal")
	for bad in [[],[null],[[0]], [row(-1)], [row(1,9)], [[1,[0.,0.,0.],[0],[NAN]]],
			[[1,[0.,0.,0.],[0],[]]], [[1,[0.,0.,0.],[1.25],[1.]]], [[1,[0.,INF,0.],[0],[1.]]]]:
		check(not p.configure(s,ORIGIN,Vector3.UP,bad),"reject malformed samples before binding")
	check(p.configure(s,ORIGIN,Vector3.UP,[row(0),row(1,4)]),"valid retry")
	check(not p.configure(s,ORIGIN,Vector3.UP,[row()]),"reject rebinding")
	for input in [[0.,0.,0.],[-.01,0.,0.],[.126,0.,0.],[NAN,0.,0.],
			[.01,.101,0.],[.01,-.101,0.],[.01,INF,0.],[.01,0.,-.001],[.01,0.,NAN]]:
		check(not p.advance(input[0],input[1],input[2]),"reject invalid contact update")
	s.basis[4]=Vector3(0.,NAN,0.)
	check(is_nan(p.evaluate()) and not p.advance(.01,.002),"a valid row cannot hide a non-finite sample")
	s.reset()
	check(free_pose(s) and p.advance(.01,.0),"finite input after reset")
	# Reconfiguration may change the control count without changing width.
	var new_solver:=patch(1)
	var stale:=Pad.new()
	check(stale.configure(new_solver,ORIGIN,Vector3.UP,[row()]),"bind a shared volume")
	check(new_solver.configure(9,linear(2),[],[]),"replace polynomial with equal width")
	check(is_nan(stale.evaluate()) and not stale.advance(.01,.0),"reject stale contact cache")

func _initialize() -> void:
	envelope()
	load_and_release()
	locked()
	failed_contact()
	var slow:=response(30)
	check(is_finite(slow) and absf(slow-response(60))<1.e-7 and absf(slow-response(120))<1.e-7,
			"same step response over equal physical time")
	invalid()
	print("PATCH_SUPPORT_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
