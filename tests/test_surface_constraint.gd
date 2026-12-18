extends SceneTree
const SurfaceConstraint = preload("res://addons/aster_motion/surface_constraint.gd")
const N = Vector3(0.0, 0.8, 0.6)
const T = Vector3.RIGHT
const GAP = 0.002
const EPS = 2.0e-6
var checks := 0
var failed := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed < 12:
			push_error(msg)

func cleared(c: SurfaceConstraint) -> bool:
	return not c.active and not c.sliding and c.hand_delta == Vector3.ZERO \
			and c.surface_delta == Vector3.ZERO and c.pressure == 0.0 and c.slip == 0.0

func trial(dt: float) -> void:
	var c := SurfaceConstraint.new()
	var s := Vector3(0.1, 0.07, -0.01)
	var point := s + N * GAP
	check(not c.step(dt, point + N * 0.003, s, N, GAP, false), "No free attraction")
	check(not c.step(dt, point + N * 0.03, s, N, GAP, true), "No long reach")
	check(not c.step(dt, point + T * 0.05, s, N, GAP, true), "Off patch")
	check(c.step(dt, point + N * 0.005, s, 2.0*N, GAP, true, 1.0, 3.0, 1.0), "Capture")
	check((c.hand_delta + N * 0.00375).length() < EPS, "Correct towards surface")
	check((c.surface_delta - N * 0.00125).length() < EPS, "Mobile patch response")
	check(c.pressure > 0.0 and c.pressure < 0.1, "Small preload at closure")
	check(c.step(dt, point + N * 0.008, s, N, GAP, true), "Bounded reach")
	check((c.hand_delta - c.surface_delta).length() <= c.max_pull + EPS, "Pull cap")
	check(c.pressure == 0.0 and c.slip == 0.0, "No friction across open gap")
	check(c.step(dt, point - N * 0.025, s, N, GAP, false), "Fast penetration")
	check(absf((c.hand_delta - c.surface_delta).dot(N) - c.max_push) < EPS, "Push cap")
	check(c.pressure == 1.0, "Pressure saturates")
	c.step(dt, point - N * 0.004, s, N, GAP, false, 0.5, 0.0, 1.0)
	check(c.hand_delta == Vector3.ZERO and (c.surface_delta + N * 0.002).length() < EPS, "Pinned hand")
	c.step(dt, point - N * 0.004, s, N, GAP, false, 1.0, 1.0, 0.0)
	check(c.surface_delta == Vector3.ZERO and (c.hand_delta - N * 0.004).length() < EPS, "Pinned surface")
	check(not c.step(dt, point, s, N, GAP, true, 1.0, 0.0, 0.0) and cleared(c), "Immovable pair")
	# Moving material point. Static friction tracks the surface and kinetic
	# slip begins with a large sweep. Reversing the sweep permits re-stick.
	var h := point - N * 0.001
	c.step(dt, h, s, N, GAP, true)
	var travel := T * 0.001
	c.step(dt, h, s + travel, N, GAP, true)
	var corrected := h + c.hand_delta - (s + travel + c.surface_delta)
	check((corrected - N * GAP).length() < EPS, "Matched moving patch")
	check(not c.sliding and c.slip == 0.0, "Static friction")
	check(c.hand_delta.dot(T) > 0.0 and c.surface_delta.dot(T) < 0.0, "Mutual shear")
	var more := T * 0.010
	c.step(dt, h, s + more, N, GAP, true)
	check(c.sliding and c.slip > 0.006, "Slip past friction cone")
	check((c.hand_delta - c.surface_delta).slide(N).length() < 0.0036, "Shear bounded")
	c.step(dt, h, s + more - travel, N, GAP, true)
	check(not c.sliding and c.slip == 0.0, "Re-stick on reversal")
	var shift := Vector3(1, 0.2, 0.5)
	c.step(dt, h + shift, s + more - travel + shift, N, GAP, true)
	check(c.hand_delta.slide(N).length() < EPS and not c.sliding, "Common teleport")
	c.step(dt, h + shift, s + more + shift, N, GAP, true)
	c.step(dt, s + shift - N * GAP, s + more + shift, -N, GAP, true)
	check(c.hand_delta.slide(N).length() < EPS and c.slip == 0.0, "Normal reversal")
	check(not c.step(dt, point, s, N, GAP, true, 0.0) and cleared(c), "Sleep")
	check(c.step(dt, point + T * 0.001, s, N, GAP, true) and c.hand_delta.length() < EPS, "Wake")
	for bad in [0.0, -0.1, 0.25, NAN, INF]:
		c.step(dt, point, s, N, GAP, true)
		check(not c.step(bad, point, s, N, GAP, true) and cleared(c), "Invalid time")
	check(not c.step(dt, point, s, Vector3.ZERO, GAP, true), "Missing normal")
	check(not c.step(dt, point, Vector3.INF, N, GAP, true), "Invalid patch")
	check(not c.step(dt, point, s, N, NAN, true), "Invalid gap")
	check(not c.step(dt, point, s, N, GAP, true, NAN), "Invalid weight")
	c.friction = 0.0
	c.step(dt, point, s, N, GAP, true)
	c.step(dt, point, s + travel, N, GAP, true)
	check(c.hand_delta.slide(N).length() < EPS and not c.sliding, "Frictionless")
	c.reset()
	check(cleared(c), "Manual reset")

func motion(hz: int) -> Vector3:
	var c := SurfaceConstraint.new()
	var dt := 1.0 / hz
	var ticks := hz * 2
	for i in range(ticks + 1):
		var t := float(i) / ticks
		var surface := N * (0.001 * sin(TAU * 3 * t)) + T * (0.0015 * t)
		var hand := N * (GAP - 0.0015) + T * (0.0002 * sin(TAU * t))
		c.step(dt, hand, surface, N, GAP, true, 1.0, 2.0, 1.0)
		var delta := c.hand_delta - c.surface_delta
		check((hand - surface + delta - N*GAP).length() < EPS, "Contact under perturbation")
		check((c.hand_delta + 2.0*c.surface_delta).length() < EPS, "Mobility ratio")
	return c.hand_delta

func _initialize() -> void:
	for hz in [30, 60, 120]:
		trial(1.0 / hz)
	var reference := motion(60)
	check((motion(30) - reference).length() < EPS, "30/60 Hz contact")
	check((motion(120) - reference).length() < EPS, "120/60 Hz contact")
	print("SURFACE_CONSTRAINT ", checks - failed, "/", checks)
	quit(int(failed > 0))
