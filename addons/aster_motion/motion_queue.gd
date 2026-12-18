# SPDX-License-Identifier: MIT
extends RefCounted
## One cancellable incoming score. The host is the only owner of tick().
## Call before_tick() once before each tick, even when active just became false.
## A landing, turn, protected motion or composite stride can defer an interruption.
const Player=preload("motion_player.gd")
const Studies=preload("practice_cues.gd")
var pending:=false
var started:=false
var route:=""
var wait_seconds:=.0
var start_count:=0
var started_study:=""
var error:=""
var _owner:WeakRef
var _token:=-1
var _cue:=[]
var _study:=""
var _prior
var _index:=-1

func _bad(reason:String)->bool:
	error=reason
	return false

func cancel()->void:
	if _prior!=null and _owner:
		var a=_owner.get_ref()
		if a and a.token==_token and a.active:
			_prior.seek(a.score.time)
			a.score=_prior
	_prior=null
	_owner=null
	_token=-1
	_cue=[]
	_study=""
	started_study=""
	pending=false
	started=false
	route=""
	_index=-1
	wait_seconds=.0
	error=""

func _stride(player:Player)->void:
	var q=player.score
	var row:Dictionary=q.current
	if row.parallel!="":return
	var run:bool=row.id=="run"
	var lead:=.125 if run else .12
	var tail:=.14 if run else .12
	var count:=int(row.count)
	var period:float=(float(row.span)-lead-tail)/(count+1.)
	var stop:=clampi(ceili((q.local-lead)/period+.40),1,count)
	if stop==count:return
	var shortened:=Player.Score.new()
	shortened.steps.assign(q.steps.slice(0,q.index+1,true))
	var last:Dictionary=shortened.steps[-1]
	last.count=stop
	last.span=lead+tail+period*(stop+1.)
	last.end=float(last.start)+float(last.span)
	shortened.duration=last.end
	shortened.seek(q.time)
	_prior=q
	player.score=shortened

## Validate before changing the outgoing motion. A second valid request may
## replace the pending score without applying a second brake to the old one.
func request(player:Player,data:Variant,protect:=false)->bool:
	if player==null:return _bad("player")
	var study:String=data if data is String and data in Studies.MODES else ""
	var plan:Variant=Studies.BASE[study] if not study.is_empty() else data
	if not plan is Array:return _bad("score")
	var check:=Player.Score.new()
	if not check.build(plan):return _bad(check.error)
	if pending and (_owner.get_ref()!=player or player.token!=_token):cancel()
	_cue=plan.duplicate(true)
	_study=study
	error=""
	started=false
	started_study=""
	if pending:return true
	pending=true
	wait_seconds=.0
	_token=player.token
	_owner=weakref(player)
	_index=player.score.index
	var id:String=player.pose.id if player.active else ""
	if not player.active:route="ready"
	elif protect or id in ["jump","sway","turn","dodge"]:
		route="finish"
	elif id in ["walk","run"]:
		route="stride"
		_stride(player)
	else:
		route="release"
		player.stop(.374 if id in ["clap","wave","fold","greet"] else .245)
	return true

func before_tick(player:Player,dt:float,grounded:=true)->bool:
	started=false
	started_study=""
	if not pending:return true
	if player==null or _owner.get_ref()!=player or player.token!=_token:
		cancel()
		return _bad("superseded")
	if not is_finite(dt) or dt<.0 or dt>.10001:return _bad("clock")
	if not grounded or (player.active and (route=="release" or player.score.index==_index)):
		wait_seconds+=dt
		return true
	_prior=null
	if not player.play(_cue):
		cancel()
		return _bad("play "+player.reason)
	pending=false
	started=true
	started_study=_study
	start_count+=1
	_cue=[]
	_study=""
	_owner=null
	error=""
	return true
