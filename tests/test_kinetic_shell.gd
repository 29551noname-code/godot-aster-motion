extends SceneTree
const Shell=preload("res://addons/aster_motion/kinetic_shell.gd")
var checks:=0
var failures:=0

func expect(ok:bool,msg:String):
	checks+=1
	if not ok:
		if failures<6:push_error(msg)
		failures+=1

func _initialize():
	var s=Shell.new()
	for k in 16:
		var radial=Vector3.RIGHT.rotated(Vector3.UP,k*TAU/16.)
		for scale in [.45,1.,1.8]:
			var high=(radial*.15+Vector3.UP*.19)*scale
			var low=(radial*.30-Vector3.UP*.15)*scale
			var mid=(high+low)*.5
			var n=(radial*.34+Vector3.UP*.15).normalized()
			var point=mid+n*.02*scale
			var d=s.project(point,.033*scale,high,low,radial,.002*scale)
			expect(s.valid and d.is_equal_approx(n*.011*scale),"slope")
			var next=s.project(point+d,.033*scale,high,low,radial,.002*scale)
			expect(next.length()<.000001,"idempotent")
			d=s.project(mid-.063*scale*n,.03*scale,high,low,radial)
			expect(s.gap<0 and d.dot(n)>.09299*scale,"direction inside")
			expect(s.project(high+Vector3.UP*.05*scale,.03*scale,high,low).length()<.000001,"open top")
			expect(s.project(low-Vector3.UP*.05*scale,.03*scale,high,low).length()<.000001,"open bottom")
	expect(s.project(Vector3.INF,.04,Vector3.UP,Vector3.DOWN).is_zero_approx() and not s.valid,"bad point")
	expect(s.project(Vector3.RIGHT,.04,Vector3.ZERO,Vector3.UP).is_zero_approx() and not s.valid,"inverted ring")
	print("KINETIC SHELL ",checks-failures,"/",checks)
	quit(int(failures>0))
