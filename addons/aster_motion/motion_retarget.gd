# SPDX-License-Identifier: MIT
extends RefCounted
## Lossless named rotation channels in a shared body frame. Samples are plain
## JSON data. The target keeps its own segment lengths and intermediate joints.
## Capture the authored body pose before secondary motion and surface response.
const Contract=preload("skeleton_contract.gd")
const Digits=preload("motion_digits.gd")
const FORMAT:="aster.pose/1"
var error:=""
var profile:Contract
var _generation:=-1
var _parents:Array[PackedInt32Array]=[]

func _fail(message:String)->bool:
 error=message
 return false

func bind(contract:Contract)->bool:
 profile=null
 _parents.clear()
 if contract==null or not contract.unchanged():return _fail("profile")
 var s:=contract.rig
 for i in Contract.ROLES.size():
  var parent:int=Contract.PARENTS[i]
  var stop:=contract.ids[parent] if parent>=0 else -1
  var k:=s.get_bone_parent(contract.ids[i])
  var chain:=PackedInt32Array()
  while k!=stop:
   if k<0 or chain.size()>=s.get_bone_count():return _fail("chain:"+Contract.ROLES[i])
   chain.append(k)
   k=s.get_bone_parent(k)
  chain.reverse()
  _parents.append(chain)
 profile=contract
 _generation=contract.generation()
 error=""
 return true

func valid()->bool:
 return profile!=null and profile.generation()==_generation and profile.unchanged()

static func _vec(a:Vector3)->Array:return [a.x,a.y,a.z]
static func _numbers(a:Variant,n:int)->bool:
 if not a is Array or a.size()!=n:return false
 for v in a:
  if not (v is int or v is float) or not is_finite(v):return false
 return true

func capture()->Dictionary:
 if not valid():
  _fail("stale")
  return {}
 var frame:=profile.frame
 var s:=profile.rig
 var rot:={}
 var travel:=[]
 for i in Contract.ROLES.size():
  var id:=profile.ids[i]
  var pose:=Digits.joint_frame(s,id)
  if not Contract.rigid(pose):
   _fail("pose:"+Contract.ROLES[i])
   return {}
  var delta:=frame.transposed()*pose.basis*profile.rest[i].basis.transposed()*frame
  var q:=delta.orthonormalized().get_rotation_quaternion()
  if q.w<0.:q=-q
  rot[Contract.ROLES[i]]=[q.x,q.y,q.z,q.w]
  if i<2:
   var neutral:=s.get_bone_rest(id)
   var axes:=profile.rest[i].basis*neutral.basis.transposed()
   travel.append(_vec(frame.transposed()*axes*(s.get_bone_pose(id).origin-neutral.origin)/profile.leg))
 error=""
 return {"format":FORMAT,"skeleton":Contract.VERSION,"body":rot,"root":travel[0],"hips":travel[1]}

## Optional pivots are semantic points on the source and target rigs. A point
## that turns around an old origin retains its path when that origin changes.
## This computes the *additional* source-to-target translation in target metres.
static func pivot_delta(source:Contract,target:Contract,role:String,rotation:Basis,source_pin:Vector3,target_pin:Vector3)->Vector3:
 var i:=Contract.ROLES.find(role)
 if i<0 or not source.valid() or not target.valid() or not source_pin.is_finite() or not target_pin.is_finite() or not Contract.rigid(Transform3D(rotation,Vector3.ZERO)):return Vector3.INF
 var a:=source.frame.transposed()*source.rest[i].basis*source_pin
 var b:=target.frame.transposed()*target.rest[i].basis*target_pin
 return target.frame*Contract.pivot_shift(b-a*(target.leg/source.leg),rotation)

