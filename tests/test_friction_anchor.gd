extends SceneTree
const Pair = preload("res://addons/aster_motion/contact_pair.gd")
const Anchor = preload("res://addons/aster_motion/friction_anchor.gd")
var checks := 0
var failed := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _initialize() -> void:
	for scale in [0.25, 1.0, 3.0]:
		for hz in [30, 60, 120]:
			trial(scale, 1.0 / hz)
	print("FRICTION ", checks - failed, "/", checks)
	quit(1 if failed else 0)

func trial(scale: float, dt: float) -> void:
	var pair := Pair.new()
	var anchor := Anchor.new()
	var n := Vector3(0.0, 0.8, 0.6)
	var t := Vector3.RIGHT
	var base := Vector3(0.01, -0.015, 0.003) * scale
	for i in 20:
		pair.solve(dt, Vector3.ZERO, n, 1.0, 0.002, 0.00176)
	check(pair.latched and pair.pressure > 0.0, "Normal preload")
	check(anchor.solve(dt, base, n, pair, scale).is_zero_approx(), "No initial impulse")
	var small := t * 0.0009 * scale
	var stick := anchor.solve(dt, base + small + n * 0.001 * scale, n, pair, scale)
	check((stick + small).length() < 1e-7 * scale and not anchor.sliding, "Static correction")
	check(absf(stick.dot(n)) < 1e-7 * scale, "Pure tangent")
	var far := base + t * 0.009 * scale
	var slide := anchor.solve(dt, far, n, pair, scale)
	check(anchor.sliding and anchor.slip > 0.0, "Slip outside cone")
	check(slide.dot(t) < 0.0 and slide.length() <= scale * anchor.max_shear, "Bounded friction")
	anchor.solve(dt, far - t * 0.0005 * scale, n, pair, scale)
	check(not anchor.sliding and anchor.slip == 0.0, "Re-stick on reversal")
	pair.solve(dt, Vector3.ZERO, n, 0.0, 0.022, 0.01)
	check(anchor.solve(dt, far, n, pair, scale) == Vector3.ZERO and not anchor.latched, "Release")
	pair.solve(dt, Vector3.ZERO, n, 1.0, 0.00018, 0.0)
	check(anchor.solve(dt, far, n, pair, scale) == Vector3.ZERO and anchor.latched, "Clean re-contact")
	check(anchor.solve(dt, base, -n, pair, scale) == Vector3.ZERO, "New contact normal")
	check(anchor.solve(dt, base + t * scale, n, pair, scale) == Vector3.ZERO, "Teleport")
	for bad in [0.0, -1.0, NAN, INF]:
		check(anchor.solve(dt, base, n, pair, bad) == Vector3.ZERO and not anchor.latched, "Invalid scale")
		check(anchor.solve(bad, base, n, pair, scale) == Vector3.ZERO and not anchor.latched, "Invalid time")
	check(anchor.solve(dt, Vector3.INF, n, pair) == Vector3.ZERO, "Invalid offset")
	check(anchor.solve(dt, base, Vector3.ZERO, pair) == Vector3.ZERO, "Missing normal")
