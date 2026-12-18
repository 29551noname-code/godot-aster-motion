# SPDX-License-Identifier: MIT
extends Control
const Simulation=preload("simulation.gd")
const Press=preload("press.gd")
const SIZE:=Vector2(1280,720)
const INK:=Color("ecf6f7")
const DIM:=Color("9bb2bd")
const MINT:=Color("5ff1cc")
const GOLD:=Color("ffad67")
const BLUE:=Color("9dc2ff")
const GRID:=Color("213a48")
const DARK:=Color("08151f")
const PRESS:=Rect2(40,613,246,65)
const AUTO:=Rect2(300,613,168,65)
const LOCK:=Rect2(482,613,264,65)
const SLIDE:=Rect2(775,611,465,72)
const FIELD:=Rect2(40,96,775,489)
const PAUSE:=Rect2(1090,24,149,47)

var sim:=Simulation.new()
var automatic:=true
var locked:=true
var paused:=false
var goal:=0.
var held:=false
var dragging:=false
var ready_to_run:=false
var _press
var _accumulator:=.0
var _hover:=Vector2(-1.,-1.)

func _ready() -> void:
	_press=Press.new(self)
	if not sim.start():
		push_error("Could not configure the instrument.")
		return
	# Fill the scope with one actual cycle before the first frame.
	for i in 600:
		if not sim.step(sim.automatic()):
			push_error("Initial cycle: "+sim.error)
			return
	ready_to_run=true
	queue_redraw()

func stroke(amount:float) -> void:
	automatic=false
	paused=false
	goal=clampf(amount,0.,1.)

func trigger(down:bool) -> void:
	if down:
		held=true
		stroke(1.)
	elif held:
		held=false
		stroke(0.)

func toggle_auto() -> void:
	automatic=not automatic
	paused=false
	held=false
	goal=clampf((sim.command+sim.GAP)/(sim.TRAVEL+sim.GAP),0.,1.)

func advance_ticks(count:int) -> bool:
	if not ready_to_run:return false
	for i in count:
		if not sim.step(sim.automatic() if automatic else goal):
			paused=true
			push_error("Simulation: "+sim.error)
			return false
	return true

func _process(delta:float) -> void:
	if paused or not ready_to_run:return
	_accumulator+=minf(delta,.1)
	var steps:=floori(_accumulator/sim.DT)
	if steps>0:
		_accumulator-=steps*sim.DT
		advance_ticks(steps)
		queue_redraw()

func _zoom() -> float:
	return minf(size.x/SIZE.x,size.y/SIZE.y)

func _origin() -> Vector2:
	return .5*(size-SIZE*_zoom())

func _gui_input(event:InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):return
	var p:Vector2=(event.position-_origin())/maxf(_zoom(),.0001)
	_hover=p
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			if PRESS.has_point(p) or FIELD.has_point(p):trigger(true)
			elif AUTO.has_point(p):toggle_auto()
			elif LOCK.has_point(p):locked=not locked
			elif PAUSE.has_point(p):paused=not paused
			elif SLIDE.has_point(p):dragging=true
		else:
			dragging=false
			trigger(false)
	if dragging:stroke((p.x-795.)/425.)
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if _interactive(p) else Control.CURSOR_ARROW
	queue_redraw()

func _interactive(p:Vector2) -> bool:
	return PRESS.has_point(p) or FIELD.has_point(p) or AUTO.has_point(p) or LOCK.has_point(p) or SLIDE.has_point(p) or PAUSE.has_point(p)

func _unhandled_key_input(event:InputEvent) -> void:
	if not event is InputEventKey or event.echo:return
	if event.keycode==KEY_SPACE:trigger(event.pressed)
	elif event.pressed:
		match event.keycode:
			KEY_A:toggle_auto()
			KEY_V:locked=not locked
			KEY_P:paused=not paused
			KEY_LEFT,KEY_RIGHT:
				var current:float=clampf((sim.command+sim.GAP)/(sim.TRAVEL+sim.GAP),0.,1.) if automatic else goal
				stroke(current+(.05 if event.keycode==KEY_RIGHT else -.05))
			_:return
	queue_redraw()

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		dragging=false
		if held:trigger(false)

func text_at(x:float,y:float,label:String,px:=16,tint:=INK,width:float=-1.,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),label,align,width,px,tint)

func box(rect:Rect2,fill:Color,edge:Color,r:=14) -> void:
	var frame:=StyleBoxFlat.new()
	frame.bg_color=fill
	frame.border_color=edge
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(r)
	draw_style_box(frame,rect)

func _panel(x:float,y:float,title:String,value:String,tint:Color,ratio:float) -> void:
	text_at(x,y,title,17,INK)
	text_at(x,y,value,20,tint,346.,HORIZONTAL_ALIGNMENT_RIGHT)
	box(Rect2(x,y+13.,346.,6.),GRID,GRID,3)
	if ratio>.004:box(Rect2(x,y+13.,346.*clampf(ratio,0.,1.),6.),tint,tint,3)

func _trace(a:PackedFloat32Array,tint:Color) -> void:
	var pts:=PackedVector2Array()
	for i in sim.HISTORY:
		var x:=869.+i*346./(sim.HISTORY-1)
		var y:=524.-a[(sim.head+i)%sim.HISTORY]*85./sim.TRAVEL
		pts.append(Vector2(x,y))
	draw_polyline(pts,Color(tint,.12),6.,true)
	draw_polyline(pts,tint,2.2,true)
	draw_circle(pts[-1],4.,tint)

