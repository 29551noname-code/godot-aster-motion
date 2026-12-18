extends SceneTree
const Motion = preload("res://addons/aster_motion/motion_text.gd")
var total := 0
var failed := 0

func check(ok: bool, hint: String) -> void:
	total+=1
	if not ok:
		failed+=1
		if failed<24:printerr("BAD ",hint)

func good(text: String, expected: Array) -> void:
	var answer := Motion.parse(text)
	if not answer.ok or not answer.error.is_empty() or answer.steps.size()!=expected.size():
		check(false,text+" → "+str(answer))
		return
	check(answer.steps.is_typed() and answer.steps.get_typed_builtin()==TYPE_DICTIONARY,text+" steps type")
	for i in expected.size():
		var st: Dictionary=answer.steps[i]
		var exp: Dictionary={"id":expected[i]} if expected[i] is String else expected[i]
		for k in exp:
			check(st.has(k) and st[k]==exp[k],text+" "+str(st)+" expected "+str(exp))
		check(st.size()==13 and not st.has("_seen"),"step shape "+str(st))
		check(st.count is int and st.count>=1 and st.count<=4 and st.side in [-1,0,1] and st.pitch in [-1,0,1],text+" discrete controls")
		check(st.speed is float and st.speed>=.6 and st.speed<=1.4 and st.amount is float and st.amount>=.5 and st.amount<=1.2,text+" modifiers")
		check(st.degrees is float and st.seconds is float and st.smile is bool and st.camera is bool and st.both is bool and st.parallel is String,text+" control types")

func bad(text: String) -> void:
	var answer := Motion.parse(text)
	check(not answer.ok and not answer.error.is_empty() and answer.steps.is_empty(),"reject "+text+" → "+str(answer))

