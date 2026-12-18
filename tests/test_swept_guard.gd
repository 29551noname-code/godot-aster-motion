extends SceneTree
const Guard = preload("res://addons/aster_motion/swept_guard.gd")
const Z := Vector3.ZERO
const X := Vector3.RIGHT
const Y := Vector3.UP
const E := .000006
var checks := 0
var failed := 0
var rng := RandomNumberGenerator.new()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 12:push_error(msg)

func gaps() -> void:
	check(absf(Guard.gap(Z,X,.02,Y,Y+X,.04)-.94) < E, "Parallel distance")
	check(absf(Guard.gap(Z,X,.02,Y,-Y,.04)+.06) < E, "Endpoint intersection")
	check(absf(Guard.gap(-X,X,.02,Y,-Y,.04)+.06) < E, "Interior intersection")
	check(absf(Guard.gap(-X,X,.03,Y,Y,.03)-.94) < E, "Sphere and link")
	check(absf(Guard.gap(Z,Z,.01,X,X,.05)-.94) < E, "Two spheres")
	check(absf(Guard.gap(-X*.0009,X*.0002,.00001,Y*.0004,-Y*.0008,.00002)+.00003) < 1.e-7, "Tiny links")
	check(Guard.gap(-X,X,.01,Vector3(-1.,-.0001,.08),Vector3(1.,.0001,.08),.03) > .03999, "Almost parallel")
	check(Guard.gap(Z,X,-.01,Y,Y,.02) == -INF, "Negative radius is invalid")
	check(Guard.gap(Z,X,.01,Vector3.INF,Y,.02) == -INF, "Invalid position")

func direct(scale: float, mirror: float) -> void:
	var g := Guard.new()
	var k := scale * mirror
	var y := .12*Y*scale
	var r := .022*scale
	var s := .046*scale
	var skin := .002*scale
	var l := X*(-1.23*k)
	var h := X*(.91*k)
	check(g.cast(l-y,l+y,h-y,h+y,r,-2.*y,2.*y,-2.*y,2.*y,s,skin),"Through entire obstacle")
	check(g.valid and not g.exhausted and g.iterations<4,"Simple efficient cast")
	check(absf(g.safe_fraction - (1.23-.07)/2.14) < E, "Hit fraction")
	check(absf(g.start_gap-1.162*scale)<E and absf(g.end_gap-.842*scale)<E,"Unpadded endpoint gaps")
	check((g.normal+mirror*X).length()<E,"Normal toward moving limb")
	check((g.point_a-g.point_b+.07*k*X).length()<E,"Medial witnesses")
	check(g.delta_b==Z and (g.delta_a+.98*k*X).length()<E,"Whole pass-through corrected")
	var corrected := h+g.delta_a
	check(not g.cast(l-y,l+y,corrected-y,corrected+y,r,-2.*y,2.*y,-2.*y,2.*y,s,skin),"Slide replay")
	check(g.valid and g.safe_fraction==1. and g.normal==Z and g.delta_a==Z,"Clear has no stale contact")
	# Segment endpoints are both clear. Its interior rotates across a sphere.
	var pivot := -.34*k*X
	var src := .44*k*X+.30*scale*Y
	var dst := .44*k*X-.30*scale*Y
	check(g.cast(pivot,src,pivot,dst,r,Z,Z,Z,Z,s,skin),"Rotating segment interior")
	var height := .07*.78/sqrt(.34*.34-.07*.07)
	check(absf(g.safe_fraction-(.3-height)/.6)<.00002,"Interior first hit")
	check(not g.exhausted and absf(g.normal.length()-1.)<E,"Unit normal")
	check(absf(g.point_a.distance_to(g.point_b)-.07*scale)<E,"Witness distance")
	var t := g.safe_fraction
	var wave := Vector3(.35,-.71,.17)*scale
	check(g.cast(Z,Z,wave,wave,s,src,pivot,dst+wave,pivot+wave,r,skin,1.,3.),"Swap and translate")
	check(absf(g.safe_fraction-t)<E,"Common motion cancels")
	check((g.delta_a*3.+g.delta_b).length()<E,"Relative mobility")
	check(g.cast(-X*scale,-X*scale,X*scale,X*scale,r,Z,Z,Z,Z,s,skin,.0,.0) and g.delta_a==Z and g.delta_b==Z,"Pinned fallback")
	# Adjacent links have different radii. Only the thicker base should block.
	var local := Y*.043*scale
	var near := X*.50*scale
	check(not g.cast(local-near,local-near,local+near,local+near,.008*scale,Z,Z,Z,Z,r),"Small distal radius")
	check(g.cast(local-near,local-near,local+near,local+near,.029*scale,Z,Z,Z,Z,r),"Larger root radius")
	var offset := .07*scale*Y
	check(not g.cast(offset-near,offset-near,offset+near,offset+near,r,Z,Z,Z,Z,s,skin),"Exact grazing arc")
	check(not g.exhausted,"Grazing converged")
	offset -= Y*(.00020*scale)
	check(g.cast(offset-near,offset-near,offset+near,offset+near,r,Z,Z,Z,Z,s,skin),"Shallow graze")
	check(g.safe_fraction>.48 and g.safe_fraction<.5 and not g.exhausted,"Grazing time")
	check(g.delta_a.dot(g.normal)>.0 and g.delta_a.cross(g.normal).length()<E,"No tangential impulse")

