extends RefCounted
## Feasibility pass before two-bone IK. Inputs are in an upright frame in
## metres. Slots are left hip, right hip, left shoulder, right shoulder.
## Active feet have priority over hand reach and a requested pelvis shift.
var offset := Vector3.ZERO
var lean := Vector3.ZERO
var foot_residual := 0.0
var hand_residual := 0.0

func reset() -> void:
	offset = Vector3.ZERO
	lean = Vector3.ZERO
	foot_residual = 0.0
	hand_residual = 0.0

func _limit(v: Vector3, radius: float) -> Vector3:
	return v.limit_length(radius) if radius > 0.0 else Vector3.ZERO

## A hand following a belt or garment translates with the pelvis. Mark it
## in relative_hands, so only the spine can make up any shortfall.
func solve(joints: PackedVector3Array, goals: PackedVector3Array,
		lengths: PackedFloat32Array, weights: Vector4, spine: Vector3,
		request: Vector3, max_shift: float, max_lean: float,
		relative_hands := false) -> bool:
	reset()
	if joints.size() != 4 or goals.size() != 4 or lengths.size() != 4:
		return false
	if not request.is_finite() or not spine.is_finite() or not weights.is_finite() \
			or not is_finite(max_shift) or not is_finite(max_lean) or minf(max_lean, max_shift) < 0.0:
		return false
	for i in 4:
		if weights[i] > 0.0 and (not joints[i].is_finite() or not goals[i].is_finite() \
				or not is_finite(lengths[i]) or lengths[i] <= 0.00001):
			return false
	if weights.x <= 0.0 and weights.y <= 0.0:
		return false
	offset = _limit(request, max_shift)
	var rot := Basis.IDENTITY
	for iteration in 4:
		# Sum both arm residuals before taking a step to avoid side bias.
		var omega := Vector3.ZERO
		var linear := Vector3.ZERO
		var total := 0.0
		for i in range(2, 4):
			if weights[i] <= 0.0:
				continue
			var arm := rot * (joints[i] - spine)
			var d := goals[i] - spine - arm
			if not relative_hands:
				d -= offset
			var distance := d.length()
			if distance <= lengths[i]:
				continue
			var n := d / distance
			var jac := arm.cross(n)
			jac.y = 0.0
			var mobility := 0.0 if relative_hands else 0.034
			var weight := clampf(weights[i], 0.0, 1.0)
			var step := weight * (distance - lengths[i]) / (jac.length_squared() + mobility + 0.0003)
			omega += jac * step
			linear += n * (mobility * step)
			total += weight
		if total > 0.0:
			lean = _limit(lean + omega / maxf(1.0, total), max_lean)
			if lean.length_squared() > 1.0e-12:
				rot = Basis(lean.normalized(), lean.length())
			else:
				rot = Basis.IDENTITY
			offset = _limit(offset + linear / maxf(1.0, total), max_shift)
		# Project onto each support sphere, reversing order on alternate passes.
		var fixed := true
		for k in 2:
			var i := (iteration + k) % 2
			if weights[i] <= 0.0:
				continue
			var delta := goals[i] - joints[i] - offset
			var excess := delta.length() - lengths[i]
			if excess > 0.000001:
				offset = _limit(offset + delta.normalized() * excess, max_shift)
				fixed = false
		if fixed and total == 0.0:
			break
	for i in 4:
		if weights[i] <= 0.0:
			continue
		if i < 2:
			foot_residual = maxf(foot_residual, (joints[i] + offset).distance_to(goals[i]) - lengths[i])
		else:
			var shoulder := spine + rot * (joints[i] - spine)
			if not relative_hands:
				shoulder += offset
			hand_residual = maxf(hand_residual, shoulder.distance_to(goals[i]) - lengths[i])
	return true

## Retime one footstep in a shared frame. Hold the old contact until the
## other foot has reached support. Start and end have zero derivatives.
static func plant(start: Transform3D, end: Transform3D, time: float,
		delay: float, duration: float, clearance: float) -> Transform3D:
	if duration <= 0.0 or time >= delay + duration:
		return end
	if time <= delay:
		return start
	var u := (time - delay) / duration
	var w := u*u*u*(10.0 + u*(-15.0 + 6.0*u))
	var result := start.interpolate_with(end, w)
	result.origin.y += 16.0*u*u*(1.0-u)*(1.0-u)*maxf(clearance,0.0)
	return result

## In the ground plane, take a curved step if the straight path would
## pass over the support foot. The driver applies the returned displacement
## with a zero-ended arc. All inputs must use the same units and frame.
static func swing_clearance(start: Vector3, end: Vector3, support: Vector3,
		radius: float, width: float, height: float) -> Vector3:
	if not start.is_finite() or not end.is_finite() or not support.is_finite() \
			or not is_finite(radius) or radius <= 0.0 or not is_finite(width) or not is_finite(height):
		return Vector3.ZERO
	var line := end - start
	var toward := support - start
	line.y = 0.0
	toward.y = 0.0
	var phase := toward.dot(line) / maxf(1.0e-8, line.length_squared())
	if phase <= 0.0 or phase >= 1.0:
		return Vector3.ZERO
	var nearest := line * phase - toward
	var weight := smoothstep(0.0,0.27,phase) * (1.0-smoothstep(0.76,1.0,phase))
	weight *= 1.0 - smoothstep(0.315 * radius, radius, nearest.length())
	var outward := Vector3(-line.z,0.0,line.x).normalized()
	if outward.dot(nearest) < 0.0:
		outward = -outward
	var arc := (outward + line.normalized() * 0.52).normalized()
	return weight * (arc * maxf(width,0.0) + Vector3.UP * maxf(height,0.0))

## Keep a local point on the sole in place as the ankle changes yaw.
static func keep_pivot(previous: Quaternion, current: Quaternion, point: Vector3, cap: float) -> Vector3:
	if not point.is_finite() or not is_finite(cap) or cap <= 0.0 \
			or not previous.is_normalized() or not current.is_normalized():
		return Vector3.ZERO
	var shift := previous * point - current * point
	shift.y = 0.0
	return shift.limit_length(cap)
