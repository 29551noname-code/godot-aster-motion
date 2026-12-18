extends RefCounted
## Closed Chinese motion grammar. Parses the whole input before returning
## executable steps. No file access, expressions, evaluation or scene calls.
## Spatial signs are actor-relative (-1 left, +1 right). For "reach", side
## selects the arm and direction selects the target (0 means forward).
## seconds=0 means the host's normal duration except for explicit holds.
## Counts on walk/run are steps. A simultaneous head action shares timing.

const MAX_CHARS := 256
const MAX_STEPS := 16
const MAX_COUNT := 4
const MIN_HOLD := 0.2
const MAX_HOLD := 10.0
const SUSTAIN := ["open","reach","look","greet","bow","fold","curtsy","crouch","smile","emotion","guard"]

const _DIGITS := {"零":0, "一":1, "二":2, "两":2, "三":3, "四":4, "五":5,
	"六":6, "七":7, "八":8, "九":9}
const _HEADINGS := {"左":-1,"右":1}
const _VERBS := {
	"slash":["轻击","横斩","挥剑","挥刀","轻斩","轻攻击"],
	"reverse":["反手斩","回斩","反手横斩","反手挥剑"],
	"finish":["终结斩","突刺","刺击","收尾突刺"],
	"heavy":["重击","重斩","蓄力斩","重攻击","下劈","劈斩"],
	"counter":["反击","弹反追击","反制"], "guard":["防御","格挡","举手格挡"],
	"dodge":["闪避","侧闪","侧身闪避","躲闪"], "cast":["施法","放技能","投枪","释放技能","远程施法"],
	"hit":["受击","受击后仰","后仰受击"],
	"wave":["挥手","挥挥手","挥了挥手","挥动手臂","挥一挥手","挥手示意","挥手致意","挥动手","挥手问好","挥手打个招呼","招手示意","挥舞","挥挥","挥手告别","挥手打招呼","挥挥手打招呼","招手","招招手","招了招手","招一招手","摆摆手","打招呼","打个招呼","挥一挥","挥动","挥","招"],
	"nod":["点头","点点头","点了点头","点一点头","点下头","点头致意","点头示意","颔首","颔首致意","点个头","点头问好"],
	"shake":["摇头","摇摇头","摇了摇头","摇一摇头","摇下头","摇头示意"],
	"bow":["鞠躬","鞠躬致意","鞠个躬","鞠躬致谢","鞠了一躬","鞠一躬","弯腰鞠躬","向前鞠躬","行鞠躬礼","鞠躬行礼"],
	"curtsy":["提裙","提裙礼","提起裙摆","提起裙子","提起裙摆致意","行提裙礼","提裙行礼","提起裙摆行礼","提起裙子行礼","拉起裙摆行礼","提裙致意","提裙屈膝","提裙鞠躬","提裙屈膝行礼","屈膝礼","行屈膝礼","屈膝行礼","行礼"],
	"greet":["手放胸前","手放在胸前","手放到胸前","手放胸口","手放在胸口","把手放胸前","把手放在胸前","将手放在胸前","手搁在胸前","放在胸口","放胸口","抚在胸前","放至胸前","手按在胸前","手贴胸前","放在胸前","放到胸前","放胸前","按在胸前","贴在胸前","抚胸","抚胸礼","行抚胸礼","手抚胸口","抚胸致意","抚胸行礼"],
	"open":["展开双臂","张开双臂","打开双臂","伸展双臂","展开双手","张开双手","张开手臂","展开手臂","打开手臂","伸展手臂","向两侧展开","向两边展开","向两侧张开双臂","向两边张开双臂","向两侧展开双臂","向两侧张开","向两侧伸展","展开","张开","打开"],
	"fold":["交叠","交叠身前","交叠在身前","交叠于身前","交叠在腹前","交叠于腹前","交叠放在身前","交叠在腰前","叠放腹前","叠放在腹前","交叉在身前","交叉于身前","重叠在身前","叠放身前","叠放在身前","在身前交叠","在腹前交叠","身前交叠","交叉放在身前","叠在身前","在身前交叉","交叠双手","在身前交叠双手"],
	"sway":["摆动","轻摆","摆动身子","左右轻摆","摇摆身子","轻摆身体","轻轻摆动","左右摆动","摆摆","摇摆","左右摇摆","摇摆身体","摆动身体","跳舞","跳个舞","跳支舞","跳一支舞","跳一段舞","跳一段舞蹈","舞蹈"],
	"walk":["走","走路","行走","迈步","迈","迈出","前进","向前走","往前走","朝前走","向前行走","往前行走","朝前行走","向前迈","向前迈出","往前迈","往前迈出","向前迈步","往前迈步","前走","向前走路","往前走路","走向前方","向前走出","往前走出","前行","向前移动","向前行进"],
	"run":["跑","向前跑","往前跑","朝前跑","跑步","奔跑","向前奔跑","往前奔跑","向前跑步","小跑","向前小跑","往前小跑","小跑向前","跑向前方","往前跑去"],
	"jump":["跳","跳起","起跳","跳跃","跳起来","原地跳","原地跳跃","原地跳起","向上跳","蹦","蹦起来","蹦跳","跳一跳"],
	"crouch":["蹲下","蹲","下蹲","蹲下去","蹲下来","蹲下起身","蹲下再起身","蹲下后起身","蹲下站起","蹲起","蹲下并起身","蹲一蹲","蹲下再站起来","蹲下再站起","蹲下后站起来","蹲下再起来"],
	"reset":["复位","回到原姿势","恢复原状","回到初始站姿","恢复站立姿势","回到正常站姿","恢复正常站姿","恢复初始姿势","恢复自然站立","重新站好","回到初始姿势","恢复原姿势","恢复站姿","回到站姿","回到站立姿势","恢复站立","站好","站直","直起身","站起来","起身","站起","恢复自然站姿","自然站立","站立","站定","放下手","放下双手"],
	"smile":["微笑","笑","笑笑","一笑","露出一个微笑","笑了笑","微笑示意","露出微笑","露出笑容","微微一笑","浅笑","笑一笑","微笑一下"],
	"blink":["眨眼","眨眼睛","眨眨眼","眨眨眼睛","眨了眨眼","眨了眨眼睛","眨一眨眼","眨一眨眼睛"],
	"clap":["拍手","拍拍手","拍手掌","拍了拍手掌","拍了拍手","拍一拍手","拍掌","鼓掌","鼓鼓掌","击掌","鼓掌致意","拍手鼓掌"]
}
const FEELINGS:={
	"curious":["好奇","疑惑","好奇地看一看"],"shy":["害羞","羞涩","腼腆","有点害羞"],
	"pleased":["开心","高兴","会心一笑","浅笑"],"cheer":["欢笑","大笑","欢欣","开怀一笑"],
	"surprise":["惊讶","吃惊","惊喜","露出惊讶的表情"],"pensive":["沉思","思考","若有所思"],
	"proud":["得意","骄傲","自信"],"playful":["俏皮","调皮","坏笑","狡黠","调皮地笑"],
	"worried":["担心","忧虑","委屈","难过","忧伤"],"stern":["认真","严肃","专注"],
	"angry":["生气","愤怒","气鼓鼓"],"sleepy":["困倦","犯困","困了","打瞌睡"],
	"relief":["松一口气","松了口气","释然","安心"],"expectant":["期待","满怀期待"],
	"wink":["眨一只眼","单眼眨眼","眨单眼","眨眨一只眼","俏皮地眨眼","wink","Wink","WINK"]
}
const _PREFIX := {
	"mood":[["带着好奇","好奇地","疑惑地","curious"],["害羞地","腼腆地","羞涩地","shy"],["开心地","高兴地","愉快地","pleased"],["惊讶地","吃惊地","surprise"],["得意地","骄傲地","自信地","proud"],["俏皮地","调皮地","playful"],["担心地","委屈地","难过地","worried"],["认真地","严肃地","stern"],["生气地","angry"],["困倦地","睡眼惺忪地","sleepy"],["期待地","满怀期待地","expectant"]],
	"speed":[["非常慢地","非常慢","很慢地","极慢地",0.60],["慢慢地","缓缓地","徐徐地","缓缓","慢一些","缓慢地","慢慢","缓慢","徐徐","慢速","慢一点","慢些","慢点儿","慢",0.75],["稍慢地","稍慢","较慢","悠然地","从容地",0.86],["稍快地","稍快","较快","轻快地",1.15],["快速地","迅速地","飞快地","快速","迅速","飞快","快点儿","快一点","快些","快步","快一些","快",1.28],["非常快地","非常快","很快地","极快地",1.40]],
	"amount":[["小幅度地","小幅度","小幅","很轻地",0.50],["轻轻地","轻轻","轻柔地","轻柔","小心地","轻轻的","微微地","微微","稍微","略微","轻一点","轻些","轻点儿",0.68],["优雅地","优雅","柔和地","温柔地","温柔","矜持地","轻盈地","轻盈",0.85],["用力地","用力","大幅度地","大幅度","大幅","大力","使劲","热情地","热情","夸张地",1.20]],
	"smile":[["面带微笑地","面带微笑","微笑着","笑着","带着微笑","含笑",true]],
	"hand":[["抬起左手","举起左手","抬左手","举左手","用左手","将左手","把左手","左手",-1],["抬起右手","举起右手","抬右手","举右手","用右手","将右手","把右手","右手",1],["用双手","用两只手","双手","两手","两只手","双臂","两臂","两只手臂","将双手","把双手",0]]
}
const _SUFFIX := {
	"speed":[["慢一点儿","慢一些","慢一点","慢些","慢点",0.75],["快一点儿","快一些","快一点","快些","快点",1.28]],
	"amount":[["幅度小一点","小幅度","轻一点儿","轻一点","轻些",0.68],["幅度大一点","大幅度","用力一点",1.20]]
}
const _SAMPLE := "试试“向右看，轻轻点头，再挥两次手，最后双手提裙行礼”。"
const _REPEAT := "次数或步数请写 1 至 4，例如“挥两次手”或“前走三步”。"
const _WAIT := "停留时间请写 0.2 至 10 秒，例如“停两秒”或“等一秒半”。"
const _TURN := "请指定转向，角度限 1 至 360 度。例如“向左转 90 度”或“转一圈”。"
const _PARALLEL := "可边走边挥手、点头或摇头，也可以边挥手边点头或摇头。其他组合请用“然后”分开。"