func _initialize() -> void:
	good("向右看，轻轻点头，再挥两次手，最后双手提裙行礼",[{"id":"look","side":1},{"id":"nod","amount":.68},{"id":"wave","count":2},{"id":"curtsy","both":true}])
	good("先往前走三步，慢慢转向左边，笑着挥挥手",[{"id":"walk","count":3},{"id":"turn","side":-1,"degrees":90.,"speed":.75},{"id":"wave","smile":true}])
	good("看向镜头，停两秒，鞠躬",[{"id":"look","camera":true},{"id":"wait","seconds":2.0},"bow"])
	good("请让角色先抬头，然后低头，最后回正。",[{"id":"look","pitch":1},{"id":"look","pitch":-1},{"id":"look","pitch":0,"camera":false}])
	good("向左看，点点头，摇摇头，慢慢地行屈膝礼",[{"id":"look","side":-1},"nod","shake","curtsy"])
	good("向前走两步再右转90度然后挥手两次",[{"id":"walk","count":2},{"id":"turn","degrees":90.,"side":1},{"id":"wave","count":2}])
	good("先向前跑四步，原地跳一下，蹲下再站起来，回到站姿",[{"id":"run","count":4},"jump","crouch","reset"])
	good("向右伸手；用左手指向前方。伸出右手指向左边",[{"id":"reach","side":1,"direction":1},{"id":"reach","direction":0,"side":-1},{"id":"reach","direction":-1,"side":1}])
	good("左手放在胸前，行抚胸礼，再展开双臂，双手交叠在身前",[{"id":"greet","side":-1},"greet",{"id":"open","both":true},"fold"])
	good("轻摆、跳舞、微笑、眨两下眼睛、鼓掌三次",["sway","sway","smile",{"id":"blink","count":2},{"id":"clap","count":3,"both":true}])
	good("左转，向右转九十度；转身；向左转半圈；原地旋转一圈；转两圈",[{"degrees":90.,"side":-1},{"degrees":90.,"side":1},{"degrees":180.},{"degrees":180.},{"degrees":360.},{"degrees":360.,"count":2}])
	good("转一百八十度，向左转三百六十度，往右转４５°",[{"degrees":180.},{"degrees":360.},{"side":1,"degrees":45.}])
	good("等半秒，等一秒半，停留零点五秒，停 0.2 秒，站着不动两秒，暂停十秒",[{"seconds":.5},{"seconds":1.5},{"seconds":.5},{"seconds":.2},{"id":"wait","seconds":2.0},{"seconds":10.0}])
	good("一边挥手一边点头，边摇头边右手挥手",[{"id":"wave","parallel":"nod"},{"id":"wave","parallel":"shake","side":1}])
	good("一边慢慢点头，一边左手挥手两次",[{"id":"wave","side":-1,"speed":.75,"count":2,"parallel":"nod"}])
	good("笑着挥手，同时点头",[{"id":"wave","smile":true,"parallel":"nod"}])
	good("右手轻轻地挥两次手，再快速向前走三步，然后鞠躬后站好",[{"id":"wave","side":1,"amount":.68,"count":2},{"id":"walk","count":3,"speed":1.28},"bow","reset"])
	good("举起左手挥挥手，双手挥手，挥右手",[{"id":"wave","side":-1},{"id":"wave","both":true},{"id":"wave","side":1}])
	good("点头→微笑 -> 眨眼\n拍手，站好！",["nod","smile","blink","clap","reset"])
	good("连续点头两次，鞠个躬",[{"id":"nod","count":2},"bow"])
	good("看向镜头两秒，鞠躬一秒半，微笑持续三秒，双手前伸2秒",[{"id":"look","camera":true,"seconds":2.0},{"id":"bow","seconds":1.5},{"id":"smile","seconds":3.0},{"id":"reach","direction":0,"both":true,"seconds":2.0}])
	good("快速张开双臂0.5秒，双手提裙行礼两秒，双手交叠在身前保持一秒，抚胸礼半秒，蹲下3秒",[{"id":"open","seconds":.5},{"id":"curtsy","seconds":2.0},{"id":"fold","seconds":1.0},{"id":"greet","seconds":.5},{"id":"crouch","seconds":3.0}])
	good("向前慢慢走两步，往左轻轻转身，再快点头三次",[{"id":"walk","count":2,"speed":.75},{"id":"turn","side":-1,"amount":.68},{"id":"nod","count":3,"speed":1.28}])
	good("缓缓地向右侧看一眼，微微一笑，伸出左手，向右伸手",[{"id":"look","side":1},"smile",{"id":"reach","side":-1,"direction":0},{"id":"reach","side":1,"direction":1}])
	for s in ["伸手向","向右伸手指向","左转向","转右边","转向前","转向","转朝","转向90度","朝转向左","站着不动1秒后跑去","站着不动时挥手","双手向左伸手","双手放在胸前","抬头-2秒","鞠躬一两秒","停止转身","摇头一秒","挥手两秒","看向镜头0秒","蹲下十一秒","连续点头一次","边点头三次边挥手两次","一边慢慢挥手一边快速点头","拇指向前","微笑两次两秒前跳","请别跑","抬手伸出头"]:
		bad(s)
	for s in ["","  ","先","挥手然后","先挥手，再","不要挥手","请不要向左转","挥手，然后别跳","禁止点头","不要先挥手再点头","挥手并删除文件","挥手前先跑","挥手+点头","跑去开门","转身挥手","跳下悬崖","攻击","拍手前向右看","微笑？","挥手，未知，跳","挥手，跳楼","暂停99秒","等十一秒","停0秒","停0.1秒","停-1秒","等一两秒","停1e2秒","停nan秒","转零度","转361度","转四百五十度","挥手零次","点头五次","跳9999次","往前走两次步","点头向右","向右转左边","向右转九十","一边跳一边挥手","一边挥手","一边点头一边摇头","左手点头","右手提裙","左手鼓掌","用双手行抚胸礼","快快速挥手","慢慢快速点头","挥手两步","挥手一百次","先帮我攻击再挥手","挥手然后跳四下再前走四步再自毁","挥手/点头","../挥手","挥手;quit()","OS.execute('挥手')","[url]挥手[/url]","挥手".repeat(130),"点头，".repeat(17)]:
		bad(s)
	var a := Motion.parse("挥手")
	var b := Motion.parse("挥手")
	if a.ok and b.ok:
		a.steps[0].count=3
		check(b.steps[0].count==1,"no shared dictionary state")
	print("MOTION_TEXT ",total-failed,"/",total)
	quit(int(failed>0))
