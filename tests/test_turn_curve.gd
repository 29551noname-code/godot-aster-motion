extends SceneTree
const C=preload("res://addons/aster_motion/turn_curve.gd")
var checks:=0
var errors:=0
func check(ok:bool):
	checks+=1
	if not ok:errors+=1
func _initialize():
	var c=C.new()
	var keys:=PackedVector3Array([Vector3(0.,0.,1.),Vector3(.6,-.11,1.3),Vector3(1.5,.13,.4),Vector3(2.08,-.12,1.),Vector3(3.1,0.,1.)])
	check(not c.bind(PackedVector3Array([keys[0],keys[0]])))
	check(c.bind(keys,PackedFloat32Array([1.,-.6,.84,-.5])))
	for k in keys:
		check(absf(c.at(k.x)-k.y)<1.e-6)
		var d:=.0005
		var l:float=(k.y-c.at(k.x-d))/d
		var r:float=(c.at(k.x+d)-k.y)/d
		check(absf(l-r)<.002)
	for k in range(keys.size()-1):
		var u:=keys[k]
		var v:=keys[k+1]
		var last:=u.y
		for j in range(1,241):
			var t:float=lerpf(u.x,v.x,j/240.)
			var y:float=c.at(t)
			check((y-last)*(v.y-u.y)>=-.0000001)
			last=y
	check(c.at(NAN)==0.)
	print("TURN_CURVE ",checks-errors,"/",checks)
	quit(int(errors>0))
