extends RefCounted
## Authored in the actor's chest frame (+X left, +Y up, +Z forward).
## Reach vectors are fractions of the sum of the two arm segment lengths.
## The retargeter never scales rest bones. One instance per performer.
const Combat=preload("combat_pose.gd")
const Score = preload("motion_score.gd")

class Hand:
	var weight := 0.
	var offset := Vector3.ZERO
	var axis := Vector3.DOWN
	var inside := Vector3.FORWARD
	var pole := Vector3.DOWN
	var clearance := Vector3.ZERO
	var center_weight := 0.
	var curl := .13
	var fan := .036
	var lift := 0.
	var swivel := 0.
	var elbow := Vector3.ZERO
	var wrist := Vector3.ZERO
	var error := 0.

	func reset() -> void:
		weight = 0.
		center_weight = 0.
		axis = Vector3.DOWN
		inside = Vector3.FORWARD
		pole = Vector3.DOWN
		offset = Vector3.ZERO
		clearance = Vector3.ZERO
		lift = 0.
		swivel = 0.
		curl = .13
		fan = .036
		error = 0.

	## Return a point in the shoulder's frame. The arc keeps the hand in
	## front of a garment on its way up and down, including interrupted lifts.
	func position(shoulder: Vector3, center: Vector3, base: Vector3, length: float) -> Vector3:
		var target := shoulder.lerp(center,center_weight)+offset*length
		return base.lerp(target,weight)+clearance*(length*4.*weight*(1.-weight))

	## Reach-limited analytic two-link preview. Use the same target as the
	## host IK, even if the latter distributes roll over extra twist bones.
	func solve(shoulder: Vector3, target: Vector3, upper: float, lower: float) -> bool:
		if not shoulder.is_finite() or not target.is_finite() or not is_finite(upper+lower) or minf(upper,lower)<.001: return false
		var line := target-shoulder
		var n := line.normalized() if line.length_squared()>.00000001 else Vector3.DOWN
		var d := clampf(line.length(),absf(upper-lower)+.001*minf(upper,lower),upper+lower-.003*minf(upper,lower))
		wrist = shoulder+n*d
		error = wrist.distance_to(target)
		var edge := pole-n*n.dot(pole)
		if edge.length_squared()<.000001:
			edge = n.cross(Vector3.UP if absf(n.y)<.94 else Vector3.RIGHT)
		var axial := (upper*upper-lower*lower+d*d)/(2.*d)
		elbow = shoulder+n*axial+edge.normalized()*sqrt(maxf(0.,upper*upper-axial*axial))
		return elbow.is_finite() and wrist.is_finite()

var hands := [Hand.new(),Hand.new()]
var face=preload("facial_cue.gd").new()
var chest := Vector3.ZERO
var head := Vector3.ZERO
var hips := Vector3.ZERO
var shift := Vector3.ZERO
var eyes := Vector2.ZERO
var smile := 0.
var blink := 0.
var gather := 0.
var grip := 0.
var flex := 0.
var wing := 0.
var applause := 0.
var attention := 0.
var weight := 0.
var id := ""

func clear() -> void:
	face.clear()
	for h in hands: h.reset()
	chest=Vector3.ZERO
	head=Vector3.ZERO
	hips=Vector3.ZERO
	shift=Vector3.ZERO
	eyes=Vector2.ZERO
	smile=0.
	blink=0.
	gather=0.
	grip=0.
	flex=0.
	wing=0.
	applause=0.
	attention=0.
	weight=0.
	id=""

func _head_action(key: String, phase: float, amplitude: float, strength: float) -> void:
	var s := sin(phase)
	if key=="nod":
		var dip := (1.-cos(phase))*.5
		head.x += (.273*dip-.043*s)*amplitude*strength
		chest.x += .049*dip*amplitude*strength
		eyes.y += .048*s*strength
		blink = maxf(blink, .53*pow(dip,4)*strength)
	elif key=="shake":
		head.y += .362*s*amplitude*strength
		head.z -= .036*s*strength
		chest.y += .044*s*strength
		eyes.x += .083*cos(phase)*strength