static func _err(hint: String) -> Dictionary:
	var empty: Array[Dictionary] = []
	return {"ok":false,"steps":empty,"error":hint}

static func _new() -> Dictionary:
	return {"id":"","side":0,"count":1,"speed":1.0,"amount":1.0,"seconds":0.0,"pitch":0,
		"degrees":0.0,"both":false,"direction":0,"parallel":"","mood":"","camera":false,"smile":false}

## Accept decimal digits and standard Chinese numerals up to 999.
## A malformed quantity must never silently become the default.
static func _integer(s: String) -> int:
	if s.is_empty() or s.length()>5:return -1
	if _DIGITS.has(s):return _DIGITS[s]
	if s.is_valid_int():
		if s[0] in ["+","-"] or (s.length()>1 and s[0]=="0"):return -1
		return s.to_int()
	if "百" in s:
		if s.length()<2 or s[1]!="百" or _DIGITS.get(s[0],0)==0:return -1
		var hundred: int = 100*_DIGITS[s[0]]
		var rest := s.substr(2)
		if rest=="":return hundred
		if rest.length()==2 and rest[0]=="零" and _DIGITS.get(rest[1],0)>0:return hundred+_DIGITS[rest[1]]
		if not ("十" in rest) or "百" in rest or rest.begins_with("十"):return -1
		var tail := _integer(rest)
		return hundred+tail if tail>=10 and tail<100 else -1
	var tens := s.split("十", true)
	if tens.size()!=2:return -1
	var a: int = 1 if tens[0]=="" else _DIGITS.get(tens[0],-1)
	var b: int = 0 if tens[1]=="" else _DIGITS.get(tens[1],-1)
	return a*10+b if a>0 and (b>0 or tens[1]=="") else -1

