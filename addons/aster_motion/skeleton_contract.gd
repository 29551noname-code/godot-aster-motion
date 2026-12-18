# SPDX-License-Identifier: MIT
extends RefCounted
## Immutable semantic skeleton v1. A clip stores these roles, never Godot indices.
## Units are metres and radians. +X is the subject's left, +Y is up, +Z is front.
## A project supplies exact aliases at bind time. No substring or side guessing.
const VERSION := "aster.skeleton/1"
const ROLES := [
 "root","hips","spine","chest","neck","head",
 "left_shoulder","left_upper_arm","left_forearm","left_hand",
 "left_thumb_1","left_thumb_2","left_thumb_3","left_index_1","left_index_2","left_index_3",
 "left_middle_1","left_middle_2","left_middle_3","left_ring_1","left_ring_2","left_ring_3",
 "left_little_1","left_little_2","left_little_3","left_forearm_roll","left_arm_roll",
 "right_shoulder","right_upper_arm","right_forearm","right_hand",
 "right_thumb_1","right_thumb_2","right_thumb_3","right_index_1","right_index_2","right_index_3",
 "right_middle_1","right_middle_2","right_middle_3","right_ring_1","right_ring_2","right_ring_3",
 "right_little_1","right_little_2","right_little_3","right_forearm_roll","right_arm_roll",
 "left_thigh","left_shin","left_foot","right_thigh","right_shin","right_foot"
]
const PARENTS := [
 -1,0,1,2,3,4,
 3,6,7,8,9,10,11,9,13,14,9,16,17,9,19,20,9,22,23,8,7,
 3,27,28,29,30,31,32,30,34,35,30,37,38,30,40,41,30,43,44,29,28,
 1,48,49,1,51,52
]
const CHAINS := [
 ["left_upper_arm","left_forearm","left_hand"],
 ["right_upper_arm","right_forearm","right_hand"],
 ["left_thigh","left_shin","left_foot"],
 ["right_thigh","right_shin","right_foot"]
]
const DIGITS := ["thumb","index","middle","ring","little"]
var error := ""
var rig:Skeleton3D
var ids := PackedInt32Array()
var names := {}
var rest:Array[Transform3D] = []
var frame := Basis.IDENTITY
var leg := .0
var spans := {}
var _version := -1
var _watch := {}
var _generation := 0

func _fail(reason:String)->bool:
 error=reason
 rig=null
 ids.clear()
 rest.clear()
 names.clear()
 spans.clear()
 _watch.clear()
 leg=.0
 return false

static func rigid(t:Transform3D)->bool:
 if not t.is_finite() or absf(t.basis.determinant()-1.)>.0001:return false
 var b:=t.basis
 return absf(b.x.length_squared()-1.)<.0001 and absf(b.y.length_squared()-1.)<.0001 and absf(b.z.length_squared()-1.)<.0001 and absf(b.x.dot(b.y))+absf(b.y.dot(b.z))+absf(b.z.dot(b.x))<.0001

func valid()->bool:
 return is_instance_valid(rig) and rig.get_version()==_version and ids.size()==ROLES.size()

## Check at clip boundaries. Godot versions differ in how they track changes to rest data.
func unchanged()->bool:
 if not valid():return false
 for i in _watch:
  var state:Array=_watch[i]
  if rig.get_bone_name(i)!=state[0] or rig.get_bone_parent(i)!=state[1] or not rig.get_bone_rest(i).is_equal_approx(state[2]):return false
 return true

func generation()->int:return _generation