## Validate the complete sample and ancestor transforms before writing any bone.
## A non-zero pelvis correction is in the local axes of the hips' parent.
func apply(sample:Dictionary,pelvis_correction:=Vector3.ZERO)->bool:
 if not valid():return _fail("stale")
 if sample.get("format")!=FORMAT or sample.get("skeleton")!=Contract.VERSION:return _fail("format")
 var body:Variant=sample.get("body")
 if not body is Dictionary or body.size()!=Contract.ROLES.size():return _fail("roles")
 if not _numbers(sample.get("root"),3) or not _numbers(sample.get("hips"),3) or not pelvis_correction.is_finite():return _fail("travel")
 var s:=profile.rig
 var axes:=profile.frame
 var poses:Array[Transform3D]=[]
 var written:Array[Basis]=[]
 for i in Contract.ROLES.size():
  var key:String=Contract.ROLES[i]
  var row:Variant=body.get(key)
  if not _numbers(row,4):return _fail("rotation:"+key)
  var q:=Quaternion(row[0],row[1],row[2],row[3])
  if not q.is_finite() or absf(q.length_squared()-1.)>.001:return _fail("quaternion:"+key)
  var desired:=axes*Basis(q.normalized())*axes.transposed()*profile.rest[i].basis
  var parent:int=Contract.PARENTS[i]
  var before:=written[parent] if parent>=0 else Basis.IDENTITY
  for helper in _parents[i]:
   var t:=s.get_bone_pose(helper)
   if not Contract.rigid(t):return _fail("helper:"+str(s.get_bone_name(helper)))
   before=before*t.basis
  var neutral:=s.get_bone_rest(profile.ids[i])
  var pos:=neutral.origin
  if i<2:
   var v:Array=sample.root if i==0 else sample.hips
   var bind_parent:=profile.rest[i].basis*neutral.basis.transposed()
   pos+=bind_parent.transposed()*axes*Vector3(v[0],v[1],v[2])*profile.leg
   if i==1:pos+=pelvis_correction
  var local:=Transform3D((before.transposed()*desired).orthonormalized(),pos)
  if not Contract.rigid(local):return _fail("local:"+key)
  written.append(desired)
  poses.append(local)
 for i in poses.size():s.set_bone_pose(profile.ids[i],poses[i])
 error=""
 return true

## Analytic two-link IK for a world contact converted to skeleton-local metres.
## The elbow/knee pole is a point. Preserve the distal orientation and all
## relative finger poses. Unreachable contacts fail before touching the rig.
func pin(end_role:String,goal:Vector3,pole:Vector3)->bool:
 if not valid():return _fail("stale")
 if not goal.is_finite() or not pole.is_finite():return _fail("pin_position")
 var chain:Array=[]
 for row in Contract.CHAINS:
  if row[2]==end_role:chain=row
 if chain.is_empty():return _fail("end_role")
 var s:=profile.rig
 var ids:=[profile.id(chain[0]),profile.id(chain[1]),profile.id(chain[2])]
 var before:Array[Transform3D]=[]
 var original:Array[Transform3D]=[]
 for id in ids:
  var pose:=Digits.joint_frame(s,id)
  if not Contract.rigid(pose):return _fail("pin_chain")
  before.append(pose)
  original.append(s.get_bone_pose(id))
 var start:=before[0].origin
 var l1:=start.distance_to(before[1].origin)
 var l2:=before[1].origin.distance_to(before[2].origin)
 var d:=start.distance_to(goal)
 if minf(l1,l2)<.0001 or d<.0001 or d<absf(l1-l2) or d>l1+l2+.000001:return _fail("unreachable")
 var axis:=(goal-start).normalized()
 var across:=(pole-start).slide(axis)
 if across.length_squared()<1.e-10:return _fail("pole")
 var along:=(d*d+l1*l1-l2*l2)/(2.*d)
 var mid:=start+axis*along+across.normalized()*sqrt(maxf(.0,l1*l1-along*along))
 var goals:=[mid,goal]
 for j in 3:
  var i:int=ids[j]
  var prev:=Digits.joint_frame(s,s.get_bone_parent(i)).basis
  var target:=before[2].basis
  if j<2:
   var a:=Digits.joint_frame(s,i)
   var b:=Digits.joint_frame(s,ids[j+1])
   var dst:Vector3=goals[j]-a.origin
   var u:=(b.origin-a.origin).normalized()
   var v:=dst.normalized()
   # Preserve small corrections near a held note. acos(dot) loses precision
   # when the two unit vectors are within a fraction of a degree.
   var cross:=u.cross(v)
   var angle:=atan2(cross.length(),clampf(u.dot(v),-1.,1.))
   var turn:=Basis.IDENTITY
   if cross.length_squared()>1.e-16:
    turn=Basis(cross.normalized(),angle)
   elif u.dot(v)<0.:
    turn=Basis(u.cross(Vector3.UP if absf(u.y)<.8 else Vector3.RIGHT).normalized(),PI)
   target=turn*a.basis
  s.set_bone_pose_rotation(i,(prev.transposed()*target).orthonormalized().get_rotation_quaternion())
 var reached:=Digits.joint_frame(s,ids[2])
 if not reached.is_finite() or reached.origin.distance_to(goal)>.00005:
  for j in 3:s.set_bone_pose(ids[j],original[j])
  return _fail("pin_residual")
 error=""
 return true
