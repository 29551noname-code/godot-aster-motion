extends RefCounted
## Single-surface authoring utility for indexed skins without LOD streams.
## Use before LOD generation. This rebuilds the base surface only.
## Install a set of local translation handles without changing vertex order.
## The donor keeps the previous net weight when the handle is at rest.
## Call in the neutral pose, before mounting any run-time IK controllers.
const Split=preload("deform_weights.gd")
const Palette=preload("deform_palette.gd")

var error:=""
var base:=-1
var count:=0
var affected:=0
var used:=PackedInt32Array()
var vertices:=PackedInt32Array()
var rest:Array[Transform3D]=[]
var _rig:Skeleton3D
var _bone:=PackedInt32Array()

func _fail(code:String)->bool:
	error=code
	return false

## channel = {name, parent, center, sigma}. Positions are absolute in
## skeleton rest space. The box selects a local region. A positive
## feather distance fades the transfer continuously at both ends of
## an axis, with the remaining mass assigned to the original donors.
func mount(rig:Skeleton3D,actor:MeshInstance3D,channels:Array,selection:AABB,
		allow_color_mask:bool=false,feather:Vector3=Vector3.ZERO,balanced:bool=false)->bool:
	if base>=0:return _fail("already_bound")
	if not is_instance_valid(rig) or not is_instance_valid(actor) or actor.skin==null:return _fail("instance")
	var source:=actor.mesh as ArrayMesh
	var skin:=actor.skin
	var n:=rig.get_bone_count()
	if not source or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0:return _fail("surface")
	if not selection.is_finite() or not selection.has_volume() or n<1 or skin.get_bind_count()!=n:return _fail("bounds")
	if not feather.is_finite() or minf(feather.x,minf(feather.y,feather.z))<.0:return _fail("feather")
	if channels.is_empty() or channels.size()>128 or n+channels.size()>65535:return _fail("size")
	var flags:=source.surface_get_format(0)
	if (flags&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)==0:return _fail("slots")
	var tmp:Array[Transform3D]=[]
	var parents:=PackedInt32Array()
	var seen:={}
	for row in channels:
		if not row is Dictionary or not row.get("name") is String or row.name.is_empty() or ":" in row.name or "/" in row.name or rig.find_bone(row.name)>=0 or seen.has(row.name):return _fail("name")
		seen[row.name]=true
		if not Palette._index(row.get("parent"),n):return _fail("parent")
		var parent:=int(row.parent)
		var p:=Palette._vector(row.get("center"))
		var frame:=rig.get_bone_global_rest(parent)
		if not frame.is_finite() or not p.is_finite() or not Palette._rigid(frame.basis) or skin.get_bind_bone(parent)!=parent:return _fail("frame")
		var residual:=frame*skin.get_bind_pose(parent)
		if not residual.is_finite() or not residual.basis.is_equal_approx(Basis.IDENTITY) or residual.origin.length_squared()>1.e-9:return _fail("bind")
		tmp.append(frame.affine_inverse()*Transform3D(Basis.IDENTITY,p))
		parents.append(parent)
	var a:=source.surface_get_arrays(0)
	var all_points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var all_ids:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var all_weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	if all_ids.size()!=all_points.size()*8 or all_weights.size()!=all_ids.size():return _fail("inputs")
	var ids:=PackedInt32Array()
	var mass:=PackedFloat32Array()
	var points:=PackedVector3Array()
	var lookup:=PackedInt32Array()
	for i in all_points.size():
		if not selection.has_point(all_points[i]):continue
		lookup.append(i)
		points.append(all_points[i])
		for j in range(i*8,i*8+8):
			ids.append(all_ids[j])
			mass.append(all_weights[j])
	if points.is_empty():return _fail("empty")
	var result:=Split.split(points,ids,mass,{"base":n,"joints":channels},balanced)
	if not result.ok:return _fail(result.error)
	if feather!=Vector3.ZERO:
		var weighted:PackedFloat32Array=result.weights
		var new_ids:PackedInt32Array=result.bones
		var used_now:=PackedInt32Array()
		used_now.resize(channels.size())
		for i in points.size():
			var amount:=1.
			var distance:Vector3=(points[i]-selection.position).min(selection.end-points[i])
			for axis in 3:
				if feather[axis]>.0:amount*=smoothstep(.0,feather[axis],distance[axis])
			for j in range(i*8,i*8+8):
				weighted[j]=lerpf(mass[j],weighted[j],amount)
				if new_ids[j]>=n and weighted[j]>Split.CUT_OFF:used_now[new_ids[j]-n]+=1
		result.weights=weighted
		result.used=used_now
	for z in result.used:
		if z<=0:return _fail("unused")
	var color:=PackedColorArray()
	if allow_color_mask:
		if not a[Mesh.ARRAY_COLOR] is PackedColorArray:return _fail("color")
		color=a[Mesh.ARRAY_COLOR]
	var modified:=PackedInt32Array()
	for i in lookup.size():
		var weight:=0.
		for j in 8:
			var local:=8*i+j
			var offset:=8*lookup[i]+j
			all_ids[offset]=result.bones[local]
			all_weights[offset]=result.weights[local]
			if all_ids[offset]>=n:weight+=all_weights[offset]
		if weight>0.:
			modified.append(lookup[i])
			if allow_color_mask:
				var prev:=color[lookup[i]]
				prev.r=clampf(prev.r+weight,0.,1.)
				prev.g=clampf(weight,0.,1.)
				color[lookup[i]]=prev
	if allow_color_mask:a[Mesh.ARRAY_COLOR]=color
	a[Mesh.ARRAY_BONES]=all_ids
	a[Mesh.ARRAY_WEIGHTS]=all_weights
	var dest:=ArrayMesh.new()
	var mesh_flags:=flags & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS|Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE|Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	for j in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT,Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT,Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT,Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		mesh_flags|=flags & (7<<j)
	dest.add_surface_from_arrays(source.surface_get_primitive_type(0),a,[],{},mesh_flags)
	if dest.get_surface_count()!=1 or dest.surface_get_array_len(0)!=all_points.size():return _fail("rebuild")
	dest.surface_set_name(0,source.surface_get_name(0))
	dest.surface_set_material(0,source.surface_get_material(0))
	dest.custom_aabb=source.custom_aabb
	# No graph or frame data are changed until validation and rebuild succeed.
	for i in channels.size():
		var id:=n+i
		rig.add_bone(channels[i].name)
		rig.set_bone_parent(id,parents[i])
		rig.set_bone_rest(id,tmp[i])
		rig.reset_bone_pose(id)
		skin.add_bind(id,Transform3D(Basis.IDENTITY,-Palette._vector(channels[i].center)))
	actor.mesh=dest
	_rig=rig
	rest=tmp
	_bone=parents
	base=n
	count=channels.size()
	vertices=modified
	affected=modified.size()
	used=result.used
	error=""
	return true

func reset()->void:
	if base<0 or not is_instance_valid(_rig) or _rig.get_bone_count()<base+count:return
	for i in count:_rig.reset_bone_pose(base+i)

func apply(offsets:PackedVector3Array)->bool:
	if not is_instance_valid(_rig) or _rig.get_bone_count()<base+count or offsets.size()!=count:return _fail("detached")
	for d in offsets:
		if not d.is_finite():return _fail("offset")
	for i in count:_rig.set_bone_pose_position(base+i,rest[i].origin+rest[i].basis*offsets[i])
	return true
