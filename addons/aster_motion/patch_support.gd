extends RefCounted
## One-sided contact for a deforming patch and a compliant flat support.
## The plane follows the host. evaluate() uses the actual supplied vertex
## stencil, not a single control point. All lengths are in metres.
## Apply after a free PatchVolume.project(). A shared projector is mutated.
## This is a local support, not a scene-wide continuous collision detector.
const Volume=preload("patch_volume.gd")
var ready:=false
var error:=""
var nominal:=0.0
var plane:=0.0
var witness:=-1
var free:=0.0
var support:=0.0
var deflection:=0.0
var compression:=0.0
var applied:=0.0
var depth:=0.0
var _speed:=0.0
var _value:=0.0
var _n:Vector3
var _point:=PackedInt32Array()
var _rows:=PackedInt32Array()
var _column:=PackedInt32Array()
var _coeff:=PackedFloat32Array()
var _axis:=PackedFloat32Array()
var _strength:=PackedFloat32Array()
var _dc:=PackedFloat32Array()
var _material:=PackedFloat32Array()
var _null:=PackedVector3Array()
var _backup:=PackedVector3Array()
var _scale:=PackedVector3Array()
var _offset:=0.0
var _solver:Volume
var _generation:=-1

func _fail(why:String)->bool:
	error=why
	return false

## Each entry contains [surface index, rest point, column ids, coefficients].
## position = origin + sum(coeff[j] * projector.basis[column[j]]).
func configure(volume:Volume,origin:Vector3,normal:Vector3,entries:Array)->bool:
	if ready:return _fail("already_bound")
	if volume==null or not volume.ready or not origin.is_finite() or not normal.is_finite() or not normal.is_normalized() or entries.is_empty() or entries.size()>8192:return _fail("config")
	_solver=volume
	_generation=volume.generation
	_offset=origin.dot(normal)
	_n=normal
	_point.clear()
	_rows.clear()
	_column.clear()
	_coeff.clear()
	_axis.resize(volume.basis.size())
	_strength.resize(volume.count)
	_dc.resize(volume.count)
	_material.resize(volume.count)
	_null.resize(volume.count)
	_backup.resize(volume.count)
	_scale.resize(volume.count)
	_rows.append(0)
	nominal=-INF
	for entry in entries:
		if not entry is Array or entry.size()!=4 or not Volume._number(entry[0]) or entry[0]<0 or entry[0]!=floor(entry[0]) or entry[0]>2147483647 or not Volume._triple(entry[1]):return _fail("row")
		if not entry[2] is Array or not entry[3] is Array or entry[2].size()!=entry[3].size() or entry[2].size()>_axis.size():return _fail("columns")
		var pt:=Vector3(entry[1][0],entry[1][1],entry[1][2])
		if not pt.is_finite():return _fail("point")
		nominal=maxf(nominal,pt.dot(_n))
		_point.append(entry[0])
		for j in entry[2].size():
			var c=entry[2][j]
			var a=entry[3][j]
			if not Volume._number(c) or c<0 or c>=_axis.size() or c!=floor(c) or not Volume._number(a) or absf(a)>1000.:return _fail("index")
			_column.append(c)
			_coeff.append(a)
		_rows.append(_column.size())
	# A smooth, rest-local pressure footprint avoids kicks when the identity
	# of the outermost triangle changes. The extremum is still tested exactly.
	_strength.fill(0.)
	var mass:=0.
	for i in entries.size():
		var pt:=Vector3(entries[i][1][0],entries[i][1][1],entries[i][1][2])
		var kernel:=exp((pt.dot(_n)-nominal)/.0038)
		mass+=kernel
		for k in range(_rows[i],_rows[i+1]):
			var c:=_column[k]
			if c<volume.limit and c%4==0:_strength[c/4]+=_coeff[k]*kernel
	for i in volume.count:
		_strength[i]/=mass
		_material[i]=1.
	error=""
	ready=true
	reset()
	return true

