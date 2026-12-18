extends Control
## Self-contained motion score preview. The toy uses only local metre-space
## primitives. It never imports an actor, opens a file or takes mouse capture.
## Run this scene with F6. Pivots, holds and the active cue use the same clock
## as the player. Locomotion is shown in place, as on a treadmill.
const Player := preload("res://addons/aster_motion/motion_player.gd")
const Pose := preload("res://addons/aster_motion/gesture_pose.gd")
const Score := preload("res://addons/aster_motion/motion_score.gd")
const Sweep := preload("res://addons/aster_motion/body_sweep.gd")
const Guard := preload("res://addons/aster_motion/swept_guard.gd")
const CANVAS := Vector2(1280,720)
const STAGE := Vector2(854,720)
const INK := Color("#f2f8f5")
const DIM := Color("#a9bec3")
const MINT := Color("#81e4cb")
const GOLD := Color("#fbd69a")
const ALERT := Color("#ff9f81")
const PANEL := Color("#162832")
const DARK := Color("#0e1c26")
const EDGE := Color("#34505b")
const DEFAULT := "笑着挥两次手，轻轻点头，向左看，双手提裙行礼"
const EXAMPLES := [
	["挥手点头","一边挥手两次一边点头，看向镜头，微笑"],
	["转身行礼","左转一圈，双手提裙行礼，鞠躬"],
	["伸手鼓掌","右手向前伸，展开双臂，鼓掌三次"],
	["抚胸致意","抚胸礼，双手交叠在身前，停一秒，站好"],
	["起跑跳跃","向前走三步，向前跑四步，跳一下，蹲下起身"],
	["表情轻摆","眨眼两次，微笑，轻摆，摇摇头"],
]
const NAMES := {
	"wave":"挥手","nod":"点头","shake":"摇头","bow":"鞠躬","curtsy":"提裙礼","look":"看向",
	"greet":"抚胸礼","reach":"伸手","open":"展开双臂","fold":"交叠双手","sway":"轻摆",
	"wait":"停留","walk":"行走","run":"奔跑","jump":"跳跃","crouch":"蹲起","turn":"转身",
	"reset":"站好","emotion":"表情","smile":"微笑","blink":"眨眼","clap":"拍手"
}
const RADIUS := [.036,.036,.043,.043,.134,.237,.075,.075]
const LAYERS := ["左手","右手","左前臂","右前臂","躯干","头部","左腿","右腿"]
const LINKS := [0,1, 0,3, 1,2, 2,3, 0,4, 1,4, 0,5, 1,5, 2,4, 3,4, 2,5, 3,5, 0,6, 1,7]
var player := Player.new()
var guard := Sweep.new()
var legs := [Pose.Hand.new(),Pose.Hand.new()]
var ui := Control.new()
var view := SubViewport.new()
var scene := Node3D.new()
var toy := Node3D.new()
var camera := Camera3D.new()
var frame := Node3D.new()
var head := Node3D.new()
var waist := Node3D.new()
var meshes := {}
var colors := {}
var limbs := []
var proxies := []
var eyes := []
var smile := []
var petals := []
var leaf := Node3D.new()
var soles := []
var shadows := []
var trail_lines := []
var trail_samples := [PackedVector3Array(),PackedVector3Array()]
var trail_age := .0
var font := SystemFont.new()
var bold := SystemFont.new()
var input := TextEdit.new()
var helper : Label
var indicator : Label
var gap_label : Label
var current : Label
var elapsed : Label
var detail : Label
var frame_count : Label
var pause_btn : Button
var line_btn : Button
var body_btn : Button
var meter := ProgressBar.new()
var tempo := 1.
var paused := false
var replay := DEFAULT
var heading := 0.
var jump_age := 9.
var idle := 0.
var orbit := Vector2(.24,.142)
var distance := 4.95
var camera_lift := .0
var drag := false
var near_gap := INF
var nearest := Vector2i(0,1)
var signaled := 0.
var _layout_ready := false

func _ready() -> void:
	font.font_names=PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC","WenQuanYi Micro Hei","sans-serif"])
	bold.font_names=font.font_names
	bold.font_weight=700
	guard.configure(PackedFloat32Array(RADIUS),PackedInt32Array([0,1,0,1,-1,-1,-1,-1]),PackedInt32Array(LINKS))
	add_child(ui)
	ui.size=CANVAS
	_stage()
	_controls()
	_model()
	_layout_ready=true
	resized.connect(_fit)
	_fit()
	play(DEFAULT)
	_pose(1./60.)
	_refresh()

func _fit() -> void:
	if not _layout_ready:return
	ui.scale=Vector2.ONE*minf(size.x/CANVAS.x,size.y/CANVAS.y)
	ui.position=(size-CANVAS*ui.scale)*.5

func _box(color: Color,r: int,outline:=Color.TRANSPARENT) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=color
	box.set_corner_radius_all(r)
	box.set_border_width_all(0 if outline.a==.0 else 1)
	box.border_color=outline
	box.anti_aliasing=true
	return box

func _put(w: Control,x: float,y: float,width: float,height: float) -> void:
	ui.add_child(w)
	w.position=Vector2(x,y)
	w.size=Vector2(width,height)

func _text(value:String,x:float,y:float,w:float,h:float,px:=16,col:=INK,heavy:=false)->Label:
	var l:=Label.new()
	l.text=value
	l.add_theme_font_override("font",bold if heavy else font)
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",col)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_put(l,x,y,w,h)
	return l

