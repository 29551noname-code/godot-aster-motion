extends RefCounted
## Offline helper for the DeformPalette format. Operates on arrays in the
## skeleton rest frame. Preserve all original positive parent influences and
## their aggregate weights; never prune, resize or collapse a full row.
## The caller authors one centre and sigma per new helper in the initial
## profile. Use the same profile for all body and costume surfaces.
##
## Pass Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS and the
## profile. Replace only ARRAY_BONES and ARRAY_WEIGHTS on a successful result.
## Concatenate the 'used' counts across all surfaces to detect unused joints
## before committing the new palette. This intentionally stays off the frame
## path. Native vector arrays are copied once, never modified in place.
const Deform=preload("deform_palette.gd")
const MAX_INFLUENCES = [4,8]
const PARENT_RESERVE = .30
const CUT_OFF = .001
const START_WEIGHT = .014

static func _fail(problem:String)->Dictionary:
	return {"ok":false,"error":problem}

static func split(points:PackedVector3Array,ids:PackedInt32Array,weights:PackedFloat32Array,profile:Dictionary,balanced:bool=false)->Dictionary:
	var n:=points.size()
	if n==0 or ids.size()!=weights.size() or ids.size()%n!=0:return _fail("size")
	var count:=ids.size()/n
	if not count in MAX_INFLUENCES:return _fail("influences")
	if not Deform._index(profile.get("base"),65536) or not profile.get("joints") is Array:return _fail("profile")
	var base:int=int(profile.base)
	var size:int=profile.joints.size()
	if base<=0 or size<=0 or size>1024 or base+size>65535:return _fail("dimensions")
	# Organise kernels by the only donor they are allowed to draw from.
	var owned:={}
	var center:=PackedVector3Array()
	var scale:=PackedFloat64Array()
	for j in size:
		var row:Variant=profile.joints[j]
		if not row is Dictionary or not Deform._index(row.get("parent"),base):return _fail("parent")
		if not Deform._finite(row.get("sigma")) or row.sigma<1.e-6:return _fail("radius")
		var v:=Deform._vector(row.get("center"))
		if not v.is_finite():return _fail("center")
		var parent:=int(row.parent)
		if not owned.has(parent):owned[parent]=[]
		owned[parent].append(j)
		center.append(v)
		scale.append(1./pow(1.62*float(row.sigma),2.))
	var used:=PackedInt32Array()
	used.resize(size)
	var affected:=0
	var out:=ids.duplicate()
	var mass:=weights.duplicate()
	var maximum:=2 if count==4 else 5
	var where:=PackedInt32Array()
	where.resize(count)
	var parent_slots:=PackedInt32Array()
	var group:=PackedInt32Array()
	var ranked:=PackedFloat32Array()
	var candidates:Array[int]=[]
	parent_slots.resize(maximum)
	group.resize(maximum)
	ranked.resize(maximum)
	for i in n:
		var start:=i*count
		var p:=points[i]
		if not p.is_finite():return _fail("vertex")
		var free:=0
		var total:=.0
		for k in range(start,start+count):
			if ids[k]<0 or ids[k]>=base:return _fail("id")
			if not is_finite(weights[k]) or weights[k]<0.:return _fail("weight")
			if weights[k]==0.:
				where[free]=k
				free+=1
			else:
				for q in range(start,k):
					if ids[q]==ids[k] and weights[q]>.0:return _fail("duplicate")
			total+=weights[k]
		if absf(total-1.)>.00025:return _fail("unweighted")
		if free==0:continue
		var limit:=mini(free,maximum)
		ranked.fill(.0)
		candidates.clear()
		for k in range(start,start+count):
			var src:=ids[k]
			if weights[k]<=START_WEIGHT or not owned.has(src):continue
			for j in owned[src]:
				var hat:=1.-p.distance_squared_to(center[j])*scale[j]
				if hat<=.0 or .62*weights[k]*hat*hat<=CUT_OFF:continue
				candidates.append(j*count+k-start)
		if candidates.is_empty():continue
		# Retention follows joint order, independent of the order of the
		# parent indices in the input. Single-precision storage and stable
		# ties agree with offline bind files on the bilateral centreline.
		candidates.sort()
		for token in candidates:
			var k:=start+token%count
			var j:=token/count
			var hat:=1.-p.distance_squared_to(center[j])*scale[j]
			var transfer:=.62*weights[k]*hat*hat
			var least:=0
			for other in range(1,maximum):
				if ranked[other]<ranked[least]:least=other
			if transfer<=ranked[least]:continue
			ranked[least]=transfer
			parent_slots[least]=k
			group[least]=j
		affected+=1
		if balanced:
			# Retain the same number of slots as the ranked scheme. When
			# kernels overlap, scale a donor's winners together. A tiny
			# change of rank must not award one side the entire reserve.
			var ordered:=ranked.duplicate()
			ordered.sort()
			var floor_mass:=ordered[maximum-limit]
			var remaining:=limit
			for j in maximum:
				if ranked[j]>floor_mass:remaining-=1
			for j in maximum:
				if ranked[j]<floor_mass:ranked[j]=0.
				elif ranked[j]==floor_mass:
					if remaining==0:ranked[j]=0.
					else:remaining-=1
			var sum:=PackedFloat64Array()
			sum.resize(count)
			for j in maximum:
				if ranked[j]>0.:sum[parent_slots[j]-start]+=ranked[j]
			for j in maximum:
				if ranked[j]<=.0:continue
				var donor:=parent_slots[j]
				ranked[j]*=minf(1.,weights[donor]*(1.-PARENT_RESERVE)/sum[donor-start])
		for slot in limit:
			var rank:=0
			for other in range(1,maximum):
				if ranked[other]>ranked[rank]:rank=other
			if ranked[rank]<=.0:break
			var src:=parent_slots[rank]
			var ratio:=minf(ranked[rank],mass[src]-weights[src]*PARENT_RESERVE)
			ranked[rank]=0.
			if ratio<=0.:continue
			mass[where[slot]]=ratio
			out[where[slot]]=base+group[rank]
			mass[src]-=ratio
			if ratio>CUT_OFF:used[group[rank]]+=1
	return {"ok":true,"error":"","bones":out,"weights":mass,"used":used,"vertices":affected,"slots":count}
