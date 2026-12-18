extends RefCounted
## Fixed-time attack windows. Input and scene queries are owned by the host.
## Time in seconds, distances in metres. The sample clock pauses during impact.
## Schema: length, open, close, link, cost, damage, reach, forward impulse (m).
const DATA := {
	"slash":   [.56, .167,.265,.357,12.,17,2.02,.56],
	"reverse": [.54, .158,.258,.355,13.,18,2.08,.47],
	"finish":  [.79, .288,.433,.678,19.,30,2.49,.89],
	"heavy":   [1.04,.466,.603,.853,30.,45,2.61,1.04],
	"counter": [.63, .142,.271,.462, 4.,37,2.77,.82],
	"cast":    [.89, .387,.425,.747,16.,31,0.,0.],
	"guard":   [.72, .021,.149,.285, 0.,0,0.,0.],
	"dodge":   [.49, .038,.267,.371,17.,0,0.,0.],
	"hit":     [.48, .001,.089,.421, 0.,0,0.,0.]
}
const SPELL_CD := 4.8
const BUFFER := .222
const ATTACKS := ["slash","reverse","finish","heavy","counter"]
const INPUTS := ["light","heavy","guard","dodge","cast"]
var id := "idle"
var age := 0.
var serial := 0
var queued := ""
var expires := .0
var stamina := 100.
var cooldown := 0.
var delay := 0.
var riposte := 0.
var freeze := 0.
var pulse := 0.
var did_hit := false
var guard_lock := 0.
var last := ""
var link_time := 0.
var events: Array[String] = []
var step_metres := 0.
var striking := false
var progress := 0.
var sweep_from := 0.
var sweep_to := 0.
var hit_power := 0.

func reset() -> void:
	id="idle"
	age=0.
	serial=0
	stamina=100.
	cooldown=0.
	delay=0.
	riposte=0.
	freeze=0.
	pulse=0.
	guard_lock=0.
	did_hit=false
	link_time=0.
	last=""
	queued=""
	expires=0.
	hit_power=0.
	_clear_tick()

func _clear_tick() -> void:
	events.clear()
	step_metres=0.
	striking=false
	progress=0.
	sweep_from=0.
	sweep_to=0.

func request(key:String) -> bool:
	if key not in INPUTS or (key=="cast" and cooldown>BUFFER):return false
	if id=="hit" and age<.229:return false
	if key=="guard" and (guard_lock>0. or id=="guard"):return false
	# Do not erase a committed evade by holding attack.
	if queued=="dodge" and key!="dodge":return false
	queued=key
	expires=BUFFER
	return true

func _can_link(key:String) -> bool:
	if id=="idle":return true
	if id=="guard":return key!="guard" and (age>=.095 or riposte>0.)
	if key=="dodge" and id in ATTACKS:return age>=float(DATA[id][2])+.035
	return age>=float(DATA[id][3])

func _begin(action:String) -> void:
	id=action
	age=0.
	did_hit=false
	queued=""
	expires=0.
	serial+=1
	var item:Array=DATA[id]
	stamina=maxf(0.,stamina-float(item[4]))
	delay=.46
	last=id
	link_time=0.
	if id=="cast":cooldown=SPELL_CD
	if id=="counter":riposte=0.
	if id=="guard":guard_lock=.32
	events.append(id)

func _try(key:String) -> void:
	if not _can_link(key):return
	if key=="cast" and cooldown>0.:return
	if key=="guard" and (guard_lock>0. or stamina<6.):return
	var act:=key
	if key=="light":
		var chain:=id if id!="idle" or link_time<=0. else last
		act="counter" if riposte>0. else "reverse" if chain=="slash" else "finish" if chain=="reverse" else "slash"
	if stamina>=float(DATA[act][4]):_begin(act)

