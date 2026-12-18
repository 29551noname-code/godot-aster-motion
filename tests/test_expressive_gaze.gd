extends SceneTree
const Gaze = preload("res://addons/aster_motion/expressive_gaze.gd")
var total := 0
var failed := 0

func check(ok: bool, hint: String) -> void:
	total += 1
	if not ok:
		failed += 1
		if failed < 8:push_error(hint)

func pose(g, t: float) -> void:
	var aim := Vector2(0.094, 0.027) * Gaze.glance(t, .35, .12, .30, .21)
	var head := Vector2(0.067, 0.015) * Gaze.glance(t, .49, .18, .25, .24)
	g.sample(t, aim, head, 0.66, 0.15, 0.14, 0.0, 1.0)

func _initialize() -> void:
	var g := Gaze.new()
	var other := Gaze.new()
	check(Gaze.ramp(.2,.3,.2) == 0.0 and Gaze.ramp(.5,.3,.2) == 1.0, "endpoints")
	check(Gaze.glance(.49,.2,.1,.2,.17) == 1.0 and Gaze.glance(.71,.2,.1,.2,.17)==0.0, "held and released")
	check(Gaze.glance(.49,.2,.1,-.1,.17)==0.0 and Gaze.glance(.49,.2,.1,.2,NAN)==0.0, "invalid event")
	check(g.sample(0.,Vector2(.1,.06),Vector2(.06,.02),.2,.0,.0,.0,.0) and g.gaze.distance_to(Vector2(.04,.04))<.00001,"fixation")
	check(g.sample(.7,Vector2.ZERO,Vector2.ZERO,.0,.0,.0,1.) and g.gaze==Vector2.ZERO,"blink hides drift")
	g.sample(.2,Vector2(.0,.1),Vector2.ZERO,.5,.0,.0,.0,.0)
	var high := g.lids
	g.sample(.2,Vector2(.0,-.1),Vector2.ZERO,.5,.0,.0,.0,.0)
	check(g.lids < high, "lid follows gaze")
	var prior := Vector3(g.brow,g.pupil,g.corner)
	g.sample(.2,Vector2.ZERO,Vector2.ZERO,.5,.0,.59)
	check(g.brow<prior.x and g.pupil<prior.y and g.corner>prior.z and g.cheek>.10,"smile softens frown")
	check(other.gaze == Vector2.ZERO and other.cheek == 0.0, "per actor")
	check(not g.sample(.1,Vector2.INF,Vector2.ZERO,.1,.3,.1) and g.gaze==Vector2.ZERO and g.pupil==.0,"invalid input")
	check(not g.sample(.1,Vector2.ZERO,Vector2.ZERO,.1,NAN,.1),"invalid channel")
	pose(g,.46)
	check(g.gaze.x>.083,"eyes precede head")
	pose(g,.70)
	check(g.gaze.x>.014 and g.gaze.x<.042,"head catches up")
	for i in 25:
		var t := i * .73
		check(Gaze.drift(t-.00001).distance_to(Gaze.drift(t+.00001))<.00001, "no step on clock boundary")
	var sampled := PackedVector2Array()
	for hz: int in [30,60,120]:
		var last := Vector2.ZERO
		for i in (hz * 4):
			var t := float(i) / hz
			pose(g,t)
			if hz==30:
				sampled.append(g.gaze)
			elif i % (hz / 30) == 0:
				check(g.gaze.distance_to(sampled[i * 30 / hz])<.00001, "common timestamp")
			check((g.gaze-last).length() * hz < 1.85, "bounded eye speed")
			last = g.gaze
			other.sample(t,Vector2(-2.,2.),Vector2.ZERO,2.,-3.,5.)
			check(other.gaze==Vector2(-.20,.15) and absf(other.lids)<=1.0 and other.pupil>=.0 and other.corner<=1.0,"saturation")
			check(absf(g.gaze.x)<.12 and absf(g.gaze.y)<.05,"local gaze")
		for k in range(117,0,-13):
			pose(g,float(k)/30.)
			check(g.gaze.distance_to(sampled[k])<.00001,"seek")
	print("EXPRESSIVE_GAZE ",total-failed,"/",total)
	quit(int(failed>0))
