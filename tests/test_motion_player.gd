extends SceneTree
const Player=preload("res://addons/aster_motion/motion_player.gd")
var count:=0
var failed:=0
func check(ok:bool,msg:String):
	count+=1
	if not ok:
		if failed<5:push_error(msg)
		failed+=1
func _initialize():
	var a:=Player.new()
	var b:=Player.new()
	for hz in [20,30,60,90,120]:
		for text in ["向左转九十度，点头，向右转九十度，原地跳一下","向左转一圈，向右转半圈，跳两次","鼓掌三次，向前走两步，挥手，双手提裙行礼","左手前伸，保持两秒，微笑，蹲下再站起来"]:
			check(a.say(text),text+a.reason)
			var jumps:=0
			var angle:=0.
			var last:=Vector2.ZERO
			var air:=Vector2.ZERO
			var frames:=0
			var k:=0
			while a.tick(1./hz):
				angle+=a.turn_delta
				if a.request_jump:jumps+=1
				check(not b.active and b.gain==0. and b.pose.id=="","separate state")
				check(minf(a.toe_lift.x,a.toe_lift.y)<.000001,"one foot planted")
				for foot in 2:
					var yaw:=angle+a.toe_angle[foot]
					if a.toe_lift[foot]==0. and air[foot]==0. and absf(yaw-last[foot])>.000002:k+=1
					last[foot]=yaw
					air[foot]=a.toe_lift[foot]
				frames+=1
				if frames>3000:break
			check(k==0,"no planted drift "+text)
			check(absf(angle-(PI if "半圈" in text else 0.))<.0001,"net rotation")
			check(jumps==(2 if "跳两次" in text else 1 if "跳一下" in text else 0),"jump edge "+str(jumps))
			check(not a.active and a.forward==0. and a.pose.id=="","end")
	check(a.say("挥手两次"),"wave")
	for n in 45:a.tick(1./60.)
	var x:=a.score.time
	check(not a.say("让手穿过墙壁") and a.score.time==x,"reject unknown")
	a.stop(.2)
	var prior=1.
	for n in 18:
		a.tick(1./60.)
		check(prior>=a.gain and a.turn_delta==0. and a.forward==0.,"fade")
		prior=a.gain
	check(not a.active,"released")
	check(b.say("向前走三步") and not b.tick(.21) and not b.active,"pause")
	print("PLAYER ",count-failed,"/",count," failures ",failed)
	quit(int(failed>0))