## Called once for a single incident after a swept overlap. Direction is
## relative to facing. Damage, knockback and aim stay in the host.
func defend(front:bool,force:float=1.) -> String:
	if id=="dodge" and age>=DATA.dodge[1] and age<=DATA.dodge[2]:return "evade"
	if id=="guard" and front and age>=DATA.guard[1]:
		if age<DATA.guard[2] and riposte<=0.:
			riposte=.64
			stamina=minf(100.,stamina+14.)
			pulse=1.
			freeze=.051
			return "parry"
		var cost:=clampf(force,0.25,2.)*14.
		if stamina>=cost:
			stamina-=cost
			delay=.38
			pulse=.59
			return "block"
		stamina=0.
		guard_lock=.65
	hit_power=clampf(force,.4,1.3)
	riposte=.0
	freeze=0.
	pulse=1.
	_begin("hit")
	return "hurt"

func confirm() -> bool:
	if id not in ATTACKS or did_hit or not striking:return false
	did_hit=true
	freeze=.062 if id in ["heavy","finish","counter"] else .036
	pulse=1.
	return true

func sample() -> Dictionary:
	if id=="idle":
		return {"id":id,"phase":0.,"weight":0.,"power":0.,"impact":pulse,"hand":-1}
	var spec:Array=DATA[id]
	var duration:float=spec[0]
	var u:=clampf(age/duration,0.,1.)
	var centre:float=(spec[1]+spec[2])*.5
	var energy:=smoothstep(0.,centre,age)*(1.-smoothstep(centre,duration*.85,age))
	if id=="guard":energy=.4
	return {"id":id,"phase":u,"weight":smoothstep(0.,.17,u)*(1.-smoothstep(.71,1.,u)),"power":energy,"impact":pulse,"hand":1 if id=="reverse" else -1}

func mobility() -> float:
	match id:
		"guard":return .49
		"cast":return .23
		"hit":return .06
		"heavy","finish":return .13
		"slash","reverse","counter":return .36
	return 1.

## The host subdivides to <=1/60 s. Active intervals are swept, never
## equality-tested against an integer animation frame.
func tick(dt:float,holding:bool=false) -> void:
	_clear_tick()
	if not is_finite(dt) or dt<0. or dt>.10001:return
	cooldown=maxf(0.,cooldown-dt)
	guard_lock=maxf(0.,guard_lock-dt)
	delay=maxf(0.,delay-dt)
	riposte=maxf(0.,riposte-dt)
	link_time=maxf(0.,link_time-dt)
	pulse=maxf(0.,pulse-dt*6.2)
	var blocked:=minf(dt,freeze)
	freeze-=blocked
	dt-=blocked
	if dt<=.000001:return
	if queued!="":_try(queued)
	elif holding and id=="idle":_try("guard")
	if queued!="":
		expires-=dt
		if expires<=0.:queued=""
	if delay<=0. and id=="idle":stamina=minf(100.,stamina+dt*29.)
	if id=="idle":return
	var spec:Array=DATA[id]
	var prev:=age
	age+=dt
	if id=="guard":
		if holding and age>=.26 and age<.5:
			age=minf(.30,age)
			stamina=maxf(0.,stamina-dt*5.2)
			if stamina<=.001:
				guard_lock=.75
				_begin("hit")
				return
		elif not holding and age>=.26:
			age=maxf(age,.537)
	var opens:float=spec[1]
	var closes:float=spec[2]
	if id in ATTACKS:
		progress=smoothstep(opens,closes,age)
		sweep_from=clampf((prev-opens)/(closes-opens),0.,1.)
		sweep_to=clampf((age-opens)/(closes-opens),0.,1.)
		striking=not did_hit and prev<closes and age>=opens
		step_metres=float(spec[7])*(smoothstep(opens*.09,closes+.071,age)-smoothstep(opens*.09,closes+.071,prev))
	if id=="cast" and prev<opens and age>=opens:events.append("release")
	if age>=float(spec[0])-.000001:
		link_time=.197 if id in ["slash","reverse"] else 0.
		id="idle"
		age=0.
		events.append("rest")