func reset()->void:
	plane=nominal
	witness=-1
	free=nominal
	support=nominal
	deflection=0.
	compression=0.
	applied=0.
	_speed=0.
	_value=0.
	depth=0.

func sleeping()->bool:
	return _value==0. and _speed==0.

func evaluate()->float:
	if not ready or not _solver.ready or _generation!=_solver.generation or _axis.size()!=_solver.basis.size():return NAN
	for j in _axis.size():
		_axis[j]=_n.dot(_solver.basis[j])
		if not is_finite(_axis[j]):return NAN
	var z:=-INF
	witness=-1
	for j in _point.size():
		var h:=0.
		for l in range(_rows[j],_rows[j+1]):
			h+=_coeff[l]*_axis[_column[l]]
		if not is_finite(h):return NAN
		if h>z:
			z=h
			witness=_point[j]
	return _offset+z

## Command is positive into the surface. Compliance is the square root
## compliance of the prop in the same metric as the mode mobilities.
func advance(dt:float,command:float,compliance:float=.0017)->bool:
	if not ready or not _solver.ready or _generation!=_solver.generation or not is_finite(dt+command+compliance) or dt<=0. or dt>.125 or compliance<0. or absf(command)>.1:return _fail("input")
	depth=command
	free=evaluate()
	if not is_finite(free):return _fail("free")
	var wanted:=nominal-command
	var overlap:=maxf(0.,free-wanted)
	var gg:=0.
	var cg:=0.
	var cc:=0.
	for i in _solver.count:
		var j:=4*i
		var q:=_solver.sigma[j]*_solver.sigma[j]
		var g:=_solver.gradient[j]
		var c:=_n*_strength[i]
		gg+=g.dot(q*g)
		cg+=c.dot(q*g)
		cc+=c.dot(q*c)
	var projection:=cg/gg if gg>.000000000001 else 0.
	var effective:=maxf(0.,cc-cg*projection)
	var target:=minf(.012,overlap)*effective/maxf(1.e-14,effective+compliance*compliance)
	# Exact integration for a constant target. The pad absorbs any part
	# still unsatisfied while the skin is catching up or unloading.
	var decay:=exp(-29.*dt)
	var sn:=sin(36.*dt)*decay/36.
	var co:=cos(36.*dt)*decay
	var gap:=_value-target
	var next:=target+gap*co+(_speed+29.*gap)*sn
	_speed=_speed*co-(2137.*gap+29.*_speed)*sn
	_value=clampf(next,-.0018,.012)
	if target<=.0000001 and absf(_value)<.0000007 and absf(_speed)<.00002:
		_value=0.
		_speed=0.
	applied=_value
	if effective>1.e-14 and not sleeping():
		for i in _solver.count:
			var j:=4*i
			var g:=_solver.gradient[j]
			var mobility:=_solver.sigma[j]*_solver.sigma[j]
			_null[i]=mobility*(_n*_strength[i]-g*projection)/effective
			_backup[i]=_solver.basis[j]
			_scale[i]=_solver.axial[i]
		var cap:=1.
		for dir in _null:
			cap=minf(cap,.015/maxf(absf(applied)*dir.length(),1.e-12))
		applied*=cap
		for i in _solver.count:_solver.basis[4*i]=_backup[i]-applied*_null[i]
		if not _solver.project(1.,1,.004,.012):
			for j in _solver.count:
				_solver.basis[4*j]=_backup[j]
				_solver.axial[j]=_scale[j]
			_solver.estimated=_solver.evaluate()
			reset()
			return _fail("volume")
		for i in _solver.count:_solver.axial[i]=(Vector3.ONE+_scale[i])*(Vector3.ONE+_solver.axial[i])-Vector3.ONE
		support=evaluate()
	else:support=free
	if not is_finite(support):return _fail("support")
	plane=maxf(wanted,support)
	compression=free-support
	deflection=plane-wanted
	return true
