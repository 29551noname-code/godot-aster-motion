extends RefCounted
## Small angular position-based constraints, in skeleton metres. A terminal
## anchor leaves one degree of freedom: swivel around the root-tip axis.
## Contact impulses change rotations only. The driver keeps full ownership
## of translations, root motion, bone lengths and the tip's world rotation.
var _saved={}
var _joint:Array[int]=[]
var last_angle:=.0
var peak:=.0
var count:=0

func restore(s:Skeleton3D,controls):
 for id in _joint:
  s.set_bone_pose_rotation(id,_saved[id][0])
  controls[id]=_saved[id][1]
 _joint.clear()
 _saved.clear()
 peak=.0
 count=0

func _write(s:Skeleton3D,controls,id:int,q:Quaternion):
 if not _saved.has(id):
  _joint.append(id)
  _saved[id]=[s.get_bone_pose_rotation(id),controls[id]]
 controls[id]=q
 s.set_bone_pose_rotation(id,q)

func project(s:Skeleton3D,controls,root:int,tip:int,point:Vector3,delta:Vector3,pin:bool,max_angle:float)->bool:
 var start:=s.get_bone_global_pose(root)
 var end:=s.get_bone_global_pose(tip)
 var lever:=point-start.origin
 var axis:=lever.cross(delta)
 var denom:=lever.length_squared()
 if pin:
  var unit:=(end.origin-start.origin).normalized()
  axis=unit*unit.dot(axis)
  denom=unit.cross(lever).length_squared()
 var turn:=axis/(denom+.00048)
 var rad:=turn.length()
 if not is_finite(rad) or rad<.00004:return false
 var step:=minf(max_angle,rad)
 var rot:=Basis(turn/rad,step)
 var basis:=s.get_bone_global_pose(s.get_bone_parent(root)).basis.orthonormalized()
 var local:=(basis.transposed()*rot*start.basis).orthonormalized()
 _write(s,controls,root,local.get_rotation_quaternion().normalized())
 var base:=s.get_bone_global_pose(s.get_bone_parent(tip)).basis.orthonormalized()
 _write(s,controls,tip,(base.transposed()*end.basis).orthonormalized().get_rotation_quaternion().normalized())
 count+=1
 last_angle=step
 peak=maxf(peak,step)
 return true

## Return the segment point and a displacement away from an ellipsoid.
## Compute the signed distance in scaled coordinates and use its gradient
## to project back along the physical normal. Iterate for deep contacts.
static func ellipsoid(x:Vector3,y:Vector3,center:Vector3,axes:Vector3):
 var d:=(y-x)/axes
 var v:=(x-center)/axes
 var t:=clampf(-v.dot(d)/maxf(.00000001,d.length_squared()),.0,1.)
 var q:=v+t*d
 var r2:=q.length_squared()
 if r2>=1. or r2<.00000001:return null
 var grad:=q/axes
 var r:=sqrt(r2)
 return [x.lerp(y,t),grad*(r*(1.-r)/maxf(.000000001,grad.length_squared()))]