func _button(value:String,x:float,y:float,w:float,h:float,action:Callable,variant:=0)->Button:
	var b:=Button.new()
	b.text=value
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.toggle_mode=variant==2
	var solid:=variant==1
	var pad:=_box(MINT if solid else Color("#203943"),10,Color.TRANSPARENT if solid else EDGE)
	b.add_theme_font_override("font",bold if solid else font)
	b.add_theme_font_size_override("font_size",17 if solid else 15)
	b.add_theme_stylebox_override("normal",pad)
	b.add_theme_stylebox_override("hover",_box(MINT.lightened(.14) if solid else Color("#2a4851"),10,MINT))
	b.add_theme_stylebox_override("pressed",_box(MINT.darkened(.10) if solid else Color("#17453f"),10,MINT))
	b.add_theme_stylebox_override("hover_pressed",_box(Color("#1b5148"),10,MINT))
	for n in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
		b.add_theme_color_override(n,Color("#0e2929") if solid else MINT if "pressed" in n else INK)
	b.pressed.connect(action)
	_put(b,x,y,w,h)
	return b

func _controls()->void:
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",_box(PANEL,22,Color("#28434a")))
	_put(panel,855,20,405,680)
	var mark:=Polygon2D.new()
	mark.color=MINT
	var points:=PackedVector2Array()
	for j in 16:
		points.append(Vector2.RIGHT.rotated(TAU*j/16.)*(17. if j%4==0 else 11.2 if j%2==0 else 6.2))
	mark.polygon=points
	mark.position=Vector2(49,46)
	ui.add_child(mark)
	_text("Aster Motion",76,25,222,39,24,INK,true)
	_text("动作预览",250,29,150,34,17,DIM)
	_button("重置视角",713,27,104,37,_reset_view)
	current=_text("就绪",38,96,315,43,25,INK,true)
	detail=_text("",39,141,214,48,14,DIM)
	_text("拖动旋转   /   滚轮缩放",470,31,222,28,14,DIM).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_text("关节人偶   ·   原地步态",39,186,213,28,14,DIM)
	frame_count=_text("←  →   逐帧检查",39,219,235,28,14,MINT)
	var player_bg:=Panel.new()
	player_bg.add_theme_stylebox_override("panel",_box(Color("#11242efa"),17,Color("#2e4852")))
	_put(player_bg,20,616,816,76)
	_button("重播",38,634,86,40,func():play(replay))
	pause_btn=_button("暂停",134,634,86,40,_pause)
	pause_btn.tooltip_text="空格暂停，按左右键逐帧检查"
	meter.show_percentage=false
	meter.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	meter.add_theme_stylebox_override("background",_box(Color("#38525f"),5))
	meter.add_theme_stylebox_override("fill",_box(MINT,5))
	_put(meter,242,650,356,9)
	meter.draw.connect(func():
		var length:=player.score.duration
		if length<=.0:return
		for cue in player.score.steps:
			var x:float=roundf(cue.start/length*meter.size.x)
			if x>1.:meter.draw_line(Vector2(x,0),Vector2(x,meter.size.y),DARK,2.))
	var hit:=Control.new()
	hit.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	hit.tooltip_text="点击跳转到这一时刻，左右键按 60 帧/秒检查"
	_put(hit,242,637,356,34)
	hit.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT and ev.pressed:
			seek(clampf(ev.position.x/hit.size.x,0.,1.)))
	elapsed=_text("",611,635,125,38,14,INK)
	var speed:=_button("1.0 ×",742,634,78,40,_speed)
	speed.name="Tempo"
	speed.tooltip_text="切换播放速度"
	_text("动作指令",883,43,194,39,23,INK,true)
	_text("%d 类动作"%NAMES.size(),1080,49,149,29,14,MINT).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	input.text=DEFAULT
	input.placeholder_text="输入动作，用逗号分开"
	input.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	input.add_theme_font_override("font",font)
	input.add_theme_font_size_override("font_size",17)
	input.add_theme_constant_override("line_spacing",6)
	input.add_theme_color_override("font_color",INK)
	input.add_theme_color_override("caret_color",MINT)
	for n in ["normal","focus"]:
		var skin:=_box(DARK,12,EDGE if n=="normal" else MINT)
		skin.content_margin_left=15
		skin.content_margin_right=12
		skin.content_margin_top=11
		skin.content_margin_bottom=8
		input.add_theme_stylebox_override(n,skin)
	_put(input,883,96,348,93)
	input.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_ENTER,KEY_KP_ENTER] and ev.ctrl_pressed:
			input.accept_event()
			play(input.text))
	helper=_text("",885,194,346,42,13,DIM)
	helper.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	helper.clip_text=true
	_button("播放动作",883,242,234,46,func():play(input.text),1)
	_button("停止",1129,242,102,46,_stop)
	_text("示例",883,314,153,34,18,INK,true)
	_text("点击直接演示",1065,317,164,28,14,DIM).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for i in EXAMPLES.size():
		_button(EXAMPLES[i][0],883+180*(i%2),356+49*floori(i/2.),168,40,_example.bind(i))
	var rule:=ColorRect.new()
	rule.color=EDGE
	_put(rule,883,517,348,1)
	_text("接触检查",883,535,190,34,18,INK,true)
	indicator=_text("",1050,535,178,34,15,MINT)
	indicator.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	gap_label=_text("",884,577,346,29,14,DIM)
	body_btn=_button("碰撞代理",883,628,168,43,_toggle_body,2)
	line_btn=_button("手腕轨迹",1063,628,168,43,_clear_lines,2)
	body_btn.tooltip_text="显示参与检测的胶囊体。近碰警示不代表实体网格相交。"
	line_btn.tooltip_text="显示双腕最近半秒的运动轨迹。"

