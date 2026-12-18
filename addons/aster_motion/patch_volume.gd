extends RefCounted
## Project a set of affine displacement modes onto the swept-volume
## constraint of a skin patch. Meters for points, profile volume units for
## errors. One instance per independent patch. No rig or mesh dependencies.
##
## v = origin + sum_i shape_i * basis[i]. The first 4 columns of each
## control are a translation and the change of its three basis axes.
## The host supplies any remaining carrier terms. A preintegrated cubic
## evaluates the signed volume change and its first derivative together.

var count:=0
var limit:=0
var basis:=PackedVector3Array()
var before:=PackedVector3Array()
var sigma:=PackedVector3Array()
var diagonal:=PackedVector3Array()
var gradient:=PackedVector3Array()
var direction:=PackedVector3Array()
var axial:=PackedVector3Array()
var lin:=PackedVector3Array()
var ijk:=PackedInt32Array()
var coeff:=PackedFloat32Array()
var initial:=0.0
var estimated:=0.0
var steps:=0
var error:=""
var ready:=false
var generation:=0
var _translation_profile:=false

static func _number(x)->bool:
	return (x is int or x is float) and is_finite(float(x))
static func _triple(x)->bool:
	return x is Array and x.size()==3 and _number(x[0]) and _number(x[1]) and _number(x[2])
func _fail(s:String)->bool:
	error=s
	return false

## Linear contains 4 vectors per control. A triple (i,j,k) with
## 0<=i<j<k multiplies the determinant [B_i,B_j,B_k].
func configure(width:int,linear:Array,triples:Array,values:Array)->bool:
	generation+=1
	_translation_profile=false
	ready=false
	error=""
	var n:=linear.size()
	if n==0 or n%4!=0 or width<n or width>2048 or triples.size()!=values.size()*3 or values.size()>100000:
		return _fail("dimension")
	for l in linear:
		if not _triple(l):return _fail("linear")
	for x in triples:
		if not _number(x) or x<0 or x>=width or x!=floor(x):return _fail("index")
	for x in values:
		if not _number(x):return _fail("coefficient")
	var trip:=PackedInt32Array(triples)
	for i in range(0,trip.size(),3):
		if trip[i]>=n or trip[i]>=trip[i+1] or trip[i+1]>=trip[i+2]:return _fail("triple")
	limit=n
	count=n/4
	ijk=trip
	coeff=PackedFloat32Array(values)
	basis.resize(width)
	for a in [lin,gradient,diagonal,sigma,direction,before]:
		a.resize(n)
	axial.resize(count)
	for i in n:
		lin[i]=Vector3(linear[i][0],linear[i][1],linear[i][2])
		if not lin[i].is_finite():return _fail("linear_range")
		sigma[i]=Vector3.ZERO
	for f in coeff:
		if not is_finite(f):return _fail("coefficient_range")
	ready=true
	reset()
	return true

func reset()->void:
	basis.fill(Vector3.ZERO)
	gradient.fill(Vector3.ZERO)
	axial.fill(Vector3.ZERO)
	initial=0.
	estimated=0.
	steps=0

## Mobility is specified as translation in metres and relative scale
## changes along each rotated axis. Zero locks a degree of freedom.
func mobility(index:int,translation:Vector3,scale:Vector3)->bool:
	if not ready or index<0 or index>=count or not translation.is_finite() or not scale.is_finite() or minf(translation[translation.min_axis_index()],scale[scale.min_axis_index()])<0.:
		return _fail("mobility")
	if not (translation*translation).is_finite() or not (scale*scale).is_finite():return _fail("mobility_range")
	var i:=4*index
	sigma[i]=translation
	sigma[i+1]=Vector3(scale.x,0.,0.)
	sigma[i+2]=Vector3(0.,scale.y,0.)
	sigma[i+3]=Vector3(0.,0.,scale.z)
	return true

