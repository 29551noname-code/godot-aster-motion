# SPDX-License-Identifier: MIT
extends RefCounted
## Stateless, local preview. No node lookup, tool dispatch or scene mutation.
## Each accepted score runs on its own MotionPlayer with a fixed physics tick.
const Player := preload("../motion_player.gd")
const Score := preload("../motion_score.gd")
const Face := preload("../facial_cue.gd")
const Wire := preload("wire.gd")
const HZ := 60
const MAX_SAMPLES := 64
const ACTIONS := [
	"walk","run","turn","jump","crouch","wait","reset",
	"wave","nod","shake","bow","curtsy","look","greet","reach","open","fold",
	"clap","smile","blink","sway","emotion",
	"slash","reverse","finish","heavy","counter","guard","dodge","cast","hit"
]
const FIELDS := [
	"id","speed","amount","side","seconds","count","both","direction","pitch",
	"degrees","smile","parallel","parallel_count","mood"
]
const SPECIFIC := {
	"both":["wave","reach"], "side":["wave","reach","greet","look","turn","walk"],
	"direction":["reach"], "pitch":["look"], "degrees":["turn"],
	"parallel":["walk","wave"], "parallel_count":["walk"]
}

static func failure(code: String, path: String = "$") -> Dictionary:
	return {"version":1,"ok":false,"error":{"code":code,"path":path}}

static func request_json(text: String) -> Dictionary:
	var parsed := Wire.parse(text)
	if parsed.has("error"):
		return failure(parsed.error)
	return request(parsed.value)

static func request_bytes(data: PackedByteArray) -> Dictionary:
	if data.size() > Wire.LIMIT:
		return failure("too_large")
	for byte in data:
		if byte == 0 or byte >= 128:
			return failure("syntax")
	return request_json(data.get_string_from_ascii())

static func _number(value: Variant, low: float, high: float, whole: bool = false) -> bool:
	if not (value is int or value is float) or not is_finite(value):
		return false
	return value >= low and value <= high and (not whole or value == floor(value))

static func _valid_field(key: String, value: Variant) -> bool:
	match key:
		"id": return value is String and value in ACTIONS
		"speed": return _number(value,.6,1.4)
		"amount": return _number(value,.5,1.2)
		"seconds": return _number(value,.2,10.)
		"count","parallel_count": return _number(value,1,4,true)
		"side": return _number(value,-1,1,true) and value != 0
		"direction","pitch": return _number(value,-1,1,true)
		"degrees": return _number(value,1,360)
		"both","smile": return value is bool
		"parallel": return value is String and value in ["wave","nod","shake"]
		"mood": return value is String and Face.VALUES.has(value)
	return false

static func _step(raw: Variant, path: String) -> Dictionary:
	if not raw is Dictionary or raw.size() > FIELDS.size():
		return failure("step",path)
	if not raw.has("id"):
		return failure("missing",path+".id")
	# Only copy checked primitive values. Don't stringify, duplicate, compare
	# or invoke arbitrary nested objects supplied by an in-process caller.
	var row := {}
	for key in raw:
		if not key is String or key not in FIELDS:
			return failure("unknown_field",path)
		if not _valid_field(key,raw[key]):
			return failure("value",path+"."+key)
		row[key] = raw[key]
	var id: String = row.id
	for key in SPECIFIC:
		if row.has(key) and id not in SPECIFIC[key]:
			return failure("combination",path+"."+key)
	if row.has("seconds") and id != "wait" and id not in Score.SUSTAIN:
		return failure("combination",path+".seconds")
	if row.has("mood") and id in ["wait","sway","reset"]:
		return failure("combination",path+".mood")
	if row.get("both",false) and (row.has("side") or row.get("direction",0) != 0):
		return failure("combination",path+".both")
	var overlay: String = row.get("parallel","")
	if id == "wave" and overlay == "wave":
		return failure("combination",path+".parallel")
	if row.has("parallel_count") and overlay == "":
		return failure("combination",path+".parallel_count")
	if id == "walk" and row.has("side") and overlay != "wave":
		return failure("combination",path+".side")
	return {"row":row}

static func describe() -> Dictionary:
	return {
		"version":1,"ok":true,"op":"describe","ops":["describe","validate","sample"],
		"hz":HZ,"max_seconds":Score.LIMIT,"max_steps":Score.MAX_STEPS,
		"max_samples":MAX_SAMPLES,"max_bytes":Wire.LIMIT,"actions":ACTIONS.duplicate(),
		"moods":Face.VALUES.keys(),"fields":FIELDS.duplicate(),"specific":SPECIFIC.duplicate(true),
		"hold_actions":Score.SUSTAIN.duplicate(),"side":{"left":-1,"right":1},
		"ranges":{"count":[1,4],"parallel_count":[1,4],"speed":[.6,1.4],
			"amount":[.5,1.2],"seconds":[.2,10],"degrees":[1,360],"pitch":[-1,1],"direction":[-1,1]},
		"overlays":{"walk":["wave","nod","shake"],"wave":["nod","shake"]},
		"example":{"version":1,"op":"sample","steps":[{"id":"wave","side":-1}],"frames":[0,45]}
	}

