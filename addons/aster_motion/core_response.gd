extends RefCounted
## Bilateral lower wall, central wall, flanks and lower ribs. Inputs in a
## rest-aligned (+Y up, +Z forward) local frame. Positions are in metres.
## Kinematic approximation for a clothed actor, not a physiological model.
const Layers=preload("kinetic_layers.gd")
const PAIRS=4
const OUTPUTS=8
var phase:=0.
var effort:=0.
var air:=0.
var brace:=0.
var loaded:=0.
var frequency:=.241
var drive:=PackedFloat32Array()
var pressure:=PackedFloat32Array()
var offsets:=PackedVector3Array()
var layers:=Layers.new()
var _previous:=PackedVector3Array()
var _rates:=PackedVector3Array()
var _breath:Vector4
var _time:=0.
var _squeeze:=0.
var _turn:=0.
var _fall:=0.
var _reaction:=Vector3.ZERO
var _ready:=false

func _init()->void:
	_ready=layers.configure(OUTPUTS,PackedInt32Array([0,1,2,3,4,5,6,7,0,2,1,3,0,4,1,5,2,4,3,5,2,6,3,7,4,6,5,7]),
		PackedFloat32Array([.52,.65,.04,.48,1.,1.,.7,.7,1.,1.,.82,.82,.64,.64]))
	for a in [drive,pressure,offsets,_previous,_rates]:a.resize(OUTPUTS)
	reset()

func reset()->void:
	layers.reset()
	phase=0.
	effort=0.
	brace=0.
	air=0.
	loaded=0.
	frequency=.241
	_squeeze=0.
	_time=0.
	_turn=0.
	_fall=0.
	_reaction=Vector3.ZERO
	_breath=Vector4.ZERO
	for a in [drive,pressure]:a.fill(0.)
	for a in [offsets,_previous,_rates]:a.fill(Vector3.ZERO)

## Compression, axial turn and voluntary brace are normalized controls.
## contact is explicit left and right external pressure, not inferred from
## proximity. A negative air_override chooses the autonomous rhythm.
const BRACE_SHAPE:=[.77,.99,.62,.74]
const FLEX_SHAPE:=[.84,.58,.37,.28]
const TURN_SHAPE:=[.18,.35,.86,.43]
const PRESSURE_SHAPE:=[1.,.72,.27,.05]
const INERTIA_SHAPE:=[1.,.85,.61,.48]
const RATE_SHAPE:=[34.,38.,39.,43.]
func advance(dt:float,work:float,flex:float,turn:float,tone:float,acceleration:Vector3,
			contact:=Vector2.ZERO,air_override:float=-1.)->bool:
	if not _ready or not is_finite(dt+work+flex+turn+tone+air_override) or not acceleration.is_finite() or not contact.is_finite() or dt<=0. or dt>.1:
		reset()
		return false
	var n:=clampi(ceili(dt*120.-.00001),1,12)
	var h:=dt/n
	work=clampf(work,0.,1.)
	flex=clampf(flex,-1.,1.)
	turn=clampf(turn,-1.,1.)
	tone=clampf(tone,0.,1.)
	acceleration=acceleration.limit_length(48.)
	contact=contact.clamp(Vector2.ZERO,Vector2.ONE)
	for i in n:
		if not _tick(h,work,flex,turn,tone,acceleration,contact,air_override):return false
	return true

func _tick(h:float,work:float,flex:float,turn:float,tone:float,accel:Vector3,contact:Vector2,air_override:float)->bool:
	_time+=h
	effort=lerpf(effort,work,1.-exp(-h*(2.15 if work>effort else .49)))
	brace=lerpf(brace,tone,1.-exp(-h*(41. if tone>brace else 8.2)))
	_squeeze=lerpf(_squeeze,flex,1.-exp(-h*31.))
	_turn=lerpf(_turn,turn,1.-exp(-h*25.))
	_reaction=_reaction.lerp(accel,1.-exp(-h*34.))
	frequency=.241+.199*effort+.006*sin(_time*.91)
	phase=fposmod(phase+frequency*h,1.)
	# Asymmetric Fourier rhythm: shorter inhale and a longer exhale.
	var a:=TAU*phase
	var breath:=clampf(.5-.5*cos(a+.28*(1.-cos(a))),0.,1.)
	air=clampf(air_override,0.,1.) if air_override>=0. else breath
	var body:=air*(1.+.43*effort)*(1.-.48*brace)
	_breath.x=lerpf(_breath.x,body,1.-exp(-h*10.))
	_breath.y=lerpf(_breath.y,body,1.-exp(-h*16.))
	_breath.z=lerpf(_breath.z,body,1.-exp(-h*12.))
	_breath.w=lerpf(_breath.w,body,1.-exp(-h*21.))
	loaded=0.
	var flexion:=maxf(.0,_squeeze)
	for j in OUTPUTS:
		var row:=j/2
		var s:=1.-2.*float(j%2)
		var turn_term:=maxf(0.,s*_turn)
		drive[j]=clampf(brace*float(BRACE_SHAPE[row])+flexion*float(FLEX_SHAPE[row])+turn_term*float(TURN_SHAPE[row])+effort*.15,0.,1.)
		pressure[j]=contact[j%2]*float(PRESSURE_SHAPE[row])
		loaded=maxf(loaded,drive[j])
	if not layers.advance(h,drive,pressure):return false
	var inertial:=(Vector3(.000103,.000128,.000092)*_reaction).limit_length(.0046)
	for j in OUTPUTS:
		var row:=j/2
		var side:=1.-2.*float(j%2)
		var force:=layers.muscle[j]
		var lag:=layers.fascia[j]
		var slip:=layers.shear[j]
		var press:=layers.skin[j]
		var breath_out:=_breath[row]
		var off:Vector3
		match row:
			0:
				off=Vector3(side*(.0013*breath_out+.0024*maxf(.0,_squeeze)+.0011*press),-.0016*breath_out+.0056*_squeeze+.001*slip,.0067*breath_out-.0036*force+.0060*_squeeze-.010*press)
			1:
				off=Vector3(.0018*_turn+side*(.00095*breath_out+.0006*lag),-.0025*breath_out+.0027*_squeeze-.0018*slip,.0081*breath_out-.0047*force+.0021*_squeeze-.008*press)
			2:
				off=Vector3(side*(.0046*breath_out+.0037*lag+.002*press),-.003*breath_out-.0044*side*_turn,.0009*breath_out-.003*side*_turn+.0016*slip)
			3:
				off=Vector3(side*(.0031*breath_out+.0016*force),.0046*breath_out-.0024*_squeeze+.0014*slip,.0048*breath_out-.001*lag+.002*side*_turn-.003*press)
		# Skin inertia fades with bracing. Analytical response remains
		# continuous over changes in host animation rate.
		off-=inertial*(1.-.63*force)*float(INERTIA_SHAPE[row])
		var w:=float(RATE_SHAPE[row])*(1.+.26*force)
		var z:=.56+.16*force
		var decay:=exp(-z*w*h)
		var f:=w*sqrt(1.-z*z)
		var sn:=sin(f*h)*decay/f
		var co:=cos(f*h)*decay
		var dx:=_previous[j]-off
		var v:=_rates[j]
		_previous[j]=(off+dx*co+(v+z*w*dx)*sn).limit_length(.016)
		_rates[j]=(v*co-(w*w*dx+z*w*v)*sn).limit_length(.55)
		offsets[j]=_previous[j]
	return true
