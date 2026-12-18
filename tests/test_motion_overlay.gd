extends SceneTree
const Player=preload("res://addons/aster_motion/motion_player.gd")
var count:=0
var bad:=0
func check(v:bool,msg:String):
	count+=1
	if not v:
		if bad<5:printerr("BAD ",msg)
		bad+=1
func _initialize():
	for key in ["边走边挥手","一边向前走三步一边笑着挥两次手","边左手挥手边走两步","边轻轻摇头边走四步","一边点头一边慢慢向前走","一边走一边向我挥手"]:
		for hz in [24,30,60,90]:
			var p=Player.new()
			if not p.say(key):check(false,key+p.reason);continue
			var q=p.score.current
			check(q.id=="walk" and q.parallel!="",key)
			if "两次" in key:check(q.parallel_count==2 and q.count==3,key)
			var high=Vector2.ZERO
			var distance=.0
			var head=.0
			while p.tick(1./hz,Vector2(.41,-.15)):
				distance+=p.forward/hz
				for i in 2:high[i]=maxf(high[i],p.pose.hands[i].weight)
				head=maxf(head,p.pose.head.length())
			check(distance>.13 and head>.043,key+" motion")
			if q.parallel=="wave":
				var side=0 if q.side<0 else 1
				check(high[side]>.95 and high[1-side]==.0,key+" hands")
			else:check(high==Vector2.ZERO,key+" kept hands")
	for key in ["边走边双手挥手","边走边跳","边快速走两步边慢慢挥手","一边跳一边挥手","边走边停两秒"]:
		check(not Player.new().say(key),key)
	for q in [{"id":"walk","parallel":"wave","parallel_count":0},{"id":"walk","parallel":"wave","both":true},{"id":"walk","parallel":"bow"},{"id":"turn","parallel_count":3}]:
		check(not Player.new().play([q]),str(q))
	print("MOTION_OVERLAY ",count-bad,"/",count)
	quit(1 if bad else 0)
