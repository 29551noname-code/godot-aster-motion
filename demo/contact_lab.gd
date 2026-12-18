extends Control
## Deterministic, seekable cross-section of two approaching palms.
## The host supplies geometry, resolves contact and sets the pressure scale.
const Biped = preload("res://addons/aster_motion/kinetic_biped.gd")
const DT := 1.0 / 60.0
const FRAMES := 150
const R := 0.040
const MINT := Color("63dfbd")
const PEACH := Color("f5a77b")
const BLUE := Color("92bfff")
const INK := Color("eef6f2")
const DIM := Color("a2b8b7")
const LINE := Color("293f45")

var body := Biped.new()
var a := PackedVector3Array()
var b := PackedVector3Array()
var samples: Array[Dictionary] = []
var cursor := 0.0
var playing := true
var dragging := false

func _ready() -> void:
	# Rig-local metres. Chest, waist, collar, pelvis, head, then six spans per side.
	a.resize(17)
	b.resize(17)
	for i in 5:
		a[i] = Vector3(-.11,[.0,-.17,.14,-.32,.32][i],-.48)
		b[i] = a[i] + Vector3.RIGHT * .22
	for side in 2:
		var base := 5 + 6 * side
		var s := 1.0 if side == 0 else -1.0
		a[base] = Vector3(s*.19,.08,-.48)
		b[base] = Vector3(s*.45,0,0)
		a[base+1] = b[base]
		a[base+3] = Vector3(s*.1,-.32,-.48)
		b[base+3] = a[base+3] + Vector3.DOWN * .42
		a[base+4] = b[base+3]
		b[base+4] = a[base+4] + Vector3.DOWN * .40
		a[base+5] = b[base+4]
		b[base+5] = a[base+5] + Vector3.BACK * .14
	var radii := PackedFloat32Array([.10,.09,.05,.10,.09,.05,.035,R,.07,.05,.04,.05,.035,R,.07,.05,.04])
	if not body.configure(radii):
		push_error("Invalid contact layout")
		return
	# Cache a full loop so scrubbing never runs the solver backwards.
	for i in FRAMES:
		var t := i * DT
		var amount := clampf((t-.3)/.64,0.,1.) - clampf((t-1.3)/.64,0.,1.)
		if not sample_pose(lerpf(.136,-.024,amount)):
			samples.clear()
			push_error("Invalid contact frame")
			return

func palms(half: float) -> void:
	for side in 2:
		var hand := 7 + 6 * side
		var axis := Vector3.RIGHT if side == 0 else Vector3.LEFT
		b[hand] = axis * half
		a[hand] = b[hand] + axis * .055
		b[hand-1] = a[hand]

func sample_pose(requested_gap: float) -> bool:
	# 1. Submit the new animated pose. Pre-contact activity alone cannot press skin.
	palms(R + requested_gap*.5)
	body.begin()
	if not body.field.evaluate(DT,a,b):
		return false
	var risk: float = body.field.risk[7]
	# 2. Resolve this symmetric, one-axis case in the host. A full rig uses IK.
	var gap := b[7].distance_to(b[13]) - 2.*R
	var load_fraction := clampf(-gap/.024,0.,1.)
	var brake := clampf(body.field.correction[7].x,0.,.006) if gap>0. else 0.
	var solved := maxf(0.,gap) + 2.*brake
	palms(R + solved*.5)
	for index in [7,13]:
		body.load_span(index,0.,load_fraction)
	# 3. Commit the accepted geometry, advance tissue response and read lane 8.
	if not body.field.remember(a,b) or not body.finish(DT):
		return false
	var layers = body.layers
	samples.append({"gap":solved,"risk":risk,"pressure":load_fraction,
		"skin":layers.skin[8],"muscle":layers.muscle[8],"fascia":layers.fascia[8]})
	return true

func _process(delta: float) -> void:
	if playing:
		cursor = fposmod(cursor + delta * .25 / DT, float(FRAMES))
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
		if dragging: playing = false
	if dragging and (e is InputEventMouseButton or e is InputEventMouseMotion):
		cursor = round(clampf((e.position.x * 1280./size.x - 68.)/1144.,0.,1.) * (FRAMES-1))
		queue_redraw()

func _unhandled_key_input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed: return
	match e.keycode:
		KEY_SPACE:
			if not e.echo: playing = not playing
		KEY_LEFT, KEY_RIGHT:
			playing = false
			cursor = posmod(int(cursor) + (1 if e.keycode==KEY_RIGHT else -1), FRAMES)
		_: return
	queue_redraw()

