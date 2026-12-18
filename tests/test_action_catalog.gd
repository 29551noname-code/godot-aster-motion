# SPDX-License-Identifier: MIT
extends SceneTree
## Headless action compatibility gate. The checked-in data are read-only.
## A changed contract needs an explicit fixture review, never an auto-update.
const Catalog := preload("action_catalog/catalog.gd")
const Observer := preload("action_catalog/observer.gd")
const Preview := preload("res://demo/score_preview.gd")
const Player := preload("res://addons/aster_motion/motion_player.gd")
const Agent := preload("res://addons/aster_motion/agent/motion_agent.gd")
const Clock := preload("res://addons/aster_motion/combat_clock.gd")
const DATA := "res://tests/action_catalog/reference.json"
const OBSERVATIONS := [
	"duration_s","steps","peak_step_m","peak_step_rad","boundary_m","boundary_rad",
	"excursion_m","directional_m_s","energy_m2_s","smile_s","blink_s","gaze_s",
	"travel_s","crouch_s","lift_s","lids_s","jaw_s","grin_joy_s","cue_timeline"
]
var checks:=0
var failed:=0
var frames:=0
var transitions:=0
var observed:={}
var probe:=Observer.new()

func check(ok:bool, why:String) -> bool:
	checks+=1
	if not ok:
		failed+=1
		if failed<=12:push_error(why)
	return ok

func _initialize() -> void:
	call_deferred("_run")

func _same(a:Array,b:Array) -> bool:
	var first:=a.duplicate()
	var second:=b.duplicate()
	first.sort()
	second.sort()
	return first==second

func vocabulary() -> void:
	var desc:=Agent.request({"version":1,"op":"describe"})
	check(desc.ok and desc.hz==60,"API version and sampling rate")
	check(desc.actions==Catalog.IDS,"API action list changed")
	check(_same(Player.Score.LENGTH.keys(),Catalog.IDS),"score action list changed")
	check(_same(Clock.DATA.keys(),Catalog.IDS.slice(22)),"combat actions changed")
	check(_same(Player.Score.PULSE.keys(),Catalog.PULSES),"repetition semantics")
	check(_same(desc.hold_actions,Catalog.SUSTAIN) and _same(Player.Text.SUSTAIN,Catalog.SUSTAIN),"hold semantics")
	check(_same(desc.moods,Catalog.MOODS) and _same(Player.Text.FEELINGS.keys(),Catalog.MOODS),"mood list changed")
	var schema=JSON.parse_string(FileAccess.get_file_as_string("res://agent/request.schema.json"))
	if check(schema is Dictionary,"request schema missing"):
		var fields:Dictionary=schema.get("$defs",{}).get("step",{}).get("properties",{})
		check(fields.get("id",{}).get("enum",[])==Catalog.IDS,"schema action list changed")
		check(fields.get("mood",{}).get("enum",[])==Catalog.MOODS,"schema mood list changed")
	for i in Catalog.IDS.size():
		var said:=Player.Text.parse(Catalog.SPOKEN[i])
		check(said.ok and said.steps.size()==1 and said.steps[0].id==Catalog.IDS[i],"spoken "+Catalog.IDS[i])
	for id in Clock.DATA:
		check(Player.Score.LENGTH.get(id)==Clock.DATA[id][0],"combat duration "+id)

func finite_pose(p) -> bool:
	var q=p.pose
	var f=q.face
	if not (p.toe_lift.is_finite() and p.toe_angle.is_finite() and q.eyes.is_finite() and f.gaze.is_finite()):return false
	for v in [p.gain,p.forward,p.crouch,q.smile,q.blink,q.weight,q.applause,q.gather,q.grip,f.weight,f.wink]:
		if not is_finite(v) or v<-.00001 or v>1.00001:return false
	if not is_finite(p.turn_delta+q.flex+q.wing+q.attention+f.smile+f.lids+f.grin+f.brow+f.jaw+f.joy+f.tilt):return false
	for h in q.hands:
		if not is_finite(h.weight+h.curl+h.lift+h.fan+h.swivel+h.center_weight):return false
		if not (h.axis.is_finite() and h.pole.is_finite() and h.inside.is_finite() and h.clearance.is_finite() and h.offset.is_finite()):return false
	return true

