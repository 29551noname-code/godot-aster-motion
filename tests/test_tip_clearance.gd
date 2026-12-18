extends SceneTree
const Tip=preload("res://addons/aster_motion/tip_clearance.gd")
func _initialize():
 var failed=0
 var peaks=[]
 for hz in [24,30,60,120]:
  var f=Tip.new()
  var dt=1./hz
  var last=Vector3.ZERO
  var peak=0.
  var speed=0.
  for n in range(4*hz):
   var t=(n+1)*dt
   var pressure=.014*cos((t-1.5)*PI*.75) if t<=2.9 else -.014
   var travel=f.advance(dt,Vector3(.0,f.radius-pressure,.0),.82)
   speed=maxf(speed,last.distance_to(travel)/dt)
   peak=maxf(peak,travel.length())
   if travel.y<.0 or travel.length()>f.limit+1e-6 or absf(travel.x)+absf(travel.z)>1e-7:failed+=1
   if t<.20 and not travel.is_zero_approx():failed+=1
   last=travel
  if peak<.01595 or speed>f.speed_limit+1e-5 or last.length()>1e-5:failed+=1
  f.advance(dt,Vector3.UP*.03)
  if f.advance(.15,Vector3.UP*.03)!=Vector3.ZERO:failed+=1
  if f.advance(dt,Vector3.ZERO)!=Vector3.ZERO:failed+=1
  if f.advance(dt,Vector3(NAN,.0,.0))!=Vector3.ZERO:failed+=1
  if f.advance(dt,Vector3.UP*.03,.0)!=Vector3.ZERO:failed+=1
  print(hz," Hz peak mm ",peak*1000.," speed ",speed)
  peaks.append(peak)
 var lever=Vector3(-.05,-.06,.02)
 var travel=Vector3(.001,.012,.004)
 var q=Tip.bend(lever,travel)
 if not q.is_normalized() or q.get_angle()>.0451 or (q*lever-lever).dot(travel)<=.0:failed+=1
 if Tip.bend(lever,Vector3.ZERO)!=Quaternion.IDENTITY:failed+=1
 if failed>0:push_error("failed "+str(failed))
 else:print("PASS tip contact")
 quit(failed)
