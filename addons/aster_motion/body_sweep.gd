extends RefCounted
## A per-actor, allocation-stable broad phase and contact collector. Capsule
## endpoints share one local metre frame. Group -1 is immovable. Each moving
## group receives its strongest correction, then the host can run IK and retry.
## Always remember the ACCEPTED pose, including all downstream constraints.
const Sweep = preload("swept_guard.gd")
var sweep := Sweep.new()
var count := 0
var groups := 0
var begin := PackedVector3Array()
var end := PackedVector3Array()
var radii := PackedFloat32Array()
var group := PackedInt32Array()
var pairs := PackedInt32Array()
var previous_a := PackedVector3Array()
var previous_b := PackedVector3Array()
var predicted := PackedFloat32Array()
var point := PackedVector3Array()
var correction := PackedVector3Array()
var source := PackedInt32Array()
var obstacle := PackedInt32Array()
var budget_stop := false
var fraction := 1.
var invalid := false
var overlaps := 0
var candidates := 0
var warnings := 0
var contacts := 0
var min_gap := INF
var lookahead := .065
var horizon := .055
var skin := .001
var history := false
var _low := PackedVector3Array()
var _high := PackedVector3Array()
var _bounds := PackedFloat32Array()
var _priority := PackedFloat32Array()

func configure(sizes: PackedFloat32Array, owners: PackedInt32Array, links: PackedInt32Array) -> bool:
	if sizes.size()<2 or sizes.size()!=owners.size() or links.size()%2!=0 or links.is_empty(): return false
	var n:=0
	for i in sizes.size():
		if sizes[i]<=.0 or not is_finite(sizes[i]) or owners[i]<-1 or owners[i]>63:return false
		n=maxi(n,owners[i]+1)
	for i in range(0,links.size(),2):
		var j:=links[i]
		var k:=links[i+1]
		if mini(j,k)<0 or maxi(j,k)>=sizes.size() or owners[j]==owners[k]:return false
	groups=n
	count=sizes.size()
	radii=sizes.duplicate()
	group=owners.duplicate()
	pairs=links.duplicate()
	begin.resize(count)
	end.resize(count)
	_low.resize(count)
	_high.resize(count)
	_bounds.resize(count)
	previous_a.resize(count)
	previous_b.resize(count)
	predicted.resize(groups)
	point.resize(groups)
	correction.resize(groups)
	source.resize(groups)
	obstacle.resize(groups)
	_priority.resize(groups)
	reset()
	return true

func _clear() -> void:
	candidates=0
	contacts=0
	overlaps=0
	warnings=0
	fraction=1.
	budget_stop=false
	min_gap=INF
	predicted.fill(0.)
	_priority.fill(0.)
	correction.fill(Vector3.ZERO)
	point.fill(Vector3.ZERO)
	source.fill(-1)
	obstacle.fill(-1)

func reset() -> void:
	_clear()
	history=false
	invalid=false

func _valid() -> bool:
	if count<2 or begin.size()!=count or end.size()!=count: return false
	for i in count:
		if not begin[i].is_finite() or not end[i].is_finite(): return false
	return true

func remember() -> bool:
	if not _valid():
		reset()
		invalid=true
		return false
	for i in count:
		previous_a[i]=begin[i]
		previous_b[i]=end[i]
	history=true
	return true

func _record(i:int,j:int,at:Vector3,delta:Vector3,force:float) -> void:
	var k:=group[i]
	if k<0 or force<=_priority[k]:return
	_priority[k]=force
	source[k]=i
	obstacle[k]=j
	point[k]=at
	correction[k]=delta

## Invalid geometry returns true and fraction zero. The host must reject it.
## Predictive padding only wakes candidates. It never pushes a resting limb
## away from a contact or fabric surface before the actual collision skin.
func evaluate(dt: float, allow_repair: bool=true) -> bool:
	_clear()
	invalid=not _valid() or not is_finite(dt) or dt<=0. or not is_finite(lookahead+horizon+skin) or minf(minf(lookahead,horizon),skin)<0.
	if invalid:
		fraction=0.
		return true
	if not history or dt>.125: remember()
	for i in count:
		var a:=begin[i]
		var b:=end[i]
		var c:=previous_a[i]
		var d:=previous_b[i]
		var padding:=Vector3.ONE*(radii[i]+.5*skin)
		_low[i]=a.min(b).min(c).min(d)-padding
		_high[i]=a.max(b).max(c).max(d)+padding
		var speed:=sqrt(maxf(a.distance_squared_to(c),b.distance_squared_to(d)))/dt
		_bounds[i]=minf(horizon,speed*lookahead)
	for h in range(0,pairs.size(),2):
		var i:=pairs[h]
		var j:=pairs[h+1]
		var apart:=(_low[i]-_high[j]).max(_low[j]-_high[i])
		var pad:=_bounds[i]+_bounds[j]
		var separation:=maxf(apart.x,maxf(apart.y,apart.z))
		if separation>pad: continue
		var k:=group[i]
		var l:=group[j]
		if pad>.0001:
			var risk:=1.-clampf(separation/pad,0.,1.)
			if k>=0:predicted[k]=maxf(predicted[k],risk)
			if l>=0:predicted[l]=maxf(predicted[l],risk)
			warnings+=1
		if separation>.0: continue
		candidates+=1
		var stuck:=sweep.cast(previous_a[i],previous_b[i],begin[i],end[i],radii[i],
			previous_a[j],previous_b[j],begin[j],end[j],radii[j],skin,float(k>=0),float(l>=0))
		if not sweep.valid:
			invalid=true
			fraction=0.
			return true
		min_gap=minf(min_gap,sweep.end_gap)
		if sweep.end_gap<-.00001:overlaps+=1
		if not stuck and (not allow_repair or sweep.end_gap>=-.00001):continue
		fraction=minf(fraction,sweep.safe_fraction)
		budget_stop=budget_stop or sweep.exhausted
		var push:=sweep.delta_a-sweep.delta_b
		var a:=sweep.point_a
		var b:=sweep.point_b
		if allow_repair and sweep.end_gap<-.00001 and push.length_squared()<sweep.end_gap*sweep.end_gap:
			var uv:=Sweep._closest(begin[i]-begin[j],end[i]-begin[j],end[j]-begin[j])
			a=begin[i].lerp(end[i],uv.x)
			b=begin[j].lerp(end[j],uv.y)
			var normal:=(a-b).normalized()
			if not stuck or normal.dot(sweep.normal)>.0: push=normal*(skin-sweep.end_gap)
		if k>=0 and l>=0:push*=.5
		var priority:=push.length_squared()
		_record(i,j,a,push,priority)
		_record(j,i,b,-push,priority)
		contacts+=1
	return contacts>0