func matches(s:Dictionary,p,heading:float,jumps:int) -> bool:
	return s.active==p.active and s.id==p.pose.id and s.motor.jumps==jumps \
		and absf(s.motor.yaw_rad-heading)<.00001 and absf(s.motor.forward-p.forward)<.00001 \
		and absf(s.pose.head_rad[1]-p.pose.head.y)<.00001 and absf(s.pose.hands[0].weight-p.pose.hands[0].weight)<.00001

func public_examples() -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var sentences:=[Preview.DEFAULT]
	for example in Preview.EXAMPLES:sentences.append(example[1])
	for i in sentences.size():
		var parsed:=Player.Text.parse(sentences[i])
		if check(parsed.ok,"preview sample "+str(i)):
			result.append({"key":"preview/"+str(i),"steps":parsed.steps,"spoken":true})
	var files:=DirAccess.get_files_at("res://agent/examples")
	for file in files:
		if not file.ends_with(".json"):continue
		var raw:=FileAccess.get_file_as_string("res://agent/examples/"+file)
		var reply:=Agent.request_json(raw)
		if check(reply.ok,"agent example "+file) and reply.op!="describe":
			result.append({"key":"example/"+file,"steps":reply.steps})
	return result

func timeline(p) -> String:
	var cue_list:=PackedStringArray()
	for cue in p.score.steps:
		cue_list.append("%s@%d+%d" % [cue.id,roundi(cue.end*1000000.),roundi(cue.hold*1000000.)])
	return ",".join(cue_list)

func run_case(entry:Dictionary,hz:int) -> void:
	var key:String=entry.key
	var p:=Player.new()
	if not check(p.play(entry.steps),key+" rejected"):return
	var length:=p.score.duration
	var n:=ceili(length*hz-1.e-9)
	if not check(is_finite(length) and n>0 and n<=90*hz,key+" duration"):return
	var principal:=hz==60
	var samples:=[]
	if principal:probe.reset()
	if principal and not entry.get("spoken",false):
		var reply:=Agent.request({"version":1,"op":"sample","steps":entry.steps})
		if not check(reply.ok and reply.last_frame==n and absf(reply.duration_s-length)<1.e-7,key+" API timing "+str(reply.get("error",""))):return
		samples=reply.samples
	var expected_yaw:=.0
	var expected_jumps:=0
	for row in entry.steps:
		var repeats:=int(row.get("count",1))
		if row.id=="turn":
			expected_yaw+=deg_to_rad(row.get("degrees",180.))*repeats*(1. if row.get("side",1)==-1 else -1.)
		if row.id=="jump":expected_jumps+=repeats
	var yaw:=.0
	var jumps:=0
	var index:=-1
	var holds:={}
	var sample_index:=0
	var last_heading:=Vector2.ZERO
	var last_lift:=Vector2.ZERO
	for frame in n+1:
		var t:=length if frame==n else float(frame)/hz
		var dt:=t-p.score.time
		var live:=p.tick(dt)
		frames+=1
		if not check(live==(frame<n) and p.reason.is_empty() and finite_pose(p),key+" invalid frame "+str(frame)):return
		if live:
			if p.score.index!=index:
				check(p.score.index==index+1,key+" skipped cue")
				if index>=0:transitions+=1
				index=p.score.index
			if p.score.holding:
				holds[index]=true
				check(absf(p.score.u-.5)<.000001,key+" hold phase")
			check(p.score.u>=0. and p.score.u<=1. and p.pose.id==p.score.current.id,key+" phase")
		yaw+=p.turn_delta
		jumps+=int(p.request_jump)
		if p.pose.id=="turn":
			check(minf(p.toe_lift.x,p.toe_lift.y)<.000001,key+" double lift")
			for side in 2:
				if last_lift[side]==0. and p.toe_lift[side]==0.:
					check(absf(yaw+p.toe_angle[side]-last_heading[side])<.00001,key+" planted turn drift")
		last_heading=Vector2(yaw,yaw)+p.toe_angle
		last_lift=p.toe_lift
		if principal:
			if not check(probe.observe(p,dt),key+" skeleton frame "+str(frame)):return
			if sample_index<samples.size() and samples[sample_index].frame==frame:
				check(matches(samples[sample_index],p,yaw,jumps),key+" controller and API disagree")
				sample_index+=1
	check(index==p.score.steps.size()-1 and not p.active and not p.request_jump and p.forward==0. and p.pose.id=="",key+" terminal state")
	check(jumps==expected_jumps and absf(yaw-expected_yaw)<.00005,key+" integrated motor")
	for i in p.score.steps.size():
		check(holds.has(i)==(p.score.steps[i].hold>0.),key+" missing hold")
	if principal:
		check(sample_index==(0 if entry.get("spoken",false) else 7) and probe.restored(),key+" sparse samples or rest pose")
		check(probe.peak_position<.30 and probe.peak_angle<.90,key+" discontinuity")
		check(probe.seam_position<.09 and probe.seam_angle<.50,key+" cue boundary discontinuity")
		if entry.steps.size()==1:
			match entry.steps[0].id:
				"blink","smile","emotion":check(probe.face_area.length()>.005,key+" missing face cue")
				"look":
					if entry.steps[0].has("side"):check(absf(probe.face_area.z)>.01,key+" missing gaze")
				"wait","reset":check(probe.peak_travel<.0001,key+" idle drift")
				_:check(probe.peak_travel>.002,key+" empty motion")
		observed[key]=[length,p.score.steps.size()]+probe.measurement()+[timeline(p)]

