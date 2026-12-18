extends RefCounted
## Normal compliance of a guided, foam-covered target. Inputs are the two
## signed overtravels of real hand support points relative to the rest plane.
## Unit scale is metres. Coefficients tune a game prop, not a sport instrument.
const THICKNESS:=.116
const SLIDER_MASS:=4.7
const SLIDER_K:=1820.
const SLIDER_C:=86.
const FOAM_K:=12100.
const ARM_K:=3410.
const COMPLIANCE:=1./ARM_K+1./FOAM_K
var impact:=0.
var compression:=0.
var hit_count:=0
var last_hit:=-1
var force_n:=0.
var impulse_ns:=0.
var displacement:=0.
var speed:=0.
var peak_motion:=0.
var rebound:=Vector2.ZERO
var retreat:=Vector2.ZERO
var loads:=Vector2.ZERO
var _time:=0.
var _last:=-1.
var _contacts:=0
var _previous:=Vector2(-1.,-1.)

func reset()->void:
	impact=.0
	compression=.0
	hit_count=0
	last_hit=-1
	force_n=.0
	impulse_ns=.0
	displacement=.0
	speed=.0
	peak_motion=.0
	rebound=Vector2.ZERO
	retreat=Vector2.ZERO
	loads=Vector2.ZERO
	_time=.0
	_last=-1.
	_contacts=0
	_previous=Vector2(-1.,-1.)

func advance(dt:float,depth:Vector2)->bool:
	if dt<=.0 or dt>.1 or not is_finite(dt) or not depth.is_finite():return false
	var n:=clampi(ceili(dt*240.-.00001),1,24)
	var h:=dt/n
	var total:=.0
	var peak:=.0
	_time+=dt
	for k in n:
		var z:=_previous.lerp(depth,float(k+1)/n)
		for i in 2:loads[i]=minf(maxf(.0,z[i]-displacement)/COMPLIANCE,540.)
		var force:=loads.x+loads.y
		var damp:=SLIDER_C+(92. if displacement<.0 and speed<.0 else .0)
		speed=(speed+h*(force-SLIDER_K*displacement)/SLIDER_MASS)/(1.+h*damp/SLIDER_MASS)
		displacement+=speed*h
		if displacement<-.012:
			displacement=-.012
			speed=maxf(.0,speed)
		total+=force*h
		peak=maxf(peak,force)
	force_n=total/dt
	impulse_ns+=total
	peak_motion=maxf(peak_motion,displacement)
	compression=clampf((maxf(depth.x,depth.y)-displacement)/(COMPLIANCE*FOAM_K),.0,.038)
	impact=maxf(impact*exp(-dt*13.5),minf(1.,peak/325.))
	var bits:=0
	for i in 2:
		var bit:=1<<i
		if loads[i]>(3. if _contacts&bit else 13.):
			bits|=bit
			if not (_contacts&bit) and _time-_last>.10:
				hit_count+=1
				last_hit=i
				_last=_time
		var pressure:=minf(1.,loads[i]/275.)
		rebound[i]=lerpf(rebound[i],pressure,1.-exp(-dt*(48. if pressure>rebound[i] else 11.)))
		retreat[i]=maxf(.0,depth[i]-displacement-compression+.00046)
	_contacts=bits
	_previous=depth
	return is_finite(force_n+displacement+compression+impact) and retreat.is_finite()
