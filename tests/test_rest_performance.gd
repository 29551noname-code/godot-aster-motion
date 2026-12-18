# SPDX-License-Identifier: MIT
extends SceneTree
const Rest=preload("res://addons/aster_motion/rest_performance.gd")
var checks:=0
var errors:=0

func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		if errors<8:push_error(label)

func _initialize()->void:
	var score=Rest.new()
	var loop=Rest.new()
	var peak:=Vector3.ZERO
	var range_x:=Vector2.ZERO
	var before:=Vector3.ZERO
	var neck:=Vector3.ZERO
	var last:=.0
	var n:=roundi(120.*Rest.PERIOD)
	for i in n+1:
		var t:=i/120.
		expect(score.sample(t),"regular sample")
		expect(loop.sample(t+Rest.PERIOD),"loop sample")
		expect(score.chest.is_equal_approx(loop.chest) and score.head.is_equal_approx(loop.head) and score.shift.is_equal_approx(loop.shift),"stable body loop")
		expect(score.face.gaze.length()<.251 and score.head.length()<.64 and score.chest.length()<.32,"rotation bounds")
		expect(score.raise>=-.00001 and score.raise<=1.00001 and score.lift>=-.00001 and score.lift<=1.00001 and score.release>=-.00001 and score.release<=1.00001,"cue bounds")
		expect(score.gather*(score.release+score.raise)<.0001,"no contradictory contact")
		if i:
			peak=peak.max(Vector3(score.shift.distance_to(before),score.head.distance_to(neck),absf(score.raise-last)))
		neck=score.head
		before=score.shift
		last=score.raise
		range_x.x=minf(range_x.x,before.x)
		range_x.y=maxf(range_x.y,before.x)
	expect(peak.x<.0008 and peak.y<.016 and peak.z<.021,"continuity")
	expect(range_x.y-range_x.x>.04,"load transfer")
	score.sample(8.84)
	expect(absf(score.face.gaze.x)>.10 and absf(score.glance)<.001,"eyes lead shoulder")
	score.sample(9.91)
	expect(score.glance>.98 and score.gather>.98,"listen with the hands together")
	score.sample(2.522)
	expect(score.lift>score.raise and score.raise>score.reach,"elbow leads the wrist")
	score.sample(3.37)
	expect(score.brush>.97 and score.reach>.97,"end of arc")
	score.sample(3.37,.0)
	expect(score.chest.is_zero_approx() and score.head.is_zero_approx() and score.shift.is_zero_approx() and score.face.gaze.is_zero_approx() and score.face.corner==.0 and score.raise==.0 and score.blink==.0,"disabled")
	expect(not score.sample(INF) and not score.sample(.0,NAN),"finite input")
	print("REST_PERFORMANCE ",JSON.stringify({"checks":checks,"errors":errors,"max_step_120":str(peak),"transfer_m":range_x.y-range_x.x}))
	quit(0 if errors==0 else 1)
