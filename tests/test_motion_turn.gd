extends SceneTree
## Synthetic yaw and plant checks. No rig, input events, renderer or assets.
const Player=preload("res://addons/aster_motion/motion_player.gd")
var checks:=0
var failures:=0

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		if failures<6:push_error(what)
		failures+=1

func _initialize()->void:
	for hz in [30,60,120]:
		for angle in [-360,-180,-90,90,180,360]:
			for stop_at in [-1.,.07,.126,.25,.38,.489,.532,.655,.781,.92]:
				trial(hz,angle,stop_at)
	var p:=Player.new()
	check(p.play([{"id":"turn","side":1,"degrees":180}]),"load")
	for _i in 34:p.tick(1./60.)
	p.stop(.0)
	check(not p.active and p.toe_lift==Vector2.ZERO and p.turn_delta==.0,"immediate reset")
	print("PIVOT ",checks-failures,"/",checks," failures ",failures)
	quit(int(failures!=0))

func trial(hz:int,angle:int,stop_at:float)->void:
	var p:=Player.new()
	check(p.play([{"id":"turn","degrees":absi(angle),"side":-signi(angle)}]),"build")
	var root_yaw:=.0
	var world:=Vector2.ZERO
	var raised:=Vector2.ZERO
	var stopped:=false
	var frames:=0
	while p.active:
		if stop_at>=.0 and not stopped and p.score.u>=stop_at:
			stopped=true
			p.stop(.42)
			p.stop(.42)
			check(p.toe_lift.is_equal_approx(raised),"cancellation must not drop the foot")
		p.tick(1./hz)
		root_yaw+=p.turn_delta
		if stopped:check(p.turn_delta==.0,"no post-cancel steering")
		if not stopped and p.active and p.score.u>.22 and p.score.u<.78:
			check(absf(p.turn_delta)>.000001,"no mid-turn root stalls")
		check(minf(p.toe_lift.x,p.toe_lift.y)==.0,"at least one foot planted")
		for i in 2:
			var heading:=root_yaw+p.toe_angle[i]
			if p.toe_lift[i]==.0 and raised[i]==.0:
				check(absf(heading-world[i])<.000002,"planted foot moved")
			check(absf(heading-world[i])*hz<8.25,"shoe sweep speed")
			world[i]=heading
		raised=p.toe_lift
		frames+=1
		if frames>hz*6:break
	check(not p.active and p.toe_lift==Vector2.ZERO and p.toe_angle==Vector2.ZERO,"final stance")
	if not stopped:check(absf(rad_to_deg(root_yaw)-angle)<.001,"wrong turn angle")