func bind(s:Skeleton3D,aliases:Dictionary={})->bool:
 _generation+=1
 _fail("")
 if not is_instance_valid(s):return _fail("skeleton")
 for key in aliases:
  if not (key is String or key is StringName) or not ROLES.has(String(key)):return _fail("unknown_role:"+str(key))
 var mapped:={}
 for role in ROLES:
  var name:Variant=aliases.get(role,role)
  if not (name is String or name is StringName) or String(name).is_empty():return _fail("alias:"+role)
  var idx:=s.find_bone(name)
  if idx<0:return _fail("missing:"+role)
  if mapped.has(idx):return _fail("duplicate:"+role)
  names[role]=String(name)
  mapped[idx]=ids.size()
  ids.append(idx)
 for i in ROLES.size():
  var k:=ids[i]
  var parent:=-1
  var depth:=0
  var g:=Transform3D.IDENTITY
  while k>=0:
   if k>=s.get_bone_count() or depth>=s.get_bone_count():return _fail("cycle:"+ROLES[i])
   if k!=ids[i] and mapped.has(k) and parent<0:parent=mapped[k]
   var local:=s.get_bone_rest(k)
   if not rigid(local):return _fail("rest:"+ROLES[i])
   if not _watch.has(k):_watch[k]=[s.get_bone_name(k),s.get_bone_parent(k),local]
   g=local*g
   k=s.get_bone_parent(k)
   depth+=1
  if parent!=PARENTS[i]:return _fail("parent:"+ROLES[i])
  if not rigid(g):return _fail("global_rest:"+ROLES[i])
  if parent>=0 and i not in [25,26,46,47] and g.origin.distance_to(rest[parent].origin)<.00001:
   return _fail("zero_length:"+ROLES[i])
  rest.append(g)
 var up:=rest[5].origin-rest[1].origin
 var lateral:=rest[7].origin-rest[28].origin
 if up.length()<.01 or lateral.slide(up.normalized()).length()<.005:return _fail("body_axes")
 var y:=up.normalized()
 var x:=lateral.slide(y).normalized()
 frame=Basis(x,y,x.cross(y)).orthonormalized()
 if (rest[48].origin-rest[51].origin).dot(x)<.001:return _fail("crossed_sides")
 for chain in CHAINS:
  var a:=ROLES.find(chain[0])
  var b:=ROLES.find(chain[1])
  var c:=ROLES.find(chain[2])
  var lens:=Vector2(rest[a].origin.distance_to(rest[b].origin),rest[b].origin.distance_to(rest[c].origin))
  if minf(lens.x,lens.y)<.001:return _fail("length:"+chain[0])
  spans[chain[2]]=lens
  if c==50 or c==53:leg+=.5*(lens.x+lens.y)
 rig=s
 _version=s.get_version()
 error=""
 return true

## Mapping for the existing MotionRig API. Optional radii remain per actor.
func motion_map()->Dictionary:
 if not valid():return {}
 var out:=names.duplicate()
 for side in ["left_","right_"]:
  var fingers:=[]
  for digit in DIGITS:
   var chain:=[]
   for k in range(1,4):chain.append(names[side+digit+"_"+str(k)])
   fingers.append(chain)
  out[side+"fingers"]=fingers
  out[side+"middle"]=names[side+"middle_1"]
 return out

func id(role:String)->int:
 var i:=ROLES.find(role)
 return ids[i] if i>=0 and valid() else -1

## A point authored in the first role's rest frame, expressed in the second.
## Local offsets survive a pivot migration. Retain the landmark, change its owner.
func point(from_role:String,to_role:String,offset:=Vector3.ZERO)->Vector3:
 var a:=ROLES.find(from_role)
 var b:=ROLES.find(to_role)
 if a<0 or b<0 or not valid() or not offset.is_finite():return Vector3.INF
 return rest[b].affine_inverse()*(rest[a]*offset)

## Fraction along an anatomical segment in bind space, including lateral offsets.
func landmark(from_role:String,toward:String,fraction:float,owner:String,offset:=Vector3.ZERO)->Vector3:
 var a:=ROLES.find(from_role)
 var b:=ROLES.find(toward)
 var k:=ROLES.find(owner)
 if not valid() or mini(a,mini(b,k))<0 or not is_finite(fraction) or not offset.is_finite():return Vector3.INF
 return rest[k].affine_inverse()*(rest[a].origin.lerp(rest[b].origin,fraction)+frame*offset)

static func pivot_shift(anchor:Vector3,rotation:Basis)->Vector3:
 return anchor-rotation*anchor
