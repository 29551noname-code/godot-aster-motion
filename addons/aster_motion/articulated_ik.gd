extends "chain_projection.gd"
## Contact IK for one skeleton. The optional base, root and hinge share
## one normal constraint. A pinned chain swivels around its end points.
## All points and rotations use skeleton space, not the node's world space.
const Driver = preload("skeleton_driver.gd")
enum Limb { LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG }
var binding_error := ""
var _binding_id := 0
var _version := -1
var _slots := {}
var swivel_weight := 4.0
var base_weight := 0.055
var hinge_weight := 1.25
var _owner := 0

## Reuse the deformation driver's role map and hierarchy checks once,
## then use bone indices in the inner loop. No retained skeleton reference.
func bind(s: Skeleton3D, roles: Dictionary = {}) -> bool:
	if not _joint.is_empty():
		binding_error = "Restore corrections before rebinding"
		return false
	_slots.clear()
	_binding_id = 0
	var driver := Driver.new()
	if not driver.bind(s, roles):
		binding_error = driver.error
		return false
	for chain in driver._chains:
		var ids: PackedInt32Array = chain.bones
		_slots[chain.id] = PackedInt32Array([chain.collar, ids[0], ids[1], ids[2]])
	_binding_id = s.get_instance_id()
	_version = s.get_version()
	binding_error = ""
	return true

func solve_limb(s: Skeleton3D, controls, limb: Limb, point: Vector3, delta: Vector3,
		distal: bool, pin: bool, max_angle: float) -> bool:
	if not is_instance_valid(s) or _binding_id != s.get_instance_id() or _version != s.get_version() or not _slots.has(limb):
		last_angle = 0.0
		return false
	var ids: PackedInt32Array = _slots[limb]
	return solve(s, controls, ids[0], ids[1], ids[2], ids[3], point, delta, distal, pin, max_angle)

func restore(s: Skeleton3D, controls):
	if _owner != 0 and s.get_instance_id() != _owner:
		return
	super.restore(s, controls)
	last_angle = 0.0
	_owner = 0

func _below(s: Skeleton3D, child: int, ancestor: int) -> bool:
	while child >= 0:
		child = s.get_bone_parent(child)
		if child == ancestor:
			return true
	return false

func _turn(s: Skeleton3D, controls, id: int, omega: Vector3, scale: float):
	var rad := omega.length()
	if rad < 1.0e-9:
		return
	var p := s.get_bone_parent(id)
	var frame := s.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
	var rotation := Quaternion(frame.transposed() * (omega / rad), scale * rad)
	_write(s, controls, id, (rotation * s.get_bone_pose_rotation(id)).normalized())

## Pass -1 for no base. distal means the point belongs to the second
## segment. controls is the caller's bone-indexed local rotation buffer.
func solve(s: Skeleton3D, controls, base: int, root: int, mid: int, tip: int,
		point: Vector3, delta: Vector3, distal: bool, pin: bool, max_angle: float) -> bool:
	last_angle = 0.0
	if not is_instance_valid(s) or not point.is_finite() or not delta.is_finite():
		return false
	if (_owner != 0 and _owner != s.get_instance_id()) or not is_finite(max_angle) or max_angle <= 0.0:
		return false
	var n := s.get_bone_count()
	if base < -1 or mini(root, mini(mid, tip)) < 0 or maxi(maxi(root, mid), maxi(base, tip)) >= n:
		return false
	if controls.size() < n or not _below(s, tip, mid) or not _below(s, mid, root):
		return false
	if base >= 0 and not _below(s, root, base):
		return false
	var a := s.get_bone_global_pose(root).origin
	var b := s.get_bone_global_pose(mid).origin
	var end := s.get_bone_global_pose(tip)
	var u := b - a
	var v := end.origin - b
	var dist := delta.length()
	if minf(u.length_squared(), v.length_squared()) < 1.0e-10 or dist < 1.0e-7:
		return false
	var line := (end.origin - a).normalized()
	var normal := delta / dist
	var j := (point - a).cross(normal)
	var spin := line * j.dot(line)
	var shoulder := spin if pin else j + maxf(0.0, swivel_weight) * spin
	var hinge := Vector3.ZERO
	var collar := Vector3.ZERO
	var denom := j.dot(shoulder)
	if not pin and distal:
		var axis := u.cross(v)
		if axis.length_squared() > 1.0e-5 * u.length_squared() * v.length_squared():
			axis = axis.normalized()
			var h := (point - b).cross(normal)
			hinge = axis * h.dot(axis) * maxf(0.0, hinge_weight)
			denom += h.dot(hinge)
	if not pin and base >= 0:
		var k := (point - s.get_bone_global_pose(base).origin).cross(normal)
		collar = k * maxf(0.0, base_weight)
		denom += k.dot(collar)
	# Damping scales with limb length and limits motion near singularities.
	var longest := maxf(shoulder.length(), maxf(hinge.length(), collar.length()))
	if longest < 1.0e-8 or not is_finite(longest):
		return false
	var damping := 0.002 * (u + v).length_squared() + 0.0005 * (u.length_squared() + v.length_squared())
	var scale := minf(dist / (denom + damping), max_angle / longest)
	if not is_finite(scale) or scale * longest < 0.00004:
		return false
	_owner = s.get_instance_id()
	if base >= 0:
		_turn(s, controls, base, collar, scale)
	_turn(s, controls, root, shoulder, scale)
	_turn(s, controls, mid, hinge, scale)
	var parent := s.get_bone_global_pose(s.get_bone_parent(tip)).basis.orthonormalized()
	var local := parent.transposed() * end.basis.orthonormalized()
	_write(s, controls, tip, local.get_rotation_quaternion().normalized())
	last_angle = longest * scale
	count += 1
	peak = maxf(peak, last_angle)
	return true
