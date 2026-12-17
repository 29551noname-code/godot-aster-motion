extends SceneTree

const Track = preload("res://addons/aster_motion/phase_track.gd")
const Support = preload("res://addons/aster_motion/foot_support.gd")
const Response = preload("res://addons/aster_motion/response.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	_tracks()
	for fps in [30, 60, 120]:
		_landing(1.0 / fps, fps)
		_inertia(1.0 / fps, fps)
	print("LAYERS ", checks - failures, "/", checks)
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _tracks() -> void:
	var track := Track.new()
	check(track.sample(0.0).is_empty(), "Empty track")
	var original := PackedFloat32Array([0, 2, 4, 6])
	check(track.configure(original, 2), "Read clip")
	original[0] = 333
	check(track.sample(0.25) == PackedFloat32Array([2, 4]), "Interpolate")
	check(track.sample(-0.25) == track.sample(0.25), "Negative phase")
	check(track.sample(1.0) == PackedFloat32Array([0, 2]), "Loop seam")
	check(track.sample(1.0, false) == PackedFloat32Array([4, 6]), "Last frame")
	check(not track.configure([0, 1, 2], 2) and not track.configure([1, 2], 0), "Reject incomplete rows")
	check(not track.configure([NAN, 1], 1) and not track.configure([1, INF], 1), "Reject nonfinite data")
	var out := PackedFloat32Array([10, 10])
	check(track.sample_into(out, 0.25, true, 0.5) and out == PackedFloat32Array([6, 7]), "Blend")
	check(not track.sample_into(out, NAN) and not track.sample_into(out, 0.0, true, INF), "Reject bad phase and blend")
	check(not track.sample_into([1], 0.0) and out == PackedFloat32Array([6, 7]), "No partial writes")

func _landing(dt: float, hz: int) -> void:
	var feet := Support.new()
	feet.advance(dt, Vector2.ONE, 0.8)
	check(feet.support.is_equal_approx(Vector2(0.8, 0.2)), "Double support")
	for i in hz:
		feet.advance(dt, Vector2.ZERO, -1.0, -3.0, 2.0)
	check(feet.support.length() < 1e-5 and feet.strain == Vector4.ZERO, "Unload in flight")
	feet.advance(dt, Vector2(1, 0), -1.0, 0.0, 2.0)
	check(absf(feet.strain.x - 0.174) < 0.001 and feet.strain.y == 0.0, "Left landing at " + str(hz))
	check(feet.strain.z > 0.0 and feet.strain.z < feet.strain.x and feet.strain.w == 0.0, "Delayed strain")
	for i in hz:
		feet.advance(dt, Vector2(1, 0), -1.0, 0.0, 2.0)
	check(feet.strain.length() < 0.0001, "Impact decay")
	feet.advance(dt, Vector2(0, 1), -1.0, 0.0, 0.0)
	check(feet.strain.y > 0.4 and feet.strain.x < 0.0001, "Braking")
	feet.advance(0.3, Vector2.ONE)
	check(feet.strain == Vector4.ZERO, "Resynchronize")
	check(not feet.advance(dt, Vector2(INF, 0)) and feet.support == Vector2.ZERO, "Invalid contact")

func _move(r: RefCounted, dt: float, x: float) -> void:
	r.begin(dt)
	var hip := Vector3(x, 1.0, 0)
	r.leg(0, 0.6, 0.0, 0.0, 0.7, 1.0, hip, hip + Vector3.DOWN * 0.4, hip + Vector3.DOWN * 0.8)

func _inertia(dt: float, hz: int) -> void:
	var r := Response.new()
	for frame in range(hz + 1):
		_move(r, dt, frame * dt)
	check(r.inertia[10].length() < 1e-5, "Constant motion")
	_move(r, dt, 1.0)
	check(r.inertia[10].x > 0.0005 and r.inertia[10].length() <= 0.00401, "Bounded overshoot")
	_move(r, dt, 3.0)
	check(r.inertia[10] == Vector3.ZERO, "Teleport")
	var snapshot := r.snapshot()
	r.reset()
	check(snapshot.muscle[10] > 0.0 and r.muscle[10] == 0.0, "Immutable snapshot")
	_move(r, dt, 0.0)
	_move(r, 0.2, 0.2)
	check(r.inertia[10] == Vector3.ZERO, "Pause")
	r.simulate_inertia = false
	_move(r, dt, 0.22)
	check(r.inertia[10] == Vector3.ZERO and r.compression[10] > 0.0, "External solver override")