func cancel(id:String) -> void:
	var p:=Player.new()
	if not check(p.play([{"id":id}]),id+" cancel setup"):return
	for i in floori(.42*p.score.duration*60.0):p.tick(1./60.)
	var t:=p.score.time
	check(not p.play([{"id":id},{"id":"missing"}]) and p.score.time==t and p.active,id+" failed replacement")
	p.stop(.2)
	for i in 16:
		var prior:=p.gain
		p.tick(1./60.)
		check(finite_pose(p) and p.gain<=prior+.000001 and not p.request_jump and p.forward==0. and p.turn_delta==0.,id+" stop")
	check(not p.active and p.gain==0.,id+" release")

func compare_reference() -> void:
	var golden=JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not check(golden is Dictionary and golden.get("columns")==OBSERVATIONS,"missing or invalid reference"):return
	var rows:Dictionary=golden.get("rows",{})
	if not check(_same(observed.keys(),rows.keys()),"catalog cases changed"):return
	for key in observed:
		var actual:Array=observed[key]
		var expected:Array=rows[key]
		if not check(expected.size()==OBSERVATIONS.size(),key+" columns"):continue
		check(actual[-1]==expected[-1],key+" cue timeline changed")
		for i in expected.size()-1:
			var eps:=1.e-7 if i<2 else .002 if i in [3,5] else .00025
			if absf(actual[i]-expected[i])>eps:
				check(false,"%s %s %.7f expected %.7f" % [key,OBSERVATIONS[i],actual[i],expected[i]])
			else:checks+=1

func _run() -> void:
	vocabulary()
	root.add_child(probe.rig)
	if check(probe.setup(),probe.driver.error):
		for row in Catalog.cases()+public_examples():
			if not check(not observed.has(row.key),"duplicate case "+row.key):continue
			run_case(row,60)
			run_case(row,24)
		for id in Catalog.IDS:cancel(id)
		compare_reference()
	probe.rig.free()
	print("ACTION_CATALOG ",JSON.stringify({"actions":Catalog.IDS.size(),"cases":observed.size(),"frames":frames,"transitions":transitions,"checks":checks,"failed":failed}))
	quit(1 if failed else 0)