func _reset_view()->void:
	orbit=Vector2(.24,.142)
	distance=4.95
	_camera()

func _speed()->void:
	tempo=.6 if tempo==1. else 1.4 if tempo<1. else 1.
	ui.get_node("Tempo").text="%.1f ×"%tempo

func _pause()->void:
	if not player.active:play(replay)
	else:paused=not paused
	_refresh()

func _stop()->void:
	paused=false
	player.stop(.21)
	_refresh()

func _example(i:int)->void:
	input.text=EXAMPLES[i][1]
	play(input.text)

func play(command:String)->bool:
	if not player.say(command):
		helper.text="编排时长请控制在 90 秒内。" if player.reason=="too_long" else player.reason
		helper.add_theme_color_override("font_color",ALERT)
		input.tooltip_text=helper.text
		return false
	input.release_focus()
	helper.text="用逗号分隔动作，按 Ctrl + Enter 播放"
	helper.add_theme_color_override("font_color",DIM)
	input.tooltip_text=""
	if command!=input.text:input.text=command
	if replay!=command:meter.queue_redraw()
	replay=command
	paused=false
	heading=0.
	jump_age=9.
	idle=0.
	guard.reset()
	signaled=.0
	_clear_lines()
	_refresh()
	return true

func seek(fraction:float)->void:
	var was_paused:=paused
	var edit:=input.text
	if not play(replay):return
	if edit!=input.text:input.text=edit
	var target:=clampf(fraction,0.,1.)*player.score.duration
	while player.active and player.score.time+1.e-6<target:
		var dt:=minf(1./60.,target-player.score.time)/tempo
		_step(dt)
		if line_btn.button_pressed and player.score.time>target-.51 and player.score.time+1.e-6<target:_pose(dt)
	paused=was_paused and player.active
	_pose(1./60.)
	_refresh()

# One frame on a 60 Hz reference timeline, regardless of playback speed.
func _single_frame(direction:int)->void:
	if player.score.duration<=.0:return
	var t:=player.score.time
	var f:=floori(t*60.+.00001)+1 if direction>0 else ceili(t*60.-.00001)-1
	paused=true
	seek((f/60.)/player.score.duration)

func _unhandled_key_input(event:InputEvent)->void:
	if input.has_focus():return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT:_single_frame(-1)
			KEY_RIGHT:_single_frame(1)
			KEY_SPACE:_pause()
			KEY_ESCAPE:_stop()
			KEY_R:_reset_view()
			KEY_ENTER:play(input.text)

func _orbit(ev:InputEvent)->void:
	if ev is InputEventMouseButton:
		if ev.button_index==MOUSE_BUTTON_LEFT:
			drag=ev.pressed
			if drag:input.release_focus()
		if ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			distance=clampf(distance*(.91 if ev.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.91),2.8,6.7)
			_camera()
	elif ev is InputEventMouseMotion and drag:
		orbit.x-=ev.relative.x*.008
		orbit.y=clampf(orbit.y+ev.relative.y*.006,-.03,.58)
		_camera()

func _camera()->void:
	var focus:=Vector3.UP*(.779+camera_lift+.448*(1.-smoothstep(2.8,4.95,distance)))
	var diff:=Vector3(sin(orbit.x)*cos(orbit.y),sin(orbit.y),cos(orbit.x)*cos(orbit.y))
	camera.position=focus+distance*diff
	camera.look_at(focus)


