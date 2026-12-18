# SPDX-License-Identifier: MIT
extends SceneTree
const Contract=preload("res://addons/aster_motion/skeleton_contract.gd")
const Transfer=preload("res://addons/aster_motion/motion_retarget.gd")
const Driver=preload("res://addons/aster_motion/motion_rig.gd")
const Fixture=preload("action_catalog/rig_fixture.gd")
const Catalog=preload("action_catalog/catalog.gd")
const Player=preload("res://addons/aster_motion/motion_player.gd")
var checks:=0
var failures:=0
var max_rotation_error:=.0
var max_travel_error:=.0
var max_pin_error:=.0
var poses:=0

func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:
  failures+=1
  if failures<9:printerr("RETARGET failed ",label)
 return ok

func _initialize()->void:
 var source:=Fixture.new()
 var target:=Fixture.new()
 var a:=source.make()
 var b:=target.make(true)
 run(source,target)
 a.free()
 b.free()
 print("RETARGET ",JSON.stringify({"checks":checks,"failed":failures,"roles":Contract.ROLES.size(),"poses":poses,"max_quaternion_error":max_rotation_error,"max_travel_error_leg":max_travel_error,"max_pin_error_m":max_pin_error}))
 quit(1 if failures>0 else 0)

func run(source:Fixture,target:Fixture)->void:
 var x:=Contract.new()
 var y:=Contract.new()
 var a:=source.rig
 var b:=target.rig
 if not check(x.bind(a),"source "+x.error) or not check(y.bind(b,target.aliases),"target "+y.error):return
 check(Contract.VERSION=="aster.skeleton/1" and Contract.ROLES.size()==54 and Contract.PARENTS.size()==54,"interface")
 check(Contract.ROLES==source.expected.keys(),"v1 order")
 for role in source.expected:
  check(y.id(role)==target.expected[role],"named "+role)
 check(absf(y.leg/x.leg-.826)<.0001,"unit")
 var ca:=Transfer.new()
 var cb:=Transfer.new()
 if not check(ca.bind(x) and cb.bind(y),"bind"):return
 var p:=Player.new()
 var driver:=Driver.new()
 if not check(driver.bind_contract(x),"driver "+driver.error):return
 var changed_helper:=b.find_bone("helper_left_forearm")
 var helper_pose:=b.get_bone_pose(changed_helper)
 for key in Catalog.IDS:
  if not check(p.play([{"id":key}]),"play "+key):continue
  for i in 24:
   p.tick(1./30.)
   if not check(driver.apply(p),key+" drive "+driver.error):break
   var source_pose:=ca.capture()
   if not check(source_pose.size()>0,"capture "+key+" "+ca.error):break
   var sample:Dictionary=JSON.parse_string(JSON.stringify(source_pose,"",false,true)) if i==0 else source_pose
   if not check(cb.apply(sample),"write "+key+" "+cb.error):break
   var resampled:=cb.capture()
   if not check(not resampled.is_empty(),"sample "+key+" "+cb.error):break
   poses+=1
   for role in Contract.ROLES:
    var u:Array=sample.body[role]
    var v:Array=resampled.body[role]
    var one:=Quaternion(u[0],u[1],u[2],u[3])
    var two:=Quaternion(v[0],v[1],v[2],v[3])
    var e:=minf((one-two).length(),(one+two).length())
    max_rotation_error=maxf(e,max_rotation_error)
    check(e<.00002,"roundtrip "+key+" "+role)
   for channel in ["root","hips"]:
    for j in 3:
     var err:=absf(resampled[channel][j]-sample[channel][j])
     max_travel_error=maxf(err,max_travel_error)
     check(err<.00001,"travel "+channel)
   check(b.get_bone_pose(changed_helper).is_equal_approx(helper_pose),"helper ownership")
  driver.restore()
 check(poses==31*24,"all verbs")
 b.reset_bone_poses()
 var pin_a:=x.landmark("spine","chest",.25,"hips")
 var pin_b:=y.landmark("spine","chest",.25,"hips")
 var input_rot:=Basis(Vector3.BACK,.28)
 var additional:=Transfer.pivot_delta(x,y,"hips",input_rot,pin_a,pin_b)
 var old:=x.frame.transposed()*x.rest[1].basis*pin_a
 var now:=y.frame.transposed()*y.rest[1].basis*pin_b
 var delta:=now-old*(y.leg/x.leg)
 check(additional.length()>.03,"offset regression must be visible")
 check((y.frame.transposed()*additional+input_rot*delta).distance_to(delta)<.000005,"pivot invariance")
 check(y.point("left_index_3","left_hand").is_finite() and not y.point("missing","left_hand").is_finite(),"landmarks")
 # Two analytic exercises, deliberately independent of character and film assets.
 for i in 240:
  var t:=TAU*i/240.
  var lean:=Basis(Vector3.BACK,.24*sin(t))
  var anchor:=y.rest[1]*pin_b
  var at:=y.rest[1].origin+y.frame*Contract.pivot_shift(now,lean)
  check((at+y.frame*lean*now).distance_to(anchor)<.00001,"waist marker")
  for sign_x in [1.,-1.]:
   var side:="left_" if sign_x>0. else "right_"
   var top:=y.rest[Contract.ROLES.find(side+"upper_arm")].origin
   var goal:=top+y.frame*Vector3(sign_x*(.06+.033*sin(t)),-.22+.015*sin(4.*t),.335)
   var pole:=top+y.frame*Vector3(sign_x*.23,-.29,-.09)
   var ok:=cb.pin(side+"hand",goal,pole)
   if check(ok,"target "+side+" "+cb.error):
    var actual:=Transfer.Digits.joint_frame(b,y.id(side+"hand")).origin
    max_pin_error=maxf(max_pin_error,actual.distance_to(goal))
    check(actual.distance_to(goal)<.00005,"pin error")
 var saved:=b.get_bone_pose(y.id("left_hand"))
 check(not cb.pin("left_hand",Vector3.ONE*9.,Vector3.ZERO) and cb.error=="unreachable","unreachable")
 check(b.get_bone_pose(y.id("left_hand")).is_equal_approx(saved),"invalid pin atomic")
 var sample:=ca.capture()
 var malformed:=sample.duplicate(true)
 malformed.body.right_foot=[.0,.0,.0,.0]
 check(not cb.apply(malformed),"non-unit")
 check(b.get_bone_pose(y.id("left_hand")).is_equal_approx(saved),"invalid frame atomic")
 malformed=sample.duplicate(true)
 malformed.root[0]=NAN
 check(not cb.apply(malformed),"nan")
 malformed=sample.duplicate(true)
 malformed.skeleton="aster.skeleton/2"
 check(not cb.apply(malformed),"major version")
 var bad:=Contract.new()
 check(not bad.bind(a,{"head":"deleted"}),"missing")
 check(not bad.bind(a,{"head":"neck"}),"alias")
 check(not bad.bind(a,{"next":"head"}),"unknown")
 var fore:=x.id("left_forearm")
 var old_parent:=a.get_bone_parent(fore)
 a.set_bone_parent(fore,x.id("right_upper_arm"))
 check(not bad.bind(a) and bad.error=="parent:left_forearm","other side "+bad.error)
 check(not ca.valid(),"stale after topology edit")
 a.set_bone_parent(fore,old_parent)
 check(x.bind(a) and not ca.valid(),"explicit rebind")
 var skew:=a.get_bone_rest(fore)
 skew.basis.x*=2.
 a.set_bone_rest(fore,skew)
 check(not x.unchanged() and not bad.bind(a),"non-rigid rest")
 b.add_bone("another_driver")
 check(not cb.apply(sample),"stale target")
