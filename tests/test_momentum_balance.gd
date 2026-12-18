extends SceneTree
const Filter = preload("res://addons/aster_motion/momentum_balance.gd")
var checks := 0
var failed := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func _initialize() -> void:
	for size in [0.5, 1.0, 1.8]:
		var low := scenario(size, 30, 1.5)
		var mid := scenario(size, 60, 2.1)
		var high := scenario(size, 120, 3.0)
		check((low-mid).length() < 0.008 and (mid-high).length() < 0.008, "rate stability")
		print("size ",size," 30/60/120 Hz peak radians ",low,mid,high)
	var f := Filter.new()
	var p := Vector2.ZERO
	var t := 1.0 / 60.0
	var v := Vector2(0, 2)
	f.advance(t,p,v,0,Vector2.ONE)
	f.advance(t,p,v,1.2,Vector2.ONE)
	check(f.tilt == Vector2.ZERO, "turning on the spot in a moving frame")
	f.advance(t,p,Vector2.ZERO,0,Vector2.ONE,1.0,Vector2(-0.1,0))
	check(f.tilt == Vector2.ZERO, "respect authored pitch")
	f.advance(t,p,v,0,Vector2.ONE)
	f.advance(t,p,Vector2.ZERO,0,Vector2.ONE)
	check(f.tilt.x < 0, "braking")
	f.advance(t,p+Vector2(5,0),v,0,Vector2.ONE)
	check(f.tilt == Vector2.ZERO and f.share_delta == 0, "teleport")
	f.advance(0.4,p,Vector2.ZERO,0,Vector2.ONE)
	check(f.tilt == Vector2.ZERO, "long frame")
	f.advance(t,p,v,0,Vector2.ZERO)
	check(f.support == Vector2.ZERO, "flight")
	f.advance(t,p,-v,0,Vector2.ONE)
	check(f.tilt.x < 0, "instantaneous reversal")
	var coast := f.tilt.length()
	f.advance(t,p,-v,0,Vector2.ONE,1.0,Vector2.ZERO,0.0)
	check(f.tilt.length() > 0.0 and f.tilt.length() < coast, "smooth release")
	for invalid in [0.0, -1.0, NAN, INF]:
		check(not f.advance(invalid,p,v,0,Vector2.ONE), "bad time")
		check(not f.advance(t,p,v,0,Vector2.ONE,invalid), "bad scale")
	check(not f.advance(t,p,Vector2.INF,0,Vector2.ONE), "bad velocity")
	print("MOMENTUM ",checks-failed,"/",checks)
	quit(int(failed>0))

func scenario(size: float, hz: int, cadence: float) -> Vector2:
	var f := Filter.new()
	var dt := 1.0 / hz
	var p := Vector2.ZERO
	var peak := Vector2.ZERO
	var shift := 0.0
	var factor := sqrt(size)
	var bounded := true
	var protected := true
	for k in hz * 4:
		var t := k * dt
		var yaw := clampf((t-0.25)*3.0,0.0,1.5)
		var vel := Vector2(sin(yaw),cos(yaw)) * (3.4 * factor * (1.0-smoothstep(1.3,1.5,t)))
		p += vel * dt
		var phase := sin(t * cadence * TAU)
		var feet := Vector2.ONE if absf(phase)<0.5 else Vector2.RIGHT if phase>0 else Vector2.DOWN
		var prev: Vector2 = f.tilt
		f.advance(dt,p,vel,yaw,feet,size)
		bounded = bounded and f.tilt.length() <= 0.06601 and (f.tilt-prev).length() < dt*0.691/factor
		protected = protected and is_equal_approx(f.support.x+f.support.y,1.0)
		if feet!=Vector2.ONE:
			protected = protected and f.support == feet and f.share_delta == 0
		peak = peak.max(-f.tilt)
		shift = maxf(shift,f.share_delta)
	check(peak.x > 0.014 and peak.y > 0.028, "brake and bank")
	check(shift > 0.025 and shift <= 0.0721, "bilateral transfer")
	check(f.tilt == Vector2.ZERO and f.share_delta == 0.0, "settled")
	check(bounded and protected, "rate and foot protection")
	return peak
