# SPDX-License-Identifier: MIT
extends RefCounted
## An asymmetric test rig in metres. Observe world-space endpoints and all
## local rotations so a motion can fail even when cue timing is unchanged.
const Rig := preload("res://addons/aster_motion/motion_rig.gd")
const TRACK := ["hips","head","left_hand","right_hand","left_foot","right_foot"]
var driver := Rig.new()
var rig := Skeleton3D.new()
var markers := PackedInt32Array()
var rest: Array[Transform3D] = []
var last: Array[Transform3D] = []
var previous: Array[Quaternion] = []
var peak_position := 0.
var peak_angle := 0.
var seam_position := 0.
var seam_angle := 0.
var frames := 0
var signed_pose := 0.
var pose_energy := 0.
var face_area := Vector3.ZERO
var expression_area := Vector3.ZERO
var motor_area := Vector3.ZERO
var peak_travel := 0.
var _last_cue := -1

func _add(key: String, parent: int, offset: Vector3) -> int:
	var j := rig.add_bone(key)
	if parent>=0: rig.set_bone_parent(j,parent)
	rig.set_bone_rest(j,Transform3D(Basis.IDENTITY,offset))
	rig.set_bone_pose_position(j,offset)
	rest.append(rig.get_bone_rest(j))
	return j

func setup() -> bool:
	var mapping := {}
	var base := _add("hips",-1,Vector3(0,.91,0))
	var chest := _add("chest",base,Vector3(0,.30,0))
	_add("head",chest,Vector3(0,.275,.01))
	for side in [1.,-1.]:
		var key := "left_" if side>0 else "right_"
		var arm := _add(key+"upper_arm",chest,Vector3(.159*side,.115,0))
		var elbow := _add(key+"forearm",arm,Vector3(.069*side,-.272,-.049))
		var hand := _add(key+"hand",elbow,Vector3(.025*side,-.243+.004*side,.078))
		var thigh := _add(key+"thigh",base,Vector3(.093*side,0,0))
		var shin := _add(key+"shin",thigh,Vector3(0,-.40,.045))
		_add(key+"foot",shin,Vector3(-.009*side,-.425,-.054))
		var chains := []
		for digit in 5:
			var parent := hand
			var names := []
			for part in 3:
				var joint := key+"digit_%d_%d" % [digit,part]
				var v := Vector3(.006*side,-.080,(2-digit)*.020) if part==0 else Vector3(-.012*side,-.026,.003)
				parent=_add(joint,parent,v)
				names.append(joint)
			chains.append(names)
		mapping[key+"fingers"]=chains
		mapping[key+"middle"]=chains[2][0]
	for key in TRACK: markers.append(rig.find_bone(key))
	return driver.bind(rig,mapping) and driver.animated_bones().size()==45

func reset() -> void:
	driver.restore()
	frames=0
	_last_cue=-1
	peak_position=0.
	peak_angle=0.
	seam_position=0.
	seam_angle=0.
	signed_pose=0.
	pose_energy=0.
	face_area=Vector3.ZERO
	expression_area=Vector3.ZERO
	motor_area=Vector3.ZERO
	peak_travel=0.
	last.clear()
	previous.clear()

func observe(p, dt: float) -> bool:
	if not driver.apply(p):return false
	var cue:int=p.score.index if p.active else -1
	var boundary := frames>0 and cue!=_last_cue
	_last_cue=cue
	# Local rotations include the digits. Quaternions q and -q are equivalent.
	for i in rig.get_bone_count():
		var q:=rig.get_bone_pose_rotation(i)
		if not q.is_finite() or not q.is_normalized():return false
		if frames==0:previous.append(q)
		var step:=q.angle_to(previous[i])
		peak_angle=maxf(peak_angle,step)
		if boundary:seam_angle=maxf(seam_angle,step)
		previous[i]=q
	var marker_sum:=.0
	for i in markers.size():
		var x:=rig.get_bone_global_pose(markers[i])
		if not x.is_finite() or absf(x.basis.determinant()-1.)>.0003:return false
		if frames==0:last.append(x)
		var gap:=last[i].origin.distance_to(x.origin)
		peak_position=maxf(peak_position,gap)
		if boundary:seam_position=maxf(seam_position,gap)
		# Include direction, handedness and trajectory, not just extrema.
		var travel:=x.origin-rig.get_bone_global_rest(markers[i]).origin
		peak_travel=maxf(peak_travel,travel.length())
		marker_sum+=travel.dot(Vector3(.51,-.77,.31))*float(i+1)
		pose_energy+=travel.length_squared()*dt
		last[i]=x
	signed_pose+=marker_sum*(.5+float(p.score.time)/p.score.duration)*dt
	var pose=p.pose
	var face=pose.face
	face_area+=Vector3(pose.smile+face.smile*face.weight,pose.blink+face.wink,face.brow*face.weight+pose.eyes.x)*dt
	expression_area+=Vector3(face.lids,face.jaw,face.grin+face.joy)*face.weight*dt
	motor_area+=Vector3(p.forward,p.crouch,p.toe_lift.x+p.toe_lift.y)*dt
	frames+=1
	return is_finite(signed_pose+pose_energy) and motor_area.is_finite() and face_area.is_finite() and expression_area.is_finite()

func restored() -> bool:
	for i in rest.size():
		if not rig.get_bone_rest(i).is_equal_approx(rest[i]) or not rig.get_bone_pose(i).is_equal_approx(rest[i]):
			return false
	return true

func measurement() -> Array:
	return [peak_position,peak_angle,seam_position,seam_angle,peak_travel,signed_pose,pose_energy,
		face_area.x,face_area.y,face_area.z,motor_area.x,motor_area.y,motor_area.z,
		expression_area.x,expression_area.y,expression_area.z]
