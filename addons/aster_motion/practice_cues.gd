extends RefCounted
## Deterministic practice tracks for testing a new rig adapter.
## Use a mode as well as the score; a wait by itself carries no hand pose.
const MODES:=["boxing","digits","toes","core","pads"]
const BASE:={
	"boxing":[{"id":"wait","seconds":6.30}],
	"digits":[{"id":"wait","seconds":6.68},{"id":"reset"}],
	"toes":[{"id":"wait","seconds":7.80},{"id":"walk","count":2},{"id":"reset"}],
	"core":[{"id":"wait","seconds":5.85},{"id":"crouch"},{"id":"reset"}],
	"pads":[{"id":"wait","seconds":4.33}]
}
static func pulse(t:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

## Positions in actor coordinates, pressure target in metres, drive in [0,1].
static func sample(mode:String,time:float,cmd:Dictionary)->bool:
	if not is_finite(time) or time<0.:return false
	match mode:
		"core":
			if time<=5.55:cmd.breath_sample=pulse(time,.16,1.34,1.58,2.54)
			cmd.core_tone=pulse(time,2.74,2.98,3.42,3.98)
			cmd.core_load=Vector2.ONE*pulse(time,4.09,4.24,4.82,4.95)
		"pads":
			var press:=-.026+.034*pulse(time,.29,1.12,1.95,2.18)
			var jab:=-.026+.034*pulse(time,2.62,2.76,2.8,2.99)
			cmd.pad_load=Vector4.ONE*press if time<2.4 else Vector4(jab,-.026,-.026,jab)
		"toes":
			var a:=PackedFloat32Array()
			a.resize(10)
			if time<5.8:
				var u:=(time-.14)/.55
				var k:=floori(u)
				if k>=0 and k<10:a[k]=pow(sin(PI*(u-k)),2.)
			elif time<7.50:
				for i in 10:
					var u:=clampf((time-5.80-.10*(i%5))/.97,0.,1.)
					a[i]=-.46*pow(sin(PI*u),2.)
			cmd.toe_flex=a
		"digits":
			cmd.hand_show=pulse(time,.0,.66,5.5,6.52)
			cmd.hand_fist=pulse(time,.82,1.34,2.05,2.56)
			cmd.hand_pinch=pulse(time,3.14,3.71,4.62,5.13)
			cmd.hand_study=true
		"boxing":
			cmd.pad_guard=pulse(time,.11,.82,5.22,6.08)
			cmd.pad_stance=pulse(time,.02,.68,5.38,6.25)
			cmd.pad_draw=pulse(time,2.84,3.57,3.61,3.96)
			cmd.jab=pulse(time,1.245,1.421,1.425,1.624)
			cmd.cross_punch=pulse(time,1.692,1.895,1.901,2.132)
			cmd.heavy_punch=pulse(time,3.767,3.983,3.991,4.261)
			cmd.hand_show=pulse(time,.02,.64,5.22,6.08)
			cmd.hand_fist=pulse(time,.04,.55,4.96,5.57)
			cmd.core_tone=maxf(cmd.pad_draw*.74,maxf(cmd.jab,cmd.cross_punch+cmd.heavy_punch))
		_:return false
	cmd.practice=mode
	cmd.practice_t=time
	return true
