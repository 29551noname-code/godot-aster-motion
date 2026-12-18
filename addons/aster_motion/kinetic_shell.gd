extends RefCounted
## Outer contact for an open draped surface sampled on the ray of the
## approaching limb. Rings are expressed in a common local Y-up frame.
## Only use on the outside of a garment. A leg inside uses the opposite
## material constraint in the cloth solver. Leave anchored grasps alone.
var normal := Vector3.ZERO
var point := Vector3.ZERO
var gap := INF
var valid := false

## Interpolate two samples from adjacent garment rings. For an interior
## point keep a signed gap, so a fast gesture cannot tunnel to the back
## side and pull the surface inside-out. The two open ends are rounded.
func project(at: Vector3, radius: float, above: Vector3, below: Vector3,
		direction: Vector3 = Vector3.ZERO, allowance := 0.) -> Vector3:
	valid = false
	gap = INF
	normal = Vector3.ZERO
	point = Vector3.ZERO
	if not at.is_finite() or not above.is_finite() or not below.is_finite() or not direction.is_finite() \
			or not is_finite(radius + allowance) or radius <= 0. or allowance < 0. or above.y - below.y <= 0.0001:
		return Vector3.ZERO
	var radial := direction if not direction.is_zero_approx() else at
	radial.y = 0.0
	if radial.length_squared() < 1.e-10:
		return Vector3.ZERO
	radial = radial.normalized()
	var top := Vector2(above.dot(radial), above.y)
	var bottom := Vector2(below.dot(radial), below.y)
	var p := Vector2(at.dot(radial), at.y)
	var edge := bottom - top
	var t := clampf((p - top).dot(edge) / edge.length_squared(), 0., 1.)
	var closest := top + edge * t
	var delta := p - closest
	var n := Vector2(-edge.y, edge.x).normalized()
	point = radial * closest.x + Vector3.UP * closest.y
	# Ends genuinely above or below an open edge can round over it.
	# A lateral point behind the slope keeps a consistent exit side.
	if (p.y >= top.y or p.y <= bottom.y) and delta.length_squared() > 1.e-12:
		n = delta.normalized()
		if n.x < 0.0:
			n = Vector2.UP if p.y >= top.y else Vector2.DOWN
	normal = radial * n.x + Vector3.UP * n.y
	gap = n.dot(delta) - radius
	valid = true
	return normal * maxf(0., -gap - allowance)
