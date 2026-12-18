extends SceneTree
const Clock = preload("res://addons/aster_motion/phrase_clock.gd")
var failed := 0
var checks := 0

func check(ok: bool, msg: String):
	checks += 1
	if not ok:
		failed += 1
		push_error(msg)

func _initialize():
	const P = 1.5
	for skew in [-1.0, -.12, .0, .15, 1.0]:
		var prev := Clock.phase(-P, P, skew)
		for i in range(-119,121):
			var t := float(i) * P / 120.0
			var x := Clock.phase(t, P, skew)
			check(x > prev, "phase must move forwards")
			check(absf(Clock.phase(t + P, P, skew) - x - TAU) < 1e-6, "cycle length")
			prev = x
		var h := 0.00001
		check(absf((Clock.phase(h, P, skew) + Clock.phase(-h, P, skew)) / h) < .001, "continuous slope")
	check(Clock.phase(NAN, P) == 0.0 and Clock.phase(0.2, 0.0) == 0.0, "invalid phase")
	check(Clock.envelope(0, 0, .3, .6, 1) == .0, "start")
	check(Clock.envelope(.3, 0, .3, .6, 1) == 1., "attack")
	check(Clock.envelope(.6, 0, .3, .6, 1) == 1., "hold")
	check(Clock.envelope(1, 0, .3, .6, 1) == .0, "exit")
	check(Clock.envelope(.3, 0, .5, .2, 1) == .0, "unordered")
	var target := Vector3(.13, .0, -.01)
	check(Clock.plant_offset(-1, target, .03) == Vector3.ZERO, "start plant")
	check(Clock.plant_offset(1.1, target, .03) == target, "end plant")
	check(Clock.plant_offset(.5, target, .03).is_equal_approx(target*.5 + Vector3.UP*.03), "apex")
	check(Clock.plant_offset(.5, target, -.03).y == .0, "non-negative lift")
	print("PHRASE TEST ", checks, " checks, ", failed, " failures")
	quit(int(failed > 0))
