extends SceneTree
const Weights=preload("res://addons/aster_motion/deform_weights.gd")
var total:=0
var errors:=0
func test(value:bool,message:String):
	total+=1
	if value:return
	errors+=1
	push_error(message)
func _initialize():
	var vertices:=PackedVector3Array([Vector3.ZERO,Vector3.UP*.5,Vector3.RIGHT*4.,Vector3.LEFT*.1])
	var spec={"base":4,"joints":[{"parent":1,"center":[0,0,0],"sigma":1.},
		{"parent":1,"center":Vector3.LEFT*.1,"sigma":.25},{"parent":2,"center":Vector3.DOWN,"sigma":.15}]}
	var keys:=PackedInt32Array([1,0,0,0,1,0,0,0,1,0,0,0,0,1,2,3])
	var w:=PackedFloat32Array([1.,.0,.0,.0,.5,.5,.0,.0,1.,.0,.0,.0,.12,.44,.22,.22])
	var copy:=w.duplicate()
	var ids:=keys.duplicate()
	var result:=Weights.split(vertices,keys,w,spec)
	test(result.ok,result.error)
	if result.ok:
		test(result.bones[1]==4 and result.bones[2]==5,"largest kernel first")
		test(is_equal_approx(result.weights[0],.30),"parent minimum")
		test(result.vertices==2 and result.used[2]==0,"unused regions")
		test(result.weights.slice(8)==w.slice(8),"distant and full rows")
		test(keys==ids and w==copy,"immutable input")
	var ji:=PackedInt32Array([1,0,0,0,0,0,0,0])
	var ww:=PackedFloat32Array([1.,.0,.0,.0,.0,.0,.0,.0])
	var mesh:=PackedVector3Array([Vector3.ZERO])
	var hi:=Weights.split(mesh,ji,ww,spec)
	test(hi.ok and hi.slots==8 and hi.used==PackedInt32Array([1,1,0]),"eight influences")
	for k in [0,1,2,3]:
		var broken:=ww.duplicate()
		broken[k]=NAN
		test(not Weights.split(mesh,ji,broken,spec).ok,"invalid mass")
	for size in [-1.,NAN,"wrong"]:
		var invalid:=spec.duplicate(true)
		invalid.joints[0].sigma=size
		test(not Weights.split(mesh,ji,ww,invalid).ok,"invalid radius")
	ww[0]=.5
	test(not Weights.split(mesh,ji,ww,spec).ok,"partial sum")
	ww[1]=.5
	ji[1]=1
	test(not Weights.split(mesh,ji,ww,spec).ok,"duplicate")
	var rng:=RandomNumberGenerator.new()
	rng.seed=71721
	var random=PackedVector3Array()
	var random_j=PackedInt32Array()
	var random_w=PackedFloat32Array()
	for i in 128:
		random.append(Vector3(rng.randf_range(-.5,.5),rng.randf_range(-1.,1.),rng.randf_range(-.5,.5)))
		var share:=rng.randf()
		random_j.append_array(PackedInt32Array([1,2,0,0]))
		random_w.append_array(PackedFloat32Array([share,1.-share,.0,.0]))
	var reduced:=Weights.split(random,random_j,random_w,spec)
	test(reduced.ok,"random fixture")
	if reduced.ok:
		for i in random.size():
			var remap:=Vector2.ZERO
			for j in range(i*4,i*4+4):
				var id:int=reduced.bones[j]
				if id>=spec.base:id=spec.joints[id-spec.base].parent
				if id>0:remap[id-1]+=reduced.weights[j]
			test(absf(remap.x-random_w[i*4])<.000001 and absf(remap.y-random_w[i*4+1])<.000001,"donor conservation")
	print("DEFORM_WEIGHTS ",total-errors,"/",total)
	quit(0 if errors==0 else 2)
