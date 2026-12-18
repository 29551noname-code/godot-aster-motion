extends SceneTree
const Body := preload("res://addons/aster_motion/travel_dynamics.gd")
const Plant := preload("res://addons/aster_motion/travel_foothold.gd")
const Pivot := preload("res://addons/aster_motion/travel_pivot.gd")
var checks := 0
var fails := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		if fails <= 10: push_error(label)

func launch_dir(i: int, hz: int) -> Vector3:
	var f := Body.new()
	var dt := 1.0 / float(hz)
	var dir := Vector3.BACK.rotated(Vector3.UP, (float(i) + 0.01) * PI / 4.0)
	f.advance(dt, Vector3.ZERO, 0.0, Vector3.ZERO, false, 0.0)
	for k in range(1, int(hz / 10.0) + 1):
		f.advance(dt, dir * k * dt * 2.0, 0.0, dir, false, 0.0)
	check(f.sector == i and f.launch > 0.69, "eight-way departure")
	return f.shift

func drop(height: float, hz: int) -> Vector3:
	var f := Body.new()
	var dt := 1.0 / float(hz)
	var t := 0.0
	f.advance(dt, Vector3.UP * height, 0.0, Vector3.ZERO, false, 0.0)
	while true:
		t += dt
		var y := height - 8.4 * t * t
		f.advance(dt, Vector3.UP * maxf(y, 0.0), 0.0, Vector3.ZERO, y > 0.0, -t * 16.8 if y > 0.0 else 0.0)
		if y <= 0.0: break
	var up := 0.0
	var low := 0.0
	var grade := f.landing
	for k in hz:
		f.advance(dt, Vector3.ZERO, 0.0, Vector3.ZERO, false, 0.0)
		up = maxf(up, f.shift.y)
		low = minf(low, f.shift.y)
	check(f.landing == Body.Landing.NONE and f.shift.length() < 0.0001, "release after drop")
	return Vector3(float(grade), -low, up)

func test_gather() -> void:
	check(Plant.approach(0.03, 0.5, 9.81) == Vector2.ZERO, "ascent")
	check(Plant.approach(0.15, -1.9, 0.0) == Vector2.ZERO, "gravity")
	var a := Plant.approach(0.03, -1.9, 16.8)
	var b := Plant.approach(0.15, -7.1, 16.8)
	check(a.x == 1.0 and b.x == 1.0 and a.y < b.y, "approach by impact speed")
	check(Plant.approach(0.65, -1.6, 16.8).x == 0.0, "preserve midair")
	check(Plant.approach(0.156, -0.01, 16.8).x > 0.49, "short drop")
	var feet := [Plant.new(), Plant.new()]
	var mark := Vector3(2.0, 0.107, -5.0)
	var stance := 0
	var crossings := [false, false]
	var peak := 0.0
	var old := [Vector3.ZERO, Vector3.ZERO]
	for j in 61:
		for i in 2:
			var p: RefCounted = feet[i]
			var approach := mark + Vector3(0.0, 0.04, 0.046 if i == 0 else -0.046)
			if j == 0: p.solve(approach, false, true, true, 0.0, 0.8, 1.0, i == 1)
			var to: Vector3 = p.solve(mark, true, false, true, j / 60.0, 0.8, 1.0, i == 1)
			if j == 0: check(is_equal_approx(to.z, approach.z) and to.y == mark.y, "contact stays on last xz")
			if j == 60: check(to == mark and p.planted and not p.active, "neutral")
			if j > 0 and to.y > mark.y + 0.001: crossings[i] = true
			if j > 0: peak = maxf(peak, old[i].distance_to(to))
			if j > 0 and p.planted and j / 60.0 < 0.201:
				check(to == old[i], "no drift under load")
			old[i] = to
		if feet[0].planted or feet[1].planted: stance += 1
	check(stance == 61 and crossings[0] and crossings[1] and peak < 0.011, "staggered transfer")
	var first: RefCounted = feet[0]
	first.solve(mark + Vector3.RIGHT * 0.02, false, true, false, 0.0, 0.0, 1.0, true)
	check(first.solve(mark, true, false, false, 0.0, 0.2, 1.0, true) == mark and not first.active, "step out")
	first.solve(mark + Vector3.RIGHT * 4.0, false, true, false, 0.0, 0.0, 1.0, true)
	check(first.solve(mark, true, false, true, 0.0, 0.2, 1.0, true) == mark, "warp")
	first.solve(mark + Vector3.RIGHT * 0.02, false, true, false, 0.0, 0.0, 1.0, true)
	var ankle := mark + Vector3.RIGHT * 0.03
	check(not first.observe_before_load(ankle + Vector3.LEFT, 1.0), "reject stale sample")
	check(first.observe_before_load(ankle, 1.0), "accept measured ankle")
	check(first.solve(mark, true, false, true, 0.0, 0.2, 1.0, true).is_equal_approx(ankle), "anchor solved pose")
	check(not first.observe_before_load(mark, 1.0), "avoid post contact feedback")
	first.solve(ankle + Vector3.UP * 0.40, false, true, false, 0.0, 0.0, 1.0, true)
	check(first.solve(mark, true, false, true, 0.0, 0.8, 1.0, false, 0.39).is_equal_approx(ankle), "long tick descent")
	first.solve(ankle + Vector3.UP * 0.40, false, true, false, 0.0, 0.0, 1.0, true)
	check(first.solve(mark, true, false, true, 0.0, 0.8, 1.0, false) == mark, "large untracked vertical movement")

