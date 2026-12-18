extends SceneTree
## Integration test with a procedural, meter-scale fixture. No rig asset needed.
const Biped = preload("res://addons/aster_motion/kinetic_biped.gd")
const Shell = preload("res://addons/aster_motion/kinetic_shell.gd")
var checked := 0
var failed := 0

func expect(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		print("Mismatch: ",label)

func setup_radii() -> PackedFloat32Array:
	var radii := PackedFloat32Array()
	radii.resize(17)
	radii.fill(0.02)
	return radii

func isolated_pair(x: float) -> PackedVector3Array:
	var p := PackedVector3Array()
	for i in 17:
		p.append(Vector3(0.,0.5+0.2*i,0.))
	p[0] = Vector3.ZERO
	p[7] = Vector3(x,0.,0.)
	return p

func run(hz: float) -> void:
	var dt := 1.0 / hz
	var unit := Biped.new()
	expect(unit.configure(setup_radii()), "configure")
	expect(unit.field.pairs.size()==184, "default pair count")
	var last := isolated_pair(.053 + .8 * dt)
	var now := isolated_pair(.053)
	expect(unit.field.remember(last,last), "history")
	unit.begin()
	expect(unit.field.evaluate(dt,now,now), "approach")
	expect(unit.field.forecasts==1 and unit.field.correction[7].x>0., "palm anticipates trunk")
	expect(unit.finish(dt), "approach response")
	var previous := unit.drive[8]
	expect(previous>0. and unit.layers.skin[8]==0., "anticipate without pressure")
	expect(unit.field.remember(now,now), "save motion")
	# The next frame skips prediction (e.g. a reduced-cost update).
	# Fresh contact loads still work. Last frame's prediction must not recur.
	unit.begin()
	unit.load_span(13,.35,.75)
	expect(unit.finish(dt), "no new sweep")
	print("Hz ",hz," predicted drive ",previous," skipped update ",unit.drive[8])
	expect(unit.drive[8]==0. and unit.drive[9]>.3 and unit.layers.skin[9]>0., "stale forecast")
	expect(unit.field.history, "skip keeps motion history")
	unit.begin()
	var near := isolated_pair(.051)
	expect(unit.field.evaluate(dt,near,near) and unit.finish(dt), "resume")
	for k in int(hz):
		unit.begin()
		unit.finish(dt)
	expect(absf(unit.layers.skin[9])<.001 and absf(unit.layers.muscle[8])<.001, "settles")
	unit.reset()
	expect(not unit.field.history and unit.layers.live_count==0, "reset")
	expect(unit.configure(setup_radii(),true) and unit.field.pairs.size()==176, "external hands")
	var pair := isolated_pair(.01)
	pair[0]=Vector3.UP*.15
	pair[13]=Vector3.ZERO
	last=pair.duplicate()
	last[7]=Vector3(.07,0.,0.)
	unit.field.remember(last,last)
	unit.begin()
	expect(unit.field.evaluate(dt,pair,pair) and unit.field.forecasts==0 and unit.field.crossings==0, "exclusive hand pairs")
	var shell := Shell.new()
	var at := Vector3(.185,.5,0.)
	var correction := shell.project(at,.03,Vector3(.2,.7,0.),Vector3(.2,.3,0.),Vector3.RIGHT)
	expect(correction.x>.044 and correction.x<.046, "sleeve correction")
	unit.load_span(7,.0,clampf(correction.length()/.05,.0,1.))
	expect(unit.finish(dt) and unit.layers.skin[8]>0., "host routes sleeve load to skin")

func _initialize() -> void:
	for freq in [24.,30.,60.,120.,144.]:
		run(freq)
	print("KINETIC_BIPED ",checked-failed,"/",checked)
	quit(int(failed>0))