func _stage()->void:
	var bg:=ColorRect.new()
	bg.color=DARK
	_put(bg,0,0,CANVAS.x,CANVAS.y)
	var backdrop:=ColorRect.new()
	var shader:=Shader.new()
	shader.code="""
shader_type canvas_item;
void fragment(){
	vec2 uv = (UV - vec2(.51,.42))*vec2(1.2,1.);
	float light = exp(-6.7*dot(uv,uv));
	vec3 tint = mix(vec3(.055,.109,.149), vec3(.186,.346,.375),light);
	float grain = fract(sin(dot(FRAGCOORD.xy,vec2(12.9898,78.233)))*43758.5453);
	COLOR = vec4(tint+.008*(grain-.5),1.);
}"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	backdrop.material=mat
	_put(backdrop,0,0,848,720)
	var container:=SubViewportContainer.new()
	container.mouse_default_cursor_shape=Control.CURSOR_MOVE
	container.gui_input.connect(_orbit)
	_put(container,0,0,STAGE.x,STAGE.y)
	view.size=Vector2i(STAGE)
	view.transparent_bg=true
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	container.add_child(view)
	view.add_child(scene)
	scene.add_child(toy)
	scene.add_child(camera)
	camera.fov=31.
	camera.current=true
	_camera()
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	world.environment.background_mode=Environment.BG_COLOR
	world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color=Color("#c8e0f3")
	world.environment.ambient_light_energy=.33
	scene.add_child(world)
	_light(Vector3(2.3,4.4,3.3),Color("#fff0dd"),.52,true)
	_light(Vector3(-2.6,2.1,1.4),Color("#c4e2ff"),.22)
	_light(Vector3(-1.8,2.8,-3.5),Color("#b8fff3"),.27)
	for i in 2:
		var line:=Line2D.new()
		line.width=3.5
		line.joint_mode=Line2D.LINE_JOINT_ROUND
		line.end_cap_mode=Line2D.LINE_CAP_ROUND
		line.gradient=Gradient.new()
		line.gradient.colors=PackedColorArray([Color.TRANSPARENT,GOLD if i==0 else MINT])
		ui.add_child(line)
		trail_lines.append(line)

func _light(pos:Vector3,c:Color,power:float,shadow:=false)->void:
	var l:=DirectionalLight3D.new()
	l.light_color=c
	l.light_energy=power
	l.shadow_enabled=shadow
	l.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	l.directional_shadow_max_distance=9.
	l.shadow_bias=.106
	l.shadow_normal_bias=2.4
	l.shadow_blur=1.7
	l.light_angular_distance=.68
	scene.add_child(l)
	l.position=pos
	l.look_at(Vector3(0,.6,0))

func _paint(name_:String,c:Color,rough:=.44,metal:=.0,glow:=.0)->void:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=rough
	m.metallic=metal
	if glow>.0:
		m.emission_enabled=true
		m.emission=c
		m.emission_energy_multiplier=glow
	if c.a<.99:
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test=name_!="shadow"
	colors[name_]=m

func _node(parent:Node3D,pos:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new()
	parent.add_child(n)
	n.position=pos
	return n

func _mesh(parent:Node3D,shape:String,color:String,at:Vector3,span:Vector3)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	parent.add_child(n)
	n.mesh=meshes[shape]
	n.material_override=colors[color]
	n.position=at
	n.scale=span
	if color in ["shadow","proxy","warn","hot","rim","lite"]:
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func _oval(parent:Node3D,mat:String,at:Vector3,span:Vector3)->MeshInstance3D:
	return _mesh(parent,"orb",mat,at,span)

func _disc(parent:Node3D,mat:String,at:Vector3,w:float,h:float)->MeshInstance3D:
	return _mesh(parent,"disc",mat,at,Vector3(w,h,w))

func _band(parent:Node3D,mat:String,at:Vector3,r:float,t:float)->void:
	var ring:=TorusMesh.new()
	ring.inner_radius=r-t
	ring.outer_radius=r+t
	ring.rings=84
	ring.ring_segments=8
	meshes["ring"]=ring
	_mesh(parent,"ring",mat,at,Vector3.ONE)

func _model()->void:
	var sphere:=SphereMesh.new()
	sphere.radial_segments=32
	sphere.rings=17
	meshes.orb=sphere
	var disc:=CylinderMesh.new()
	disc.height=1.
	disc.radial_segments=72
	meshes.disc=disc
	meshes.box=BoxMesh.new()
	_paint("ivory",Color("#dccdb5"),.48,.04)
	_paint("porcelain",Color("#c7d8df"),.51,.065)
	_paint("ink",Color("#183541"),.34,.19)
	_paint("visor",Color("#0f222c"),.40,.29)
	_paint("teal",Color("#26887e"),.39,.15)
	_paint("aqua",Color("#64ddc2"),.33,.09)
	_paint("rim",Color("#75e7d0"),.39,.04,.35)
	_paint("lite",Color("#69d4ba"),.68,.02,.38)
	_paint("rose",Color("#fe8a77"),.54,.0,.11)
	_paint("coral",Color("#e25c43"),.57)
	_paint("amber",Color("#efb462"),.28,.41)
	_paint("pad",Color("#1e303c"),.82)
	_paint("shadow",Color(.02,.05,.07,.60))
	_paint("proxy",Color(.26,.94,.83,.24))
	_paint("warn",Color(1.,.74,.22,.40))
	_paint("hot",Color(1.,.24,.14,.47))
	_disc(scene,"ink",Vector3(0,-.084,0),2.15,.11)
	_disc(scene,"teal",Vector3(0,-.049,0),2.169,.017)
	_disc(scene,"pad",Vector3(0,-.023,0),2.18,.046)
	_band(scene,"rim",Vector3(0,.001,0),1.038,.0042)
	_band(scene,"ink",Vector3(0,.001,0),.876,.0053)
	for j in 48:
		var yaw:=TAU*float(j)/48.
		var primary:=j%6==0
		var tick:=_mesh(scene,"box","aqua" if primary else "teal",Vector3(sin(yaw),.002,cos(yaw))*.97,Vector3(.013 if primary else .006,.002,.064 if primary else .029))
		tick.rotation.y=yaw
	_oval(toy,"shadow",Vector3(0,.001,0),Vector3(.65,.001,.45))
	toy.add_child(waist)
	toy.add_child(frame)
	frame.add_child(head)
	_oval(frame,"ink",Vector3(0,-.266,0),Vector3(.25,.243,.211))
	_oval(frame,"ivory",Vector3(0,-.136,0),Vector3(.386,.382,.288))
	_oval(frame,"teal",Vector3(0,-.112,.118),Vector3(.197,.158,.067))
	for j in 4:
		var a:=PI*.5*j
		var star:=_oval(frame,"rim",Vector3(.022*sin(a),-.112+.022*cos(a),.151),Vector3(.018,.059,.011))
		star.rotation.z=-a
	_disc(frame,"ink",Vector3(0,.082,0),.176,.205)
	var collar:=_oval(frame,"coral",Vector3(0,.042,0),Vector3(.39,.132,.342))
	collar.rotation.z=-.059
	_oval(frame,"rose",Vector3(.129,.013,.126),Vector3(.099,.087,.079))
	_oval(frame,"amber",Vector3(.126,.013,.161),Vector3(.045,.046,.024))
	_oval(waist,"teal",Vector3.ZERO,Vector3(.386,.23,.285))
	_band(waist,"amber",Vector3(0,.059,0),.151,.012)
	# A small bell-shaped overskirt made of overlapping articulated panels.
	for i in 16:
		var phi:=float(i)*TAU/16.
		var pivot:=_node(waist,Vector3(.146*sin(phi),.03,.127*cos(phi)))
		pivot.rotation.y=phi
		var petal:=_node(pivot)
		_oval(petal,"teal" if i%2 else "aqua",Vector3(0,-.085,0),Vector3(.143,.252,.059))
		_oval(petal,"amber",Vector3(0,-.168,.018),Vector3(.033,.032,.023))
		if i==3 or i==13:
			# Slightly longer side tabs for the demonstration grip.
			var side:=1. if i==3 else -1.
			_oval(petal,"teal",Vector3(side*.01,-.196,.0),Vector3(.076,.079,.043))
			_oval(petal,"amber",Vector3(side*.013,-.216,.007),Vector3(.049,.044,.038))
		petals.append(petal)
	_face()
	for i in 2:
		var sign_x:=1. if i==0 else -1.
		var arm:=_limb(toy,.117,.109)
		var leg:=_limb(toy,.145,.126)
		var hand:=_node(toy)
		_disc(hand,"amber",Vector3(0,-.008,0),.097,.032)
		_oval(hand,"ivory",Vector3(0,.066,0),Vector3(.118,.143,.081))
		var digits:=[]
		for n in 3:
			var knuckle:=_node(hand,Vector3((n-1)*.034,.104,0))
			_oval(knuckle,"porcelain",Vector3(0,.026,0),Vector3(.041,.092-.015*absf(n-1),.048))
			digits.append(knuckle)
		_oval(hand,"porcelain",Vector3(-sign_x*.057,.061,.012),Vector3(.049,.082,.063)).rotation.z=.46*sign_x
		var boot:=_node(toy)
		_oval(boot,"ink",Vector3(0,-.082,.047),Vector3(.177,.068,.295))
		_oval(boot,"teal",Vector3(0,-.035,.043),Vector3(.166,.145,.276))
		_oval(boot,"porcelain",Vector3(0,-.042,.112),Vector3(.163,.105,.145))
		_disc(boot,"amber",Vector3(0,.019,0),.151,.028)
		soles.append(boot)
		shadows.append(_oval(toy,"shadow",Vector3.ZERO,Vector3(.206,.002,.346)))
		limbs.append({"arm":arm,"leg":leg,"hand":hand,"digits":digits})
	for r in guard.radii:
		proxies.append([_disc(toy,"proxy",Vector3.ZERO,2.*r,1.),_oval(toy,"proxy",Vector3.ZERO,Vector3.ONE*2.*r),_oval(toy,"proxy",Vector3.ZERO,Vector3.ONE*2.*r)])
	_toggle_body()

func _face()->void:
	_oval(head,"porcelain",Vector3.ZERO,Vector3(.623,.535,.508))
	_oval(head,"ink",Vector3(0,-.023,.131),Vector3(.596,.376,.295))
	_oval(head,"visor",Vector3(0,-.023,.147),Vector3(.579,.347,.29))
	for i in 2:
		var x:=1. if i==0 else -1.
		var ear:=_node(head,Vector3(x*.302,-.022,-.014))
		ear.rotation.z=PI*.5
		_disc(ear,"ink",Vector3.ZERO,.199,.068)
		_disc(ear,"amber",Vector3(0,-.038*x,0),.153,.018)
		_disc(ear,"ivory",Vector3(0,-.05*x,0),.117,.016)
		_oval(ear,"teal",Vector3(0,-.061*x,0),Vector3(.061,.015,.061))
		var eye:=_node(head)
		_oval(eye,"lite",Vector3.ZERO,Vector3(.049,.105,.018))
		_oval(eye,"porcelain",Vector3(-.006,.024,.007),Vector3(.018,.023,.011))
		eyes.append(eye)
		var blush:=_oval(head,"rose",Vector3(x*.172,-.077,.256),Vector3(.065,.025,.013))
		blush.rotation.y=.35*x
		blush.rotation.z=.08*x
	for j in 8:
		smile.append(_disc(head,"lite",Vector3.ZERO,.009,1.))
	leaf.position=Vector3(0,.249,-.04)
	head.add_child(leaf)
	_disc(leaf,"amber",Vector3(0,.05,0),.022,.121)
	_oval(leaf,"aqua",Vector3(.041,.096,0),Vector3(.07,.16,.079)).rotation.z=-.94
	_oval(leaf,"teal",Vector3(-.038,.086,-.004),Vector3(.064,.128,.068)).rotation.z=1.04
	_oval(leaf,"amber",Vector3(0,.012,0),Vector3(.081,.04,.082))

func _limb(parent:Node3D,r1:float,r2:float)->Array:
	var r:=minf(r1,r2)*.89
	return [_oval(parent,"ink",Vector3.ZERO,Vector3.ONE*r1),_oval(parent,"ivory",Vector3.ZERO,Vector3.ONE),
		_oval(parent,"ink",Vector3.ZERO,Vector3.ONE*r),_oval(parent,"porcelain",Vector3.ZERO,Vector3.ONE),
		_oval(parent,"ink",Vector3.ZERO,Vector3.ONE*r*.76),r1,r2]

func _link(n:Node3D,a:Vector3,b:Vector3,w:float,extra:=0.)->void:
	var length:=maxf(.00001,(b-a).length())
	n.position=(a+b)*.5
	n.basis=Basis(Quaternion(Vector3.UP,(b-a).normalized()) if length>.00002 else Quaternion.IDENTITY)
	n.scale=Vector3(w,length+extra,w)

func _place_limb(parts:Array,a:Vector3,b:Vector3,c:Vector3)->void:
	parts[0].position=a
	parts[2].position=b
	parts[4].position=c
	_link(parts[1],a,b,parts[5],.028)
	_link(parts[3],b,c,parts[6],.028)


func _process(delta:float)->void:
	if paused:
		_trail_screen()
		return
	var dt:=clampf(delta,.00001,.12)
	var steps:=maxi(1,ceili(dt*60.*maxf(1.,tempo)-.000001))
	for i in steps:
		_step(dt/steps)
		_pose(dt/steps)
	_refresh()

func _step(dt:float)->void:
	idle+=dt
	player.speed_scale=tempo
	var dir:=camera.position-Vector3.UP*1.43
	var look:=Vector2(wrapf(orbit.x-heading,-PI,PI),-atan2(dir.y,Vector2(dir.x,dir.z).length()))
	player.tick(dt,look)
	heading+=player.turn_delta
	jump_age+=dt*tempo
	if player.request_jump:jump_age=0.

func _pose(dt:float)->void:
	var p:=player.pose
	var sc:=player.score
	var u:=sc.u
	var crouch:=player.crouch
	var step_beat:=0.
	var stride:=0.
	var run:=player.run
	if p.id in ["walk","run"]:
		var period:float=(.27 if run else .38)/sc.current.speed
		var end:float=period*sc.current.count
		step_beat=clampf(sc.local/period,0.,sc.current.count)*PI
		stride=Score.bell(sc.local,0.,period*.53,end-.02,end+.21)*player.gain
	var arm_swing:=stride*cos(step_beat)
	var airborne:=maxf(.0,2.39*jump_age-4.905*jump_age*jump_age)
	var land:=Score.bell(jump_age,.48,.553,.572,.78)
	var lift:=airborne/.291
	if absf(camera_lift-.166*lift)>.0001:
		camera_lift=.166*lift
		_camera()
	var dance:=Score.bell(u,.0,.124,.87,1.)*player.gain if p.id=="sway" else 0.
	var angle:=u*TAU*8.
	var sway:=dance*sin(angle)
	var lean:=dance*sin(angle-.4)
	var breath:=.005*sin(idle*2.04)
	var origin:=Vector3(.011*sin(idle*1.14)+.062*sway+.024*arm_swing,.671+breath+airborne-.21*crouch-.056*land,.0)
	origin.z-=.111*crouch
	origin.y+=stride*((.061 if run else .029)*sin(step_beat)*sin(step_beat)-.028)
	origin+=p.shift
	toy.rotation.y=heading
	waist.position=origin
	waist.rotation=p.hips+Vector3(.09*crouch+.043*land,-arm_swing*.115-.159*sway,-.073*sway)
	var body_angles:=p.chest+Vector3(.406*crouch+.126*land+(.21 if run else .07)*stride,arm_swing*.19-.19*lean,.09*lean-.035*arm_swing)
	frame.basis=Basis.from_euler(body_angles)
	frame.position=origin+frame.basis*Vector3.UP*.397
	head.position=Vector3(0,.361,-.006)
	head.rotation=p.head+Vector3(-.27*crouch-.11*stride-.044*lift+.026*dance*sin(angle*2.),-.05*arm_swing,-.183*dance*sin(angle-.68)+.018*sin(idle*1.43))
	leaf.rotation.z=-.21+.09*sin(idle*2.04)+.147*lean-.18*lift
	leaf.rotation.x=-.14-.18*land+.128*lift
	var joy:=clampf(lerpf(p.smile+.26*dance,p.face.smile,p.face.weight),.0,1.)
	var lids:=maxf(p.blink,Score.bell(fposmod(idle,4.72),3.9,3.982,4.0,4.14))
	for i in 2:
		var sign_x:=1. if i==0 else -1.
		var x:=sign_x*.111+p.eyes.x*.176
		var y:=-.011-p.eyes.y*.123+.011*joy
		var depth:=.147+.145*sqrt(maxf(.0,1.-pow(x/.289,2.)-pow((y+.023)/.173,2.)))
		eyes[i].position=Vector3(x,y,depth+.002)
		eyes[i].rotation=Vector3(.0,sign_x*.21,-.067*joy*sign_x)
		var closure:=maxf(lids,p.face.wink if i==1 else .0)
		eyes[i].scale=Vector3(1.+.38*closure,maxf(.12,(1.-closure)*(1.-.18*joy+p.face.lids*p.face.weight*.31)),1.)
		_leg(i,step_beat,stride,run,lift,p.grip)
	for i in 8:
		_link(smile[i],_lip(i/8.,joy),_lip((i+1)/8.,joy),.009,.002)
	var hinge:=PackedFloat32Array()
	for j in petals.size():
		var phi:=TAU*j/petals.size()
		var gather:=p.grip*pow(absf(sin(phi)),3.)
		var front:=maxf(.0,cos(phi))
		var rest:float=-.41-.54*gather-.81*crouch*front-.22*lift-.14*stride*(.5+cos(step_beat+phi*.5))-.22*front*p.flex-.145*dance*sin(angle+sin(phi)*1.4)
		hinge.append(_clear_thighs(petals[j],rest))
		petals[j].rotation.z=.073*lean*sin(phi)+.016*sin(idle*2.04+phi)
	# Couple adjacent overlapping petals while retaining knee clearance.
	for direction in [1,-1]:
		for step in 2*hinge.size():
			var j:=posmod(step*direction,hinge.size())
			hinge[j]=minf(hinge[j],hinge[posmod(j-direction,hinge.size())]+.155)
	for j in petals.size():petals[j].rotation.x=hinge[j]
	var reach_up:=smoothstep(.14,.98,lift)
	for i in 2:_arm(i,arm_swing,run,reach_up,crouch,dance,stride)
	guard.begin[4]=origin+Vector3.UP*.023
	guard.end[4]=frame.position-frame.basis.y*.075
	guard.begin[5]=frame.transform*head.position-Vector3.RIGHT*.044
	guard.end[5]=guard.begin[5]+Vector3.RIGHT*.088
	_check(dt)
	_track(dt)

# Conservative skirt clearance using the thigh joints already solved for
# this frame. Project both capsules into each panel's hinge plane.
func _clear_thighs(panel:Node3D,rest:float)->float:
	var parent:Node3D=panel.get_parent()
	var space:Transform3D=(waist.transform*parent.transform).inverse()
	var tilt:=rest
	for i in [6,7]:
		var a:=space*guard.begin[i]
		var b:=space*guard.end[i]
		if minf(a.x,b.x)>.14 or maxf(a.x,b.x)<-.14:continue
		for t in [.35,.5,.65,.8,.95]:
			var pos:=a.lerp(b,t)
			var reach:=Vector2(pos.y,pos.z).length()
			if absf(pos.x)>=.14 or reach>.307 or reach<.067:continue
			var radius:=.102*sqrt(1.-pow(pos.x/.14,2.))
			var angle:=atan2(pos.z,-pos.y)+asin(minf(.995,radius/reach))
			var influence:=smoothstep(.067,.122,reach)*(1.-smoothstep(.215,.307,reach))
			tilt=minf(tilt,lerpf(rest,maxf(-1.42,-angle),influence))
	return tilt

func _lip(f:float,joy:float)->Vector3:
	var x:=f*2.-1.
	var y:=-.087-.011*joy+x*x*(.010+.034*joy)
	return Vector3(x*(.033+joy*.023),y,.147+.145*sqrt(1.-pow((y+.023)/.173,2.))+.003)

func _leg(i:int,phase:float,stride:float,run:bool,lift:float,grip:float)->void:
	var sig:=1. if i==0 else -1.
	var swing:=maxf(0.,sig*sin(phase))
	var raise:=stride*swing*(.151 if run else .079)
	var q:=player.toe_angle[i]
	var back:=grip if i==1 else .0
	var foot:=Basis(Vector3.UP,q)*Vector3(sig*(.124-back*.051),.115,-.147*back)
	foot.y+=raise+.091*player.toe_lift[i]+(.313 if i==0 else .352)*lift+.052*back*(1.-back)*4.
	foot.z-=sig*stride*cos(phase)*(.228 if run else .16)+(.076 if i==0 else .121)*lift
	var hip:=waist.transform*Vector3(sig*.104,.0,.0)
	var k:Pose.Hand=legs[i]
	k.pole=Vector3(sig*.18,.0,1.).rotated(Vector3.UP,q*.6)
	k.solve(hip,foot,.309,.301)
	_place_limb(limbs[i].leg,hip,k.elbow,k.wrist)
	soles[i].position=k.wrist
	soles[i].rotation=Vector3(.22*lift+.28*raise,q+sig*.093,.0)
	shadows[i].position=Vector3(foot.x,.003,foot.z+.045)
	shadows[i].scale=Vector3(.206,.002,.346)*(1.-.35*lift-.65*raise)
	shadows[i].rotation.y=q
	guard.begin[6+i]=hip
	guard.end[6+i]=k.elbow

func _palm(axis:Vector3,normal:Vector3)->Basis:
	var y:=axis.normalized()
	var x:=y.cross(normal)
	if x.length_squared()<1.e-7:x=y.cross(Vector3.RIGHT if absf(y.x)<.9 else Vector3.UP)
	x=x.normalized()
	return Basis(x,y,x.cross(y))

func _arm(i:int,swing:float,run:bool,lift:float,crouch:float,dance:float,stride:float)->void:
	var sig:=1. if i==0 else -1.
	var p:=player.pose
	var h:Pose.Hand=p.hands[i]
	var shoulder:=Vector3(.219*sig,.0,.0)
	var turn:=Score.bell(player.score.u,.0,.11,.87,1.) if p.id=="turn" else .0
	var base:=Vector3(sig*(.356+.030*turn+.016*sin(idle*2.)+.137*lift+.124*crouch),-.451+.21*lift+.133*crouch,.103+.224*crouch)
	base.x+=sig*.025*stride
	base.z+=sig*swing*(.249 if run else .183)+(.148*stride if run else .0)
	base.y+=absf(swing)*(.13 if run else .059)
	if run:base.y+=.051*stride
	var target:=h.position(shoulder,Vector3.ZERO,base,.503)
	var pole:=Vector3(sig*.80,-.29,-.81).lerp(h.pole,h.weight)
	var axis:=Vector3(sig*.12,-1.,.13+crouch+.54*lift+.6*sig*swing).normalized()
	var normal:=Vector3(-sig*.64,.0,.77)
	var palm:=_palm(axis,normal)
	if h.weight>.0:
		var action_axis:=h.axis
		if p.id=="clap":
			# Match the preview toy's wide cuffs to its palm contact point.
			target.x+=sig*.0275*p.applause*p.applause
			action_axis.x-=sig*.073*p.applause
		palm=palm.slerp(_palm(action_axis,h.inside),h.weight)

	var fold:=p.gather
	if fold>.0:
		target=target.lerp(Vector3(sig*.086,-.316,.247+(.043 if i==0 else -.043)),fold)+Vector3(.055*sig,.0,.143)*4.*fold*(1.-fold)
		palm=palm.slerp(_palm(Vector3(-sig,-.18,.0),Vector3.BACK),fold)
	var grip:=maxf(p.grip,dance)
	if p.grip>.0:
		var panel:Node3D=petals[3 if i==0 else 13]
		var anchor:Node3D=panel.get_parent()
		var hem:=waist.transform*anchor.transform*panel.transform*Vector3(0,-.168,.0)
		var pinch:=frame.transform.inverse()*(hem+Vector3(sig*.091,.024,.037))
		var rim:=_palm(Vector3(-sig*.41,-.80,.0),Vector3.BACK)
		target=target.lerp(pinch-rim.y*.135,p.grip)+Vector3(sig*.054,.0,.055)*4.*p.grip*(1.-p.grip)
		palm=palm.slerp(rim,p.grip)
	elif dance>.0:
		target=target.lerp(Vector3(sig*(.367-.173*dance),-.334+.136*dance,.105+.069*dance),dance)
		palm=palm.slerp(_palm(Vector3(-sig*(.41+.23*dance),-.80,.0),Vector3.BACK),dance)
	# Ease the runner's elbow before the arm reaches its extension limit.
	if stride>.0:
		var line:=target-shoulder
		if line.length()>.465:
			var extent:=.465+.027*tanh((line.length()-.465)/.027)
			target=target.lerp(shoulder+line.normalized()*extent,stride)
	var original_pole:=h.pole
	h.pole=pole.normalized()
	h.solve(shoulder,target,.258,.245)
	h.pole=original_pole
	var a:Vector3=frame.transform*shoulder
	var elbow:Vector3=frame.transform*h.elbow
	var wrist:Vector3=frame.transform*h.wrist
	_place_limb(limbs[i].arm,a,elbow,wrist)
	var hand:Node3D=limbs[i].hand
	hand.position=wrist
	hand.basis=frame.basis*palm
	for n in 3:limbs[i].digits[n].rotation=Vector3(h.curl+.23*grip,.0,(1.-n)*h.fan*1.72)
	guard.begin[i]=wrist
	guard.end[i]=hand.transform*Vector3(.0,.145,.0)
	guard.begin[2+i]=elbow
	guard.end[2+i]=wrist

func _toggle_body()->void:
	for group in proxies:
		for part in group:part.visible=body_btn.button_pressed
	if body_btn.button_pressed:_proxies()

func _check(dt:float)->void:
	guard.evaluate(dt)
	near_gap=INF
	for i in range(0,LINKS.size(),2):
		var a:int=LINKS[i]
		var b:int=LINKS[i+1]
		var gap:=Guard.gap(guard.begin[a],guard.end[a],guard.radii[a],guard.begin[b],guard.end[b],guard.radii[b])
		if gap<near_gap:
			near_gap=gap
			nearest=Vector2i(a,b)
	# Report the scored pose, including deliberate touches. Never silently
	# alter a developer's choreography in this diagnostic.
	signaled=.18 if guard.contacts>0 else maxf(.0,signaled-dt)
	guard.remember()
	if body_btn.button_pressed:_proxies()

func _proxies()->void:
	for i in proxies.size():
		var mat:Material=colors.proxy
		if (nearest.x==i or nearest.y==i) and near_gap<.024:mat=colors.hot if near_gap<0. else colors.warn
		var set_:Array=proxies[i]
		for part in set_:part.material_override=mat
		_link(set_[0],guard.begin[i],guard.end[i],2.*guard.radii[i])
		set_[1].position=guard.begin[i]
		set_[2].position=guard.end[i]

func _clear_lines()->void:
	trail_age=.0
	for i in 2:
		trail_samples[i].clear()
		trail_lines[i].clear_points()

func _track(dt:float)->void:
	if not line_btn.button_pressed:return
	trail_age+=dt
	if trail_age<.016:return
	trail_age=fmod(trail_age,.016)
	for i in 2:
		var points:PackedVector3Array=trail_samples[i]
		points.append(toy.transform*guard.begin[i])
		if points.size()>32:points.remove_at(0)
		trail_samples[i]=points
	_trail_screen()

func _trail_screen()->void:
	if not line_btn.button_pressed:return
	for i in 2:
		var pixels:=PackedVector2Array()
		for pos in trail_samples[i]:pixels.append(camera.unproject_position(pos))
		trail_lines[i].points=pixels

func _refresh()->void:
	var score:=player.score
	var id:=player.pose.id
	frame_count.text=("第 %d 帧   ·   ←  →"%roundi(score.time*60.)) if paused else "←  →   逐帧检查"
	pause_btn.text="继续" if paused else "暂停" if player.active else "播放"
	meter.max_value=maxf(.01,score.duration)
	meter.value=score.time
	elapsed.text="%04.1f / %04.1f 秒"%[score.time,score.duration]
	indicator.text="代理相交" if near_gap<-.0001 else "接触" if signaled>.0 else "靠近" if near_gap<.024 else "分离"
	indicator.add_theme_color_override("font_color",ALERT if near_gap<-.0001 else GOLD if near_gap<.024 or signaled>.0 else MINT)
	gap_label.text="%s与%s   ·   %s %.1f mm"%[LAYERS[nearest.x],LAYERS[nearest.y],"相交" if near_gap<0. else "间隙",absf(near_gap)*1000.]
	if player.active:
		var q:=score.current
		var title:String=NAMES.get(id,"")
		if id=="look":
			title="看向镜头" if q.camera else "抬头" if q.pitch==1 else "低头" if q.pitch==-1 else "向左看" if q.side==-1 else "向右看" if q.side==1 else "回正"
		if q.parallel!="":title+=" · "+NAMES[q.parallel]
		current.text=title
		detail.text="第 %d / %d 段   ·   %s"%[score.index+1,score.steps.size(),"暂停" if paused else "保持" if score.holding else "播放中"]
	else:
		current.text="已完成" if score.completed else "已停止"
		detail.text="共 %d 段"%score.steps.size()
