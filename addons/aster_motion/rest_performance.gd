# SPDX-License-Identifier: MIT
extends RefCounted
## Time-addressable standing score, independent of a rig and its solver.
## +X is the actor's left, +Y up, +Z forward. Torso angles are absolute
## deltas from rest. Neck is relative to chest. Shift is in metres for a
## 1 m hip-height reference actor. Arm tracks are normalised intentions.
## A caller can give a different score the same contacts and IK targets.
const Gaze=preload("expressive_gaze.gd")
const PERIOD:=39.4
var face=Gaze.new()
var chest:=Vector3.ZERO
var head:=Vector3.ZERO
var hip:=Vector3.ZERO
var shift:=Vector3.ZERO
var gather:=.0
var raise:=.0
var lift:=.0
var reach:=.0
var brush:=.0
var release:=.0
var support:=.0
var drape:=.0
var glance:=.0
var relax:=.0
var blink:=.0
var wrist:=.0
var weight:=.0

static func bell(t:float,a:float,b:float,c:float,d:float)->float:
	return Gaze.ramp(t,a,b-a)*(1.0-Gaze.ramp(t,c,d-c))

func sample(seconds:float,amount:float=1.0)->bool:
	if not is_finite(seconds) or not is_finite(amount):return false
	weight=clampf(amount,0.,1.)
	var time:=fposmod(seconds,PERIOD)
	var t:=fposmod(time,PERIOD*.5)
	var even:=time<PERIOD*.5
	var s:=-1. if even else 1.
	var reach_t:=t if even else t-13.06
	var tilt_t:=t if even else t+6.14
	# Independent cues for looking, lifting, rotating a wrist and letting go.
	# The hand follows a short arc over the contact, then settles outwards.
	var mark:=bell(reach_t,1.73,1.868,3.61,3.87)
	var bow:=bell(reach_t,1.894,2.52,3.77,4.67)
	var lift_body:=bell(reach_t,1.99,2.79,4.06,5.18)
	lift=bell(reach_t,2.10,2.85,3.93,5.05)*weight
	raise=bell(reach_t,2.186,3.006,3.796,4.973)*weight
	reach=bell(reach_t,2.292,3.19,3.75,4.762)*weight
	brush=bell(reach_t,2.939,3.36,3.558,4.179)*weight
	wrist=(bell(reach_t,2.28,2.70,2.77,3.31)-.68*bell(reach_t,3.893,4.548,4.68,5.316))*weight
	var gaze:=bell(tilt_t,8.71,8.856,10.25,10.519)
	var notice:=bell(tilt_t,8.85,9.424,10.39,11.48)
	var listen:=bell(tilt_t,9.092,9.83,10.716,11.864)
	var lean:=bell(tilt_t,9.336,10.19,10.81,11.83)
	var detail:=bell(tilt_t,9.731,9.872,10.04,10.266)
	var answer:=bell(tilt_t,10.402,10.827,10.91,11.342)
	var happy:=bell(tilt_t,10.42,11.19,12.64,14.16)
	var forward:=bell(t,.083,.234,1.052,1.49)
	var greet:=bell(t,.249,.785,1.06,1.934)
	var shift_side:=bell(t,5.033,6.994,13.39,15.674)
	var counter:=bell(t,5.25,7.188,13.58,15.941)
	var follow:=bell(t,5.498,7.421,13.706,16.269)
	var thinking:=bell(t,7.20,7.41,7.93,8.251)
	var glance_down:=bell(t,7.348,7.921,8.07,8.679)
	var opening:=bell(t,13.043,13.952,14.207,15.097)
	var stride:=bell(t,14.55,15.581,16.758,18.021) if even else bell(t,5.612,6.387,6.64,7.08)
	var soften:=bell(t,5.13,5.84,6.291,7.626)+bell(t,13.498,14.644,14.881,16.244)
	var settle:=bell(t,5.962,6.764,6.93,7.91)-bell(t,14.674,15.24,15.43,16.556)
	var attention:=bell(t,14.08,14.289,15.214,15.549) if even else .0
	var turn:=bell(t,14.23,14.851,15.319,16.142) if even else .0
	var lifted:=bell(t,15.187,15.887,16.14,17.492) if even else .0
	var flourish:=bell(t,16.002,16.67,16.867,17.916) if even else .0
	gather=smoothstep(7.08,8.32,t)*(1.-smoothstep(12.88,14.55,t))*weight
	release=stride*weight
	relax=opening*weight
	drape=flourish*weight
	glance=listen*weight
	support=(.725-1.442*shift_side-.068*settle+.057*sin(TAU*7.*time/PERIOD))*weight
	# Load one leg before the shoulders change direction. The upper spine
	# counters the pelvic tilt. The breath controller owns rib inflation.
	var b:=.74-1.47*counter
	var sway:=.75-1.48*follow
	var drift:=sin(TAU*5.*time/PERIOD+.26)
	var slow:=sin(TAU*3.*time/PERIOD+1.72)
	var pulse:=sin(TAU*11.*time/PERIOD-.53)
	shift=Vector3(.033*support,(-.0053-.007*soften-.0043*answer+.0021*lifted+.0017*slow)*weight,(-.003+.008*lift_body-.004*turn+.0021*drift)*weight)
	hip=Vector3(.006+.014*soften,-.077*b+.013*drift+.034*turn,.070*b-.009*settle)*weight
	chest=Vector3(-.031+.059*lift_body-.018*lifted+.026*answer+.006*slow,
			.101*sway+.021*drift+.061*lift_body+s*.102*listen+.074*turn,
			-.073*sway+.025*lift_body+.018*opening+.015*slow+s*.026*lean)*weight
	var look_at:=Vector3(-.014+.204*bow+.082*glance_down+.093*answer-.056*happy-.067*lifted-.024*notice+.009*pulse,
			.071*sway+.129*greet-.084*bow+s*.317*notice-.072*glance_down+.187*turn-.021*flourish+.034*slow,
			.014+.092*greet-.065*bow+s*(.106*lean-.039*answer)-.061*happy-.098*turn+.073*lifted+.013*drift)
	head=look_at*weight-chest*Vector3(.84,.83,.80)
	# Saccades start before the head. Subtract the later head turn from
	# the desired gaze. Do not feed these eye-only samples into neck IK.
	var target:=Vector2(.101*forward-.063*mark+s*(.157*gaze+.037*detail)-.062*thinking+.129*attention,
			-.124*mark+.028*gaze-.093*thinking+.032*lifted-.024*answer)
	var compensation:=Vector2(.078*greet-.032*bow+s*.107*notice-.043*glance_down+.089*turn,
			-.061*bow-.056*glance_down+.012*lifted)
	blink=maxf(.82*bell(tilt_t,10.312,10.391,10.428,10.572),.61*bell(t,13.422,13.499,13.528,13.672))*weight
	var smile:float=.15+.291*happy+.154*brush+.135*greet+.138*lifted
	if not face.sample(seconds,target,compensation,.0,.349*gaze+.163*forward,smile,blink,.82):return false
	face.gaze*=weight
	face.corner*=weight
	face.brow*=weight
	face.lids*=weight
	return true
