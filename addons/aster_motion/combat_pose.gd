extends RefCounted
## Authoring space matches GesturePose: +X actor left, +Y up, +Z forward.
## Arm offsets are fractions of two-link length. No world motion or damage here.
const Timing=preload("combat_clock.gd")

static func _arc(a:float,b:float,c:float,d:float,x:float)->float:
	return smoothstep(a,b,x)*(1.-smoothstep(c,d,x))

static func _arm(h,side:float,reach:Vector3,axis:Vector3,palm:Vector3,weight:float,curl:float=.28)->void:
	h.offset=reach.limit_length(.965)
	h.axis=axis.normalized()
	h.inside=palm.slide(h.axis).normalized()
	h.weight=weight
	h.lift=smoothstep(-.36,.22,h.offset.y)*weight
	h.clearance=Vector3(side*.135,.074,.18)
	h.curl=curl
	h.fan=.025 if curl>.5 else .067
	h.pole=Vector3(side*.93,-.84,-.41).normalized()

static func paint(p,id:String,u:float,gain:float=1.,impact:float=.0)->void:
	if not Timing.DATA.has(id):return
	u=clampf(u,0.,1.)
	var spec:Array=Timing.DATA[id]
	var launch:float=spec[1]/spec[0]
	var stop:float=spec[2]/spec[0]
	var side:=1. if id=="reverse" else -1.
	var wind:=_arc(.0,launch*.51,launch*.53,launch+.135,u)*gain
	var load_arm:=_arc(.0,launch*.61,launch*.63,launch+.173,u)*gain
	var drive:=_arc(launch*.50,launch+.128,stop,.90,u)*gain
	var lead:=_arc(launch*.53,launch,stop-.024,.76,u)*gain
	var thrust:=_arc(launch*.70,launch+.168,stop+.04,.971,u)*gain
	var end:=_arc(stop-.12,stop+.089,.734,.994,u)*gain
	var env:=_arc(0.,clampf(launch*.79,.238,.298),.68,1.,u)*gain
	var on:=smoothstep(launch*.614,stop+.11,u)
	p.id=id
	p.weight=env
	p.attention=env
	p.wing=.116*env
	p.face.sample("stern",.62*env,u)
	p.eyes.x=-side*.026*wind
	p.head.x=.046*env
	p.shift.y=-.048*env
	if id in Timing.ATTACKS:
		var strong:=id in ["heavy","finish"]
		var vertical:=id=="heavy"
		var jab:=id in ["counter","finish"]
		var width:=.81 if jab else .74 if vertical else 1.
		# Pelvis leads the chest. The wrist carries on after the hips brake.
		p.hips+=Vector3(.075*lead,side*(.215*wind-.261*lead)*width,.049*side*drive)
		p.chest+=Vector3(.046*wind+.212*drive-.024*end,side*(.393*wind-.426*drive-.094*end)*width,side*(.11*wind-.135*thrust))
		p.head+=Vector3(-.119*drive,-.62*p.chest.y,-.50*p.chest.z)
		p.shift+=Vector3(side*(.034*wind-.046*drive),-(.038 if strong else .014)*wind-.014*drive,.089*drive-.041*wind)
		p.wing+=.174*wind+.269*end
		p.flex=.23*wind+.137*drive
		for i in 2:
			var sig:=1. if i==0 else -1.
			var h=p.hands[i]
			if sig==side:
				var start:=Vector3(sig*(.33+.293*load_arm),(.13 if strong else -.035)+(.568 if vertical else .26)*load_arm,.49-.201*load_arm)
				var across:=Vector3(-sig*.245,-.233,.659)
				if vertical:across=Vector3(-sig*.07,-.385,.714)
				if jab:across=Vector3(-sig*.067,.056,.878)
				var target:=start.lerp(across,on)
				var sweep:=sin(PI*on)
				target.z+=.312*sweep
				target.y+=.137*sweep
				target.y-=.087*end
				target.x+=sig*.082*end
				var axis:=Vector3(sig*(.487-.676*on),.25+.61*load_arm-.27*on,.8)
				_arm(h,sig,target,axis,Vector3(-sig,-.232,.134),env,.81 if jab else .59)
			else:
				var target:=Vector3(sig*(.196+.39*drive),-.139-.162*thrust,.531-.339*thrust)
				_arm(h,sig,target,Vector3(sig*.213,.467-.845*thrust,.62),Vector3(-sig,.0,.25),env,.35)
	elif id=="guard":
		env=_arc(.0,.166,.758,1.,u)*gain
		p.weight=env
		p.attention=env
		p.chest=Vector3(.128*env-.16*impact,-.238*env,.05*env)
		p.hips.y=-.105*env
		p.shift=Vector3(-.021,-.069,-.038)*env
		p.shift.z-=.03*impact
		p.head=Vector3(-.052,.179,-.03)*env
		p.wing=.074*env
		for i in 2:
			var s:=1. if i==0 else -1.
			var o:=Vector3(-s*.101,-.113+.127*s,.514+.118*s-.063*impact)
			_arm(p.hands[i],s,o,Vector3(-s*.286,1.,.41),Vector3(-s*.24,.0,1.),env,.40)
	elif id=="cast":
		var release:=smoothstep(.326,.495,u)
		var recoil:=_arc(.435,.494,.507,.651,u)*gain
		p.chest+=Vector3(.136*drive-.159*wind-.089*recoil,.405*drive-.31*wind,.071*drive)
		p.hips.y=.17*lead-.147*wind
		p.head+=Vector3(-.47*p.chest.x,-.81*p.chest.y,.013*drive)
		p.wing=.19*env+.26*thrust
		p.shift+=Vector3(.0,.066*wind,.08*drive-.044*recoil)
		_arm(p.hands[1],-1.,Vector3(-.418,.54,.41).lerp(Vector3(-.07,.016,.957),release)-Vector3.BACK*.134*recoil,
			Vector3(-.121,1.,.38),Vector3(.37,-.074,1.),env,.57*wind+.087)
		_arm(p.hands[0],1.,Vector3(.15,-.11,.57).lerp(Vector3(.71,-.18,.17),release),
			Vector3(.497,.137-.562*release,.639),Vector3(-.785,-.27,.42),env,.172)
	elif id=="dodge":
		var dip:=_arc(0.,.18,.30,.92,u)*gain
		p.chest+=Vector3(.44,.372,-.31)*dip
		p.hips=Vector3(.075,.222,-.11)*env
		p.head=Vector3(-.26,-.20,.184)*env
		p.shift=Vector3(.086,-.146,.008)*dip
		p.wing=-.22*env
		for i in 2:
			var s:=1. if i==0 else -1.
			_arm(p.hands[i],s,Vector3(s*.411,-.413,.368-.526*s),Vector3(s*.4,-.54,-s*.58),Vector3(-s,0.,.31),env,.36)
	elif id=="hit":
		var shock:=_arc(.0,.11,.186,.782,u)*gain
		var lag:=_arc(.077,.25,.308,.90,u)*gain
		p.chest=Vector3(-.246,.24,.09)*shock
		p.hips=Vector3(-.032,.066,.035)*lag
		p.head=Vector3(-.16,-.26,.109)*lag
		p.shift=Vector3(-.034,-.065,-.098)*shock
		p.blink=shock
		p.face.sample("surprise",.65*lag,u)
		for i in 2:
			var s:=1. if i==0 else -1.
			_arm(p.hands[i],s,Vector3(.536*s,-.293+.23*lag,.352+.203*s),Vector3(s*.469,-.13,.612),Vector3(-s,-.52,.168),env,.19)

