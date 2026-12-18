extends RefCounted
## Pre-IK wrist clearance for the end of a thin box or an upright panel.
## The shoulder, wrist and half-extents are in the collider's local metres.
## Both tip arguments are vectors from the wrist (new and preceding pose).
## Return the translation of the entire hand, preserving tangential motion.
## Pair with swept contacts: the fade near an edge cannot guarantee separation.

static func offset(shoulder:Vector3,wrist:Vector3,tip:Vector3,previous_tip:Vector3,half:Vector3,scale:float=1.)->Vector3:
	if not shoulder.is_finite() or not wrist.is_finite() or not tip.is_finite() or not previous_tip.is_finite() or not half.is_finite() or not is_finite(scale) or scale<=.0:return Vector3.ZERO
	if minf(half.x,minf(half.y,half.z))<=.0:return Vector3.ZERO
	var gap:=shoulder.abs()-half
	if maxf(gap.x,gap.z)<.061*scale:return Vector3.ZERO
	var k:=0 if gap.x>=gap.z else 2
	var j:=2-k
	var sig:=signf(shoulder[k])
	var push:=.0
	for i in 3:
		var p:=wrist+(tip if i==0 else previous_tip if i==1 else Vector3.ZERO)
		var edge:=maxf(absf(p[j])-half[j],absf(p.y)-half.y)
		# Deep on a face the existing flat wall constraint takes over.
		if edge<-.07*scale or edge>.214*scale:continue
		var pressure:=smoothstep(-.07*scale,-.012*scale,edge)*(1.-smoothstep(.05*scale,.214*scale,edge))
		var depth:=half[k]+(.055 if i==2 else .049)*scale-p[k]*sig
		push=maxf(push,depth*pressure)
	var n:=Vector3.ZERO
	n[k]=sig*minf(push,.154*scale)
	return n