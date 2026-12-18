extends RefCounted
## Optional direct Skeleton3D target for a rehearsal or an Animation clip.
## Bind in an upright neutral standing pose, before any temporary overrides.
## Supported chains may contain helper/twist bones. Local units are metres.
## The host owns translation and turning of the character node in live mode.
const Score=preload("motion_score.gd")
const Player=preload("motion_player.gd")
const Digits=preload("motion_digits.gd")
const Pose=preload("gesture_pose.gd")
const ReachGuard=preload("swept_guard.gd")
const Contract=preload("skeleton_contract.gd")
const ROLES=["hips","chest","head","left_upper_arm","left_forearm","left_hand",
 "right_upper_arm","right_forearm","right_hand","left_thigh","left_shin","left_foot",
 "right_thigh","right_shin","right_foot"]
const CHAIN=[3,6,9,12]
var error:=""
var reach_error:=0.
var scale:=1.
var _rig:Skeleton3D
var _version:=-1
var _bones:=PackedInt32Array()
var _source:Array[Transform3D]=[]
var _relative:Array[Transform3D]=[]
var _frame:=Basis.IDENTITY
var _normal:Array[Basis]=[]
var _solver:=[Pose.Hand.new(),Pose.Hand.new(),Pose.Hand.new(),Pose.Hand.new()]
var _written:=false
var _digits:=[Digits.new(),Digits.new()]
var _palm_span:=Vector2.ZERO
# Wrist and palm capsule radii, in skeleton-local metres.
var _radii:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var _centres:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _pair_span:=.0
var _pair_height:=.0
var _torso_scale:=1.
var _torso_contact:=Vector2.ZERO
var _reach_offset:=PackedVector3Array([Vector3.INF,Vector3.INF])
var _reach_pole:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _reach_anchor:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _reach_turn:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
var _fold_x:=Vector2.ZERO
var _fold_depth:=.0
var hand_spacing:=.0
var _lengths:=PackedVector2Array()
var _poles:=PackedVector3Array()
var _feet:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _foot_roll:=Vector2.ZERO
var pelvis_drop:=0.

func _fail(label:String)->bool:
 error=label
 return false

static func _ancestor(s:Skeleton3D,child:int,parent:int)->bool:
 var k:=s.get_bone_parent(child)
 while k>=0:
  if k==parent:return true
  k=s.get_bone_parent(k)
 return false

static func _hand(shaft:Vector3,palm:Vector3)->Basis:
 var y:=shaft.normalized()
 var z:=palm.slide(y)
 if z.length_squared()<1.e-9:z=Vector3.UP.slide(y) if absf(y.y)<.96 else Vector3.BACK.slide(y)
 z=z.normalized()
 return Basis(y.cross(z),y,z)

func bound()->bool:
 return is_instance_valid(_rig) and _version==_rig.get_version() and _bones.size()==ROLES.size()

## Strict path for versioned actors. The legacy bind() stays available for
## sparse procedural rigs. Override only per-actor contact radii here.
func bind_contract(contract:Contract,contacts:Dictionary={})->bool:
 if contract==null or not contract.unchanged():return _fail("contract")
 var mapping:=contract.motion_map()
 for key in contacts:
  if key not in ["left_contact","right_contact","torso_contact"]:return _fail("contact_key:"+str(key))
  mapping[key]=contacts[key]
 return bind(contract.rig,mapping)