static func _number(s: String) -> float:
	if s=="半":return 0.5
	if s=="几":return 3.0
	var chunks := s.replace("点",".").split(".",true)
	if chunks.size()==1:return float(_integer(s))
	if chunks.size()!=2 or chunks[1].length()<1 or chunks[1].length()>2:return -1.0
	var base := _integer(chunks[0])
	if base<0:return -1.0
	var fraction := 0.0
	var place := .1
	for token in chunks[1]:
		var digit := _integer(token)
		if digit<0 or digit>9:return -1.0
		fraction+=float(digit)*place
		place*=.1
	return float(base)+fraction

static func _normalize(text: String) -> String:
	var s := text.strip_edges().replace("　","").replace(" ","").replace("\t","")
	for i in 10:s=s.replace(String.chr(0xff10+i),str(i))
	s=s.replace("．",".").replace("°","度").replace("->","，").replace("→","，")
	for marker in ["\r\n","\r","\n",",","。","、",";","；","!","！"]:
		s=s.replace(marker,"，")
	while s.ends_with("，") or s.ends_with("."):s=s.left(-1)
	for prefix in ["请你","请","麻烦你","麻烦","帮我","让她","让他","让角色","让主角","让人物","角色","主角","她","他","先来一个","先来个","首先","先"]:
		s=s.trim_prefix(prefix)
	return s