func test_pivot() -> void:
	var p := Pivot.new()
	var base := Vector3(0.1, 3.2, -19.2)
	for i in 4:
		var at := base - Vector3.BACK * 0.03 * i
		var v := p.correction(1.0 / 60.0, at, true)
		check((at + v).distance_to(base) < 0.00001, "preserve horizontal anchor")
	var prior := p.offset.length()
	for i in 7:
		var v := p.correction(1.0 / 60.0, base, false)
		check(v.length() <= prior and v.y == 0.0, "swing returns toward author")
		prior = v.length()
	check(p.offset == Vector3.ZERO, "clear by next plant")
	p.correction(0.02, base, true)
	check(p.correction(0.02, base + Vector3(0.04, 0.16, 0), true) == Vector3.ZERO, "new tread")
	check(p.correction(0.02, base + Vector3(0.9, 0.16, 0), true) == Vector3.ZERO, "overreach release")
	for hz in [30, 60, 120]:
		var dt := 1.0 / float(hz)
		var phase := Pivot.touchdown_phase(0.221, 4.94, 2.584, 0.699, dt)
		check(is_equal_approx(phase * 2.584 + dt * 4.94, 0.699 * 0.47), "same touchdown phase")
	check(Pivot.touchdown_phase(0.221, 1.7, 1.36, 0.732, 0.0167) == 0.221, "keep walking phase")
	check(Pivot.touchdown_phase(0.221, 1.7, 0.0, 0.732, 0.0167) == 0.221, "invalid stride")

func test_recovery() -> void:
	var prior := 0.0
	var max_speed := 0.0
	for i in 101:
		var t := float(i) / 100.0
		var at := Pivot.recovery(t)
		check(at >= prior and is_equal_approx(at + Pivot.recovery(1.0-t), 1.0), "smooth recovery")
		max_speed = maxf(max_speed, (at - prior) * 100.0)
		prior = at
	check(max_speed <= 1.334 and prior == 1.0, "bounded peak recovery velocity")
	check(Pivot.recovery(0.001) < 0.00001 and Pivot.recovery(0.999) > 0.99999, "no endpoint kick")

func _initialize() -> void:
	test_recovery()
	test_pivot()
	var reference := []
	for rate in [60, 30, 120]:
		for i in 8:
			var v := launch_dir(i, rate)
			if rate == 60: reference.append(v)
			else: check(reference[i].distance_to(v) < 0.0001, "consistent at equal time")
		var soft := drop(0.14, rate)
		var middle := drop(1.1, rate)
		var high := drop(2.15, rate)
		check(soft.x == Body.Landing.BRUSH and middle.x == Body.Landing.SETTLE and high.x == Body.Landing.BRACE, "height bands")
		check(soft.y < middle.y and middle.y < high.y and high.y < 0.033, "stroke by impact")
		check(soft.z < middle.z and middle.z < high.z, "rebound by impact")
	var f := Body.new()
	var g := Body.new()
	var t := 1.0 / 60.0
	for j in 16:
		var theta := j * 0.075
		f.advance(t, Vector3.RIGHT * j * t * 2.0, theta, Vector3.RIGHT, false, 0.0)
		g.advance(t, Vector3.LEFT * j * t * 2.0, -theta, Vector3.LEFT, false, 0.0)
		check(is_equal_approx(f.gaze.x, -g.gaze.x) and is_equal_approx(f.shift.x, -g.shift.x), "bilateral")
		if j == 1:
			var head := (f.neck.y + f.chest.y) / 0.196
			check(f.gaze.x / 0.148 > head and head > f.chest.y / 0.109, "turn timing")
	for j in 80: f.advance(t, Vector3.RIGHT * 0.5, 1.125, Vector3.ZERO, false, 0.0)
	check(f.shift.length() < 0.0001 and f.chest.length() < 0.0001 and f.gaze.length() < 0.0001, "steady rest")
	f.reset()
	for j in range(1, 26): f.advance(t, Vector3.BACK * j * t * 4.85, 0.0, Vector3.BACK, false, 0.0)
	for j in range(1, 5): f.advance(t, Vector3.BACK * t * (25.0 * 4.85 + j * 1.55), 0.0, Vector3.BACK, false, 0.0)
	check(f.braking > 0.35 and f.chest.x < -0.03, "run to walk")
	check(not f.advance(t, Vector3.RIGHT * 20.0, 0.0, Vector3.ZERO, false, 0.0) and f.shift == Vector3.ZERO, "teleport")
	for value in [0.0, NAN, INF, -0.02, 0.25]:
		check(not f.advance(value, Vector3.ZERO, 0.0, Vector3.ZERO, false, 0.0), "invalid tick")
	check(not f.advance(t, Vector3.INF, 0.0, Vector3.ZERO, false, 0.0), "invalid position")
	check(not f.advance(t, Vector3.ZERO, 0.0, Vector3.ZERO, false, 0.0, 0.0, 0.0), "invalid scale")
	test_gather()
	print("Travel ", checks-fails, "/", checks)
	quit(int(fails > 0))
