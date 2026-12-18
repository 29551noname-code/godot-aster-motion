extends SceneTree
const Field=preload("res://addons/aster_motion/body_sweep.gd")
var n:=0
var errors:=0
func test(ok:bool,msg:String):
	n+=1
	if not ok:
		if errors<4:push_error(msg)
		errors+=1
func _initialize():
	var f=Field.new()
	test(not f.configure([.1,.2],[0,-1],[1]),"odd")
	test(not f.configure([.1,.2],[1,1],[0,1]),"same owner")
	test(not f.configure([.1,.2],[0,-1],[0,2]),"index")
	test(f.configure([.03,.03,.09],[0,1,-1],[0,1,0,2,1,2]),"setup")
	for hz in [24,30,60,90,120]:
		for scale in [.5,1.,2.]:
			f.reset()
			f.radii=PackedFloat32Array([.03*scale,.03*scale,.09*scale])
			f.skin=.001*scale
			f.begin[0]=Vector3(-.2,.0,.0)*scale
			f.begin[1]=Vector3(.2,.0,.0)*scale
			f.begin[2]=Vector3(.0,.0,-.4)*scale
			for i in 3:f.end[i]=f.begin[i]+Vector3(0,.1,0)*scale
			test(not f.evaluate(1./hz) and f.candidates==0,"broadphase")
			f.begin[0].x=.2*scale
			f.begin[1].x=-.2*scale
			for i in 2:f.end[i].x=f.begin[i].x
			test(f.evaluate(1./hz) and f.contacts==1 and f.overlaps==0,"tunnel")
			test(f.fraction<.45 and f.fraction>.4 and f.correction[0].x<0 and f.correction[1].x>0 and f.obstacle[1]==0,"slide")
			for i in 2:
				f.begin[i]+=f.correction[i]
				f.end[i]+=f.correction[i]
			test(not f.evaluate(1./hz),"projection retest")
			f.remember()
			f.begin[0].x=-.2*scale
			f.end[0].x=-.2*scale
			test(not f.evaluate(1./hz),"exit")
			f.reset()
			f.begin[0]=f.begin[2]+Vector3(.11*scale,0.,0.)
			f.end[0]=f.begin[0]
			test(f.evaluate(1./hz) and f.overlaps==1 and f.correction[0].x>.009*scale,"static repair")
			f.begin[0].x+=.005*scale
			f.end[0]=f.begin[0]
			test(not f.evaluate(1./hz,false),"allow separating contact")
	f.begin[0]=Vector3.INF
	test(f.evaluate(.01) and f.invalid and f.fraction==0.,"invalid")
	test(not f.remember() and not f.history,"reset")
	print("BODY SWEEP ",n-errors,"/",n)
	quit(int(errors>0))
