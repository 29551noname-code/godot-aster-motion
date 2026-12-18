extends SceneTree
const P=preload("res://addons/aster_motion/motion_phrases.gd")
var tests:=0
var bad:=0
func check(v:bool,label:String):
	tests+=1
	if not v:
		bad+=1
		if bad<8:printerr("BAD ",label)
func _initialize():
	var p=P.new()
	var recipe="看向镜头，边走边挥手，最后双手提裙行礼"
	check(p.remember("月夜迎宾",recipe),p.message)
	check(not p.remember("月夜迎宾","微笑"),"duplicate")
	check(p.remember("晚宴开场","月夜迎宾，鞠躬"),p.message)
	var v=p.compile("先月夜迎宾，然后眨眼，晚宴开场")
	check(v.ok and v.steps.size()==8 and v.duration>10.,"chain")
	check(p.forget("月夜迎宾"),"forget")
	check(p.compile("晚宴开场").ok,"flat")
	check(not p.compile("月夜迎宾").ok,"removed")
	var raw=p.encode()
	var b=P.new()
	check(b.decode(raw) and b.names()==p.names() and b.encode()==raw,"round trip")
	for key in ["","挥手","停止","不要演","先来一个","很长的名字很长的名字很长的名字","x/y","等一秒","再见","打开手臂","然后","✿"]:
		check(not p.remember(key,"鼓掌三次"),key)
	for s in ["","晚宴开场，原地飞行","晚宴开场，停止","晚宴开场，".repeat(6)+"点头","晚宴开场，然后","挥手".repeat(1000)]:
		check(not p.compile(s).ok,"blocked "+s.left(20))
	for item in ["[1]",'{"format":1,"items":3}','{"format":2,"items":[]}','{"format":1,"items":[["甲乙","甲乙"]]}','{"format":1,"items":[["甲乙","点头"],["甲乙","鼓掌"]]}','{"format":1,"items":[["动作甲",12]]}',"invalid"]:
		check(not b.decode(item) and b.encode()==raw,"reject invalid")
	for i in 31:check(b.remember("动作%d"%i,"微笑"),"entry "+str(i))
	check(not b.remember("动作限额","点头"),"capacity")
	check(p.decode(b.encode()) and p.names().size()==32,"full")
	print("PHRASES ",tests-bad,"/",tests)
	quit(1 if bad else 0)
