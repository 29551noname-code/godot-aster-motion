extends SceneTree
const Phrases=preload("res://addons/aster_motion/motion_phrases.gd")
var n=0
var errors=0
func verify(v,hint):
	n+=1
	if not v:
		errors+=1
		printerr("BAD ",hint)
func _initialize():
	var p=Phrases.new()
	var key="向镜头轻轻挥手"
	var old=JSON.stringify({"format":1,"items":[[key,"点头"],["晚宴致意","鞠躬"]]})
	verify(p.decode(old),"prior alias import")
	var result=p.compile(key)
	verify(result.ok and result.steps[0].id=="nod","old alias precedence")
	verify(p.compile("晚宴致意").steps[0].id=="bow","other aliases survive")
	verify(p.forget(key),"removal")
	verify(p.compile(key).steps[0].camera,"built-in after removal")
	verify(not p.remember(key,"点头"),"reserved for new aliases")
	verify(not p.decode(JSON.stringify({"format":1,"items":[["挥手","点头"]]})),"old reserved names")
	for pair in [["先让大小姐看向镜头，再挥两次手，最后双手提裙行礼",["look","wave","curtsy"]],["一边走，边点头",["walk"]],["挥手告别",["wave"]],["跟我打个招呼吧",["wave"]],["麻烦，先看镜头，再微笑",["look","smile"]]]:
		var answer=p.compile(pair[0])
		var ids=[]
		for item in answer.steps:ids.append(item.id)
		verify(answer.ok and ids==pair[1],pair[0])
	var right=p.compile("朝镜头用右手挥两下")
	verify(right.ok and right.steps[0].side==1 and right.steps[0].camera and right.steps[0].count==2,"hand selection")
	var smiling=p.compile("对着镜头笑着挥挥手")
	verify(smiling.ok and smiling.steps[0].camera and smiling.steps[0].smile,"smile")
	for prompt in ["挥手，让她","挥手，吧","大小姐，挥手，然后再，最后点头","向镜头笑着别挥手","先让她挥手，别挥手告别","让大小姐先不要挥手告别","先让她点头，然后让她别挥手","边走边用双手朝镜头挥手","让她先挥手，麻烦去开门","先向镜头轻轻挥手，最后","麻烦让角色挥手，取消","我想让她快速慢慢挥手"]:
		var item=p.compile(prompt)
		verify(not item.ok and item.steps.is_empty(),prompt)
	for label in ["取消","拒绝","无须","无需","避免"]:
		var bank=Phrases.new()
		verify(not bank.remember(label,"挥手"),"reserved new "+label)
		var stored=JSON.stringify({"format":1,"items":[[label,"挥手"],["开场礼","点头"]]})
		verify(bank.decode(stored),"load old "+label)
		var input=bank.compile("开场礼，"+label)
		verify(not input.ok and input.steps.is_empty(),"deactivate "+label)
		verify(bank.compile("开场礼").ok and bank.forget(label),"remain usable "+label)
	print("MOTION_SPOKEN ",n-errors,"/",n)
	quit(1 if errors else 0)
