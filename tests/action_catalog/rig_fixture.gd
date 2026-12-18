# SPDX-License-Identifier: MIT
extends RefCounted
## Small analytic T-poses, independent of the runtime role table or a mesh.
## The second export has renamed joints, a different facing, new joint axes,
## longer arms, a lower pivot, transparent helper nodes and a new index order.
var aliases:={}
var rig:=Skeleton3D.new()
var expected:={}
var rest:={}
var variant:=false
var uniform:=1.
var pivot:=.0
var basis:=Basis.IDENTITY

func _bone(name:String,parent:int,t:Transform3D)->int:
 var i:=rig.get_bone_count()
 rig.add_bone(name)
 rig.set_bone_parent(i,parent)
 var local:=rig.get_bone_global_rest(parent).affine_inverse()*t if parent>=0 else t
 rig.set_bone_rest(i,local)
 rig.set_bone_pose(i,local)
 return i

func _add(role:String,parent:String,at:Vector3)->void:
 var i:=int(expected[parent]) if not parent.is_empty() else -1
 var axes:=basis
 if variant:
  if role in ["root","left_forearm","right_forearm","neck","left_index_2","left_shin"]:
   var pos:Vector3=(rest[parent]+at)*.5 if i>=0 else Vector3.ZERO
   i=_bone("helper_"+role,i,Transform3D(Basis(Vector3.BACK,.24),basis*(pos*uniform)))
  axes=basis*Basis(Vector3.UP,.21*sin(expected.size()+.2))*Basis(Vector3.RIGHT,.14)
 var name:="Rig_"+role if variant else role
 aliases[role]=name
 rest[role]=at
 expected[role]=_bone(name,i,Transform3D(axes,basis*(at*uniform)))

func make(changed:=false)->Skeleton3D:
 variant=changed
 if changed:
  uniform=.826
  pivot=.164
  basis=Basis(Vector3.UP,-.63)
 _add("root","",Vector3.ZERO)
 _add("hips","root",Vector3(0.,.96-pivot,0.))
 _add("spine","hips",Vector3(0.,1.10,0.))
 _add("chest","spine",Vector3(0.,1.32,0.))
 _add("neck","chest",Vector3(0.,1.49,.0))
 _add("head","neck",Vector3(0.,1.59,.0))
 for step in 2:
  var side:=1-step if changed else step
  var k:="left_" if side==0 else "right_"
  var sign_x:=1.-2.*side
  var x:=Vector3.RIGHT*sign_x
  var extra:=.045 if changed else .0
  var origin:=Vector3.UP*1.425
  _add(k+"shoulder","chest",origin+x*.051)
  _add(k+"upper_arm",k+"shoulder",origin+x*.182)
  _add(k+"forearm",k+"upper_arm",origin+x*(.463+extra)-Vector3.BACK*.009)
  var wrist:=origin+x*(.712+extra*1.6)
  _add(k+"hand",k+"forearm",wrist)
  for j in 5:
   var finger:String=k+["thumb","index","middle","ring","little"][j]+"_"
   for t in 3:
    var before:=k+"hand" if t==0 else finger+str(t)
    _add(finger+str(t+1),before,wrist+x*(.055+t*.023)+Vector3.BACK*(2-j)*.019)
  _add(k+"forearm_roll",k+"forearm",origin+x*(.61+extra))
  _add(k+"arm_roll",k+"upper_arm",origin+x*.32)
 for side in 2:
  var k:="left_" if side==0 else "right_"
  var x:=(1.-2.*side)*.091
  _add(k+"thigh","hips",Vector3(x,.904,0.))
  _add(k+"shin",k+"thigh",Vector3(x,.487,.019))
  _add(k+"foot",k+"shin",Vector3(x,.073,0.))
 return rig
