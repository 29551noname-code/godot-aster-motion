extends SceneTree
## Mount two controls on an indexed quad and verify the actual skin transforms.
const Mount = preload("res://addons/aster_motion/auxiliary_mount.gd")
const Palette = preload("res://addons/aster_motion/deform_palette.gd")
const REGION = AABB(Vector3(-.01,-.01,-.02),Vector3(.125,.07,.04))
var checks:=0
var failures:=0

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func fixture(colors:=true,slots:=8) -> Dictionary:
	var rig:=Skeleton3D.new()
	root.add_child(rig)
	var skin:=Skin.new()
	for i in 2:
		rig.add_bone("link_%d"%i)
		if i>0:rig.set_bone_parent(i,i-1)
		var local:=Transform3D(Basis(Vector3.UP,.29),Vector3(.0,.1,.0)) if i==0 else Transform3D(Basis(Vector3.RIGHT,.17),Vector3(.06,-.08,.0))
		rig.set_bone_rest(i,local)
		rig.reset_bone_pose(i)
		skin.add_bind(i,rig.get_bone_global_rest(i).affine_inverse())
	var donor:=rig.get_bone_count()-1
	var points:=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*.1,Vector3.UP*.16,Vector3(.1,.16,.0)])
	var source:=ArrayMesh.new()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=points
	a[Mesh.ARRAY_CUSTOM0]=points.to_byte_array().to_float32_array()
	a[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,2,1,3])
	a[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE])
	var ids:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var tint:=PackedColorArray()
	for i in points.size():
		tint.append(Color(.2,.3,.4,.8))
		for j in slots:
			ids.append(donor if j==0 else 0)
			weights.append(1. if j==0 else 0.)
	if colors:a[Mesh.ARRAY_COLOR]=tint
	a[Mesh.ARRAY_BONES]=ids
	a[Mesh.ARRAY_WEIGHTS]=weights
	var flags:=Mesh.ARRAY_CUSTOM_RGB_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if slots==8:flags|=Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},flags)
	source.surface_set_name(0,"quad")
	source.surface_set_material(0,StandardMaterial3D.new())
	source.custom_aabb=AABB(-Vector3.ONE,Vector3.ONE*2.)
	var actor:=MeshInstance3D.new()
	rig.add_child(actor)
	actor.skeleton=NodePath("..")
	actor.mesh=source
	actor.skin=skin
	var channels:=[]
	for i in 2:channels.append({"name":"handle_%d"%i,"parent":donor,"center":points[i],"sigma":.024})
	return {"rig":rig,"actor":actor,"skin":skin,"source":source,"channels":channels,"donor":donor}

func bind_palette(f:Dictionary) -> Palette:
	var palette:=Palette.new()
	var profile:={"version":1,"base":f.rig.get_bone_count(),
			"links":[{"a":0,"b":f.donor,"angle":1.,"axis":Vector3.UP}],
			"joints":[{"name":"hinge","parent":f.donor,"driver":0,
				"pivot":Vector3(.009,.017,.0),"flex":Vector3(.0,.004,.0),
				"slip":Vector3(.001,.0,.0),"roll":.07,"lag":.02}]}
	check(palette.bind(f.rig,f.skin,profile),"bind a corrective before mounting")
	return palette

func skin_point(f:Dictionary,vertex:int) -> Vector3:
	var a:Array=f.actor.mesh.surface_get_arrays(0)
	var p:Vector3=a[Mesh.ARRAY_VERTEX][vertex]
	var out:=Vector3.ZERO
	for j in range(vertex*8,vertex*8+8):
		var slot:int=a[Mesh.ARRAY_BONES][j]
		var id:int=f.skin.get_bind_bone(slot)
		var pose:Transform3D=f.rig.get_bone_global_pose(id)*f.skin.get_bind_pose(slot)
		out+=(pose*p)*a[Mesh.ARRAY_WEIGHTS][j]
	return out

