# SPDX-License-Identifier: MIT
extends SceneTree
const Agent := preload("res://addons/aster_motion/agent/motion_agent.gd")
const Player := preload("res://addons/aster_motion/motion_player.gd")
var checks := 0
var failed := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failed += 1
	if failed <= 8:
		push_error(label)

func reject(result: Dictionary, code: String) -> void:
	check(result.get("ok") == false and result.get("error",{}).get("code") == code
		and not result.has("steps") and not result.has("samples"),"expected " + code + " got " + str(result.get("error")))

func run_score(rows: Array) -> Dictionary:
	return Agent.request({"version":1,"op":"validate","steps":rows})

func fixture(name: String) -> String:
	return FileAccess.get_file_as_string("res://agent/examples/" + name + ".json")

func test_wire() -> void:
	var short := '{"op":"describe","version":1}'
	check(Agent.request_bytes(short.to_ascii_buffer()).ok,"bytes")
	check(Agent.request_json(short.rpad(8192," ")).ok,"limit")
	reject(Agent.request_json(short.rpad(8193," ")),"too_large")
	reject(Agent.request_bytes(PackedByteArray([97,0,98])),"syntax")
	reject(Agent.request_bytes(PackedByteArray([255])),"syntax")
	reject(Agent.request_json("[".repeat(4000)),"depth")
	reject(Agent.request_json('{"op":"validate","version":1,"steps":[{"id":"walk","id":"run"}]}'),"duplicate")
	reject(Agent.request_json('{"op":"describe","op":"validate","version":1}'),"duplicate")
	for text in ["","{","{}{}","1.","[]//","{,}",'{"op":"describe","version":1,}',
			'{"x":01}', '[0,]', "[] #", '{"x":NaN}', '"bad\\n"', '{"x":1e}', "nulla", "--script"]:
		reject(Agent.request_json(text),"syntax")
	check(Agent.request_json('{"version":1e0,"op":"validate","steps":[{"id":"wave","both":true,"speed":0.6}]}').ok,"strict tokens")

func test_limits() -> void:
	reject(Agent.request([]),"object")
	reject(Agent.request({"version":true,"op":"describe"}),"version")
	reject(Agent.request({"version":1,"op":"exec"}),"operation")
	reject(Agent.request({"version":1,"op":"describe","steps":[]}),"unknown_field")
	reject(Agent.request({"version":1,"op":"sample","file":"unknown"}),"unknown_field")
	reject(Agent.request({"version":1,"op":"validate","steps":[{"id":"jump"}],"frames":[0]}),"unknown_field")
	reject(run_score([]),"steps")
	reject(run_score([false]),"step")
	reject(run_score([{}]),"missing")
	reject(run_score([{"id":"jump","code":"anything"}]),"unknown_field")
	reject(run_score([{"id":"jump"}, {"id":"unsupported"}]),"value")
	for invalid in [NAN,INF,-INF,false,null,[],{},&"wave",Vector3.ONE,Callable(),Player.new()]:
		reject(run_score([{"id":"blink","speed":invalid}]),"value")
	for row in [{"id":"run","count":1.25},{"id":"jump","speed":1.41},
			{"id":"emotion","mood":"other"},{"id":"reach","both":1},
			{"id":"wait","seconds":.199},{"id":"turn","degrees":361},{"id":"turn","side":0}]:
		reject(run_score([row]),"value")
	for row in [{"id":"wave","seconds":1},{"id":"wave","parallel":"wave"},
			{"id":"walk","side":1},{"id":"wait","mood":"proud"},{"id":"greet","both":true},
			{"id":"reach","direction":-1,"both":true},{"id":"wave","both":true,"side":1},
			{"id":"walk","parallel_count":2},{"id":"run","parallel":"wave"},{"id":"jump","pitch":1}]:
		reject(run_score([row]),"combination")
	var many := []
	for i in 16:
		many.append({"id":"blink"})
	check(run_score(many).ok,"16 steps")
	many.append({"id":"blink"})
	reject(run_score(many),"steps")
	var long_rows := [{"id":"wait","seconds":10,"count":4},{"id":"wait","seconds":10,"count":4},{"id":"wait","seconds":10}]
	check(run_score(long_rows).last_frame == 5400,"90 seconds")
	long_rows.append({"id":"wait","seconds":.2})
	reject(run_score(long_rows),"too_long")
	for bad in [[],null,42,range(65),[-1],[0,0],[2,1],[true],[0.1],[61]]:
		var err := "frames" if not bad is Array or bad.is_empty() or bad.size() > 64 else "frame"
		reject(Agent.request({"version":1,"op":"sample","steps":[{"id":"wait"}],"frames":bad}),err)

