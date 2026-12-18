extends SceneTree
const Follow = preload("res://addons/aster_motion/secondary_follow.gd")
var failures := 0
var count := 0

func expect(ok: bool, name: String) -> void:
	count += 1
	if not ok:
		failures += 1
		if failures <= 5:push_error(name)

func exercise(fps: int) -> void:
	var dt := 1.0 / fps
	var quick := Follow.new()
	var slow := Follow.new()
	expect(quick.configure(2.8, 0.82, 0.5, 0.25), "Configure shorter strand")
	expect(slow.configure(1.3, 0.66, 0.5, 0.25), "Configure longer strand")
	var best_short := Vector2(-1.0, 0.0)
	var best_long := best_short
	var driver := Vector3.ZERO
	# Two cycles per three seconds, measuring the crest at t=3.
	for i in range(4 * fps + 1):
		var t := i * dt
		driver = Vector3(0.12*cos(t*TAU/1.5), 0.025*sin(t*TAU), 0.0)
		var a := quick.advance(dt,driver)
		var b := slow.advance(dt,driver)
		expect((b - driver - slow.lag).length() < 1.e-6, "Absolute and additive outputs")
		expect(absf(a.z) + absf(b.z) < 1.e-6, "No cross-channel motion")
		if t < 2.75:continue
		if a.x > best_short.x:best_short = Vector2(a.x,t)
		if b.x > best_long.x:best_long = Vector2(b.x,t)
	var lag_a := best_short.y - 3.0
	var lag_b := best_long.y - 3.0
	print("SECONDARY_PHASE ",fps," Hz ",lag_a," / ",lag_b," s")
	expect(lag_a > 0.05 and lag_a < 0.14 and lag_b > lag_a+0.04 and lag_b < 0.27, "Peak timing by length")
	for i in 3*fps:
		slow.advance(dt, driver)
	expect(slow.lag.length() < 1.e-5 and slow.velocity.length() < 1.e-4, "Settle to rest")
	var peak := 0.0
	slow.advance(dt,Vector3.ZERO,true)
	for i in fps:
		peak = maxf(peak,slow.advance(dt,Vector3.RIGHT*0.1).x)
	expect(peak > 0.102 and peak < 0.11, "Small overshoot")
	expect(slow.advance(dt,Vector3.LEFT) == Vector3.LEFT and slow.velocity == Vector3.ZERO, "Teleport")
	expect(slow.advance(dt,Vector3.LEFT*0.9,true) == Vector3.LEFT*0.9 and slow.lag==Vector3.ZERO, "Cut")
	expect(slow.advance(0.125,Vector3.LEFT*0.8)==Vector3.LEFT*0.8 and slow.velocity==Vector3.ZERO, "Long interval")
	expect(slow.advance(dt,Vector3.INF)==Vector3.ZERO and not slow.ready, "Clean invalid driver")
	expect(slow.advance(dt,driver)==driver, "No stale memory")
	slow.reset()
	expect(not slow.ready and slow.lag==Vector3.ZERO and slow.velocity==Vector3.ZERO, "Reset")

func ramp(ratio: float) -> void:
	var reference := Follow.new()
	var variable := Follow.new()
	reference.configure(2.1,ratio)
	variable.configure(2.1,ratio)
	var step := 1.0/120.0
	var i := 0
	var k := 0
	var widths := PackedInt32Array([1,3,2,4])
	reference.advance(step,Vector3.ZERO)
	variable.advance(step,Vector3.ZERO)
	for direction: Vector3 in [Vector3.RIGHT,Vector3.DOWN,Vector3.BACK]:
		var first := reference.value
		# Each step uses a piecewise linear driver, identical in both runs.
		for block in 24:
			var n := widths[block%4]
			for j in n:
				i += 1
				reference.advance(step,first+direction*((i-k)*step))
			variable.advance(n*step,first+direction*((i-k)*step))
			expect((reference.value-variable.value).length() < 4.e-6, "Variable tick displacement")
			expect((reference.velocity-variable.velocity).length() < 6.e-5, "Variable tick velocity")
		k = i

func _initialize() -> void:
	for fps in [30,60,120]:exercise(fps)
	for ratio in [0.37,0.72,0.999999,1.0]:ramp(ratio)
	var v := Follow.new()
	expect(not v.configure(-0.1,0.7) and not v.configure(2.0,NAN), "Reject invalid coefficients")
	expect(not v.configure(2.0,0.6,INF) and not v.configure(2.0,0.6,0.5,-0.1),"Reject invalid bounds")
	expect(v.configure(1.4,0.69,0.0,0.03),"Physical travel limit")
	v.advance(1.0/60.0,Vector3.ZERO)
	for i in 120:
		var target := Vector3(0.1*i,0.3*cos(0.1*i),0.0)
		v.advance(1.0/60.0,target)
		expect(v.lag.length() <= 0.030001, "Bound angular or linear excursion")
	print("SECONDARY_FOLLOW ",count-failures,"/",count)
	quit(int(failures>0))
