extends SceneTree
const Player=preload("res://addons/aster_motion/motion_player.gd")
const Expr=preload("res://addons/aster_motion/facial_cue.gd")
const Words=preload("res://addons/aster_motion/motion_text.gd")
var n:=0
var failures:=0
func check(test:bool,note:String):
 n+=1
 if not test:
  if failures<7:printerr("BAD ",note)
  failures+=1
func _initialize():
 var p=Player.new()
 for key in Words.FEELINGS:
  check(Expr.VALUES.has(key),"unknown cue "+key)
  for text in Words.FEELINGS[key]:
   var parsed=Words.parse(text)
   check(parsed.ok and parsed.steps.size()==1 and parsed.steps[0].get("mood","")==key,"alias "+key+" "+text)
  var label=Words.FEELINGS[key][0]
  check(p.say(label+"一秒"),"build "+key)
  p.tick(.01)
  var peak=0.
  while p.tick(1./60.):
   var f=p.pose.face
   peak=maxf(peak,f.weight)
   check(is_finite(f.smile+f.brow+f.lids+f.wink+f.grin+f.joy+f.jaw+f.tilt+f.gaze.x+f.gaze.y),"finite "+key)
   check(absf(f.tilt)<.18 and f.gaze.length()<.13 and f.weight<=1. and f.weight>=.0,"bounds "+key)
   check(f.wink<.000001 or key=="wink","wink split")
  check(peak>.995 and p.pose.face.weight==.0,"reset "+key)
 for text in ["好奇地向右看，俏皮地挥两次手，再害羞地提裙行礼","一边开心地走三步一边挥手","微微惊讶，再露出好奇的表情","快步向前走两步，眨一只眼，挥手"]:
  check(p.say(text),text+" "+p.reason)
 for text in ["露出长长的句子","不要害羞","眨一只眼加十次","边生气地点头边开心地挥手","伸手，禁止跳","惊讶十七秒"]:
  check(not p.say(text),text)
 for row in [{"id":"emotion","mood":"XYZ"},{"id":"emotion","mood":"res://anything"},{"id":"emotion","mood":22}]:
  check(not p.play([row]),"invalid "+str(row))
 print("FACIAL_CUE ",n-failures,"/",n)
 quit(1 if failures else 0)