## Call again to change actor. Invalid maps cannot partly overwrite the rig.
func bind(target:Skeleton3D,mapping:Dictionary={})->bool:
 restore()
 _rig=null
 _bones.clear()
 _relative.clear()
 _source.clear()
 _normal.clear()
 _lengths.clear()
 _poles.clear()
 _digits=[Digits.new(),Digits.new()]
 if not is_instance_valid(target):return _fail("missing_skeleton")
 for role in ROLES:
  var key:Variant=mapping.get(role,role)
  if not (key is String or key is StringName):return _fail("role:"+role)
  var i:=target.find_bone(key)
  if i<0 or i in _bones:return _fail("bone:"+role)
  var m:=Digits.joint_frame(target,i)
  if not m.is_finite() or m.basis.determinant()<=0. or not m.basis.get_scale().is_equal_approx(Vector3.ONE):return _fail("scale_or_transform:"+role)
  _bones.append(i)
  _source.append(m)
  _relative.append(target.get_bone_pose(i))
 if not _ancestor(target,_bones[1],_bones[0]) or not _ancestor(target,_bones[2],_bones[1]):return _fail("torso_order")
 for k in CHAIN:
  if not _ancestor(target,_bones[k],_bones[1 if k<9 else 0]):return _fail("attachment:"+ROLES[k])
  for j in 2:
   if not _ancestor(target,_bones[k+j+1],_bones[k+j]):return _fail("order:"+ROLES[k])
  var l:=Vector2(_source[k].origin.distance_to(_source[k+1].origin),_source[k+1].origin.distance_to(_source[k+2].origin))
  if minf(l.x,l.y)<.001:return _fail("length:"+ROLES[k])
  _lengths.append(l)
  var axis:=(_source[k+2].origin-_source[k].origin).normalized()
  var bend:=(_source[k+1].origin-_source[k].origin).slide(axis)
  _poles.append(bend.normalized() if bend.length()>.001 else Vector3.ZERO)
 var x:=(_source[3].origin-_source[6].origin).slide(Vector3.UP).normalized()
 if x.length_squared()<.99 or _source[2].origin.y<=_source[0].origin.y:return _fail("standing_frame")
 _frame=Basis(x,Vector3.UP,x.cross(Vector3.UP))
 scale=(_lengths[2].x+_lengths[2].y+_lengths[3].x+_lengths[3].y)/1.61
 _torso_scale=_source[2].origin.distance_to(_source[0].origin)/.575
 _torso_contact=Vector2(.115,.032)*_torso_scale
 if mapping.has("torso_contact"):
  var surface:Variant=mapping.torso_contact
  if not surface is Vector2 or not surface.is_finite() or minf(surface.x,surface.y)<=.0 or maxf(surface.x,surface.y)>.30*_torso_scale:return _fail("torso_contact")
  _torso_contact=surface
 _reach_offset.fill(Vector3.INF)
 for i in 2:
  var prefix:="left_" if i==0 else "right_"
  var key:Variant=mapping.get(prefix+"middle",prefix+"middle")
  var m:=target.find_bone(String(key)) if key is String or key is StringName else -1
  var wrist:=5+3*i
  var line:=_source[wrist].origin-_source[wrist-1].origin
  var knuckle:=m>=0 and _ancestor(target,m,_bones[wrist])
  if knuckle:
   var handle:=Digits.joint_frame(target,m).origin-_source[wrist].origin
   knuckle=handle.is_finite() and handle.length_squared()>.00001
   if knuckle:line=handle
  var inside:=_frame*Vector3(-1. if i==0 else 1.,-.05,.12)
  var palm:=_hand(line,inside)
  _normal.append(palm.inverse()*_source[wrist].basis)
  var arm:=_lengths[i]
  var span:=arm.x+arm.y
  # A leg length change must not change palm separation. Where no middle
  # metacarpal is given, estimate from this arm only.
  var size:=clampf(line.length(),.10*span,.29*span) if knuckle else .172*span
  _palm_span[i]=size
  _centres[i]=_frame.transposed()*(_source[wrist-2].origin-_source[1].origin)
  var radii:=Vector2(maxf(.135*arm.y,.276*size+.034*arm.y),.242*size)
  if mapping.has(prefix+"contact"):
   var v:Variant=mapping[prefix+"contact"]
   if not v is Vector2 or not v.is_finite() or minf(v.x,v.y)<=0. or maxf(v.x,v.y)>.22*span:return _fail(prefix+"contact")
   radii=v
  _radii[i]=radii
  if mapping.has(prefix+"fingers"):
   var finger:Digits=_digits[i]
   if not finger.bind(target,_bones[wrist],palm,mapping[prefix+"fingers"]):return _fail(prefix+finger.error)
   if finger.ids[6]!=m:return _fail(prefix+"middle")
   for joint in finger.ids:
    if joint in _bones or (i==1 and joint in _digits[0].ids):return _fail("shared_digit")
 _pair_span=minf(_lengths[0].x+_lengths[0].y,_lengths[1].x+_lengths[1].y)
 _pair_height=.5*(_centres[0].y+_centres[1].y)
 var pair:=[]
 var detailed:bool=_digits[0].ids.size()==15 and _digits[1].ids.size()==15
 for i in 2:
  var sig:=1. if i==0 else -1.
  var orientation:=_fold_hand(sig)
  _fold_x[i]=(1.063 if detailed else .81)*_palm_span[i]
  var start:=Vector3(sig*_fold_x[i],.0,.0)
  pair.append(_digits[i].shapes(target,_bones[5+3*i],orientation*_normal[i],orientation.y,start,_palm_span[i],_radii[i]))
 _fold_depth=Digits.separation(pair[0],pair[1],_palm_span.x+_palm_span.y)
 if _fold_depth<=.0:_fold_depth=.488*(_palm_span.x+_palm_span.y)
 # On asymmetric hands the long fingers can pass behind the short
 # wrist. Include the forearm axis from the actual two-link solution.
 for pass_index in 3:
  for i in 2:
   var sig:=1. if i==0 else -1.
   var offset:=Vector3(.0,_pair_height-.75*_pair_span,.45*_pair_span+.5*sig*_fold_depth)
   var chain:Pose.Hand=_solver[i]
   chain.pole=Vector3(sig,-.85,-.31)
   if chain.solve(_centres[i],pair[i][0][1]+offset,_lengths[i].x,_lengths[i].y):
    pair[i][0][0]=chain.elbow-offset
  var spacing:=Digits.separation(pair[0],pair[1],_palm_span.x+_palm_span.y)
  if spacing<=_fold_depth+.000005:break
  _fold_depth=spacing
 _rig=target
 _version=target.get_version()
 error=""
 return true