func reject(m:Mount,f:Dictionary,rows:Array,bounds:AABB,mask:=false) -> void:
	var bones:int=f.rig.get_bone_count()
	var binds:int=f.skin.get_bind_count()
	check(not m.mount(f.rig,f.actor,rows,bounds,mask) and m.error!="","reject invalid mount")
	check(f.actor.mesh==f.source and f.rig.get_bone_count()==bones and f.skin.get_bind_count()==binds and m.base<0,
			"failed mount does not partially append or replace data")

func preflight() -> void:
	var f:=fixture()
	var m:=Mount.new()
	check(not m.apply(PackedVector3Array()),"no writes before binding")
	check(not m.mount(null,null,[],REGION),"missing actor")
	reject(m,f,[],REGION)
	reject(m,f,f.channels,AABB())
	reject(m,f,f.channels,AABB(Vector3.INF,Vector3.ONE))
	reject(m,f,f.channels,AABB(Vector3.ONE,Vector3.ONE))
	for pair in [["name",""],["name","a:b"],["name","a/b"],["name",f.channels[0].name],
			["name",str(f.rig.get_bone_name(f.donor))],["parent",-1],["parent",1.5],
			["parent",f.rig.get_bone_count()],["center",Vector3.INF],["center",[0.,NAN,0.]],
			["center",Vector3.ONE],["sigma",0.],["sigma",NAN]]:
		var bad:Array=f.channels.duplicate(true)
		bad[1][pair[0]]=pair[1]
		reject(m,f,bad,REGION)
	var inverse:Transform3D=f.skin.get_bind_pose(f.donor)
	f.skin.set_bind_pose(f.donor,Transform3D.IDENTITY)
	reject(m,f,f.channels,REGION)
	f.skin.set_bind_pose(f.donor,inverse)
	check(m.mount(f.rig,f.actor,f.channels,REGION),"retry after preflight")
	check(not m.mount(f.rig,f.actor,f.channels,REGION),"reject duplicate mount")
	f.rig.free()
	check(not m.apply(PackedVector3Array([Vector3.ZERO,Vector3.ZERO])),"released skeleton")
	m.reset()
	for kind in [[false,8],[true,4]]:
		var bad:=fixture(kind[0],kind[1])
		reject(Mount.new(),bad,bad.channels,REGION,true)
		bad.rig.free()

