# SPDX-License-Identifier: MIT
extends RefCounted
## Deliberately independent of runtime tables. Extend this fixture and review
## the frozen observations together when adding a public action.

const IDS := [
	"walk", "run", "turn", "jump", "crouch", "wait", "reset",
	"wave", "nod", "shake", "bow", "curtsy", "look", "greet", "reach", "open",
	"fold", "clap", "smile", "blink", "sway", "emotion",
	"slash", "reverse", "finish", "heavy", "counter", "guard", "dodge", "cast", "hit"
]
const MOODS := [
	"curious", "shy", "pleased", "cheer", "surprise", "pensive", "proud", "playful",
	"worried", "stern", "angry", "sleepy", "relief", "expectant", "wink"
]
const SUSTAIN := ["open","reach","look","greet","bow","fold","curtsy","crouch","smile","emotion","guard"]
const PULSES := ["wave","nod","shake","clap","blink"]
const SPOKEN := [
	"前走三步","向前跑","向左转九十度","跳跃","蹲下","等一秒","复位",
	"挥手","点头","摇头","鞠躬","屈膝礼","向右看","抚胸礼","向前伸手","展开双臂",
	"交叠双手","鼓掌","微笑","眨眼","轻摆","好奇",
	"轻击","反手斩","突刺","重击","反击","格挡","侧闪","施法","受击"
]
const SEQUENCES := {
	"track": [{"id":"look","side":-1},{"id":"look","side":1},{"id":"greet","side":1},{"id":"reset"}],
	"transfer": [{"id":"walk","count":4},{"id":"run","count":3},{"id":"jump"},{"id":"crouch"},{"id":"reset"}],
	"turns": [{"id":"turn","side":-1,"degrees":90},{"id":"turn","side":1,"degrees":270},{"id":"jump","count":2}],
	"hold": [{"id":"reach","side":-1},{"id":"wait","seconds":.55,"count":2},{"id":"open"},{"id":"fold"},{"id":"bow"}],
	"greeting": [{"id":"wave","both":true,"smile":true},{"id":"clap","count":3},{"id":"curtsy"},{"id":"wait","seconds":.3}],
	"combo": [{"id":"guard"},{"id":"counter"},{"id":"slash"},{"id":"reverse"},{"id":"finish"},{"id":"dodge"},{"id":"heavy"},{"id":"cast"},{"id":"hit"},{"id":"reset"}],
	"mirror": [{"id":"reach","both":true},{"id":"wave","both":true,"parallel":"shake"},{"id":"blink"}]
}

static func _variant(id: String, fast: bool) -> Dictionary:
	var item := {"id":id,"speed":1.4 if fast else .6,"amount":1.2 if fast else .5}
	if id in SUSTAIN or id=="wait":
		item["seconds"] = .2 if fast else 1.25
	if id in PULSES or id in ["walk","run","jump","slash","wait"]:
		item["count"] = 4 if fast else 2
	if id in ["wave","greet","reach","look","turn"]:
		item["side"] = -1 if fast else 1
	match id:
		"turn": item["degrees"] = 360 if fast else 45
		"look": item["pitch"] = -item.side
		"reach": item["direction"] = item.side
		"emotion": item["mood"] = "proud" if fast else "sleepy"
	return item

static func cases() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in IDS:
		result.append({"key":id,"steps":[{"id":id}]})
	for id in IDS:
		for fast in [false,true]:
			result.append({"key":("fast/" if fast else "slow/")+id,"steps":[_variant(id,fast)]})
	for mood in MOODS:
		result.append({"key":"face/"+mood,"steps":[{"id":"emotion","mood":mood}]})
	for base in ["walk","wave"]:
		for overlay in ["wave","nod","shake"]:
			if base==overlay:continue
			var cue := {"id":base,"count":3,"parallel":overlay,"smile":true}
			if base=="walk":cue["parallel_count"]=2
			if overlay=="wave":cue["side"]=-1
			result.append({"key":base+"+"+overlay,"steps":[cue]})
	for key in SEQUENCES:
		result.append({"key":"sequence/"+key,"steps":SEQUENCES[key].duplicate(true)})
	return result
