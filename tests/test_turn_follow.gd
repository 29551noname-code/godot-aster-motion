extends SceneTree
const TurnFollow = preload("res://addons/aster_motion/turn_follow.gd")
var checks := 0
var failed := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func snapshot(f: RefCounted) -> Vector4:
	return Vector4(f.eyes, f.head, f.thorax, f.wrist_lag)

func clear(f: RefCounted) -> bool:
	return snapshot(f) == Vector4.ZERO and f.arm_brake == 0.0

func _initialize() -> void:
	var reference := sweep(60)
	for rate in [30, 120]:
		var other := sweep(rate)
		check((reference - other).length() < 0.013, "same-time response")
	var f := TurnFollow.new()
	var dt := 1.0 / 60.0
	f.advance(dt, 1.4, 1.0)
	check(clear(f), "seed without motion")
	f.advance(dt, 1.4, 1.0)
	check(clear(f), "blocked heading")
	f.advance(dt, 1.54, 1.0, 0.0)
	check(f.head > 0 and f.eyes > 0 and f.thorax == 0.0 and f.wrist_lag == 0.0 and f.arm_brake == 0.0, "pinned arms")
	f.advance(dt, 1.68, 1.0)
	f.advance(dt, 1.82, 1.0, 0.0)
	check(f.wrist_lag == 0.0 and f.arm_brake == 0.0, "pin on next frame")
	f.advance(dt, 0.0, 1.0)
	check(clear(f), "discontinuity")
	f.advance(dt, PI - 0.06, 1.0)
	f.advance(dt, -PI + 0.06, 1.0)
	check(f.head > 0 and f.eyes > 0 and f.wrist_lag < 0, "wrapped yaw")
	f.advance(dt, -PI + 0.20, -PI)
	check(f.eyes > 0, "physical pivot chooses turn direction")
	f.advance(dt, -PI + 0.05, -1.0)
	check(f.eyes < 0, "reverse gaze")
	f.reset()
	check(clear(f), "reset")
	for args in [Vector4(0,1,1,1),Vector4(-1,1,1,1),Vector4(0.2,1,1,1),Vector4(NAN,1,1,1),Vector4(dt,NAN,1,1),Vector4(dt,1,INF,1),Vector4(dt,1,1,NAN)]:
		f.advance(dt, 0.0, 1.0)
		f.advance(dt, 0.12, 0.9)
		f.advance(args.x, args.y, args.z, args.w)
		check(clear(f), "invalid input")
	print("TurnFollow ", checks - failed, "/", checks)
	quit(1 if failed else 0)

func sweep(hz: int) -> Vector4:
	var positive := TurnFollow.new()
	var negative := TurnFollow.new()
	var dt := 1.0 / hz
	var peak := Vector4.ZERO
	for i in range(hz + 1):
		var yaw := minf(i * dt * 7.5, PI * 0.5)
		var gap := PI * 0.5 - yaw
		positive.advance(dt, yaw, gap)
		negative.advance(dt, -yaw, -gap)
		check(snapshot(positive).is_equal_approx(-snapshot(negative)), "mirrored")
		check(positive.arm_brake == negative.arm_brake and positive.arm_brake >= 0 and positive.arm_brake <= 1.0, "arm blend")
		check(positive.eyes <= 0.158 and positive.head <= 0.252 and positive.thorax <= 0.029 and absf(positive.wrist_lag) < 0.125, "bounds")
		if i == 1:
			check(positive.eyes / 0.157 > positive.head / 0.251 and positive.head / 0.251 > positive.thorax / 0.028, "relative onset")
		if i == hz / 10:
			peak = snapshot(positive)
			check(peak.x > 0.10 and peak.y > 0.18 and peak.z > 0.01 and peak.w < -0.05, "full response")
	check(clear(positive), "settles")
	return peak