func initial() -> void:
	var g := Guard.new()
	var r := .032
	var l := .042
	var span := X*.14
	for start: float in [.074,.0745,.063,.024,.00004]:
		var y := start*Y
		check(not g.cast(y-span,y+span,y-span+X,y+span+X,r,-span,span,-span,span,l,.002),"Free tangential motion")
		check(not g.cast(y-span,y+span,y-span+Y,y+span+Y,r,-span,span,-span,span,l,.002),"Free separation")
		check(not g.cast(y,y,y,y,r,Z,Z,Z,Z,l,.002) and g.delta_a==Z,"No startup push")
		check(g.cast(y,y,y-Y*.3,y-Y*.3,r,Z,Z,Z,Z,l,.002),"Cannot deepen")
		check(g.safe_fraction<E and absf(g.delta_a.y-.3)<E,"No artificial rebound")
		check(not g.cast(y,y,y+X*.1,y+X*.1,r,Z,Z,Z,Z,l,.002),"Tangential release")
	check(not g.cast(Z,Z,X,X,r,Z,Z,Z,Z,l),"Coincident separation")
	check(g.cast(-X,-X,Y*.25,Y*.25,.08,X,X,-Y*.25,-Y*.25,.45,.002,1.,1.),"Both moving")
	check((g.delta_a+g.delta_b).length()<E,"Symmetric correction")
	check(not g.cast(-X,-X,Y*.25+g.delta_a,Y*.25+g.delta_a,.08,X,X,-Y*.25+g.delta_b,-Y*.25+g.delta_b,.45,.002,1.,1.),"Replay after symmetric slide")

func rates() -> void:
	for hz: int in [10,15,24,30,60,90,120]:
		var g := Guard.new()
		var start := -X*.683
		var stop := X*.917
		var t := .0
		var elapsed := .0
		var length := .103
		while t<1.:
			var next := minf(1.,t+1./(hz*length))
			var a := start.lerp(stop,t)
			var b := start.lerp(stop,next)
			var u := Y*.021
			if g.cast(a-u,a+u,b-u,b+u,.007,Z,Z,Z,Z,.003):
				elapsed = lerpf(t,next,g.safe_fraction)
				break
			t = next
		check(absf(elapsed-(.683-.010)/1.60)<E,"Fast narrow crossing at %d Hz"%hz)

# An upper limb is represented by adjacent, differently sized links.
# A later pair must not override an earlier blocking fraction.
func pose_limit() -> void:
	var g := Guard.new()
	var start := -X*.46
	var finish := X*.38
	var accepted := 1.
	var links := PackedVector3Array([-Y*.15,Y*.06,Y*.13,Y*.30])
	var radii := PackedFloat32Array([.041,.030,.015])
	for j in radii.size():
		var a := links[j]
		var b := links[j+1]
		if g.cast(a+start,b+start,a+finish,b+finish,radii[j],Z,Z,Z,Z,.048,.002):
			accepted = minf(accepted,g.safe_fraction)
	check(absf(accepted-(.46-.091)/.84)<E,"Earliest body contact")
	var goal := start.lerp(finish,accepted)
	for j in radii.size():
		var a := links[j]
		var b := links[j+1]
		check(not g.cast(a+start,b+start,a+goal,b+goal,radii[j],Z,Z,Z,Z,.048,.002),"Fallback pose")