## Optional diagnostic, never called in the ordinary tick. Return the
## closest two capsule indices and a signed gap in local metres. Each side
## uses 0 for the forearm, 1 for the palm, then three joints per finger
## in thumb-to-little order. A missing skeleton yields an empty result.
func measure_hands()->Dictionary:
 if not bound():return {}
 var pair:=[]
 for i in 2:
  var k:=5+3*i
  var wrist:=_at(k)
  var line:=wrist.basis*_normal[i].inverse()
  var pieces:Array=_digits[i].shapes(_rig,_bones[k],wrist.basis,line.y,wrist.origin,_palm_span[i],_radii[i])
  pieces[0][0]=_at(k-1).origin
  pair.append(pieces)
 var best:=INF
 var nearest:=Vector2i(-1,-1)
 for i in pair[0].size():
  var a:Array=pair[0][i]
  for j in pair[1].size():
   var b:Array=pair[1][j]
   var gap:=Digits.Sweep.gap(a[0],a[1],a[2],b[0],b[1],b[2])
   if gap<best:
    nearest=Vector2i(i,j)
    best=gap
 return {"gap":best,"left":nearest.x,"right":nearest.y}

func animated_bones()->PackedInt32Array:
 var ids:=PackedInt32Array()
 if not bound():return ids
 ids.append_array(_bones)
 for hand in _digits:ids.append_array(hand.ids)
 return ids

func restore()->void:
 if _written and bound():
  for i in _bones.size():
   _rig.set_bone_pose_rotation(_bones[i],_relative[i].basis.get_rotation_quaternion())
  _rig.set_bone_pose_position(_bones[0],_relative[0].origin)
  for hand in _digits:hand.restore(_rig)
 _written=false

func _at(k:int)->Transform3D:
 return Digits.joint_frame(_rig,_bones[k])

func _orient(k:int,goal:Basis)->void:
 var id:=_bones[k]
 var parent:=_rig.get_bone_parent(id)
 var basis:=Digits.joint_frame(_rig,parent).basis.inverse()*goal if parent>=0 else goal
 _rig.set_bone_pose_rotation(id,basis.orthonormalized().get_rotation_quaternion())

func _rotation(e:Vector3)->Basis:
 return _frame*Basis.from_euler(e)*_frame.transposed()

func _aim(k:int,to:Vector3)->void:
 var body:=_at(k)
 var d:=(_at(k+1).origin-body.origin).normalized()
 var target:=(to-body.origin).normalized()
 _orient(k,Basis(Quaternion(d,target))*body.basis)

func _solve(i:int,target:Vector3,pole:Vector3,tip:Basis)->void:
 var k:int=CHAIN[i]
 var solve:Pose.Hand=_solver[i]
 solve.pole=pole
 var l:=_lengths[i]
 if not solve.solve(_at(k).origin,target,l.x,l.y):return
 reach_error=maxf(reach_error,solve.error)
 _aim(k,solve.elbow)
 _aim(k+1,solve.wrist)
 _orient(k+2,tip)

