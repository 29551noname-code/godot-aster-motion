extends RefCounted
## Plan the terminal pose BEFORE the arm bends into a nearby surface.
## All positions are in one orthonormal chest frame (+X left, +Z forward).
## The caller supplies the blocking plane from a shoulder-to-tip sweep.
## The plane includes the desired safety margin. No scene queries here.
var weight:=0.
var axis:=Vector3.UP
var palm:=Vector3.BACK
var wrist:=Vector3.ZERO
var pole:=Vector3.DOWN

func plan(shoulder:Vector3, tip:Vector3, plane:Vector3, normal:Vector3, side:float, length:float)->bool:
	weight=0.
	if not (shoulder.is_finite() and tip.is_finite() and plane.is_finite() and normal.is_finite() and is_finite(length) and is_finite(side)):return false
	if length<.001 or normal.length_squared()<.5 or absf(side)<.01:return false
	var n:=normal.normalized()
	var room:float=(shoulder-plane).dot(n)
	var shortfall:float=(plane-tip).dot(n)
	# Horizontal supports need a different (palm down) contact posture.
	if absf(n.y)>.75 or room<.02*length or shortfall<=0.:return false
	weight=smoothstep(.012,.32,shortfall/length)
	if weight<.00001:return false
	var outward:=Vector3(signf(side),0.,0.)
	var to_wall:=-n
	var front:=Vector3.BACK
	var flank:=absf(to_wall.x)
	var tangent:Vector3=(outward*.395+front*.469-Vector3.UP*.138).slide(n)
	# Reaching a close wall can collapse the elbow into the cuff. Keep
	# a lateral offset and use the vertical tangent for the fingers.
	var forward_distance:=minf(room,.655*length)
	var available:=sqrt(maxf(0.,pow(.947*length,2)-forward_distance*forward_distance))
	wrist=shoulder+to_wall*forward_distance+(tangent*length).limit_length(available)
	axis=(Vector3.UP+outward*.13+front*.105).slide(n).normalized()
	palm=to_wall
	pole=(outward*(1.19-.70*flank)-Vector3.UP*.95-front*.48).normalized()
	if room<.58*length:
		var bend:=smoothstep(.0,.31,.58-room/length)
		pole=pole.lerp((pole.slide(n)+n*.53).normalized(),bend).normalized()
	return true
