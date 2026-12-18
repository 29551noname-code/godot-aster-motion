extends RefCounted
## Offline, in-place skeletal clips. A neutral Skeleton3D is sampled synchronously
## and returned to its initial pose. No script, audio or method tracks are emitted.
## Track paths are relative to the AnimationPlayer's root node.
const Rig=preload("motion_rig.gd")
const Player=preload("motion_player.gd")
var error:=""
## Subtract accumulated turn angle from a fixed camera azimuth while baking.
var world_camera:=false
var frames:=0
var reach_error:=0.

func _fail(reason:String)->Animation:
	error=reason
	return null

func bake(skeleton:Skeleton3D,roles:Dictionary,text:String,fps:int=60,path:NodePath=^"Skeleton3D",camera:Vector2=Vector2.ZERO,heading:bool=true)->Animation:
	frames=0
	reach_error=0.
	error=""
	if fps<15 or fps>120 or not camera.is_finite():return _fail("sampling")
	if path.is_empty() or path.is_absolute() or path.get_subname_count()>0 or ".." in String(path).split("/"):return _fail("path")
	var player:=Player.new()
	if not player.say(text):return _fail(player.reason)
	var rig:=Rig.new()
	if not rig.bind(skeleton,roles):return _fail(rig.error)
	var out:=Animation.new()
	var total:float=player.score.duration
	var count:=ceili(total*fps)
	out.length=total
	out.step=total/count
	for i in player.score.steps.size():
		var s:Dictionary=player.score.steps[i]
		out.add_marker("%02d_%s"%[i+1,s.id],s.start)
	var ids:=rig.animated_bones()
	var previous:Array[Quaternion]=[]
	for bone in ids:
		var name_:=skeleton.get_bone_name(bone)
		previous.append(Quaternion.IDENTITY)
		out.track_set_path(out.add_track(Animation.TYPE_ROTATION_3D),NodePath(String(path)+":"+name_))
	var location:=out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(location,out.track_get_path(0))
	var turn:=-1
	if heading:
		turn=out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(turn,path)
	var origin:=skeleton.quaternion
	var prior:=origin
	var angle:=0.
	var last:=0.
	for frame in count+1:
		var t:=total*frame/count
		var view:=camera
		if world_camera:view.x=wrapf(camera.x-angle,-PI,PI)
		player.tick(t-last,view)
		last=t
		if not rig.apply(player):
			rig.restore()
			return _fail(rig.error)
		reach_error=maxf(reach_error,rig.reach_error)
		for k in ids.size():
			var q:=skeleton.get_bone_pose_rotation(ids[k]).normalized()
			if previous[k].dot(q)<.0:q=-q
			previous[k]=q
			out.rotation_track_insert_key(k,t,q)
		out.position_track_insert_key(location,t,skeleton.get_bone_pose_position(ids[0]))
		angle+=player.turn_delta
		if heading:
			var rotation:=origin*Quaternion(Vector3.UP,angle)
			if prior.dot(rotation)<.0:rotation=-rotation
			prior=rotation
			out.rotation_track_insert_key(turn,t,rotation)
		frames+=1
	rig.restore()
	return out