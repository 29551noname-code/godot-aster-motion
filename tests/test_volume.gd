extends SceneTree

const Patch = preload("res://addons/aster_motion/volume_patch.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	for axis in [Vector3(0.0, -4.0, 1.0), Vector3.BACK, Vector3.FORWARD, Vector3(3.0, 2.0, -7.0)]:
		_check_patch(axis, 42)
	for bad in [Vector3.ZERO, Vector3(NAN, 0, 0)]:
		check(Patch.build(Vector3.ZERO, bad, 0.2, 0.1).is_empty(), "Invalid direction")
	for radius in [0.0, -1.0, INF, NAN]:
		check(Patch.build(Vector3.ZERO, Vector3.UP, 0.2, radius).is_empty(), "Invalid radius")
	check(Patch.build(Vector3.ZERO, Vector3.UP, 0.2, 0.1, -1).is_empty(), "Invalid base")
	check(Patch.measure([], [], 0, Basis.IDENTITY, 1.0, 1.0) == Vector4.ZERO, "Missing data")
	print("VOLUME ", checks - failed, "/", checks)
	quit(1 if failed else 0)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func _check_patch(axis: Vector3, first: int) -> void:
	var center := Vector3(1.0, 2.0, 0.3)
	var data := Patch.build(center, axis, 0.2, 0.1, first)
	check(not data.is_empty(), "Cage construction")
	if data.is_empty():
		return
	var p: PackedVector3Array = data.points
	var e: PackedInt32Array = data.edges
	var c: PackedInt32Array = data.cells
	check(p.size() == 6 and e.size() == 24 and c.size() == 16, "Counts")
	check(p[0].is_equal_approx(center - axis.normalized() * 0.2), "Proximal anchor")
	check(p[1].is_equal_approx(center + axis.normalized() * 0.2), "Distal anchor")
	var seen := {}
	for i in range(0, 24, 2):
		var a := e[i] - first
		var b := e[i + 1] - first
		var edge := Vector2i(mini(a, b), maxi(a, b))
		check(edge.x >= 0 and edge.x < edge.y and edge.y < 6 and edge.y >= 2 and not seen.has(edge), "Unique edge")
		seen[edge] = true
	var volume := 0.0
	for i in range(0, 16, 4):
		var j := c[i + 2] - first
		var k := c[i + 3] - first
		check(c[i] == first and c[i + 1] == first + 1 and j >= 2 and k >= 2, "Cell indices")
		check(seen.has(Vector2i(mini(j, k), maxi(j, k))), "Ring edge")
		var signed_volume := (p[1] - p[0]).dot((p[j] - p[0]).cross(p[k] - p[0])) / 6.0
		check(signed_volume > 0.0, "Consistent winding")
		volume += signed_volume
	check(absf(volume - 4.0 * 0.2 * 0.1 * 0.1 / 3.0) < 1e-7, "Combined volume")
	var basis := Basis(Vector3.UP, 0.8).scaled(Vector3.ONE * 1.2)
	var shift := Vector3(0.001, 0.002, -0.003)
	var start := PackedVector3Array()
	var result := PackedVector3Array()
	start.resize(first)
	result.resize(first)
	for i in 6:
		var inward := (center - p[i]).normalized() * 0.002 if i >= 2 else Vector3.ZERO
		start.append(basis * p[i])
		result.append(basis * (p[i] + inward + shift))
	var measured := Patch.measure(start, result, first, basis.inverse(), 0.01, 0.01)
	check((measured - Vector4(shift.x, shift.y, shift.z, -0.002)).length() < 1e-6, "Translation and compression")
	var capped := Patch.measure(start, result, first, basis.inverse(), 0.001, 0.001)
	check(absf(Vector3(capped.x, capped.y, capped.z).length() - 0.001) < 1e-6, "Cap shift")
	check(is_equal_approx(capped.w, -0.001), "Cap compression")