## Optional acceleration for fitted membranes. The generic projector is the
## default, including for profiles that merely pass max_scale == 0.
func enable_translation_profile()->bool:
	_translation_profile=false
	if not ready:return false
	for t in ijk:
		if t<limit and t%4!=0:return false
	if not _axes_locked():return false
	_translation_profile=true
	return true

func _axes_locked()->bool:
	# Recheck public state on every projection. Never skip an axis if a caller
	# supplied a rotation/scale or unlocked scale after profile construction.
	for row in count:
		var t:=row*4
		for j in 3:
			var i:=t+j+1
			if sigma[i]!=Vector3.ZERO or basis[i]!=Vector3.ZERO:return false
	return true

func evaluate(derive:bool=true)->float:
	if not ready:return NAN
	var v:=0.
	for i in limit:
		v+=lin[i].dot(basis[i])
		if derive:gradient[i]=lin[i]
	for q in coeff.size():
		var p:=q*3
		var i:=ijk[p]
		var j:=ijk[p+1]
		var k:=ijk[p+2]
		var b:=basis[j]
		var c:=basis[k]
		var bc:=b.cross(c)*coeff[q]
		v+=basis[i].dot(bc)
		if derive:
			gradient[i]+=bc
			if j<limit:
				var a:=basis[i]*coeff[q]
				gradient[j]+=c.cross(a)
				if k<limit:gradient[k]+=a.cross(b)
	return v

func _discard(msg:String)->bool:
	for j in limit:basis[j]=before[j]
	axial.fill(Vector3.ZERO)
	estimated=initial
	steps=0
	return _fail(msg)

func project(strength:float=1.,passes:int=1,max_shift:float=.022,max_scale:float=.085)->bool:
	if not ready or not is_finite(strength+max_shift+max_scale) or max_shift<=0. or max_scale<0. or passes<1 or passes>4:return _fail("settings")
	for a in basis:
		if not a.is_finite():return _fail("basis")
	for i in limit:
		before[i]=basis[i]
	error=""
	axial.fill(Vector3.ZERO)
	var s:=clampf(strength,0.,1.)
	steps=0
	var translations:=_translation_profile and _axes_locked()
	for pass_id in passes:
		var volume:=evaluate()
		if not is_finite(volume):return _discard("nonfinite")
		if pass_id==0:initial=volume
		var target:=initial*(1.-s)
		var residual:=volume-target
		estimated=volume
		if absf(residual)<.000001:return true
		# J M^-1 J^T for a single scalar constraint. Corrections along
		# rotated axes preserve orthogonality (no shear in the bone matrix).
		var denominator:=0.
		for row in count:
			var t:=row*4
			direction[t]=gradient[t]*sigma[t]*sigma[t]
			denominator+=gradient[t].dot(direction[t])
			if translations:continue
			for a in 3:
				var i:=t+a+1
				var axis:=before[i]
				axis[a]+=1.
				var scalar:=gradient[i].dot(axis)
				var mob:=sigma[i][a]
				diagonal[i][a]=scalar*mob*mob
				denominator+=scalar*diagonal[i][a]
		if not is_finite(denominator):return _discard("denominator")
		if denominator<1.e-14:return _discard("locked")
		var multiplier:=-residual/denominator
		var delta:=0.
		for row in count:
			var t:=row*4
			var z:=basis[t]
			basis[t]=before[t]+(z-before[t]+direction[t]*multiplier).limit_length(max_shift)
			delta+=gradient[t].dot(basis[t]-z)
			if translations:continue
			var gain:=axial[row]
			for a in 3:
				var i:=t+a+1
				var axis:=before[i]
				axis[a]+=1.
				gain[a]=clampf(gain[a]+diagonal[i][a]*multiplier,-max_scale,max_scale)
				var change:=before[i]+axis*gain[a]
				delta+=gradient[i].dot(change-basis[i])
				basis[i]=change
			axial[row]=gain
		estimated=volume+delta
		if not is_finite(estimated):return _discard("correction")
		steps+=1
	return true
