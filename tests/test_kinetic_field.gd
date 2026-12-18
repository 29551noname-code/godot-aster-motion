extends SceneTree
const Field = preload("res://addons/aster_motion/kinetic_field.gd")
const Layers = preload("res://addons/aster_motion/kinetic_layers.gd")
var checks := 0
var errors := 0

func require(ok: bool, label: String):
	checks += 1
	if not ok:
		errors += 1
		if errors < 10:
			push_error(label)

func pose(x: float, y: float = 0.) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x,0,0), Vector3(y,0,0)])

func _initialize():
	var f = Field.new()
	require(not f.configure([0.02,0.02],[0,0],[0,1]), "same group")
	require(not f.configure([0.02,-0.02],[0,1],[0,1]), "negative size")
	require(not f.configure([0.02,0.02],[0,1],[0,2]), "missing limb")
	require(f.configure([0.02,0.02],[0,-1],[0,1]), "setup")
	for rate in [24.,30.,60.,120.,144.]:
		var q = pose(0.053)
		var b = pose(0.053+0.8/rate)
		f.remember(b,b)
		require(f.evaluate(1./rate,q,q) and f.forecasts==1 and f.crossings==0,"forecast")
		require(f.risk[0]>0.1 and f.risk[0]<1.0 and f.correction[0].x>0.0 and f.correction[1]==Vector3.ZERO,"approach")
		require(absf(f.time_to_contact[0] - (0.013-f.skin)/0.8)<0.0005,"time of impact")
		f.remember(q,q)
		require(f.evaluate(1./rate,b,b) and not f.forecasts and f.correction[0]==Vector3.ZERO,"escape")
		q=pose(.04)
		f.remember(q,q)
		require(f.evaluate(1./rate,q,q) and not f.candidates and f.moving==0,"no rest offset")
		b=pose(.04-.02,-.02)
		require(f.evaluate(1./rate,b,b) and f.forecasts==0 and f.crossings==0,"common velocity")
		q=pose(.09)
		f.remember(q,q)
		b=pose(-.092)
		require(f.evaluate(1./rate,b,b) and f.crossings==1 and f.correction[0].x>.13,"anti tunnelling")
		require(f.evaluate(.19,b,b) and f.moving==0 and f.crossings==0,"invalid history")
	q_invalid(f)
	for rate in [30,60,90,120]:
		response(rate)
	print("KINETIC ", checks-errors, "/", checks)
	quit(int(errors>0))

func q_invalid(f):
	require(not f.evaluate(.01,[Vector3.INF, Vector3.ZERO], pose(.1)) and not f.history, "nonfinite")
	require(not f.evaluate(.01,[],[]) and not f.valid, "malformed")
	require(not f.evaluate(0.,pose(0.),pose(0.)), "zero dt")
	require(f.configure([.02,.02],[1,0],[0,1]), "reset config")
	var q=pose(.09,-.09)
	f.remember(q,q)
	var b=pose(-.05,.05)
	require(f.evaluate(1./30.,b,b) and f.crossings==1 and f.correction[0].x>0. and (f.correction[0]+f.correction[1]).length_squared()<1.e-10, "paired")

func response(rate: int):
	var m=Layers.new()
	require(not m.configure(3,[0,1,1,0]), "no duplicate")
	require(not m.configure(3,[0,2],[-1.]), "weight")
	require(m.configure(4,[0,1,1,2]), "graph")
	var zero=PackedFloat32Array([0.,0.,0.,0.])
	var input=PackedFloat32Array([.88,0.,0.,0.])
	var p=PackedFloat32Array([.67,0.,0.,0.])
	for tick in rate:
		require(m.advance(1./rate,input,p),"advance")
		if tick == 0:
			require(m.fascia[0]<m.muscle[0] and m.fascia[1] > 0. and m.shear[0]<0., "lag + direction")
		require(m.envelope[3] == 0. and m.envelope[2]==0. and m.skin[1]==0.0, "sparse")
		require(m.skin[0]<=1.12 and m.skin[0]>=-.12, "bounded")
	require(abs(m.fascia[0]+m.fascia[1]-.88)<.0001 and abs(m.skin[0]-.67)<.0001, "equilibrium")
	var out=PackedVector4Array([Vector4.ZERO,Vector4.ZERO])
	require(m.compose(out,[.002,.002],[.001,.001]) and out[0].x>out[0].y and out[0].x<.002 and out[0].z<0.,"adapter")
	require(not m.compose(out,[.002],[.001]), "reject sizing")
	require(not m.compose(out,[.002,-.002],[.001,.001]), "reject negative")
	var bounce:=0.
	for tick in rate:
		require(m.advance(1./rate,zero,zero), "release")
		bounce=minf(bounce,m.skin[0])
	require(m.live_count==0 and bounce<-.01 and bounce>-.12 and m.skin[0]==0.,"release + sleep")
	input[1]=NAN
	require(not m.advance(.03,input,p) and m.live_count==0, "nan")
