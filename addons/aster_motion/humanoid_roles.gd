extends RefCounted
## Conservative common-name mapping. Explicit overrides always win.
## No partial hand chains and no "closest" string guesses.
const ROOTS={
	"hips":["Hips","J_Bip_C_Hips","下半身"],
	"chest":["UpperChest","Chest","J_Bip_C_UpperChest","J_Bip_C_Chest","上半身2","上半身２","上半身"],
	"head":["Head","J_Bip_C_Head","頭"]
}
const JOINT={
	"upper_arm":["UpperArm","UpperArm","腕"],
	"forearm":["LowerArm","LowerArm","ひじ"],
	"hand":["Hand","Hand","手首"],
	"thigh":["UpperLeg","UpperLeg","足"],
	"shin":["LowerLeg","LowerLeg","ひざ"],
	"foot":["Foot","Foot","足首"]
}
const DIGITS=["Thumb","Index","Middle","Ring","Little"]
const ALIAS=["親指","人指","中指","薬指","小指"]

static func _find(s:Skeleton3D,names:Array)->String:
	for key in names:
		if s.find_bone(key)>=0:return key
	return ""

static func _digit(s:Skeleton3D,side:int,digit:int,j:int)->String:
	var prefix:="Left" if side==0 else "Right"
	var label:="左" if side==0 else "右"
	var short_:="L" if side==0 else "R"
	var levels:=["Metacarpal","Proximal","Distal"] if digit==0 else ["Proximal","Intermediate","Distal"]
	var mmd:=j if digit==0 else j+1
	return _find(s,[prefix+DIGITS[digit]+levels[j],"J_Bip_"+short_+"_"+DIGITS[digit]+str(j+1),
		label+ALIAS[digit]+"０１２３"[mmd],label+ALIAS[digit]+str(mmd)])

static func resolve(s:Skeleton3D,overrides:Dictionary={},fingers:bool=true)->Dictionary:
	var map:=overrides.duplicate(true)
	if not is_instance_valid(s):return map
	for key in ROOTS:
		if map.has(key):continue
		var name_:=_find(s,[key]+ROOTS[key])
		if name_!="":map[key]=name_
	for side in 2:
		var pre:="left_" if side==0 else "right_"
		var label:="左" if side==0 else "右"
		var profile:="Left" if side==0 else "Right"
		var short_:="L" if side==0 else "R"
		for joint in JOINT:
			var k:String=pre+joint
			if map.has(k):continue
			var names:Array=JOINT[joint]
			var match_:=_find(s,[k,profile+names[0],"J_Bip_"+short_+"_"+names[1],label+names[2]])
			if match_!="":map[k]=match_
		var middle:=pre+"middle"
		if not map.has(middle):
			var mark:=_find(s,[middle,_digit(s,side,2,0)])
			if mark!="":map[middle]=mark
		if not fingers or map.has(pre+"fingers") or not map.has(middle):continue
		var chains:=[]
		for digit in 5:
			var row:=[]
			for j in 3:
				var item:=_digit(s,side,digit,j)
				if item.is_empty():break
				row.append(item)
			if row.size()!=3:break
			chains.append(row)
		if chains.size()==5 and chains[2][0]==map[middle]:map[pre+"fingers"]=chains
	return map