static func _split(s: String) -> PackedStringArray:
	# These describe one crouch/recovery cycle.
	for phrase in ["蹲下后再站起来","蹲下后再起身","蹲下再站起来","蹲下后站起来","蹲下再站起","蹲下再起来","蹲下再起身","蹲下后起身"]:
		s=s.replace(phrase,"蹲下起身")
	for word in ["然后再","之后再","接下来再","紧接着","随后再","接着再","最后再","后再","之后","然后","接下来","随后","接着","最后","再"]:
		s=s.replace(word,"，")
	s=s.replace("后，","，").replace("完，","，")
	# A final connector signals a missing action, never silently accept it.
	if s.ends_with("，"):return PackedStringArray()
	var parts := PackedStringArray()
	for token in s.split("，",false):
		var split_at := token.find("后",1)
		if split_at>0 and token[split_at-1] not in ["向","往","朝"] and split_at+1<token.length():
			parts.append(token.left(split_at))
			parts.append(token.substr(split_at+1))
		else:
			parts.append(token)
	return parts

static func _take(s: String, choices: Dictionary, prefix: bool, step: Dictionary, seen: Dictionary) -> String:
	for kind in choices:
		for group in choices[kind]:
			for i in group.size()-1:
				var word: String=group[i]
				if not (s.begins_with(word) if prefix else s.ends_with(word)):continue
				if seen.has(kind):return ""
				seen[kind]=true
				if kind=="hand":
					step.side=group.back()
					step.both=step.side==0
				else:step[kind]=group.back()
				return s.substr(word.length()) if prefix else s.left(-word.length())
	return s

static func _modifiers(s: String, step: Dictionary, seen: Dictionary) -> String:
	for pass_id in 7:
		var old := s
		s=_take(s,_PREFIX,true,step,seen)
		if old==s:s=_take(s,_SUFFIX,false,step,seen)
		# Keep direction bound to the verb when it precedes an adverb.
		if old==s and s.length()>2 and s[0] in ["向","朝","往"] and s[1] in ["前","左","右"]:
			var tail := _take(s.substr(2),_PREFIX,true,step,seen)
			if tail.is_empty():return ""
			s=s.left(2)+tail
		if s==old:break
	return s

static func _match(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)

static func _wait(s: String, step: Dictionary) -> bool:
	if s in ["稍等","稍等片刻","暂停","停顿","停留","停一下","等一下","等一等","停一停","站着不动","保持不动","站着别动","停住","静止","停一会儿","停一会","停留片刻","停顿一下","等一会儿","等一会","稍停","停下","暂停一下","稍微停一下"]:
		step.id="wait"
		step.seconds=1.0
		return true
	var m := _match("^(停留|停下|停顿|停住|暂停|稍等|等待|等候|保持不动|站着不动|站着别动|停|等|静止|保持|站立)(.+?)(秒钟|秒)(半?)$",s)
	if m==null:return false
	step.id="wait"
	step.seconds=_number(m.get_string(2))
	if m.get_string(4)!="":
		if step.seconds<=0.0 or step.seconds!=floorf(step.seconds):
			step.seconds=-1.0
		else:step.seconds+=.5
	return true

