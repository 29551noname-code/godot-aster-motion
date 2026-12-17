extends RefCounted
## Read posed chains without writing any bone transform. Roles can be mapped
## onto rigs containing extra twist or helper bones between the landmarks.
const Response = preload("response.gd")
const CHAINS := [
	["left_upper_arm", "left_forearm", "left_hand"],
	["right_upper_arm", "right_forearm", "right_hand"],
	["left_thigh", "left_shin", "left_foot"],
	["right_thigh", "right_shin", "right_foot"]
]

var response := Response.new()
var error := ""
var motion := 0.0
var axes := PackedVector3Array()
var _rig: Skeleton3D
var _version := -1
var _chains: Array[Dictionary] = []
var _reference := -1
var _previous := PackedVector3Array()
var _ready_to_diff := false

func _fail(message: String) -> bool:
	error = message
	_rig = null
	_chains.clear()
	return false

func reset() -> void:
	response.reset()
	motion = 0.0
	_ready_to_diff = false
	axes.fill(Vector3.ZERO)

func _usable(t: Transform3D) -> bool:
	return t.is_finite() and absf(t.basis.determinant()) > 1e-10

func _below(child: int, parent: int) -> bool:
	var k := _rig.get_bone_parent(child)
	while k >= 0:
		if k == parent:
			return true
		k = _rig.get_bone_parent(k)
	return false

func _resolve(role: String, mapping: Dictionary) -> int:
	var name = mapping.get(role, role)
	if not (name is String or name is StringName) or String(name).is_empty():
		return -1
	return _rig.find_bone(name)

func bind(target: Skeleton3D, mapping: Dictionary = {}) -> bool:
	reset()
	_rig = target
	error = ""
	_chains.clear()
	if not is_instance_valid(target):
		return _fail("Missing Skeleton3D")
	_version = target.get_version()
	axes.resize(4)
	_previous.resize(12)
	_reference = _resolve("chest", mapping)
	if _reference < 0 and mapping.has("chest"):
		return _fail("Missing chest reference")
	var chest := Basis.IDENTITY
	if _reference >= 0:
		var reference := target.get_bone_global_rest(_reference)
		if not _usable(reference):
			return _fail("Invalid chest transform")
		chest = reference.basis.orthonormalized().transposed()
	var used := {}
	for index in CHAINS.size():
		var ids := PackedInt32Array()
		var explicit := false
		for role in CHAINS[index]:
			explicit = explicit or mapping.has(role)
			var bone := _resolve(role, mapping)
			if bone >= 0:
				if used.has(bone):
					return _fail("Reused joint at " + role)
				used[bone] = true
				ids.append(bone)
		if ids.is_empty() and not explicit:
			continue
		if ids.size() != 3:
			return _fail("Incomplete chain: " + str(CHAINS[index]))
		if not _below(ids[1], ids[0]) or not _below(ids[2], ids[1]):
			return _fail("Incorrect hierarchy: " + str(CHAINS[index]))
		var a := target.get_bone_global_rest(ids[0])
		var b := target.get_bone_global_rest(ids[1])
		var c := target.get_bone_global_rest(ids[2])
		var u := b.origin - a.origin
		var v := c.origin - b.origin
		if not _usable(a) or not _usable(b) or not _usable(c) or minf(u.length(), v.length()) < 0.00001:
			return _fail("Invalid rest chain: " + str(CHAINS[index]))
		var collar := -1
		var offset := Vector3.ZERO
		if index < 2:
			var role := "left_shoulder" if index == 0 else "right_shoulder"
			collar = _resolve(role, mapping)
			if collar < 0 and mapping.has(role):
				return _fail("Missing " + role)
			if collar >= 0:
				if not _below(ids[0], collar):
					return _fail("Invalid " + role)
				var anchor := target.get_bone_global_rest(collar)
				if not _usable(anchor):
					return _fail("Invalid shoulder transform")
				offset = chest * (a.origin - anchor.origin)
		_chains.append({
			"id": index, "bones": ids, "collar": collar, "offset": offset,
			"base": (chest if index < 2 else Basis.IDENTITY) * u.normalized(),
			"neutral": u.angle_to(v), "wrist": b.basis.inverse() * c.basis,
			"fit": clampf(u.length() / (0.27 if index < 2 else 0.39), 0.2, 3.0)
		})
	if _chains.is_empty():
		return _fail("No complete arm or leg found")
	return true

func valid() -> bool:
	return is_instance_valid(_rig) and _rig.get_version() == _version and not _chains.is_empty()

func advance(delta: float, contact := Vector2.ZERO, grip := Vector2.ZERO) -> bool:
	if not valid() or not is_finite(delta) or delta <= 0.0 or not contact.is_finite() or not grip.is_finite():
		reset()
		return false
	response.begin(delta)
	var chest := Basis.IDENTITY
	if _reference >= 0:
		var reference := _rig.get_bone_global_pose(_reference)
		if not _usable(reference):
			reset()
			return false
		chest = reference.basis.orthonormalized().transposed()
	var travel := 0.0
	for chain in _chains:
		var index: int = chain.id
		var side := index % 2
		var ids: PackedInt32Array = chain.bones
		var a := _rig.get_bone_global_pose(ids[0])
		var b := _rig.get_bone_global_pose(ids[1])
		var c := _rig.get_bone_global_pose(ids[2])
		var u := (b.origin - a.origin).normalized()
		var v := (c.origin - b.origin).normalized()
		if not _usable(a) or not _usable(b) or not _usable(c) or u.is_zero_approx() or v.is_zero_approx():
			reset()
			return false
		var k := index * 3
		travel = maxf(travel, maxf(_previous[k].distance_squared_to(a.origin),
			maxf(_previous[k + 1].distance_squared_to(b.origin), _previous[k + 2].distance_squared_to(c.origin))))
		_previous[k] = a.origin
		_previous[k + 1] = b.origin
		_previous[k + 2] = c.origin
		axes[index] = u
		var bend: float = u.angle_to(v) - chain.neutral
		var relative: Basis = (b.basis * chain.wrist).orthonormalized().transposed() * c.basis.orthonormalized()
		var turn := smoothstep(0.02, 0.65, (relative.y - Vector3.UP).length())
		if index < 2:
			var clav := Vector3.ZERO
			if chain.collar >= 0:
				var anchor := _rig.get_bone_global_pose(chain.collar)
				if not _usable(anchor):
					reset()
					return false
				clav = chest * (a.origin - anchor.origin) - chain.offset
			var arm: Vector3 = chest * u - chain.base
			response.arm(side, bend, arm.z, arm.y, Vector2(clav.z, clav.y), turn,
				clampf(grip[side], 0.0, 1.0), chain.fit, a.origin, b.origin, c.origin)
		else:
			response.leg(side, bend, u.z - chain.base.z, turn, clampf(contact[side], 0.0, 1.0),
				chain.fit, a.origin, b.origin, c.origin)
	motion = sqrt(travel) / delta if _ready_to_diff and delta <= 0.108 else 0.0
	_ready_to_diff = true
	return true