## Reconstruct the current frame from the captured standing pose, independent
## of the last sampled time. The standalone gait is in place. Live games may
## substitute planted ankle targets from terrain IK (skeleton coordinates).
func apply(player,feet:PackedVector3Array=PackedVector3Array())->bool:
 if not bound():return _fail("binding_changed")
 if not player is Player or feet.size() not in [0,2]:return _fail("input")
 for v in feet:
  if not v.is_finite():return _fail("ankle")
 reach_error=0.
 hand_spacing=0.
 pelvis_drop=0.
 error=""
 if not player.active:
  restore()
  return true
 var p=player.pose
 var q=player.score
 if not (p.shift.is_finite() and p.head.is_finite() and p.chest.is_finite() and p.hips.is_finite()):return _fail("pose")
 for h in p.hands:
  if not (h.axis.is_finite() and h.offset.is_finite() and h.pole.is_finite() and h.inside.is_finite() and h.clearance.is_finite() and is_finite(h.weight+h.curl+h.fan)):return _fail("hand")
 if not (player.toe_angle.is_finite() and player.toe_lift.is_finite() and is_finite(player.gain+player.crouch+p.applause+p.gather+p.grip)):return _fail("player")
 restore()
 _written=true
 var u:float=q.u
 var gain:float=player.gain
 var load:float=player.crouch
 var spin:float=0.
 var stride:=0.
 var running:bool=p.id=="run"
 if p.id in ["walk","run"]:
  var phase:=clampf((u-.079)/.813,.0,1.)
  spin=phase*PI*maxi(2,q.current.count)
  stride=Score.bell(u,.01,.22,.80,.99)*gain
 var age:float=q.local-.219/q.current.speed
 var airborne:=maxf(.0,2.39*age-4.905*age*age)*gain if p.id=="jump" else .0
 var land:=Score.bell(age,.475,.555,.581,.745)*gain if p.id=="jump" else .0
 var dance:=Score.bell(u,.0,.113,.91,1.)*gain if p.id=="sway" else .0
 var sway:=sin(u*TAU*8.)*dance
 var swing:=cos(spin)*stride
 var bob:float=(.034 if running else .018)*stride*(pow(sin(spin),2)-1.8)
 var shift:Vector3=p.shift+Vector3(.021*swing+.064*sway,bob+airborne-.274*load-.066*land,-.127*load)
 var origin:Vector3=_source[0].origin+_frame*shift*scale
 var root:=_rig.get_bone_parent(_bones[0])
 _rig.set_bone_pose_position(_bones[0],Digits.joint_frame(_rig,root).affine_inverse()*origin if root>=0 else origin)
 var hip:Vector3=p.hips+Vector3(.08*load,-.113*swing-.096*sway,-.061*sway)
 var torso:Vector3=p.chest+Vector3(.39*load+.09*land+(.198 if running else .084)*stride,.134*swing-.128*sway,.057*sway)
 var head:Vector3=p.head+Vector3(-.284*load-.09*stride,.0,-.023*sway)
 _orient(0,_rotation(hip)*_source[0].basis)
 var chest:=_rotation(torso)
 _orient(1,chest*_source[1].basis)
 _orient(2,chest*_rotation(head)*_source[2].basis)
 for side in 2:
  var sig:=1. if side==0 else -1.
  var f:=11+3*side
  var yaw:float=player.toe_angle[side]
  var pivot:=Basis(Vector3.UP,yaw)
  var wave:float=sin(spin)*sig
  var toe:float=.043*player.toe_lift[side]
  var advance:float=(.24 if running else .156)*swing*sig
  var draw:float=maxf(.0,wave)*stride*(.132 if running else .065)
  var offset:=Vector3(.018*sig*load,toe+draw+airborne*(1.18+.045*sig),advance-.46*airborne)
  var target:=pivot*_source[f].origin+_frame*offset*scale
  if feet.size()==2:target=feet[side]
  _feet[side]=target
  _foot_roll[side]=.39*airborne+.27*draw
 # Keep the pelvis within both planted leg reach spheres. Ease in
 # before full extension so the knee never hits the hard limit.
 pelvis_drop=.0
 for side in 2:
  var k:=9+3*side
  var d:=_at(k).origin-_feet[side]
  var l:=_lengths[side+2]
  var r:=l.x+l.y-.003*minf(l.x,l.y)
  var allowed:=sqrt(maxf(.0,r*r-d.x*d.x-d.z*d.z))
  var reserve:=minf(.005*scale,maxf(.0,r-_source[k+2].origin.distance_to(_source[k].origin))*.8)
  var extra:=d.y-allowed
  if extra > -reserve:
   var drop:=extra
   if reserve>.000001 and extra<reserve:drop=(extra+reserve)*(extra+reserve)/(4.*reserve)
   pelvis_drop=maxf(pelvis_drop,drop)
 if pelvis_drop>.0:
  pelvis_drop=minf(pelvis_drop,.18*scale)
  origin.y-=pelvis_drop
  _rig.set_bone_pose_position(_bones[0],Digits.joint_frame(_rig,root).affine_inverse()*origin if root>=0 else origin)
 for side in 2:
  var sig:=1. if side==0 else -1.
  var f:=11+3*side
  var pivot:=Basis(Vector3.UP,player.toe_angle[side])
  var knee:=_frame*Vector3(sig*(.07+.26*load),.0,1.)
  if not _poles[2+side].is_zero_approx():knee=_poles[2+side].lerp(knee,clampf(load+stride+absf(player.toe_angle[side])*1.6,.0,1.))
  _solve(side+2,_feet[side],pivot*knee,pivot*_rotation(Vector3(_foot_roll[side],.0,.0))*_source[f].basis)
  _arm(side,player,sig,swing,load,dance,sway,airborne)
 error=""
 return true