## A sustained action carries an explicit duration so its pose can be held.
static func _duration(s: String, step: Dictionary) -> String:
	if "秒" not in s:return s
	var m := _match("^(.+?)(?:保持|持续|停留)?([一二三四五六七八九十百零两半几0-9.点]+)(?:秒钟|秒)(半?)$",s)
	if m==null:return ""
	var body := m.get_string(1)
	var value := m.get_string(2)
	if value.begins_with("点"):return ""
	var seconds := _number(value)
	if m.get_string(3)!="":
		if seconds!=floorf(seconds) or seconds<1.0:return ""
		seconds+=.5
	if seconds<MIN_HOLD or seconds>MAX_HOLD:return ""
	step.seconds=seconds
	return body

## Handle suffix counts and movable classifiers such as 点两下头.
static func _repeat(s: String, step: Dictionary, seen: Dictionary) -> String:
	var m := _match("^(.*?)([一二两三四五六七八九十百零几0-9]+)(次|遍|下|步|个|回)(头|手|眼睛|眼|掌|躬|舞|招呼)?$", s)
	if m==null:return s
	var tag := m.get_string(3)
	var tail := m.get_string(4)
	var body := m.get_string(1)
	var n := m.get_string(2)
	if tag=="步" and tail!="":return ""
	if tag=="个" and (tail=="" or tail not in ["招呼","躬","舞"]):return ""
	if tail!="" and tag in ["回","遍"]:return ""
	step.count=3 if n=="几" else _integer(n)
	seen["count"]=true
	seen["unit"]=tag
	# Keep the compound verb when its classifier is removed.
	if tag=="个" and not tail.is_empty():body+="个"
	return body+tail

static func _look(s: String, step: Dictionary) -> bool:
	if s in ["看镜头","看向镜头","看着镜头","望向镜头","朝镜头看","直视镜头","看向摄像机","望着镜头","看向我","看着我","看我","看过来","望过来"]:
		step.camera=true
	elif s in ["抬头","仰头","抬起头","抬起头来","抬头看","抬头向上看","仰望","抬头仰望","向上看","往上看","朝上看","看上方","向上望","看向上方"]:
		step.pitch=1
	elif s in ["低头","低下头","垂头","低头看","低头向下看","垂眸","向下看","往下看","朝下看","看下方","向下望","看向下方"]:
		step.pitch=-1
	elif s in ["回正","头回正","头部回正","看前方","直视前方","看向前方","看向正前方","向前看","向前方看","往前看","看向前面","目视前方","转回正面","收回视线"]:
		pass
	else:
		var m := _match("^(?:向|往|朝)?(左|右)(?:侧|边|方)?(?:看|望|看看|转头|偏头|转过头|看去|望去|看一看|看一眼)$",s)
		if m==null:
			m=_match("^(?:转头看向|转头看|看向|看|看看|望向|望|看一眼|头转向|转头向|转头朝|头朝|头向|偏向|转头往|转过头看|朝向)(左|右)(?:方|侧|边)?$",s)
		if m==null:return false
		step.side=_HEADINGS[m.get_string(1)]
	step.id="look"
	return true

static func _turn(s: String, step: Dictionary, seen: Dictionary) -> String:
	# A return value is an error hint. An empty id means no match.
	if s in ["向后转","往后转","朝后转","转过身","转过身去","转身","转个身","转身向后","转头回身","回身"]:
		step.id="turn"
		step.degrees=180.0
		return ""
	var end := "([一二三四五六七八九十百零两半0-9.点]*)(度|圈|个圈)?$"
	var m := _match("^(?:向|往|朝)?(左|右)(?:边|侧|方)?(?:转身|转动|旋转|转)"+end,s)
	if m==null:
		m=_match("^(?:转身|转|旋转)(?:向|朝|往)(左|右)(?:边|侧|方)?"+end,s)
	if m==null:
		m=_match("^()(?:转身|旋转|转动|转)"+end,s)
	if m==null:return ""
	var value := m.get_string(2)
	var unit := m.get_string(3)
	step.side=_HEADINGS.get(m.get_string(1),0)
	if unit=="":
		if value!="" or step.side==0:return _TURN
		step.degrees=90.0
	elif unit=="度":
		step.degrees=_number(value)
		if step.degrees<1.0 or step.degrees>360.0:return _TURN
	else:
		if value=="半":
			step.degrees=180.0
		else:
			var n := 1 if value=="" else _integer(value)
			if n<1 or n>MAX_COUNT or seen.has("count"):return _TURN
			step.count=n
			seen["count"]=true
			step.degrees=360.0
	step.id="turn"
	return ""

