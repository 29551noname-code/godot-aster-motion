extends RefCounted
## A profile describes intent in unitless channels, without naming a blend
## shape. Brows are positive for a frown. Lids are positive for wide eyes.
## The host still owns blinks, speech articulation and the neutral pose.
const VALUES={
#                    mouth  brow  lids  grin  jaw   joy    tilt  gaze x  y
 "curious":         [.25,-.29,.56,.04,.17,.00,.106, .035,-.022],
 "shy":             [.58,-.34,-.22,.03,.03,.11,.062,-.084,.047],
 "pleased":         [.82,-.12,-.08,.15,.09,.22,.057,.00,-.012],
 "cheer":           [.91,-.11,.06,.41,.32,.74,.048,.00,-.027],
 "surprise":        [.03,-.18,.91,.00,.42,.00,-.023,.00,-.048],
 "pensive":         [.04,-.16,-.32,.00,.03,.00,-.061,.072,.049],
 "proud":           [.61,.15,-.29,.19,.01,.00,-.051,.066,-.013],
 "playful":         [.73,.13,-.25,.51,.07,.12,.095,.058,-.017],
 "worried":         [.04,-.86,.06,.00,.11,.00,.037,-.042,.035],
 "stern":           [.02,.64,-.20,.00,.01,.00,-.023,.00,-.006],
 "angry":           [.00,.96,-.29,.00,.18,.00,-.019,.00,.013],
 "sleepy":          [.12,-.31,-.77,.00,.16,.24,.105,-.014,.053],
 "relief":          [.63,-.41,-.09,.04,.07,.41,.041,.00,.029],
 "expectant":       [.52,-.22,.59,.04,.18,.00,-.046,.00,-.052],
 "wink":            [.72,-.05,.00,.19,.04,.02,.069,.00,.00]
}
var weight:=0.
var smile:=0.
var brow:=0.
var lids:=0.
var grin:=0.
var jaw:=0.
var joy:=0.
var wink:=0.
var tilt:=0.
var gaze:=Vector2.ZERO

func clear()->void:
 weight=0.
 smile=0.
 brow=0.
 lids=0.
 grin=0.
 jaw=0.
 joy=0.
 wink=0.
 tilt=0.
 gaze=Vector2.ZERO
func sample(key:String,amount:float,u:float)->void:
 clear()
 if not VALUES.has(key) or not is_finite(amount+u) or amount<=0.:return
 var v:Array=VALUES[key]
 weight=clampf(amount,.0,1.)
 smile=v[0]
 brow=v[1]
 lids=v[2]
 grin=v[3]
 jaw=v[4]
 joy=v[5]
 tilt=v[6]*weight
 gaze=Vector2(v[7],v[8])*weight
 if key=="wink":wink=weight*smoothstep(.28,.394,u)*(1.-smoothstep(.51,.76,u))