func skinning(mask:bool) -> void:
	var f:=fixture()
	var source:ArrayMesh=f.source
	var rig:Skeleton3D=f.rig
	var owner:Skin=f.skin
	var count:=rig.get_bone_count()
	var old:=source.surface_get_arrays(0)
	var m:=Mount.new()
	if not m.mount(rig,f.actor,f.channels,REGION,mask):
		check(false,"valid mount: "+m.error)
		rig.free()
		return
	var target:ArrayMesh=f.actor.mesh
	var a:=target.surface_get_arrays(0)
	check(source!=target and f.actor.skin==owner,"new mesh preserves the supplied skin")
	check(m.base==count and m.count==2 and m.affected==2 and m.vertices==PackedInt32Array([0,1]),"selected vertices")
	check(m.used==PackedInt32Array([1,1]) and rig.get_bone_count()==count+2 and owner.get_bind_count()==count+2,"matched controls")
	check(target.surface_get_name(0)==source.surface_get_name(0) and target.surface_get_material(0)==source.surface_get_material(0) and
			target.custom_aabb==source.custom_aabb,"surface metadata")
	for stream in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_INDEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_CUSTOM0]:
		check(a[stream]==old[stream],"surface stream %d"%stream)
	check(source.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]==old[Mesh.ARRAY_WEIGHTS],"original mesh weights untouched")
	check(a[Mesh.ARRAY_COLOR][3]==old[Mesh.ARRAY_COLOR][3],"unselected colour")
	if mask:
		check(absf(a[Mesh.ARRAY_COLOR][0].g-.62)<.005 and absf(a[Mesh.ARRAY_COLOR][0].r-.82)<.005,"optional colour mask")
	else:
		check(a[Mesh.ARRAY_COLOR]==old[Mesh.ARRAY_COLOR],"mask is opt-in")
	for v in 4:
		var total:=0.
		var moved:=0.
		for j in range(v*8,v*8+8):
			var weight:float=a[Mesh.ARRAY_WEIGHTS][j]
			total+=weight
			if a[Mesh.ARRAY_BONES][j]>=count:moved+=weight
		check(absf(total-1.)<.00005 and absf(moved-(.62 if v<2 else 0.))<.00005,"conserved donor row %d"%v)
		check(skin_point(f,v).distance_to(old[Mesh.ARRAY_VERTEX][v])<.00001,"rest skin unchanged")
	var offsets:=PackedVector3Array([Vector3(.01,.0,.0),Vector3(.0,.006,.0)])
	check(m.apply(offsets),"apply local translations")
	check(skin_point(f,0).distance_to(.62*offsets[0])<.00001,"known weighted displacement")
	var previous:=rig.get_bone_pose(count)
	check(not m.apply(PackedVector3Array([Vector3.ZERO])),"offset count")
	check(not m.apply(PackedVector3Array([Vector3.ZERO,Vector3.INF])) and rig.get_bone_pose(count)==previous,"all offsets checked before first write")
	rig.set_bone_pose_rotation(f.donor,Quaternion(Vector3.UP,.77))
	var donor:Transform3D=rig.get_bone_global_pose(f.donor)*owner.get_bind_pose(f.donor)
	check(skin_point(f,1).distance_to(donor*(old[Mesh.ARRAY_VERTEX][1]+.62*offsets[1]))<.00001,"handle follows a rotated donor")
	m.reset()
	check(skin_point(f,1).distance_to(donor*old[Mesh.ARRAY_VERTEX][1])<.00001,"reset preserves parent animation")
	rig.free()

func append_chain() -> void:
	var f:=fixture()
	var rig:Skeleton3D=f.rig
	var skin:Skin=f.skin
	var p:=bind_palette(f)
	var m:=Mount.new()
	check(m.mount(rig,f.actor,f.channels,REGION),"mount after palette")
	check(not p.valid() and not p.step(.01),"tail requires explicit acceptance")
	check(p.accept_appended(skin) and p.valid() and p.step(.01),"accept matching parent and bind poses")
	var tail:=m.base
	var name:=rig.get_bone_name(tail)
	rig.set_bone_name(tail,"renamed")
	check(not p.accept_appended(skin),"protect previously accepted names")
	rig.set_bone_name(tail,name)
	var bind:=skin.get_bind_pose(tail)
	var local:=rig.get_bone_rest(tail)
	rig.set_bone_rest(tail,Transform3D(local.basis,local.origin+Vector3.UP*.01))
	skin.set_bind_pose(tail,rig.get_bone_global_rest(tail).affine_inverse())
	check(not p.accept_appended(skin),"matching inverse must not hide a changed rest")
	rig.set_bone_rest(tail,local)
	skin.set_bind_pose(tail,bind)
	var parent:=rig.get_bone_parent(tail)
	rig.set_bone_parent(tail,0)
	skin.set_bind_pose(tail,rig.get_bone_global_rest(tail).affine_inverse())
	check(not p.accept_appended(skin),"protect the accepted hierarchy")
	rig.set_bone_parent(tail,parent)
	skin.set_bind_pose(tail,bind)
	skin.set_bind_bone(tail,0)
	check(not p.accept_appended(skin),"protect accepted bind indices")
	skin.set_bind_bone(tail,tail)
	check(p.accept_appended(skin),"recover original chain")
	var newest:=rig.get_bone_count()
	rig.add_bone("tip")
	rig.set_bone_rest(newest,Transform3D(Basis.IDENTITY,Vector3.UP*.03))
	check(not p.accept_appended(skin) and not p.valid(),"reject a missing binding")
	skin.add_bind(newest,rig.get_bone_global_rest(newest).affine_inverse())
	check(not p.accept_appended(skin),"reject a new root")
	rig.set_bone_parent(newest,tail)
	rig.reset_bone_pose(newest)
	skin.set_bind_bone(newest,tail)
	check(not p.accept_appended(skin),"reject a reordered tail")
	skin.set_bind_bone(newest,newest)
	skin.set_bind_pose(newest,Transform3D.IDENTITY)
	check(not p.accept_appended(skin) and not p.valid(),"reject a wrong inverse")
	skin.set_bind_pose(newest,rig.get_bone_global_rest(newest).affine_inverse())
	check(p.accept_appended(skin) and p.valid(),"second valid extension after failures")
	var offsets:=PackedVector3Array([Vector3.UP*.01,Vector3.ZERO])
	check(m.apply(offsets) and p.step(.016),"original mount survives second extension")
	var previous:=rig.get_bone_pose(tail)
	p.reset()
	check(previous==rig.get_bone_pose(tail),"corrective reset leaves the tail alone")
	rig.free()
	check(not p.accept_appended(skin),"freed palette stays invalid")