static func _reach(s: String, step: Dictionary, seen: Dictionary) -> bool:
	if s in ["前伸","前伸手","前伸手臂"]:s="向前"+s.substr(1)
	var m := _match("^(?:(?:向|往|朝)(左|右|前|正前)(?:方|边|面|侧)?)?(伸出|伸直|伸)(左|右|双)?(手|手臂|胳膊)?(?:(?:向|朝|往|指向|伸向)(左|右|前|正前)(?:方|边|面|侧)?)?$",s)
	if m!=null:
		if m.get_string(4)=="" and (not seen.has("hand") or m.get_string(3)!=""):return false
		if m.get_string(1)!="" and m.get_string(5)!="":return false
		if m.get_string(3)!="":
			if seen.has("hand"):return false
			step.side=_HEADINGS.get(m.get_string(3),0)
			step.both=step.side==0
		var target := m.get_string(1) if m.get_string(1)!="" else m.get_string(5)
		step.direction=_HEADINGS.get(target,0)
		if not seen.has("hand") and m.get_string(3)=="":step.side=step.direction
	else:
		m=_match("^(?:用手|伸手|伸出手)?(?:指向|指着|指到)(左|右|前|正前)(?:方|边|面|侧)?$",s)
		if m==null:
			m=_match("^(?:朝|往|向)(左|右|前|正前)(?:方|边|面|侧)?(?:指|指去|指一指|伸出手去)$",s)
		if m==null:return false
		step.direction=_HEADINGS.get(m.get_string(1),0)
		if not seen.has("hand"):step.side=step.direction
	step.id="reach"
	return true

static func _verb(s: String, step: Dictionary, seen: Dictionary) -> String:
	var phrase:=s.trim_prefix("露出").trim_prefix("做出").trim_suffix("的表情").trim_suffix("表情")
	for mood in FEELINGS:
		if phrase in FEELINGS[mood]:
			if seen.has("hand") or seen.has("mood"):return "表情动作请单独指定一种心情。"
			step.id="emotion"
			step.mood=mood
			return ""
	for prefix in ["对着镜头","朝着镜头","向着镜头","向镜头","对镜头","朝镜头","对着我","朝我","向我","对我","向观众","向大家","和我","跟我"]:
		if s.begins_with(prefix):
			var tail := s.trim_prefix(prefix)
			if tail in _VERBS.wave:
				s=tail
				step.camera=true
			break
	var hand := _match("^(挥挥|挥动|挥舞|挥|招招|招|摆摆)(左|右|双)手(?:示意|致意|打招呼)?$",s)
	if hand!=null:
		if seen.has("hand"):return "请只指定一次用哪只手。"
		step.side=_HEADINGS.get(hand.get_string(2),0)
		step.both=hand.get_string(2)=="双"
		step.id="wave"
		return ""
	for id in _VERBS:
		if s in _VERBS[id]:
			step.id=id
			break
	if step.id=="" and not _look(s,step) and not _reach(s,step,seen):
		var problem := _turn(s,step,seen)
		if problem!="":return problem
	if step.id=="":
		if "秒" in s:return "请把停留单独写在动作后，例如“向右看，停两秒”。"
		if "转" in s:return _TURN
		return "没识别完整动作。"+_SAMPLE
	if seen.has("hand") and step.id not in ["wave","curtsy","open","fold","greet","reach","clap"]:
		return "请去掉这个动作前面的手部限定。"
	if step.id in ["curtsy","open","fold","clap"]:
		if seen.has("hand") and not step.both:return "这个动作需要双手。"
		step.both=true
		step.side=0
	if step.id=="reach" and step.both and step.direction!=0:return "双手请向前伸。侧向伸手请用单手。"
	if step.id=="greet" and step.both:return "抚胸礼请指定一只手。"
	if s in ["放在胸前","放胸前","放到胸前","放在胸口","放胸口","抚在胸前","放至胸前","按在胸前","贴在胸前","挥","招","挥一挥","挥动","挥舞","挥挥"] and not seen.has("hand"):
		return "请写具体动作，例如“右手放在胸前”或“挥手”。"
	if s in ["展开","张开","打开","向两侧展开","向两边展开","向两侧张开","向两侧伸展","交叠"] and not seen.has("hand"):
		return "请明确双手的姿势，例如“张开双臂”或“双手交叠”。"
	return ""

