extends SceneTree
const Score = preload("res://addons/aster_motion/motion_score.gd")
var checks := 0
var failed := 0

func check(ok: bool, msg: String):
	checks+=1
	if not ok:
		if failed<5: push_error(msg)
		failed+=1

func _initialize():
	var s=Score.new()
	check(not s.advance(.2),"empty")
	check(s.build([{"id":"look","side":-1},{"id":"wait","seconds":2.5},{"id":"wave","count":3,"parallel":"nod"},{"id":"reset"}]),"valid")
	check(s.steps.size()==3 and s.steps[0].hold==2.5,"hold folded")
	check(s.seek(1.2) and s.holding and is_equal_approx(s.u,.5) and s.attention().x==1.,"steady")
	check(s.seek(s.steps[0].end) and s.index==1 and s.u==.0 and s.started and s.attention().x==1.,"carry")
	check(not s.seek(s.duration) and s.completed and s.attention()==Vector3.ZERO,"terminal")
	check(s.seek(1.1) and s.index==0 and s.holding,"backward")
	var duration=s.duration
	for err in [[],[0],[{}],[{"id":"x"}],[{"id":"nod","speed":NAN}],[{"id":"blink","amount":INF}],[{"id":"nod","count":1.5}],[{"id":"wait","seconds":-1.}],[{"id":"look","camera":"yes"}],[{"id":"open","side":-3}],[{"id":"turn","degrees":0.}],[{"id":"wave","parallel":"jump"}],[{"id":"sway","count":4,"speed":.6}],[{"id":"jump"},{"id":1}]]:
		check(not s.build(err) and s.duration==duration and s.index==0,"atomic "+str(err))
	check(not s.advance(-.01) and not s.seek(INF) and s.time==1.1,"invalid clock")
	var src=[{"id":"turn","count":3,"side":-1,"degrees":90.}]
	check(s.build(src) and s.steps.size()==3,"repetition")
	src[0].side=1
	check(s.steps[2].side==-1,"copy")
	for id in Score.LENGTH:
		for rate in [.6,1.,1.4]:
			var item={"id":id,"count":2,"speed":rate}
			check(s.build([item]),"build "+id)
			var q=Score.new()
			q.build([item])
			var last=-1.
			var previous=-1
			for n in 100:
				var t=n*s.duration/100.
				var ok=s.seek(t)
				var other=q.advance(.0 if n==0 else q.duration/100.)
				check(ok and other and s.u>=0.0 and s.u<=1.0 and s.index>=previous and (s.index!=previous or s.u>=last),"clock "+id)
				check(absf((q.index+q.u)-(s.index+s.u))<.00001,"seek "+id)
				previous=s.index
				last=s.u
	check(absf(Score.smooth5(.5)-.5)<.000001 and Score.smooth5(-1)==0. and Score.smooth5(2)==1.,"ease")
	print("SCORE ",checks-failed,"/",checks," failed ",failed)
	quit(int(failed>0))