## Camera angles, if supplied, are actor-local yaw and downward pitch in radians.
## Host scripts retain responsibility for blink shapes, planted feet and cloth.
func sample(score, camera: Vector2=Vector2.ZERO, gain: float=1.) -> void:
	clear()
	if score.index<0 or score.completed or not is_finite(gain): return
	var q: Dictionary = score.current
	id = q.id
	var u: float = score.u
	var e := clampf(gain,0.,1.)
	var m: float = q.amount
	var k: float = q.count
	var side := 1. if q.side==-1 else -1.
	var env := Score.bell(u,.0,.36,.62,1.)*e
	var ahead := Score.bell(u,.0,.26,.56,.96)*e
	var nod := Score.smooth5((u-.06)/.86)
	var intent: Vector3 = score.attention()*e
	if not camera.is_finite(): camera = Vector2.ZERO
	var yaw := clampf(.635*intent.x+intent.z*clampf(camera.x,-.93,.93),-.93,.93)
	var pitch := clampf(.304*intent.y+intent.z*clampf(camera.y,-.36,.38),-.39,.39)
	attention = minf(1.,intent.length())
	head = Vector3(.84*pitch,.76*yaw,-.054*yaw)
	chest = Vector3(.16*pitch,.24*yaw,-.024*yaw)
	eyes = Vector2(.18*yaw,.18*pitch)
	weight = env
	if q.smile: smile = .49*ahead
	# The lower-body channel keeps the walk index, count and motor.
	# Only the gesture channel consumes the independent accent count.
	var overlay:bool=id=="walk" and q.parallel!=""
	var task:String=q.parallel if overlay else id
	if overlay:k=q.parallel_count
	if Combat.Timing.DATA.has(task):
		Combat.paint(self,task,u,e*minf(1.,m))
	match task:
		"nod","shake":
			_head_action(task,TAU*k*lerpf(u,nod,.38),m,Score.bell(u,.0,.13,.86,1.)*e)
		"smile":
			smile=.64*env*m
			head.z+=.061*env
			head.x-=.046*env
			eyes.y+=.026*ahead
		"blink":
			var a := fposmod(u*k,1.)
			blink=Score.bell(a,.15,.38,.46,.77)*e
		"wave","reach","greet","open","clap":
			var attack: float=.54 if task=="clap" else .58
			var onset: float=attack/(q.span*q.speed)
			var f := clampf((u-onset)/maxf(.08,1.-2.*onset),0.,1.)
			# Wrist leads on the first accent. Its speed goes to zero on
			# either side of the repeated phrase, before the release.
			var phase := TAU*k*(f-sin(TAU*f)*.19/TAU)
			var bob := sin(phase)
			var lift := Score.bell(u,.0,onset,1.-onset,1.)*e
			var lag := Score.bell(u,.036,onset+.046,1.-onset+.042,1.)*e
			weight = lift
			if task=="wave":
				head.z-=side*.079*ahead
				head.x-=.035*lift
				chest.y-=side*.127*ahead
				chest.z+=side*.045*lift
				shift.x-=side*.026*lift
				smile=maxf(smile,.32*lag)
				wing=.089*lift
				_head_action("" if overlay else q.parallel,phase,.72*m,lift)
			elif task=="open":
				head.x-=.111*ahead
				chest.x-=.072*lift
				shift.y+=.012*lift
				smile=maxf(smile,.39*lag)
				wing=.26*lift
			elif task=="reach":
				var direct := -float(q.direction)
				head.y+=.322*direct*ahead
				chest.y+=(-.108*side+.19*direct)*lift
				chest.x+=.089*lift
				eyes.x+=.092*direct*ahead
				shift+=Vector3(side*.017,-.012,.023)*lift
			elif task=="greet":
				head.x+=.145*lag
				chest.x+=.149*env
				chest.y-=side*.087*env
				blink=maxf(blink,.55*env)
				smile=maxf(smile,.24*ahead)
			else:
				applause=pow(.5-.5*cos(phase),1.06)*lift
				shift.y+=.007*applause
				head.x+=.089*lift-.044*applause
				smile=maxf(smile,.47*lag)
			for i in 2:
				var sign_x := 1. if i==0 else -1.
				if task not in ["clap","open"] and not q.both and sign_x!=side: continue
				var arm: Hand=hands[i]
				arm.weight=lift
				arm.pole=Vector3(sign_x*.68,-1.,-.29)
				arm.clearance=Vector3(sign_x*.115,.07,.18)
				arm.lift=lag
				if task=="wave":
					arm.offset=Vector3(sign_x*(.48+.082*m*bob),.19+.026*cos(phase),.445)
					arm.axis=Vector3(sign_x*(.12+.424*m*sin(phase-.47)),1.,.081)
					arm.inside=Vector3(-sign_x*.12,.0,1.)
					arm.pole=Vector3(sign_x*.71,-1.,.03)
					arm.clearance=Vector3(sign_x*.176,.065,.22)
					arm.fan=.089
					arm.curl=.079
					arm.swivel=.069
				elif task=="open":
					arm.weight=lift if i==0 else lerpf(lift,lag,.36)
					arm.offset=Vector3(sign_x*(.74+.134*m),-.176+.024*sign_x,.331)
					arm.axis=Vector3(sign_x,.19,.29)
					arm.inside=Vector3(-sign_x*.1,.93,.63)
					arm.pole=Vector3(sign_x*.17,-.79,-.68)
					arm.fan=.063
					arm.swivel=.061
				elif task=="reach":
					var aim := Vector3(-float(q.direction)*.8+sign_x*.095,.043,1.).normalized()
					arm.offset=aim*(.756+.178*m)+Vector3.DOWN*.097
					arm.axis=aim+Vector3.UP*.087
					arm.inside=Vector3(-sign_x*.68,-.79,.09)
					arm.fan=.045
					arm.swivel=.113
				elif task=="greet":
					arm.center_weight=1.
					arm.offset=Vector3(sign_x*.16,-.258,.411)
					arm.axis=Vector3(-sign_x*.8,.52,-.042)
					arm.inside=Vector3(.0,.0,-1.)
					arm.pole=Vector3(sign_x*.88,-.81,-.42)
					arm.clearance=Vector3(sign_x*.19,.053,.173)
					arm.curl=.118
				else:
					arm.center_weight=1.
					arm.offset=Vector3(sign_x*(.046+.294*(1.-applause)*m),-.206+.028*applause,.678)
					arm.axis=Vector3(-sign_x*.019,.85,.492)
					arm.inside=Vector3(-sign_x,.0,.0)
					arm.pole=Vector3(sign_x*.76,-1.,-.31)
					arm.clearance=Vector3(sign_x*.119,.023,.114)
					arm.fan=.028
					arm.curl=.038
				arm.axis=arm.axis.normalized()
				arm.inside=arm.inside.slide(arm.axis).normalized()
				arm.pole=arm.pole.normalized()
		"curtsy","bow":
			var lower := Score.bell(u,.131,.472,.555,.886)*e
			var depth := lower*m
			if id=="curtsy":
				grip=Score.bell(u,.027,.236,.754,.963)*e
				chest.x+=.20*depth
				chest.z-=.038*lower
				hips.y+=.068*lower
				shift=Vector3(.028,-.164,-.055)*depth
				flex=.52*depth
			else:
				chest.x+=.492*depth
				hips.x+=.102*depth
				shift=Vector3(.0,-.075,-.101)*depth
				flex=.20*depth
			head.x+=.16*Score.bell(u,.19,.51,.576,.936)*e
			blink=Score.bell(u,.272,.433,.557,.74)*e
			smile=maxf(smile,.29*env)
			wing=-.105*lower
		"fold":
			gather=Score.bell(u,.025,.387,.652,.981)*e
			head.x+=.098*Score.bell(u,.0,.27,.385,.7)*e
			smile=maxf(smile,.25*env)
		"jump":
			var prepare := Score.bell(u,.0,.108,.124,.217)*e
			shift.y=-.072*prepare
			chest.x+=.16*prepare
			head.x-=.093*env
		"turn":
			head.y+=side*.24*Score.bell(u,.0,.136,.63,.9)*e
			chest.y+=side*.13*Score.bell(u,.012,.195,.61,.958)*e
			eyes.x+=.083*side*ahead
		"crouch":
			head.x-=.042*env
	if q.get("mood","")!="":
		face.sample(q.mood,Score.bell(u,.0,.296,.66,1.)*m*e,u)
		head.z+=face.tilt
		eyes+=face.gaze*(1.-attention)
	eyes=eyes.clamp(Vector2(-.182,-.156),Vector2(.182,.156))