func label(x:float,y:float,s:String,px:int=16,tint:Color=INK) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func panel(box: Rect2) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101e24")
	style.set_corner_radius_all(15)
	style.set_border_width_all(1)
	style.border_color = LINE
	draw_style_box(style,box)

func _draw() -> void:
	if samples.is_empty(): return
	draw_set_transform(Vector2.ZERO,0.,size / Vector2(1280,720))
	draw_rect(Rect2(0,0,1280,720),Color("091419"))
	var index := int(cursor)
	var f := samples[index]
	var state := "CONTACT" if f.pressure>.0001 else "FORECAST" if f.risk>0. else "RELEASE" if f.gap<.135 and index>76 else "APPROACH" if f.gap<.135 else "AT REST"
	label(44,52,"Aster Motion    /    Palm contact",28)
	label(870,48,"17 spans     /     60 Hz     /     0.25x playback",17,DIM)
	panel(Rect2(44,84,760,345))
	panel(Rect2(822,84,414,345))
	panel(Rect2(44,449,1192,200))
	label(70,125,"PALM SECTION",15,DIM)
	label(592,125,"Surface gap   %4.1f mm" % (1000.*f.gap),15,DIM)
	for i in 17:
		var gx := 88 + i*42
		draw_line(Vector2(gx,150),Vector2(gx,348),LINE,1)
	for i in 5:
		draw_line(Vector2(88,165+i*42),Vector2(760,165+i*42),LINE,1)
	var y := 249.
	for k in 2:
		var s := -1. if k==0 else 1.
		var c := MINT if k==0 else PEACH
		var x: float = 424.+s*(58.+f.gap*725.)
		var center := Vector2(x,y)
		var wrist := center+Vector2(s*80.,0.)
		var edge := Vector2(424.+s*313.,y)
		draw_line(edge,wrist,Color(c,.18),86.,true)
		draw_line(edge,wrist,c,3.,true)
		draw_circle(edge,6.,c)
		draw_line(wrist,center,c,116.,true)
		for joint in [center,wrist]:
			draw_circle(joint,58.,c)
			draw_circle(joint,39.,c.darkened(.24))
			draw_circle(joint,15.,c.darkened(.75))
		draw_line(wrist,center,c.darkened(.24),78.,true)
		draw_line(wrist,center,c.darkened(.75),30.,true)
		for joint in [center,wrist]:draw_circle(joint,6.,INK)
	if f.pressure>0.:
		draw_line(Vector2(424,y-52*f.pressure),Vector2(424,y+52*f.pressure),INK,4.,true)
	label(70,397,state,19,PEACH if f.pressure>0. else BLUE if f.risk>0. else MINT)
	label(535,397,"Symmetric host correction",16,DIM)
	label(850,125,"REGIONAL RESPONSE",15,DIM)
	var row := 0
	for key in ["risk","pressure","muscle","fascia","skin"]:
		var ty := 168. + row*52.
		var c := [BLUE,PEACH,MINT,MINT,MINT][row] as Color
		label(850,ty,["Forecast risk","Applied load","Muscle","Fascia","Skin compression"][row],16)
		label(1145,ty,"%6.3f" % f[key],16,c)
		draw_rect(Rect2(850,ty+9,350,5),LINE)
		draw_rect(Rect2(850,ty+9,clampf(f[key],0.,1.)*350,5),c)
		row += 1
	label(68,486,"FORECAST",15,BLUE)
	label(199,486,"LOAD",15,PEACH)
	label(290,486,"SKIN",15,MINT)
	label(927,486,"Frame %03d / %d      %.3f s" % [index+1,FRAMES,index*DT],16,DIM)
	for h in [510,560,610]:
		draw_line(Vector2(68,h),Vector2(1212,h),LINE,1)
	for key in ["risk","pressure","skin"]:
		var line := PackedVector2Array()
		for i in FRAMES:
			line.append(Vector2(68.+1144.*i/(FRAMES-1),610.-92.*samples[i][key]))
		draw_polyline(line,BLUE if key=="risk" else PEACH if key=="pressure" else MINT,2.5,true)
	var xnow := 68.+1144.*index/(FRAMES-1)
	draw_line(Vector2(xnow,502),Vector2(xnow,628),INK,1.5)
	draw_circle(Vector2(xnow,628),5.,INK)
	label(46,691,"SPACE    " + ("Pause" if playing else "Play") + "         Left / Right    Step         Drag    Scrub",17)
	label(852,691,"Normalized signals    /    local metres",16,DIM)