func bad_inputs() -> void:
	var c := Guard.new()
	c.max_iterations = 1
	check(c.cast(-X+Y*.18,-X+Y*.18,X+Y*.18,X+Y*.18,.1,Z,Z,Z,Z,.1),"Conservative cap")
	check(c.exhausted and c.safe_fraction<.5,"Budget cap reported")
	c.reset()
	check(not c.valid and not c.exhausted and c.iterations==0 and c.safe_fraction==1. and c.normal==Z and c.delta_a==Z,"Explicit reset")
	check(c.cast(Vector3.INF,X,Z,Z,.1,Y,Y,Z,Z,.1) and not c.valid and c.safe_fraction==.0,"Invalid point")
	check(c.cast(X,X,Z,Z,.1,Y,Y,Z,Z,NAN) and not c.valid,"Invalid radius")
	check(c.cast(X,X,Z,Z,.1,Y,Y,Z,Z,.1,-.001) and not c.valid,"Invalid margin")
	check(c.cast(X,X,Z,Z,.1,Y,Y,Z,Z,.1,.0,-.001) and not c.valid,"Negative mobility")
	check(not c.cast(X,X,X,X,.1,Y,Y,Y,Y,.1) and c.valid and c.safe_fraction==1.,"Recovery")

func rand_vec() -> Vector3:
	return Vector3(rng.randf_range(-.65,.65),rng.randf_range(-.65,.65),rng.randf_range(-.65,.65))

# Independent analytic reference for two moving balls.
func sphere_motion() -> void:
	rng.seed = 84188
	var g := Guard.new()
	var count := 0
	for i in 600:
		var a := rand_vec()
		var b := -a + rand_vec()*.44
		var r := rng.randf_range(.03,.28)
		if a.length()<r+.001:continue
		var v := b-a
		var j := clampf(-v.dot(a)/v.length_squared(),.0,1.)
		var min_d := (a+j*v).length()
		if absf(min_d-r)<.000015:continue
		var hit := g.cast(a,a,b,b,r*.5,Z,Z,Z,Z,r*.5)
		check(g.valid and hit==(min_d<r),"Analytic sweep classification")
		if not hit:continue
		count += 1
		var t := (a.length_squared()-r*r)/(-a.dot(v)+sqrt(maxf(.0,a.dot(v)*a.dot(v)-v.length_squared()*(a.length_squared()-r*r))))
		check(absf(t-g.safe_fraction)<.00004,"Analytic sphere entry")
	check(count>150,"Analytic coverage")

# Dense samples serve as independent witnesses, not as a proof for the sweep.
func segments() -> void:
	rng.seed = 77213
	var g := Guard.new()
	var blocked := 0
	var stops := 0
	var steps := 0
	var max_steps := 0
	var rejected := 0
	for i in 400:
		var a := rand_vec()
		var b := a+rand_vec()
		var x := rand_vec()
		var y := x+rand_vec()
		var c := rand_vec()
		var d := c+rand_vec()
		var w := rand_vec()
		var z := w+rand_vec()
		var r := rng.randf_range(.035,.26)
		var hit := g.cast(a,b,x,y,r*.4,c,d,w,z,r*.6)
		if g.exhausted:stops += 1
		steps += g.iterations
		max_steps = maxi(max_steps,g.iterations)
		var s := g.safe_fraction
		if hit:blocked += 1
		var limit := minf(g.start_gap+r,r)
		var lowest := INF
		var safe := INF
		for j in 129:
			var t := j/128.
			# Include the exact accepted pose in the checks.
			if j>0 and (j-1)/128.<s and s<t:t=s
			var q := Geometry3D.get_closest_points_between_segments(a.lerp(x,t),b.lerp(y,t),c.lerp(w,t),d.lerp(z,t))
			var f := q[0].distance_to(q[1])
			lowest = minf(lowest,f)
			if t<=s:safe = minf(safe,f)
		if hit and lowest>limit+.0005:rejected+=1
		check(g.valid and safe>=limit-.00002,"Accepted interval penetrates in case %d"%i)
		check(hit or lowest>=limit-.00002,"Crossing was missed in case %d"%i)
	print("Segments blocked=",blocked," budget_stops=",stops," possible_false_alarms=",rejected," mean_iterations=",steps/400.," peak=",max_steps)
	check(blocked>80 and blocked<380,"Mixed path coverage")
	check(rejected<=4,"Conservative result should be rare")

func bench() -> void:
	var g := Guard.new()
	var start := Time.get_ticks_usec()
	var n := 0
	var it := 0
	for j in 500:
		for i in 20:
			var a := Y*(.041+i*.007)
			var l := X*(.01+.004*i)
			if g.cast(a-l,a+l,a-l+Y*.01,a+l-Y*.015,.023,Z,X*.17,Z,X*.17,.024):n+=1
			it+=g.iterations
	var us := Time.get_ticks_usec()-start
	check(n>0 and n<10000,"Benchmark coverage")
	print("Synthetic 20-pair batches: 500, us/batch=",us/500.," mean iterations per pair=",it/10000.," blocked=",n)

