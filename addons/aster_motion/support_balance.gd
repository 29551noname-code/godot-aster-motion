extends RefCounted
## Estimate planted support in a common, upright frame (+Y up, XZ ground).
## Distances are metres. Each footprint is an axis-aligned ellipse. The
## support region is the convex hull of the active ellipses. Works in a
## moving frame as long as its axes do not rotate between samples.
## No skeleton writes. Feed uncorrected poses, then apply a limited part of
## the suggested horizontal shift with the rig's own joint constraints.

var share := Vector2.ZERO  # left, right, sum 1 when supported
var projection := Vector2.ZERO  # predicted horizontal mass centre
var error := Vector2.ZERO  # shift back into the full support region
var shift := Vector2.ZERO  # filtered correction to an inset region
var inset_goal := Vector2.ZERO  # unfiltered, for motion-aware consumers
var velocity := Vector2.ZERO
var _previous := Vector2.ZERO
var _mask := 0

## Relative masses need not sum to 1. Return an invalid sentinel for bad data.
static func center(points: PackedVector3Array, masses: PackedFloat32Array) -> Vector3:
	if points.size() != masses.size():
		return Vector3.INF
	var total := 0.0
	var moment := Vector3.ZERO
	for i in points.size():
		var w := masses[i]
		if not points[i].is_finite() or not is_finite(w) or w < 0.0:
			return Vector3.INF
		total += w
		moment += points[i] * w
	return moment / total if total > 0.0 and moment.is_finite() else Vector3.INF

func reset() -> void:
	share = Vector2.ZERO
	projection = Vector2.ZERO
	error = Vector2.ZERO
	shift = Vector2.ZERO
	inset_goal = Vector2.ZERO
	velocity = Vector2.ZERO
	_previous = Vector2.ZERO
	_mask = 0

## A bounded velocity lookahead, not a physical ground reaction force.
## reserve scales the footprint radii used to anticipate a support loss.
## Return false in flight, on invalid data or when given an empty footprint.
func advance(dt: float, mass: Vector3, left: Vector3, right: Vector3,
		contact: Vector2, radii: Vector2, reserve := 0.55, horizon := 0.12) -> bool:
	if not is_finite(dt) or dt <= 0.0 or not mass.is_finite() or not left.is_finite() \
			or not right.is_finite() or not contact.is_finite() or not radii.is_finite() \
			or minf(radii.x, radii.y) < 0.0001 or not is_finite(reserve) or not is_finite(horizon):
		reset()
		return false
	var feet := int(contact.x > 0.01) + 2 * int(contact.y > 0.01)
	if feet == 0:
		reset()
		return false
	var a := Vector2(left.x, left.z)
	var b := Vector2(right.x, right.z)
	if feet == 1:
		b = a
	elif feet == 2:
		a = b
	var mid := (a + b) * 0.5
	var local := Vector2(mass.x, mass.z) - mid
	var travel := local - _previous
	var fresh := _mask != feet or dt > 0.12 or travel.length() > 3.0 * maxf(radii.x, radii.y)
	_mask = feet
	_previous = local
	velocity = Vector2.ZERO if fresh else velocity.lerp(travel / dt, 1.0 - exp(-dt * 18.0))
	var lead := (velocity * clampf(horizon, 0.0, 0.3)).limit_length(radii.length() * 0.42)
	projection = mid + local + lead
	# Estimate vertical loading along the line between foot centres.
	var span := a - b
	var ratio := 0.5
	if feet != 3:
		ratio = 1.0 if feet == 1 else 0.0
	elif span.length_squared() > 1e-8:
		ratio = clampf(0.5 + (local + lead * 0.5).dot(span) / span.length_squared(), 0.0, 1.0)
	var target := Vector2(ratio, 1.0 - ratio)
	share = target if fresh else share.lerp(target, 1.0 - exp(-dt * 15.0))
	# In scaled coordinates the ellipse is a circle, so projection against
	# its swept line gives an exact inside test even for staggered feet.
	var axis := span / radii
	var v := (local + lead) / radii
	var t := clampf(v.dot(axis) / maxf(1e-8, axis.length_squared()), -0.5, 0.5)
	var outer := v - axis * t
	error = (outer.limit_length(1.0) - outer) * radii
	var inset := (outer.limit_length(clampf(reserve, 0.0, 1.0)) - outer) * radii
	inset_goal = inset
	shift = inset if fresh else shift.lerp(inset, 1.0 - exp(-dt * 12.0))
	return true
