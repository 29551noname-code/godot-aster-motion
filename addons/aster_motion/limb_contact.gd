extends RefCounted
## All lengths in metres. A two-link limb can swivel on a circle about
## the start-to-end axis while preserving reach and both segment lengths.
static func swivel(goal:Vector3,pole:Vector3,axis:Vector3,length_a:float,length_b:float,offset:float,max_angle:float)->Vector3:
 if goal.length_squared()<1e-8 or length_a<=.0 or length_b<=.0:return pole
 var n:=goal.normalized()
 var d:=clampf(goal.length(),absf(length_a-length_b)+.003,length_a+length_b-.00015)
 var along:=(length_a*length_a-length_b*length_b+d*d)/(2.*d)
 var radius:=sqrt(maxf(.0,length_a*length_a-along*along))
 var bend:=pole.slide(n)
 var normal:=axis.slide(n)
 if radius<.003 or normal.length_squared()<1e-6 or bend.length_squared()<1e-6:return pole
 var c:=clampf((offset-along*n.dot(axis))/(normal.length()*radius),-1.,1.)
 var side:=normal.normalized()
 var outer:=n.cross(side)
 if outer.dot(bend)<.0:outer=-outer
 var next:=side*c+outer*sqrt(maxf(0.,1.-c*c))
 var angle:=bend.signed_angle_to(next,n)
 return bend.normalized().rotated(n,clampf(angle,-max_angle,max_angle))

## Test intermediate positions only for a fast pair missed at both ends.
## This is bounded substepping, not a continuous collision guarantee.
static func swept_pair(a0:Vector3,b0:Vector3,c0:Vector3,d0:Vector3,a:Vector3,b:Vector3,c:Vector3,d:Vector3,span:float,travel:float)->PackedVector3Array:
 var miss:=PackedVector3Array()
 if span<=.0 or travel<span*.70:return miss
 var prev:=Geometry3D.get_closest_points_between_segments(a0,b0,c0,d0)
 if prev[0].distance_squared_to(prev[1])<=span*span:return miss
 var n:=clampi(ceili(travel/span),2,4)
 for k in range(1,n):
  var u:=float(k)/float(n)
  var closest:=Geometry3D.get_closest_points_between_segments(a0.lerp(a,u),b0.lerp(b,u),c0.lerp(c,u),d0.lerp(d,u))
  if closest[0].distance_squared_to(closest[1])<span*span:
   var normal:=(closest[0]-closest[1]).normalized()
   if normal.is_zero_approx() or normal.dot(prev[0]-prev[1])<.0:normal=(prev[0]-prev[1]).normalized()
   closest.append(normal)
   return closest
 return miss
