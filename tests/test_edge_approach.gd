extends SceneTree
const Edge=preload("res://addons/aster_motion/edge_approach.gd")
var tests:=0
var failed:=0
func check(ok:bool,name_:String):
	tests+=1
	if not ok:
		if failed<4:push_error(name_)
		failed+=1

func _initialize():
	var box:=Vector3(.055,.60,.30)
	var anchor:=Vector3(.38,.09,.34)
	var sample:=Vector3(.073,.05,.34)
	var tip:=Vector3(-.109,.012,.0)
	var base:=Edge.offset(anchor,sample,tip,tip,box)
	check(base.x>.12 and base.x<=.154001 and base.y==0. and base.z==0.,"push along normal")
	check(Edge.offset(anchor,sample,Vector3.ZERO,tip,box)==base,"previous direction")
	check(Edge.offset(anchor,sample+Vector3.UP,tip,tip,box)==Vector3.ZERO,"above")
	check(Edge.offset(anchor,sample,tip,tip,box,.0)==Vector3.ZERO,"scale")
	check(Edge.offset(anchor,sample,tip,tip,Vector3.INF)==Vector3.ZERO,"invalid box")
	check(Edge.offset(anchor,sample,tip,tip,box,NAN)==Vector3.ZERO,"invalid scale")
	for size in [.6,1.,1.45]:
		var prior:=INF
		for j in 280:
			var pos:=sample+Vector3.BACK*(j*.001-.04)
			var d:=Edge.offset(anchor*size,pos*size,tip*size,tip*size,box*size,size)
			var mirror:=Vector3(-1.,1.,1.)
			var other:=Edge.offset(anchor*mirror,pos*mirror,tip*mirror,tip*mirror,box)
			check((d/size).is_equal_approx(other*mirror) or (d/size-other*mirror).length()<.000002,"mirror and scale")
			check(d.x>=0. and d.x<=prior+.00001 and is_zero_approx(d.z),"monotone")
			if is_finite(prior):check(absf(prior-d.x)<.0025*size,"continuous taper")
			prior=d.x
		check(prior==.0,"out of range")
	print("EDGE ",tests-failed,"/",tests)
	quit(int(failed>0))