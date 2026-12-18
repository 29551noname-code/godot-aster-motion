extends RefCounted
## Contact on the upper half of a moving ellipsoid, in its own local frame.
## One instance per weighted tip. Lengths are metres and angles are radians.
## Sample the uncorrected marker every step. Never integrate from last frame's
## final skin. The caller owns bones, bind frames and distance fading.
var radius := .05
var metric := Vector3.ONE
var direction_bias := Vector3.ONE
var knee := .003
var limit := .016
var response := 38.
var release := 18.
var lead := .038
var closing_limit := .12
var speed_limit := .102
var offset := Vector3.ZERO
var _previous := .0
var _primed := false

func reset() -> void:
 offset = Vector3.ZERO
 _previous = .0
 _primed = false

func advance(dt: float, marker: Vector3, influence: float = 1.) -> Vector3:
 if not is_finite(dt) or dt <= 0. or dt > .10 or not marker.is_finite() or not is_finite(influence) or influence <= .001:
  reset()
  return offset
 # Keep a top-facing solution on glancing or deep hits. A marker that has
 # crossed the equator must never flip the tip towards the other side.
 var shell := marker * metric
 var distance := sqrt(maxf(.0, marker.dot(shell)))
 var pressure := radius - distance
 var closing := clampf((pressure - _previous) / dt, .0, closing_limit) if _primed else .0
 _primed = true
 _previous = pressure
 pressure += closing * lead
 var goal := Vector3.ZERO
 if marker.y > .0 and pressure > -knee:
  # C1 soft onset and bounded prediction. The weight is the fraction of
  # marker travel contributed by this tip in a linear skinning blend.
  if pressure < knee:
   pressure = (pressure + knee) * (pressure + knee) / (4. * knee)
  goal = (marker * direction_bias).normalized() * minf(limit, pressure / influence)
 var gain := response if goal.length_squared() > offset.length_squared() else release
 var step := (goal - offset) * (1. - exp(-dt * gain))
 offset += step.limit_length(speed_limit * dt)
 if offset.length_squared() < 2.5e-11:
  offset = Vector3.ZERO
 return offset

## Optional partial tip rotation. The caller translates by
## travel - (rotation * lever - lever) to preserve the measured displacement.
static func bend(lever: Vector3, travel: Vector3, fraction := .28, max_angle := .045) -> Quaternion:
 var axis := lever.cross(travel)
 var magnitude := axis.length()
 if magnitude < 1e-9 or not is_finite(magnitude):
  return Quaternion.IDENTITY
 var angle := clampf(fraction * magnitude / maxf(lever.length_squared(), 1e-8), .0, max_angle)
 return Quaternion(axis / magnitude, angle)
