extends RefCounted
## Per-pair compliant goal in a common local space. Meters, +Y up.
## The unilateral stop always wins over the bilateral reach request.
var pressure := 0.0
var slip := 0.0
var latched := false
var _rest := Vector3.ZERO
var _shift := Vector3.ZERO
var _primed := false
var clearance := 0.00018
var preload_depth := 0.00023
var friction := 0.56
var limit := 0.009

func reset() -> void:
 pressure=0.; slip=0.; latched=false; _primed=false
 _rest=Vector3.ZERO; _shift=Vector3.ZERO

func solve(dt:float, separation:Vector3, normal:Vector3, reach:float, gap:float, cap:float) -> Vector3:
 if dt<=0.0 or not is_finite(dt) or not separation.is_finite() or not normal.is_finite() or normal.is_zero_approx() or not is_finite(gap) or not is_finite(reach) or not is_finite(cap):
  reset()
  return Vector3.ZERO
 if dt>.108:reset()
 var n:=normal.normalized()
 var mix:=clampf(reach,0.,1.)
 var fast:=1.0 if not _primed else 1.-exp(-dt*76.)
 _primed=true
 var permitted:=clampf(cap,-limit,limit)
 var wanted:=minf(permitted,maxf(-limit,(gap-clearance)*mix))
 var approach:=minf(wanted,permitted)
 var close:=clampf(lerpf(-_shift.dot(n),approach,fast),-limit,permitted)
 # Saturate before we would cross the surface. Enter and leave with a
 # little hysteresis to prevent the friction anchor flickering on bends.
 var remain:=gap-close
 var request:=mix>.31 and remain<(.0015 if latched else .00087)
 if request and not latched:_rest=separation
 latched=request
 var shear:=Vector3.ZERO
 var load:=0.
 if request:
  load=mix*(1.-smoothstep(.00024,.00132,remain))
  var drift:Vector3=(separation-_rest).slide(n)
  var cone:=friction*(preload_depth*load+maxf(0.,close)*.52)
  shear=-drift.limit_length(cone)
  slip=(drift+shear).length()
  if slip>0.:_rest+=drift+shear
 else:
  slip=0.
 pressure=lerpf(pressure,load*preload_depth,1.-exp(-dt*(63. if request else 31.)))
 if pressure<.000003:pressure=0.
 _shift=-n*close+shear
 return _shift