func _initialize() -> void:
	call_deferred("run")

func feathered() -> void:
	var a:=fixture()
	var b:=fixture()
	var plain:=Mount.new()
	var soft:=Mount.new()
	check(not soft.mount(b.rig,b.actor,b.channels,REGION,false,Vector3(-.1,.0,.0)),"reject negative falloff")
	check(not soft.mount(b.rig,b.actor,b.channels,REGION,false,Vector3(NAN,.0,.0)),"reject nonfinite falloff")
	check(plain.mount(a.rig,a.actor,a.channels,REGION),"straight weights")
	check(soft.mount(b.rig,b.actor,b.channels,REGION,false,Vector3(.02,.0,.0)),"smooth weights")
	var aw:PackedFloat32Array=a.actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	var bw:PackedFloat32Array=b.actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	check(absf((1.-aw[0])*.5-(1.-bw[0]))<.00004,"half attenuation at midpoint")
	check(absf((1.-aw[8])*smoothstep(.0,.02,.015)-(1.-bw[8]))<.00004,"far edge attenuated too")
	var c:=fixture()
	var larger:=AABB(REGION.position,REGION.size+Vector3(.04,.0,.0))
	check(Mount.new().mount(c.rig,c.actor,c.channels,larger,false,Vector3(.02,.0,.0)),"wider interior")
	var cw:PackedFloat32Array=c.actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	check(absf(aw[8]-cw[8])<.00004,"interior unchanged")
	c.rig.free()
	for v in 4:
		check(skin_point(a,v).distance_to(skin_point(b,v))<.00001,"rest preserved")
	a.rig.free()
	b.rig.free()

func run() -> void:
	preflight()
	feathered()
	var f:=fixture()
	var ctrl:=Mount.new()
	f.channels[1].center=Vector3.ZERO
	f.channels[0].sigma=.12
	f.channels[1].sigma=.12
	check(ctrl.mount(f.rig,f.actor,f.channels,REGION,false,Vector3.ZERO,true),"balanced transfer")
	var a:Array=f.actor.mesh.surface_get_arrays(0)
	var ids:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	var shared=[0.,.0]
	for k in 8:
		if ids[k]>=2:shared[ids[k]-2]+=weights[k]
	check(absf(shared[0]-.35)<.00004 and absf(shared[1]-.35)<.00004,"two saturated handles share equally")
	check(absf(weights[0]-.30)<.00004,"parent reserve")
	f.rig.free()
	skinning(false)
	skinning(true)
	append_chain()
	print("AUXILIARY_MOUNT_TEST ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