static func _fold_hand(sig:float)->Basis:
 return _hand(Vector3(-sig,-.16,.06),Vector3.BACK)

# Preview the fully extended reach in the chest frame. A fixed elbow swivel
# for the whole stroke prevents branch flips during entry or a cancelled exit.
func _clear_upper(i:int,a:Vector3,h:Pose.Hand,sig:float)->Vector2:
 var ik:Pose.Hand=_solver[i]
 var bones:=_lengths[i]
 ik.pole=h.pole
 var q:=a+h.offset*(bones.x+bones.y)
 if not ik.solve(a,q,bones.x,bones.y):return Vector2.ZERO
 # Scaled capsule proxies, in metres. Skip the common shoulder joint.
 var top:=Vector3(.0,.108,.005)*_torso_scale
 var e:=ik.elbow
 var gap:=ReachGuard.gap(a.lerp(e,.37),e,_torso_contact.y,Vector3.ZERO,top,_torso_contact.x)
 var lead:=.006*_torso_scale
 if gap>=lead:return Vector2.ZERO
 var axis:=(ik.wrist-a).normalized()
 var pivot:=a+axis*(e-a).dot(axis)
 var radial:=e-pivot
 var arc:=axis.cross(radial)*sig
 # If elbow swivel alone cannot clear the chest, steer the whole
 # reach outwards by a few degrees without shortening either limb.
 # Smoothly engage below 6 mm, aiming for a 1.5 mm gap on contact.
 var active:=maxf(gap+.003*_torso_scale,.0)
 var safe:=.0015*_torso_scale+active*active/(.018*_torso_scale)
 var limit:=1.34
 var lo:=.0
 var hi:=limit+.2
 for n in 12:
  var t:=(hi+lo)*.5
  var rot:=minf(t,limit)
  var test:=pivot+radial*cos(rot)+arc*sin(rot)
  if t>limit:test=a+(test-a).rotated(Vector3.UP,sig*(t-limit))
  if ReachGuard.gap(a.lerp(test,.37),test,_torso_contact.y,Vector3.ZERO,top,_torso_contact.x)<safe:lo=t
  else:hi=t
 return sig*Vector2(minf(hi,limit),maxf(.0,hi-limit))