static func _single(input: String) -> Dictionary:
	var st := _new()
	var seen := {}
	if _wait(input,st):
		if st.seconds<MIN_HOLD or st.seconds>MAX_HOLD:return {"error":_WAIT}
		return st
	for negative in ["不","没","勿","不要","禁止","别","取消","停止","拒绝","无须","无需","避免","莫"]:
		if negative in input:return {"error":"检测到否定或取消指令，请只写希望执行的动作。"}
	# Multiword expression names take precedence over an adverb plus a verb.
	if input in ["好奇地看一看","俏皮地眨眼","调皮地笑"]:
		input={"好奇地看一看":"好奇","俏皮地眨眼":"眨一只眼","调皮地笑":"俏皮"}[input]
	var s := _modifiers(input,st,seen)
	if s=="":return {"error":"动作缺失或修饰词重复。"+_SAMPLE}
	if "连续" in s:
		if not s.begins_with("连续"):return {"error":"“连续”请放在动作前，例如“连续点头两次”。"}
		s=s.trim_prefix("连续")
		seen["continuous"]=true
	s=_duration(s,st)
	if s.is_empty():return {"error":_WAIT}
	s=_repeat(s,st,seen)
	if s=="" or st.count<1 or st.count>MAX_COUNT:return {"error":_REPEAT}
	if s.begins_with("原地") and s.length()>2 and "转" in s:s=s.trim_prefix("原地")
	var problem := _verb(s,st,seen)
	if problem!="":return {"error":problem}
	if st.mood!="" and st.id in ["sway","reset","wait"]:return {"error":"请把表情和这个动作分成两段。"}
	if st.seconds>0.0 and st.id not in SUSTAIN:return {"error":"这个动作暂不支持指定时长。请试试“挥手，停两秒”。"}
	if seen.get("unit","")=="步" and st.id not in ["walk","run"]:return {"error":_REPEAT}
	if seen.has("continuous") and st.count<2:return {"error":"连续动作请写明 2 至 4 次。"}
	if st.smile and st.id=="smile":return {"error":"请直接写“微笑”，或写“笑着挥挥手”。"}
	st["_seen"]=seen
	return st

static func _pair(left: String, right: String) -> Dictionary:
	var a := _single(left)
	var b := _single(right)
	if a.has("error"):return a
	if b.has("error"):return b
	if a.get("mood","")!="" and b.get("mood","")!="" and a.mood!=b.mood:return {"error":"同时做的动作只能带一种心情。"}
	var mood:String=a.get("mood","") if a.get("mood","")!="" else b.get("mood","")
	if a.id=="walk" or b.id=="walk":
		var walk: Dictionary=a if a.id=="walk" else b
		var upper: Dictionary=b if a.id=="walk" else a
		if upper.id not in ["wave","nod","shake"]:return {"error":_PARALLEL}
		if upper.both:return {"error":"走路挥手时要留一只手提裙。试试“边走边用右手挥手”。"}
		if upper._seen.has("speed") and walk._seen.has("speed") and upper.speed!=walk.speed:
			return {"error":"同时做的两个动作请用相同速度。"}
		if not walk._seen.has("count"):walk.count=3
		if upper._seen.has("speed"):walk.speed=upper.speed
		if upper._seen.has("amount"):walk.amount=upper.amount
		walk.smile=walk.smile or upper.smile
		walk.camera=upper.camera
		walk.mood=mood
		walk.side=upper.side
		walk.parallel=upper.id
		walk["parallel_count"]=upper.count
		return walk
	if b.id=="wave":
		var swap := b
		b=a
		a=swap
	if a.id!="wave" or b.id not in ["nod","shake"]:return {"error":_PARALLEL}
	for key in ["speed","amount","count"]:
		if b._seen.has(key):
			if a._seen.has(key) and a[key]!=b[key]:return {"error":"同时做的动作请用相同速度、幅度和次数。"}
			a[key]=b[key]
	a.smile=a.smile or b.smile
	a.parallel=b.id
	a.mood=mood
	return a

