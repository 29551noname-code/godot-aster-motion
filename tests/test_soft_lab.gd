# SPDX-License-Identifier: MIT
extends SceneTree
const Scene=preload("res://demo/soft_lab/soft_lab.tscn")
var checks:=0
var failures:=0

func check(ok:bool,why:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var lab=Scene.instantiate()
	root.add_child(lab)
	lab.set_process(false)
	if not lab.ready_to_run:
		printerr("FAIL instrument startup")
		quit(1)
		return
	var sim=lab.sim
	check(lab.automatic and lab.locked and sim.step_count==600,"start with a live scope")
	var high:=0.
	var worst:=0.
	var low:=1.
	var hits:=0
	var valid:=true
	for k in 480:
		valid=valid and lab.advance_ticks(1)
		var a=sim.locked
		high=maxf(high,a.pad.compression)
		worst=maxf(worst,absf(a.ratio-1.))
		low=minf(low,sim.free.ratio)
		hits+=sim.ribbon.contacts
		if not is_finite(a.ratio) or a.pad.plane+.000001<a.height:valid=false
		if absf(sim.ribbon.points[0].y-(.062-sim.command))>.000001:valid=false
	check(valid and high>.005,"full cycle and attached marker")
	check(hits>0,"strip contacts the bench")
	check(worst<.00001 and low<.85,"constant volume and compressible comparison")
	lab.trigger(true)
	check(lab.advance_ticks(60) and not lab.automatic and lab.held,"hold to press")
	check(absf(sim.locked.pad.compression+sim.locked.pad.deflection-sim.TRAVEL)<1.e-6,"measured stroke split")
	check(sim.locked.width>sim.WIDTH and sim.free.width==sim.WIDTH,"radial bulge follows the constraint")
	var key:=InputEventKey.new()
	key.keycode=KEY_V
	key.pressed=true
	lab._unhandled_key_input(key)
	check(not lab.locked and not lab.automatic,"toggle the live comparison")
	lab._unhandled_key_input(key)
	lab.trigger(false)
	check(lab.advance_ticks(14) and not sim.locked.pad.sleeping(),"release transient")
	check(lab.advance_ticks(120) and sim.locked.pad.sleeping() and sim.free.pad.sleeping(),"settle to rest")
	check(absf(sim.locked.height-sim.HEIGHT)<1.e-6 and absf(sim.locked.width-sim.WIDTH)<1.e-6,"rest dimensions")
	lab.stroke(.6)
	check(lab.advance_ticks(120) and absf(sim.command-.006)<1.e-6,"set a partial stroke")
	lab.toggle_auto()
	check(lab.advance_ticks(480) and lab.automatic,"resume automatic cycling")
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	mouse.position=lab._origin()+lab.SLIDE.get_center()*lab._zoom()
	lab._gui_input(mouse)
	mouse.pressed=false
	lab._gui_input(mouse)
	check(not lab.automatic and absf(lab.goal-.5)<.001 and not lab.dragging,"click and hold a partial stroke")
	key.keycode=KEY_P
	lab._unhandled_key_input(key)
	var count:int=sim.step_count
	lab._process(.1)
	check(lab.paused and count==sim.step_count,"pause stops the clock")
	key.keycode=KEY_SPACE
	lab._unhandled_key_input(key)
	check(not lab.paused and lab.held and lab.advance_ticks(36),"Space starts a manual press")
	key.pressed=false
	lab._unhandled_key_input(key)
	check(not lab.held and lab.goal==0.,"key release retracts the head")
	key.keycode=KEY_A
	key.pressed=true
	lab._unhandled_key_input(key)
	check(lab.automatic,"A resumes automatic input")
	print("SOFT_LAB ",checks-failures,"/",checks,"  max volume error ",worst,"  free ratio ",low,"  ribbon contacts ",hits)
	lab.free()
	quit(0 if failures==0 else 1)