static func request(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return failure("object")
	if not _number(data.get("version"),1,1,true):
		return failure("version","$.version")
	var op: Variant = data.get("op")
	if not op is String or op not in ["describe","validate","sample"]:
		return failure("operation","$.op")
	for key in data:
		if not key is String or not (key in ["op","version"] or (key == "steps" and op != "describe") or (key == "frames" and op == "sample")):
			return failure("unknown_field")
	if op == "describe":
		return describe()
	var steps: Variant = data.get("steps")
	if not steps is Array or steps.is_empty() or steps.size() > Score.MAX_STEPS:
		return failure("steps","$.steps")
	var clean: Array[Dictionary] = []
	for i in steps.size():
		var item := _step(steps[i],"$.steps[%d]" % i)
		if item.has("error"):
			return item
		clean.append(item.row)
	var player := Player.new()
	if not player.play(clean):
		return failure("too_long" if player.reason == "too_long" else "score","$.steps")
	var duration: float = player.score.duration
	var last := ceili(duration * HZ - 1.e-9)
	var cues := []
	for cue in player.score.steps:
		cues.append({"id":cue.id,"source":cue.source,"start_s":cue.start,
			"end_s":cue.end,"hold_s":cue.hold})
	var result := {"version":1,"ok":true,"op":op,"steps":clean,"duration_s":duration,
		"hz":HZ,"last_frame":last,"cues":cues}
	if op == "validate":
		return result
	var frames := PackedInt32Array()
	if data.has("frames"):
		var requested: Variant = data.frames
		if not requested is Array or requested.is_empty() or requested.size() > MAX_SAMPLES:
			return failure("frames","$.frames")
		for i in requested.size():
			var entry: Variant = requested[i]
			if not _number(entry,0,last,true) or (i > 0 and int(entry) <= frames[-1]):
				return failure("frame","$.frames[%d]" % i)
			frames.append(int(entry))
	else:
		for i in 7:
			frames.append(roundi(last * i / 6.))
	var yaw := 0.
	var jumps := 0
	var samples := []
	var next := 0
	# Advance through every intermediate tick. A direct score seek would miss
	# the one-tick jump command and corrupt the cumulative heading.
	for frame in range(frames[-1] + 1):
		var time := duration if frame == last else float(frame) / HZ
		player.tick(time - player.score.time)
		if not player.reason.is_empty():
			return failure("internal")
		yaw += player.turn_delta
		jumps += int(player.request_jump)
		if frame != frames[next]:
			continue
		samples.append(_snapshot(player,frame,yaw,jumps))
		next += 1
	result["samples"] = samples
	return result

static func _xyz(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

static func _pair(v: Vector2) -> Array:
	return [v.x,v.y]

static func _snapshot(p, frame: int, yaw: float, jumps: int) -> Dictionary:
	var pose = p.pose
	var face = pose.face
	var hands := []
	for h in pose.hands:
		hands.append({"weight":h.weight,"offset":_xyz(h.offset),"curl":h.curl,"lift":h.lift})
	return {
		"frame":frame,"time_s":p.score.time,"active":p.active,"id":pose.id,
		"cue":p.score.index if p.active else -1,"phase":p.score.u,"holding":p.score.holding,
		"motor":{"forward":p.forward,"run":p.run,"crouch":p.crouch,
			"turn_rad":p.turn_delta,"yaw_rad":yaw,"jump":p.request_jump,"jumps":jumps,
			"toe_lift":_pair(p.toe_lift),"toe_rad":_pair(p.toe_angle)},
		"pose":{"head_rad":_xyz(pose.head),"chest_rad":_xyz(pose.chest),"hips_rad":_xyz(pose.hips),
			"shift":_xyz(pose.shift),"eyes":_pair(pose.eyes),"hands":hands,
			"smile":pose.smile,"blink":pose.blink,"grip":pose.grip,"applause":pose.applause,
			"gather":pose.gather,"flex":pose.flex,"weight":pose.weight},
		"face":{"weight":face.weight,"smile":face.smile,"brow":face.brow,"lids":face.lids,
			"jaw":face.jaw,"wink":face.wink,"joy":face.joy,"grin":face.grin}
	}