static func _clause(s: String) -> Dictionary:
	for marker in ["一边","边"]:
		if s.begins_with(marker):
			var pos := s.find(marker,marker.length())
			if pos<0:return {"error":_PARALLEL}
			return _pair(s.substr(marker.length(),pos-marker.length()),s.substr(pos+marker.length()))
	for marker in ["的同时","同时"]:
		if marker in s:
			var split := s.split(marker,true)
			if split.size()!=2:return {"error":_PARALLEL}
			return _pair(split[0],split[1])
	return _single(s)

## A narrow second pass for conversational word order. Keep the original
## spelling for saved alias names and never skip an unknown clause.
static func _spoken(text: String) -> String:
	var s := _normalize(text).trim_prefix("，").trim_suffix("吧")
	if s.ends_with("，"):return text
	if s.begins_with("我想让"):s=s.trim_prefix("我想")
	for role in ["让大小姐","大小姐"]:
		if s.begins_with(role):
			s=s.trim_prefix(role).trim_prefix("，")
			break
	s=RegEx.create_from_string("(，|然后|再)让她(?!，|再|然后|最后|$)").sub(s,"$1",true)
	# Only a complete farewell word may contain 别; the separate negation stays.
	s=RegEx.create_from_string("挥手告别(?=$|，|然后|再|最后)").sub(s,"挥手",true)
	s=s.replace("看着镜头挥","向镜头挥")
	var target := "(向镜头|朝镜头|对镜头|对着镜头|朝着镜头|向着镜头|对着我|向我|对我|朝我)"
	var adverbs := "((?:微笑着|笑着|轻轻地?|慢慢地?|用?[左右双]手){1,3})"
	s=RegEx.create_from_string(target+adverbs+"(?=挥|招|摆摆手|打招呼|打个招呼)").sub(s,"$2$1",true)
	s=RegEx.create_from_string(target+"(挥挥|挥|招招|招)(左|右|双)手").sub(s,"$3手$1$2手",true)
	# A comma can separate either form of the paired conjunction.
	s=RegEx.create_from_string("(^|，)(一?边)([^，]+)，一?边").sub(s,"$1$2$3$2",true)
	s=RegEx.create_from_string("(^|，)(微笑着|笑着)(一?边)").sub(s,"$1$3$2",true)
	return s

static func parse(text: String) -> Dictionary:
	if text.length()>MAX_CHARS:return _parse_exact(text)
	if "再" in text:
		var source := _normalize(text)
		var empty := "(?:^|，)(?:然后再|之后再|最后再|随后再|接着再|再)，(?:然后|之后|最后|接着|随后|再)"
		if "再，" in source and _match(empty,source)!=null:return _err("两个连接词之间缺少动作。"+_SAMPLE)
	var exact := _parse_exact(text)
	if exact.ok:return exact
	var spoken := _spoken(text)
	if spoken==text:return exact
	var retry := _parse_exact(spoken)
	return retry if retry.ok else exact

static func _parse_exact(text: String) -> Dictionary:
	if text.length()>MAX_CHARS:return _err("内容过长，每次最多 %d 个字。"%MAX_CHARS)
	var s := _normalize(text)
	if s.is_empty():return _err("请先输入动作。"+_SAMPLE)
	var parts := _split(s)
	if parts.is_empty():return _err("请补全每个动作。"+_SAMPLE)
	var steps: Array[Dictionary] = []
	var i := 0
	while i<parts.size():
		if steps.size()>=MAX_STEPS:return _err("动作太多，每次最多 %d 个动作。"%MAX_STEPS)
		var phrase := parts[i]
		i+=1
		for marker in ["一边","边"]:
			if phrase.begins_with(marker) and phrase.find(marker,marker.length())<0 and i<parts.size() and parts[i].begins_with(marker):
				phrase+=parts[i]
				i+=1
				break
		if i<parts.size() and parts[i].begins_with("同时"):
			phrase+=parts[i]
			i+=1
		if phrase in ["三连击","三段连击","三连斩","三连","轻击三连"]:
			if steps.size()+3>MAX_STEPS:return _err("三连斩需要留出三个动作的位置。")
			for name in ["slash","reverse","finish"]:
				var combo:=_new()
				combo.id=name
				steps.append(combo)
			continue
		var step := _clause(phrase)
		if step.has("error"):return _err("第 %d 个动作未执行。%s"%[steps.size()+1,step.error])
		step.erase("_seen")
		if step.get("mood","")=="":step.erase("mood")
		steps.append(step)
	return {"ok":true,"error":"","steps":steps}