func _arm(i:int,player,sig:float,swing:float,load:float,dance:float,sway:float,airborne:float)->void:
 var p=player.pose
 var h:Pose.Hand=p.hands[i]
 var k:=3+3*i
 var center:=_at(1).origin
 var shoulder:=_at(k).origin
 var axes:=_at(1).basis*_source[1].basis.inverse()*_frame
 var span:float=_lengths[i].x+_lengths[i].y
 var anchor:=axes.transposed()*(shoulder-center)
 var home:=_frame.transposed()*(_source[k+2].origin-_source[1].origin)
 var stride:=absf(swing)
 var base:=home+span*Vector3(sig*(stride*.05+.09*airborne),.16*stride+.43*airborne,-.38*sig*swing+.09*stride)
 base=base.lerp(anchor+span*Vector3(sig*.26,-.73,.47),load)
 var grip:float=p.grip
 base=base.lerp(anchor+span*Vector3(sig*(.40+.055*sway),-.776+.045*sway*sig,.30),maxf(grip,dance))
 var goal:=h.position(anchor,Vector3(.0,anchor.y,.0),base,span)
 # Leave space for an elbow bend even at full extension. Ease into
 # this reserve to avoid hitting a hard reach limit mid-gesture.
 if p.id=="open":
  var reach:=goal-anchor
  var mag:=reach.length()/span
  if mag>.924:
   var excess:=mag-.924
   goal=anchor+reach*((.924+.054*excess/(.054+excess))/mag)
 var aim:=h.axis
 var touch:=0.
 var tilt:=0.
 if p.id=="clap":
  touch=smoothstep(.28,.996,p.applause)
  # The wrist is wider than the palm. Keep the heel out and incline
  # the flattened hand toward the other palm's metacarpal heads.
  var size:=_palm_span[i]
  var contact:=_radii[i].y+.001*size
  var half_width:=maxf(_radii[i].x+.010*size,contact)
  tilt=asin(clampf((half_width-contact)/size,.0,.35))
  var forward:=Vector3(.0,h.axis.y,h.axis.z).normalized()
  var closed:=forward*cos(tilt)-Vector3.RIGHT*sig*sin(tilt)
  aim=h.axis.lerp(closed,touch).normalized()
  # Shoulder heights, arm lengths and palm lengths can all differ.
  # Match the knuckle heights and depth before the palms meet.
  var middle:=_palm_span[1-i]*.5+size*.5
  var meet:=Vector3(half_width*sig,_pair_height+h.offset.y*_pair_span,h.offset.z*_pair_span)
  meet+=forward*(middle-size*cos(tilt))
  goal=goal.lerp(meet,touch)
  hand_spacing+=absf(goal.x)
 var normal:=_hand(axes*aim,axes*h.inside)*_normal[i]
 var rest:=axes*_frame.transposed()*_source[k+2].basis
 var tip:=rest.slerp(normal,h.weight)
 if h.weight>.0 and (p.id=="wave" or (p.id=="walk" and player.score.current.parallel=="wave")):
  # The waving hand can cross the half-turn boundary. Blend the lift
  # and the small side-to-side motion separately, including when stopped
  # halfway through a wave. Both paths have the same end orientation.
  var raised:=_hand(axes*Vector3(-sig*.072,1.,.081),axes*Vector3(-sig*.12,.0,1.))*_normal[i]
  tip=rest.slerp(raised,h.weight)*raised.transposed()*raised.slerp(normal,h.weight)
 var rest_pole:=Vector3(sig*.56,-.54,-1.)
 if not _poles[i].is_zero_approx():
  rest_pole=(_frame.transposed()*_poles[i]).lerp(rest_pole,clampf(grip+dance+stride+load+2.*airborne,.0,1.))
 var pole:=rest_pole.lerp(h.pole,h.weight)
 if p.gather>.0:
  var t:float=p.gather
  # Let the fingers clear the other palm on the arc into and out of rest.
  var depth:=.5*_fold_depth+.192*_pair_span*t*(1.-t)
  var to:=Vector3(sig*_fold_x[i],_pair_height-.75*_pair_span,.45*_pair_span+sig*depth)
  goal=goal.lerp(to,t)+span*Vector3(.06*sig,.06,.183)*4.*t*(1.-t)
  tip=tip.slerp(axes*_fold_hand(sig)*_normal[i],t)
  pole=pole.lerp(Vector3(sig,-.85,-.31),t)
 if p.id=="reach" and h.weight>.0 and sig*h.offset.x<.0:
  # The early swing is already clear. Delay swivel until the hand crosses.
  # Stable chest-relative inputs allow the reach preview to be shared
  # by the rising, holding and lowering phases of the same gesture.
  if h.offset!=_reach_offset[i] or h.pole!=_reach_pole[i] or anchor.distance_squared_to(_reach_anchor[i])>1.e-10:
   _reach_turn[i]=_clear_upper(i,anchor,h,sig)
   _reach_offset[i]=h.offset
   _reach_pole[i]=h.pole
   _reach_anchor[i]=anchor
  var turn:Vector2=_reach_turn[i]*pow(h.weight,8.)
  if not turn.is_zero_approx():
   pole=pole.rotated((goal-anchor).normalized(),turn.x).rotated(Vector3.UP,turn.y)
   goal=anchor+(goal-anchor).rotated(Vector3.UP,turn.y)
 _solve(i,center+axes*goal,axes*pole,tip)
 _digits[i].pose(_rig,h.weight,sig,h.curl,h.fan,touch,tilt)
