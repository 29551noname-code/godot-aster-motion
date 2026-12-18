extends RefCounted
## A single compliant fingertip constrained to a moving material edge.
## Inputs share a frame, in metres. Feed the new animated pose on every
## step. Apply the returned global rotation about pivot, never accumulate it.
## Use an independent instance per finger. No rig, mesh or actor dependencies.

var clearance := 0.0008
var capture_distance := 0.006
var max_rotation := 0.17
var max_travel := 0.0045
var edge_t := 0.0
var gap := 0.0
var displacement := 0.0
var engaged := false
var contact := Vector3.ZERO

func reset() -> void:
	engaged = false
	edge_t = 0.0
	gap = 0.0
	displacement = 0.0
	contact = Vector3.ZERO

func _project(point: Vector3, a: Vector3, edge: Vector3, inv_sq: float) -> Vector3:
	edge_t = clampf((point - a).dot(edge) * inv_sq, 0.0, 1.0)
	contact = a + edge_t * edge
	var delta := point - contact
	gap = delta.length()
	return delta

func solve(pivot: Vector3, pad: Vector3, a: Vector3, b: Vector3, weight: float, scale: float = 1.0) -> Quaternion:
	reset()
	if not is_finite(weight) or weight <= 0.0 or not is_finite(scale) or scale <= 0.0 \
			or not pivot.is_finite() or not pad.is_finite() or not a.is_finite() or not b.is_finite():
		return Quaternion.IDENTITY
	if not is_finite(clearance) or clearance < 0.0 or not is_finite(capture_distance) \
			or capture_distance <= clearance or not is_finite(max_rotation) or max_rotation <= 0.0 \
			or not is_finite(max_travel) or max_travel <= 0.0:
		return Quaternion.IDENTITY
	var edge := b - a
	var lever := pad - pivot
	var radius := lever.length()
	if edge.length_squared() < 1e-12 * scale * scale or radius < 0.0001 * scale:
		return Quaternion.IDENTITY
	var inv_sq := 1.0 / edge.length_squared()
	var delta := _project(pad, a, edge, inv_sq)
	var reach := capture_distance * scale
	if gap >= reach or gap < 1e-8 * scale:
		return Quaternion.IDENTITY
	# Fade at the edge of the capture band. Bound both swept arc and angle.
	var strength := minf(weight, 1.0) * (1.0 - smoothstep(0.85 * reach, reach, gap))
	var goal := lerpf(gap, clearance * scale, strength)
	var remaining := minf(max_rotation, max_travel * scale / radius)
	var rotation := Quaternion.IDENTITY
	var initial := gap
	var start_normal := delta / gap
	for iteration in 3:
		var residual := gap - goal
		if absf(residual) < 0.00001 * scale or remaining <= 0.0:
			break
		# The derivative of gap with respect to joint rotation is r cross n.
		var arm := rotation * lever
		var axis := arm.cross(delta / gap)
		var slope := axis.length()
		if slope < 0.0001 * scale:
			break
		var step := clampf(-residual / slope, -remaining, remaining)
		var candidate := (Quaternion(axis / slope, step) * rotation).normalized()
		var next := _project(pivot + candidate * lever, a, edge, inv_sq)
		if next.dot(start_normal) <= 0.0 or absf(gap - goal) >= absf(residual):
			_project(pivot + arm, a, edge, inv_sq)
			break
		delta = next
		remaining -= absf(step)
		rotation = candidate
	displacement = initial - gap
	engaged = gap <= clearance * scale + 0.00025 * scale and weight >= 0.95
	return rotation

## Fit two pad samples against a seam. Solve both signed normal constraints
## together and give singular configurations a bounded average translation.
## Remaining error can be handled with the independent joint solves.
static func wrist_offset(first: Vector3, second: Vector3, a: Vector3, b: Vector3,
		margins: Vector2, travel_limit: float, capture: float) -> Vector3:
	if not first.is_finite() or not second.is_finite() or not a.is_finite() or not b.is_finite() \
			or not is_finite(capture) or capture <= 0.0 or not is_finite(travel_limit) or travel_limit <= 0.0 \
			or not margins.is_finite() or margins.x < 0.0 or margins.y < 0.0 or a.is_equal_approx(b):
		return Vector3.ZERO
	var da := first - Geometry3D.get_closest_point_to_segment(first, a, b)
	var db := second - Geometry3D.get_closest_point_to_segment(second, a, b)
	var la := da.length()
	var lb := db.length()
	var distance := maxf(la, lb)
	if distance >= capture or minf(la, lb) <= 1e-8:
		return Vector3.ZERO
	var na := da / la
	var nb := db / lb
	var correlation := clampf(na.dot(nb), -1.0, 1.0)
	var rhs := margins - Vector2(la, lb)
	# Damped least squares in the two-normal subspace.
	var diag := 1.025
	var v := (na * (diag * rhs.x - correlation * rhs.y)
			+ nb * (diag * rhs.y - correlation * rhs.x)) / (diag * diag - correlation * correlation)
	return v.limit_length(travel_limit) * (1.0 - smoothstep(0.8 * capture, capture, distance))
