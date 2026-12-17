extends RefCounted
## A two-anchor, four-node cage for an external constraint solver.
## Points are local. Edge and tetrahedron indices include the caller's offset.

static func build(center: Vector3, axis: Vector3, half_length: float, radius: float,
		first: int = 0) -> Dictionary:
	if not center.is_finite() or not axis.is_finite() or axis.is_zero_approx():
		return {}
	if not is_finite(half_length) or not is_finite(radius) or minf(half_length, radius) <= 0.0:
		return {}
	if first < 0 or first > 2147483642:
		return {}
	var direction := axis.normalized()
	var up := Vector3.BACK if absf(direction.z) < 0.9999 else Vector3.UP
	var lateral := direction.cross(up).normalized()
	var forward := direction.cross(lateral).normalized()
	var points := PackedVector3Array([
		center - direction * half_length, center + direction * half_length,
		center + lateral * radius, center + forward * radius,
		center - lateral * radius, center - forward * radius
	])
	var edges := PackedInt32Array()
	var cells := PackedInt32Array()
	for i in 4:
		var a := 2 + i
		var b := 2 + (i + 1) % 4
		var triple := (points[1] - points[0]).dot((points[a] - points[0]).cross(points[b] - points[0]))
		if not is_finite(triple) or triple <= 0.0:
			return {}
		edges.append_array(PackedInt32Array([first + a, first, first + a, first + 1, first + a, first + b]))
		cells.append_array(PackedInt32Array([first, first + 1, first + a, first + b]))
	return {"points": points, "edges": edges, "cells": cells}

## Return rig-space translation (xyz) and signed mean radial change (w).
## Both arrays use the same space and include the two anchor positions.
static func measure(goals: PackedVector3Array, solved: PackedVector3Array, first: int,
		inverse_basis: Basis, limit: float, radius_limit: float) -> Vector4:
	if first < 0 or first > mini(goals.size(), solved.size()) - 6 or not inverse_basis.is_finite():
		return Vector4.ZERO
	if not is_finite(limit) or not is_finite(radius_limit) or minf(limit, radius_limit) < 0.0:
		return Vector4.ZERO
	var center := (goals[first] + goals[first + 1]) * 0.5
	var shift := Vector3.ZERO
	var dr := 0.0
	for k in range(first + 2, first + 6):
		var offset := inverse_basis * (solved[k] - goals[k])
		shift += offset
		dr += offset.dot((inverse_basis * (goals[k] - center)).normalized())
	if not shift.is_finite() or not is_finite(dr):
		return Vector4.ZERO
	shift = (shift * 0.25).limit_length(limit)
	return Vector4(shift.x, shift.y, shift.z, clampf(dr * 0.25, -radius_limit, radius_limit))