func rotating_slide() -> void:
	var g := Guard.new()
	for length: float in [.05,.16,.4,.9]:
		var half := X * length
		var high := Y * .08
		var a := high-half
		var b := high+half
		var span := Y * length * .60
		for k:float in [.03,.1,.5,.9,1.4]:
			# One end rotates in, but the contemporaneous lateral
			# shift carries that end away from the obstacle. While
			# the closest point is interior, clearance is
			# (r+.6*k*t*t)/sqrt(1+.36*t*t) >= r if k>=.024.
			var drift := X*k
			var hit := g.cast(a,b,a-drift-span,b-drift+span,.04,Z,Z,Z,Z,.04)
			check(not hit,"Near-contact rotating slide")
		if length>.12:
			for k:float in [.0,.015,.023]:
				var drift := X*k
				var next_a := a-drift-span
				var next_b := b-drift+span
				check(g.cast(a,b,next_a,next_b,.04,Z,Z,Z,Z,.04),"Rotating intrusion")
				check(g.delta_a.length()<.0146,"No far-end kick at initial tangency")
				var delta := g.delta_a
				check(not g.cast(a,b,next_a+delta,next_b+delta,.04,Z,Z,Z,Z,.04),"Rotating correction replay")

# Optional larger randomized run, with a separate sequence and many shapes
# that begin close or inside. Motion may include rotation and both bodies move.
func stress() -> void:
	rng.seed = 29855
	var guard := Guard.new()
	var capped := 0
	var allowed := 0
	var clear_after := 0
	var rechecks := 0
	var worst := .0
	var alarm := 0
	var total := 6000
	for i in total:
		var a := rand_vec()
		var b := a+rand_vec()
		var c := a + .32*rand_vec()
		var d := c+rand_vec()
		var x := a+rand_vec()
		var y := x+(b-a)+rand_vec()*.18
		var w := c+rand_vec()
		var z := w+(d-c)+rand_vec()*.18
		var r := rng.randf_range(.02,.20)
		var hit := guard.cast(a,b,x,y,r*.25,c,d,w,z,r*.75,.002,.72,.28)
		var f := guard.safe_fraction
		var limit := minf(r+.002,guard.start_gap+r)
		if guard.exhausted:capped+=1
		if not hit:allowed+=1
		var low := INF
		for j in 65:
			var t := f*j/64.
			var uv := Geometry3D.get_closest_points_between_segments(a.lerp(x,t),b.lerp(y,t),c.lerp(w,t),d.lerp(z,t))
			low = minf(low,uv[0].distance_to(uv[1]))
		worst = maxf(worst,limit-low)
		check(low>=limit-2.e-5,"Early sweep exit %s, excess %s"%[i,limit-low])
		var dx := guard.delta_a
		var dy := guard.delta_b
		if hit:
			check(dx.is_finite() and dy.is_finite() and absf(guard.normal.length()-1.)<E,"Finite stress response")
			# Verify the requested correction, or fall back to the shorter
			# step. Do not assume correcting one goal cannot affect a pair.
			var still_blocked := guard.cast(a,b,x+dx,y+dx,r*.25,c,d,w+dy,z+dy,r*.75,.002,.72,.28)
			if not still_blocked:clear_after+=1
			else:rechecks+=1
		var flipped := guard.cast(d,c,z,w,r*.75,b,a,y,x,r*.25,.002,.28,.72)
		if flipped != hit or absf(guard.safe_fraction-f)>.002:alarm+=1
	check(capped==0,"Unexpected budget stop in stress fixture")
	check(alarm==0,"Reversed segment mismatch in stress fixture")
	check(clear_after+rechecks+allowed==total and clear_after>1200,"Stress motion coverage")
	print("High motion: ",total,", accepted=",allowed,", stops=",capped,", maximum measured excess (mm)=",worst*1000.,", first slide cleared=",clear_after,", need retest/fallback=",rechecks,", reciprocal deviations=",alarm)

func _initialize() -> void:
	sphere_motion()
	segments()
	bench()
	rotating_slide()
	if "stress" in OS.get_cmdline_user_args():stress()
	gaps()
	for size: float in [.1,.63,1.,1.76,4.]:
		for side: float in [-1.,1.]:
			direct(size,side)
	initial()
	rates()
	pose_limit()
	bad_inputs()
	print("SWEPT_GUARD ",checks-failed,"/",checks)
	quit(int(failed>0))