## Sweep through the same crescent used for visualisation. A capsule target
## is projected into the local attack plane. Use a separate line-of-sight test.
static func blade(id:String,fraction:float)->Vector3:
	var t:=clampf(fraction,0.,1.)
	if id=="heavy":return Vector3(.225*(t-.5),sin((.5-t)*1.95),cos((.5-t)*1.95)).normalized()
	if id in ["finish","counter"]:return Vector3(lerpf(-.31,.22,t),.128-.18*t,1.).normalized()
	var yaw:=lerpf(-1.075,.964,t)*(1. if id=="slash" else -1.)
	return Vector3(sin(yaw),.28-.51*t,cos(yaw)).normalized()

static func overlaps(id:String,a:float,b:float,local:Vector3,radius:float=.34,half:float=.36)->bool:
	if id not in Timing.ATTACKS or not local.is_finite():return false
	var reach:float=Timing.DATA[id][6]
	if local.z<=.0 or local.length()>reach+radius+half:return false
	var n:=maxi(1,ceili(absf(b-a)*23.))
	for k in n+1:
		var unit:=blade(id,lerpf(a,b,float(k)/n))
		var d:=clampf(local.dot(unit),.18,reach)
		var delta:=local-unit*d
		delta.y=signf(delta.y)*maxf(.0,absf(delta.y)-half)
		if delta.length_squared()<=radius*radius:return true
	return false