func test_player() -> void:
	var desc := Agent.request_json(fixture("describe"))
	check(desc.ok and desc.hz == 60,"description")
	check(Agent.request(desc.example).ok,"discovery example")
	var schema = JSON.parse_string(FileAccess.get_file_as_string("res://agent/request.schema.json"))
	var fields: Dictionary = schema["$defs"].step.properties
	check(desc.actions == fields.id["enum"] and desc.moods == fields.mood["enum"],"schema vocabulary")
	for action in desc.actions:
		var out := Agent.request({"version":1,"op":"sample","steps":[{"id":action}]})
		check(out.ok and out.samples.size() == 7 and out.samples[0].active and not out.samples[-1].active,action)
	for mood in desc.moods:
		var emotional := Agent.request({"version":1,"op":"sample","steps":[{"id":"emotion","mood":mood}]})
		check(emotional.ok and emotional.samples[3].face.weight > .99,mood)
	var validated := Agent.request_json(fixture("validate"))
	check(validated.ok and not validated.has("samples") and validated.cues.size() == 2 and is_equal_approx(validated.cues[1].hold_s,.6),"hold merged")
	var req: Dictionary = JSON.parse_string(fixture("walk"))
	var before := JSON.stringify(req)
	var sampled := Agent.request(req)
	check(sampled.ok and sampled.last_frame == 266 and sampled.samples.size() == 7,"fixture")
	check(JSON.stringify(req) == before,"no mutation")
	check(JSON.stringify(sampled) == JSON.stringify(Agent.request_json(fixture("walk"))),"repeatable")
	check(sampled.samples[1].motor.forward > 0. and sampled.samples[1].pose.hands[0].weight > .9,"walking wave")
	check(sampled.samples[-1].motor.jumps == 1 and absf(sampled.samples[-1].motor.yaw_rad + PI*.5) < .00001,"sparse sampling retains events")
	var direct := Player.new()
	check(direct.play(sampled.steps),"direct playback")
	var cursor := 0
	var total := 0.
	for frame in range(sampled.last_frame+1):
		var t := minf(float(frame)/60.,direct.score.duration)
		direct.tick(t-direct.score.time)
		total += direct.turn_delta
		if frame != int(req.frames[cursor]):
			continue
		var actual: Dictionary = sampled.samples[cursor]
		var head: Vector3 = direct.pose.head
		check(actual.id == direct.pose.id and actual.time_s == direct.score.time and actual.active == direct.active,"time and cue")
		check(actual.pose.head_rad == [head.x,head.y,head.z] and actual.pose.hands[0].weight == direct.pose.hands[0].weight,"pose")
		check(actual.motor.yaw_rad == total and actual.motor.forward == direct.forward and actual.motor.jump == direct.request_jump,"motor")
		cursor += 1
	var edge := Agent.request({"version":1,"op":"sample","steps":[{"id":"jump"}],"frames":[13,14,15]})
	check(not edge.samples[0].motor.jump and edge.samples[1].motor.jump and not edge.samples[2].motor.jump,"jump edge")
	var short := Agent.request({"version":1,"op":"sample","steps":[{"id":"wait","seconds":.2}]})
	check(short.last_frame == 12 and short.samples[-1].frame == 12 and not short.samples[-1].active,"exact endpoint")

func _initialize() -> void:
	test_wire()
	test_limits()
	test_player()
	print("AGENT ",checks - failed,"/",checks," failures ",failed)
	quit(int(failed > 0))