func _instruments(sample) -> void:
	box(Rect2(835,96,405,489),Color("0e202e"),GRID,18)
	text_at(864,135,"Volume retained",17,DIM)
	var color:=MINT if locked else BLUE
	text_at(862,192,"%5.2f%%"%(sample.ratio*100.),43,color)
	text_at(861,188,"%.1f mL"%(sim.REST_ML*sample.ratio),18,INK,352.,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(865,214),Vector2(1211,214),GRID)
	_panel(865.,254.,"Gel compression","%+.2f mm"%(sample.pad.compression*1000.),MINT,sample.pad.compression/sim.TRAVEL)
	_panel(865.,319.,"Pad deflection","%.2f mm"%(sample.pad.deflection*1000.),GOLD,sample.pad.deflection/sim.TRAVEL)
	text_at(865,379,"Sample diameter",17,DIM)
	text_at(865,379,"%.2f mm"%(sample.width*1000.),19,INK,346.,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(865,399),Vector2(1211,399),GRID)
	text_at(865,426,"Displacement",15,INK)
	text_at(865,426,"Last 4 s",14,DIM,346.,HORIZONTAL_ALIGNMENT_RIGHT)
	for j in 5:
		var x:=869.+j*86.5
		draw_line(Vector2(x,439),Vector2(x,539),GRID)
	for y in [439.,481.5,524.]:
		draw_line(Vector2(869,y),Vector2(1215,y),GRID if y<520 else Color("426076"))
	_trace(sample.give,GOLD)
	_trace(sample.compression,MINT)
	draw_circle(Vector2(873,557),4.,MINT)
	text_at(885,562,"Gel",14,DIM)
	draw_circle(Vector2(942,557),4.,GOLD)
	text_at(954,562,"Pad",14,DIM)
	text_at(865,562,"12 mm scale",14,DIM,347.,HORIZONTAL_ALIGNMENT_RIGHT)

func _toggle(area:Rect2,key:String,label:String,on:bool) -> void:
	var fill:=Color("1d3941") if on else Color("102330")
	if area.has_point(_hover):fill=fill.lightened(.05)
	box(area,fill,Color("357168") if on else GRID,13)
	var x:=area.position.x+17.
	box(Rect2(x,631.,30.,28.),Color("0e202a"),Color("42636a"),6)
	text_at(x,651,key,15,MINT if on else DIM,30.,HORIZONTAL_ALIGNMENT_CENTER)
	text_at(x+42.,652.,label,17,INK)
	var xx:=area.end.x-40.
	box(Rect2(xx-13.,636.,37.,19.),MINT if on else Color("35515f"),Color.TRANSPARENT,10)
	draw_circle(Vector2(xx+ (14. if on else -3.),645.5),6.2,DARK if on else DIM)

func _controls() -> void:
	var fill:=MINT.darkened(.2) if held else MINT.lightened(.17) if PRESS.has_point(_hover) else MINT
	box(PRESS,fill,fill,13)
	box(Rect2(56,630,70,30),Color(DARK,.11),Color(DARK,.46),6)
	text_at(56,651,"SPACE",14,DARK,70.,HORIZONTAL_ALIGNMENT_CENTER)
	text_at(141,652,"Release" if held else "Hold to press",18,DARK)
	_toggle(AUTO,"A","Auto",automatic)
	_toggle(LOCK,"V","Volume lock",locked)
	text_at(794,631,"Head travel",16,INK)
	var x:float=(sim.command+sim.GAP)/(sim.TRAVEL+sim.GAP)
	var u:=x if automatic or held else goal
	var mm:float=u*(sim.TRAVEL+sim.GAP)*1000.
	text_at(795,631,"%.1f / 15 mm"%mm,16,DIM,425.,HORIZONTAL_ALIGNMENT_RIGHT)
	box(Rect2(795,655,425,6),Color("294653"),Color("294653"),3)
	if u>.002:box(Rect2(795,655,425.*u,6),MINT,MINT,3)
	draw_circle(Vector2(795.+u*425.,658),10.,Color("204f50"))
	draw_circle(Vector2(795.+u*425.,658),7.,MINT)
	draw_line(Vector2(880,651),Vector2(880,665),Color("d2fdf6"),1.5)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),DARK)
	if not ready_to_run:return
	draw_set_transform(_origin(),0.,Vector2.ONE*_zoom())
	var sample=sim.locked if locked else sim.free
	for j in 3:
		var h:=50.+j*6.
		draw_polyline(PackedVector2Array([Vector2(41,h-8.),Vector2(56,h),Vector2(71,h-8.)]),MINT.darkened(j*.18),3.5,true)
	text_at(91,61,"Aster Motion",23,INK)
	draw_line(Vector2(262,34),Vector2(262,65),Color("38505b"))
	text_at(284,62,"Soft Lab",29,MINT)
	draw_circle(Vector2(922,48),4.,DIM if paused else MINT)
	text_at(936,54,"120 Hz solver",16,DIM)
	box(PAUSE,Color("1c3441") if PAUSE.has_point(_hover) else Color("102330"),GRID,11)
	text_at(1104,54,"P    Resume" if paused else "P    Pause",16,INK,120.,HORIZONTAL_ALIGNMENT_CENTER)
	box(FIELD,Color("102631"),GRID,18)
	_press.paint(sim,sample)
	var state:="Rebound" if sim.command<0. and not sample.pad.sleeping() else "At rest" if sample.pad.sleeping() else "Contact"
	if sim.command<0. and sim.speed>0.:state="Approach"
	if paused:state="Paused"
	draw_circle(Vector2(69,135),5.,GOLD if state=="Contact" else MINT)
	text_at(83,141,state,17,INK)
	text_at(64,562,"Elastic sample" if locked else "Fixed diameter",15,DIM)
	_instruments(sample)
	_controls()
