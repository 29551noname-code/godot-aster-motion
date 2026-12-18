extends RefCounted
## Validated, seekable action score. This file has no UI, character or language
## dependency. A text front end and a behaviour tree can feed the same steps.
## Side -1 means the actor's left, +1 right. Time is in seconds throughout.
const Face=preload("facial_cue.gd")
const LIMIT := 90.0
const MAX_STEPS := 16
const LENGTH := {
	"slash":.56, "reverse":.54, "finish":.79, "heavy":1.04, "counter":.63,
	"guard":.72, "dodge":.49, "cast":.89, "hit":.48,
	"wave":1.76, "nod":1.03, "shake":1.28, "bow":2.27, "curtsy":2.96,
	"look":1.43, "greet":2.13, "reach":1.98, "open":2.19, "fold":2.66,
	"clap":1.65, "smile":1.64, "blink":.52, "sway":14.4,
	"wait":1., "walk":1.0, "run":1.0, "jump":1.39, "crouch":1.94,
	"turn":1.47, "reset":.68, "emotion":1.72
}
const PULSE := {"wave":.52,"nod":.62,"shake":.78,"clap":.47,"blink":.35}
const SUSTAIN := ["open","reach","look","greet","bow","fold","curtsy","crouch","smile","emotion","guard"]
const TRAVEL := ["walk","run"]
const STARTS := ["jump","turn","sway","walk","run"]
var steps: Array[Dictionary] = []
var duration := 0.0
var error := ""
var time := 0.0
var index := -1
var current := {}
var u := 0.0
var local := 0.0
var holding := false
var completed := false
var started := false

static func _number(v: Variant, low: float, high: float) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= low and v <= high

static func _read(raw: Dictionary) -> Dictionary:
	var id: Variant = raw.get("id","")
	if not id is String or not LENGTH.has(id): return {}
	var row := {"id":id, "speed":1., "amount":1., "side":0, "seconds":0., "count":1,
		"both":false, "direction":0, "pitch":0, "degrees":180., "camera":false, "smile":false, "parallel":"", "parallel_count":1, "mood":""}
	for key in row:
		if raw.has(key): row[key] = raw[key]
	for key in ["side","direction","pitch","count","parallel_count"]:
		var counter:bool=key in ["count","parallel_count"]
		if not _number(row[key],1 if counter else -1,4 if counter else 1) or row[key]!=int(row[key]): return {}
		row[key] = int(row[key])
	for key in ["camera","smile","both"]:
		if not row[key] is bool: return {}
	if not _number(row.speed,.6,1.4) or not _number(row.amount,.5,1.2) or not _number(row.seconds,0.,10.): return {}
	if not _number(row.degrees,.0,360.) or (id=="turn" and row.degrees<1.): return {}
	if not row.mood is String or (row.mood!="" and (not Face.VALUES.has(row.mood) or id in ["sway","reset","wait"])):return {}
	if id=="emotion" and row.mood=="":row.mood="curious"
	if not row.parallel is String:return {}
	if row.parallel!="":
		if id=="walk":
			if row.both or row.parallel not in ["wave","nod","shake"]:return {}
		elif id!="wave" or row.parallel not in ["nod","shake"]:return {}
	if row.parallel_count!=1 and (id!="walk" or row.parallel==""):return {}
	if id!="wait" and id not in SUSTAIN and row.seconds!=0.: return {}
	if row.seconds>0. and row.seconds<.2: return {}
	return row

func _fail(msg: String) -> bool:
	error = msg
	return false

