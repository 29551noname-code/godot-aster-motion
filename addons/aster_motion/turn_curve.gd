extends RefCounted
## Sparse turn timing for expressive animation. X seconds, Y value,
## Z curvature emphasis. One signed speed bias per interval, if provided.
## Quintic Hermite endpoints share zero velocity and bounded curvature.
var _keys:=PackedVector3Array()
var _accel:=PackedFloat32Array()
var _bias:=PackedFloat32Array()

func bind(keys:PackedVector3Array, bias:=PackedFloat32Array())->bool:
	var n:=keys.size()
	if n<2 or (not bias.is_empty() and bias.size()!=n-1):return false
	for i in n:
		if not keys[i].is_finite() or keys[i].z<0.:return false
		if i>0 and (keys[i].x-keys[i-1].x<=.0001 or (not bias.is_empty() and not is_finite(bias[i-1]))):return false
	_keys=keys.duplicate()
	_bias=bias.duplicate()
	if _bias.is_empty():_bias.resize(n-1)
	_accel.resize(n)
	_accel.fill(0.)
	for i in range(1,n-1):
		var k:=keys[i]
		var u:=keys[i-1]-k
		var v:=keys[i+1]-k
		if u.y*v.y>0.:
			_accel[i]=signf(u.y)*minf(absf(u.y)/(u.x*u.x),absf(v.y)/(v.x*v.x))*minf(8.,k.z*5.)
	return true

func at(t:float)->float:
	if _keys.is_empty() or not is_finite(t):return 0.
	if t<=_keys[0].x:return _keys[0].y
	var hi:=_keys.size()-1
	if t>=_keys[hi].x:return _keys[hi].y
	var lo:=0
	while hi-lo>1:
		var k:=(hi+lo)>>1
		if t<_keys[k].x:hi=k
		else:lo=k
	var span:=_keys[hi].x-_keys[lo].x
	var x:=(t-_keys[lo].x)/span
	var v:=1.-x
	var d:=_keys[hi].y-_keys[lo].y
	var s:=x*x*x*(10.-15.*x+6.*x*x)
	var arc:=x*v
	var bias:=clampf(_bias[lo],-1.,1.)*5.*arc*arc*arc
	return _keys[lo].y+d*(s+bias)+.5*span*span*arc*arc*(_accel[lo]*v+_accel[hi]*x)