## On failure preserve the last score, including playhead. No partial execution.
func build(source: Array) -> bool:
	if source.is_empty() or source.size()>MAX_STEPS: return _fail("length")
	var data: Array[Dictionary] = []
	var total := 0.0
	for i in source.size():
		if not source[i] is Dictionary: return _fail("type:%d"%i)
		var row := _read(source[i])
		if row.is_empty(): return _fail("invalid:%d"%i)
		var id: String = row.id
		var count: int = row.count
		var pace: float = row.speed
		var span: float = LENGTH[id]/pace
		var repeats := count
		if id in TRAVEL:
			# The host can finish travel early on a collision. This is a budget
			# in stride units, never a request to teleport to an end point.
			span = (.53 if id=="walk" else .64) + count*(.38 if id=="walk" else .27)/pace
			if id=="walk" and row.parallel!="":
				span=maxf(span,(LENGTH[row.parallel]+(row.parallel_count-1)*PULSE[row.parallel])/pace)
			repeats = 1
		elif id=="wait":
			span = row.seconds if row.seconds>0.0 else 1.
			if not data.is_empty() and data[-1].id in SUSTAIN:
				data[-1].hold += span*count
				total += span*count
				data[-1].end = total
				if total>LIMIT: return _fail("too_long")
				continue
		elif id=="turn":
			span = (.34+.94*pow(row.degrees/90.,.74))/pace
		elif id=="jump":
			# Flight time belongs to physics, not the action playback rate.
			span = .85+.54/pace
		elif id in PULSE:
			span += (count-1)*PULSE[id]/pace
			repeats = 1
		for j in repeats:
			var s := row.duplicate()
			s.count = count if repeats==1 else 1
			s.source = i
			s.repetition = j
			s.start = total
			s.span = span
			s.hold = row.seconds if id in SUSTAIN else 0.
			total += span+s.hold
			s.end = total
			if total>LIMIT: return _fail("too_long")
			data.append(s)
	steps = data
	duration = total
	error = ""
	rewind()
	return true

func rewind() -> void:
	index = -1
	current = {}
	holding = false
	time = 0.
	local = 0.
	u = 0.
	completed = false
	started = false

## Endpoint of a cue is the start of the next one. A pause extends the middle
## of a sustained pose. Its attack and release timings remain unchanged.
func seek(seconds: float) -> bool:
	if steps.is_empty() or not is_finite(seconds): return false
	time = clampf(seconds,0.,duration)
	completed = time >= duration
	var i := maxi(0,index)
	while i>0 and steps[i].start>time: i -= 1
	while i<steps.size()-1 and steps[i].end<=time: i += 1
	started = i!=index and not completed
	index = i
	current = steps[i]
	local = time-current.start
	var midpoint: float = current.span*.5
	holding = current.hold>0. and local>=midpoint and local<midpoint+current.hold
	u = clampf((local-clampf(local-midpoint,0.,current.hold))/current.span,0.,1.)
	return not completed

func advance(dt: float) -> bool:
	if not is_finite(dt) or dt<0.: return false
	return seek(time+dt)

## Flat speed in the middle with soft entry/exit. Normalized derivative is
## useful when requesting a velocity from a host physics controller.
static func smooth5(x: float) -> float:
	var v := clampf(x,0.,1.)
	return v*v*v*(10.+v*(-15.+6.*v))

static func bell(x: float, a: float, b: float, c: float, d: float) -> float:
	return smooth5((x-a)/(b-a))*(1.-smooth5((x-c)/(d-c)))

## Keep attention through the following gesture unless a new look, return to
## neutral, or travelling step takes over. Reconstructible by a random seek.
func attention() -> Vector3:
	if index<0 or completed: return Vector3.ZERO
	var aim := Vector3.ZERO
	if current.id=="look":
		var previous := Vector3.ZERO
		if index>0 and steps[index-1].id=="look": previous = _look(steps[index-1])
		aim = previous.lerp(_look(current),smooth5(u/.38))
	elif index>0 and steps[index-1].id=="look":
		aim = _look(steps[index-1])
		if current.id in STARTS or current.id=="reset" or current.id=="look":
			aim *= 1.-smooth5(u/.35)
		else:
			aim *= 1.-smooth5((u-.55)/.45)
	if current.camera and current.id!="look":
		aim=aim.lerp(Vector3.BACK,bell(u,.0,.26,.64,1.))
	if current.id=="look" and index==steps.size()-1:
		aim *= 1.-smooth5((u-.66)/.34)
	return aim

static func _look(s: Dictionary) -> Vector3:
	return Vector3(-float(s.side),-float(s.pitch),float(s.camera))*s.amount
