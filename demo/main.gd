extends Control
## Standalone Aster Motion demonstration. Geometry and UI are generated locally.
const Motion = preload("res://addons/aster_motion/aster_motion_3d.gd")
const LEFT := Color("#63dfbd")
const RIGHT := Color("#f5a77b")
const INK := Color("#eef6f2")
const MUTED := Color("#a2b8b7")
const PANEL := Color("#101d22")
const BORDER := Color("#293d41")
const PREVIEW_SCALE := 8.0
const REGIONS := ["Shoulder", "Upper back", "Biceps", "Triceps", "Forearm", "Quads", "Hamstrings", "Calf"]
const OUTPUTS := ["Muscle", "Slide", "Inertia", "Compression"]

class Scope extends Control:
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	var limit := 1.0
	var left_color := Color("#63dfbd")
	var right_color := Color("#f5a77b")

	func push(a: float, b: float) -> void:
		left.append(a)
		right.append(b)
		if left.size() > 160:
			left.remove_at(0)
			right.remove_at(0)
		var peak := 1.0
		for i in left.size():
			peak = maxf(peak, maxf(absf(left[i]), absf(right[i])))
		limit = maxf(peak * 1.12, lerpf(limit, peak * 1.12, 0.045))
		queue_redraw()

	func clear() -> void:
		left.clear()
		right.clear()
		limit = 1.0
		queue_redraw()

	func _draw() -> void:
		if size.x < 40.0 or size.y < 40.0:
			return
		var at := Vector2(42.0, 10.0)
		var extent := Vector2(size.x - 53.0, size.y - 30.0)
		var grid := Color("#274044")
		var font := ThemeDB.fallback_font
		for i in range(5):
			var v := float(i) / 4.0
			var y := at.y + v * extent.y
			draw_line(Vector2(at.x, y), Vector2(at.x + extent.x, y), grid.lightened(0.16) if i == 2 else grid, 1.0)
			if i % 2 == 0:
				var ordinate := limit * (1.0-2.0*v)
				draw_string(font, Vector2(0, y + 4.0),"%.1f"%ordinate, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#9bb1af"))
		for i in range(9):
			var x := at.x + extent.x * float(i) / 8.0
			draw_line(Vector2(x, at.y), Vector2(x, at.y + extent.y), grid.darkened(0.18), 1.0)
		draw_string(font, Vector2(at.x, at.y + extent.y + 16.0),"−2.65 s", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#9bb1af"))
		draw_string(font, Vector2(at.x + extent.x - 21.0, at.y + extent.y + 16.0),"now", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#9bb1af"))
		_trace(left, left_color, at, extent)
		_trace(right, right_color, at, extent)

	func _trace(stream: PackedFloat32Array, color: Color, at: Vector2, extent: Vector2) -> void:
		if stream.size() < 2:
			return
		var curve := PackedVector2Array()
		for i in stream.size():
			var px := at.x + extent.x * (float(i + 160 - stream.size()) / 159.0)
			var py := at.y + extent.y * 0.5 * (1.0-clampf(stream[i] / limit, -1.0, 1.0))
			curve.append(Vector2(px, py))
		draw_polyline(curve, Color(color, 0.15), 5.0, true)
		draw_polyline(curve, color, 1.7, true)
		draw_circle(curve[-1], 2.8, color)

var pilot
var rig: Skeleton3D
var viewport3d: SubViewport
var stage: Node3D
var camera3d: Camera3D
var rig_map := {}
var segments := []
var markers := []
var levers := {}
var reading: Dictionary = {}
var scope: Scope
var region_picker: OptionButton
var output_picker: OptionButton
var values: Label
var status: Label
var mode_button: Button
var mode_auto := true
var bound := false
var phase := 0.0
var clock_bank := 0.0
var drag_angle := 0.40
var changing_controls := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_build_studio()
	_bind_motion()
	_display_state()

func _style(color: Color, radius: int, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	if edge.a > 0.0:
		box.set_border_width_all(1)
		box.border_color = edge
	return box

func _lab_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 15
	result.set_color("font_color","Label", INK)
	for item in ["Button","OptionButton"]:
		result.set_color("font_color", item, INK)
		result.set_color("font_hover_color", item, Color.WHITE)
		result.set_color("font_pressed_color", item, LEFT)
		for state in ["normal","hover","pressed","focus"]:
			var box := _style(Color("#17282c"), 7, BORDER)
			if state == "hover":
				box.bg_color = Color("#264044")
			if state == "pressed":
				box.bg_color = Color("#253e38")
			if state == "focus":
				box.bg_color = Color.TRANSPARENT
				box.border_color = LEFT
			box.content_margin_left = 13
			box.content_margin_right = 13
			box.content_margin_top = 6
			box.content_margin_bottom = 6
			result.set_stylebox(state, item, box)
	var track := _style(Color("#344e50"), 3)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	result.set_stylebox("slider", "HSlider", track)
	return result

func _label(text: String, points: int, color := INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", points)
	node.add_theme_color_override("font_color", color)
	return node

func _panel(parent: Control, fill: Color, radius := 13) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", _style(fill, radius, BORDER))
	parent.add_child(node)
	return node

func _margin(p: Control, h: int, v: int) -> MarginContainer:
	var node := MarginContainer.new()
	node.add_theme_constant_override("margin_left", h)
	node.add_theme_constant_override("margin_right", h)
	node.add_theme_constant_override("margin_top", v)
	node.add_theme_constant_override("margin_bottom", v)
	p.add_child(node)
	return node

func _space(p: BoxContainer) -> void:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(node)

func _build_ui() -> void:
	theme = _lab_theme()
	var bg := ColorRect.new()
	bg.color = Color("#091419")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var frame := _margin(self, 21, 16)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	frame.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	titles.add_child(_label("ASTER MOTION", 12, LEFT))
	titles.add_child(_label("Biomechanics Lab", 33))
	_space(header)
	mode_button = Button.new()
	mode_button.text = "Pause cycle"
	mode_button.tooltip_text = "Play or pause the automatic flexion sequence (Space)."
	mode_button.pressed.connect(_toggle_cycle)
	mode_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(mode_button)
	var reset_button := Button.new()
	reset_button.text = "Reset"
	reset_button.tooltip_text = "Reset the pose, solver and chart (R)."
	reset_button.pressed.connect(_reset_lab)
	reset_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(reset_button)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	var view := _panel(split, Color("#101c21"))
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.custom_minimum_size.x = 430.0
	var view_pad := _margin(view, 1, 1)
	var view_stack := Control.new()
	view_pad.add_child(view_stack)
	var live_view := SubViewportContainer.new()
	live_view.stretch = true
	live_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	live_view.gui_input.connect(_orbit_input)
	view_stack.add_child(live_view)
	viewport3d = SubViewport.new()
	viewport3d.size = Vector2i(750, 640)
	viewport3d.own_world_3d = true
	viewport3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport3d.msaa_3d = Viewport.MSAA_2X
	live_view.add_child(viewport3d)

	var overlay := MarginContainer.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge in ["left","right","top","bottom"]:
		overlay.add_theme_constant_override("margin_"+edge, 20)
	view_stack.add_child(overlay)
	var overlay_col := VBoxContainer.new()
	overlay_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(overlay_col)
	var studio_label := _label("BILATERAL RIG", 11, MUTED)
	studio_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_col.add_child(studio_label)
	var overlay_gap := Control.new()
	overlay_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_col.add_child(overlay_gap)
	var legend := HBoxContainer.new()
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_child(_label("●  Left", 14, LEFT))
	legend.add_child(_label("●  Right", 14, RIGHT))
	legend.add_theme_constant_override("separation", 20)
	_space(legend)
	legend.add_child(_label("Drag to orbit", 12, MUTED))
	for child in legend.get_children():
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_col.add_child(legend)

	var sidebar := _panel(split, PANEL)
	sidebar.custom_minimum_size.x = 380.0
	var inside := _margin(sidebar, 17, 14)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inside.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	stack.add_child(_label("Pose & load", 22))
	var table := GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation", 9)
	table.add_theme_constant_override("v_separation", 6)
	stack.add_child(table)
	table.add_child(_label("", 13, MUTED))
	table.add_child(_label("LEFT", 11, LEFT))
	table.add_child(_label("RIGHT", 11, RIGHT))
	_control_row(table,"Elbow flex", 125.0, 1.0,"°", [48.0, 60.0])
	_control_row(table,"Knee flex", 105.0, 1.0,"°", [26.0, 36.0])
	_control_row(table,"Foot load", 1.0, 0.01,"", [0.5, 0.5])
	_control_row(table,"Grip", 1.0, 0.01,"", [0.25, 0.30])

	var line := HSeparator.new()
	stack.add_child(line)
	var chart_header := HBoxContainer.new()
	stack.add_child(chart_header)
	chart_header.add_child(_label("Response", 22))
	_space(chart_header)
	chart_header.add_child(_label("mm", 13, MUTED))
	var choose := HBoxContainer.new()
	choose.add_theme_constant_override("separation", 7)
	stack.add_child(choose)
	region_picker = OptionButton.new()
	output_picker = OptionButton.new()
	for label in REGIONS:
		region_picker.add_item(label)
	for label in OUTPUTS:
		output_picker.add_item(label)
	region_picker.select(2)
	region_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	output_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choose.add_child(region_picker)
	choose.add_child(output_picker)
	scope = Scope.new()
	scope.custom_minimum_size = Vector2(200.0, 151.0)
	stack.add_child(scope)
	region_picker.item_selected.connect(func(_index):scope.clear())
	output_picker.item_selected.connect(func(_index):scope.clear())
	values = _label("Left   0.00 mm     Right   0.00 mm", 14)
	stack.add_child(values)
	var note := _label("3D deformation preview at 8×. Curves show actual displacement.", 12, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(note)

	var footer := HBoxContainer.new()
	column.add_child(footer)
	status = _label("Initializing motion model", 12, MUTED)
	footer.add_child(status)
	_space(footer)
	footer.add_child(_label("Space  Cycle     R  Reset", 12, MUTED))

func _control_row(table: GridContainer, title: String, maximum: float, tick: float, unit: String, initial: Array) -> void:
	table.add_child(_label(title, 14))
	var row: Array = []
	for i in range(2):
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		table.add_child(box)
		var value := _label(_formatted(initial[i], unit), 12, LEFT if i == 0 else RIGHT)
		box.add_child(value)
		var slider := HSlider.new()
		slider.max_value = maximum
		slider.step = tick
		slider.custom_minimum_size = Vector2(92.0, 17.0)
		slider.value = initial[i]
		var color := LEFT if i == 0 else RIGHT
		var filled := _style(color.darkened(0.32), 3)
		filled.content_margin_top = 2
		filled.content_margin_bottom = 2
		slider.add_theme_stylebox_override("grabber_area", filled)
		var highlighted := filled.duplicate() as StyleBoxFlat
		highlighted.bg_color = color
		slider.add_theme_stylebox_override("grabber_area_highlight", highlighted)
		slider.tooltip_text = "%s · %s" % [title, "Left" if i == 0 else "Right"]
		slider.value_changed.connect(func(next):
			value.text = _formatted(next, unit)
			if not changing_controls and mode_auto:
				_toggle_cycle()
		)
		box.add_child(slider)
		row.append(slider)
	levers[title] = row

func _formatted(value: float, unit: String) -> String:
	return "%d°" % roundi(value) if unit == "°" else "%.2f" % value

func _material(color: Color, metal := 0.0, rough := 0.43) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	return mat

func _model(mesh: Mesh, mat: Material, at := Vector3.ZERO, dimensions := Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	node.scale = dimensions
	stage.add_child(node)
	return node

func _sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 24
	mesh.rings = 12
	return mesh

func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 40
	return mesh

func _light(direction: Vector3, color: Color, energy: float, shadows := false) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = direction
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	stage.add_child(light)

func _build_studio() -> void:
	stage = Node3D.new()
	viewport3d.add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	var scene_env := environment.environment
	scene_env.background_mode = Environment.BG_COLOR
	scene_env.background_color = Color("#132428")
	scene_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	scene_env.ambient_light_color = Color("#b6d9d9")
	scene_env.ambient_light_energy = 0.34
	stage.add_child(environment)
	_light(Vector3(-37.0, -31.0, 0.0), Color("#e4fff6"), 1.01, true)
	_light(Vector3(-24.0, 126.0, 0.0), Color("#ffc5a8"), 0.84)
	_light(Vector3(-64.0, 25.0, 0.0), Color("#a7c5ff"), 0.43)

	var canvas := PlaneMesh.new()
	canvas.size = Vector2(200.0, 200.0)
	_model(canvas, _material(Color("#1b3437"), 0.05, 0.8))
	_floor_marks()
	_model(_cylinder(1.46, 1.52, 0.12), _material(Color("#14262b"), 0.35), Vector3(0.0, 0.06, 0.0))
	_model(_cylinder(1.465, 1.468, 0.016), _material(Color("#486365"), 0.7), Vector3(0.0, 0.126, 0.0))
	_model(_cylinder(1.42, 1.46, 0.043), _material(Color("#283c43"), 0.42), Vector3(0.0, 0.15, 0.0))
	_model(_cylinder(1.20, 1.20, 0.005), _material(Color("#31474a"), 0.05), Vector3(0.0, 0.176, 0.0))
	_platform_marks()

	rig = Skeleton3D.new()
	rig.name = "LabRig"
	stage.add_child(rig)
	_joint("SpineBase", -1, Vector3(0.0, 1.38, 0.0))
	var neutral := _material(Color("#7f9397"), 0.38)
	var dark := _material(Color("#24383e"), 0.58)
	var shell := _material(Color("#bdc7bc"), 0.23)
	_model(_sphere(), dark, Vector3(0.0, 1.44, 0.0), Vector3(0.50, 0.31, 0.30))
	_model(_sphere(), neutral, Vector3(0.0, 1.88, 0.0), Vector3(0.41, 0.94, 0.31))
	_model(_sphere(), shell, Vector3(0.0, 2.112, -0.036), Vector3(0.68, 0.58, 0.37))
	_model(_cylinder(0.105, 0.14, 0.24), dark, Vector3(0.0, 2.472, 0.0))
	_model(_sphere(), shell, Vector3(0.0, 2.665, 0.0), Vector3(0.36, 0.44, 0.33))
	_model(_sphere(), dark, Vector3(0.0, 2.69, 0.117), Vector3(0.32, 0.18, 0.17))

	for side in range(2):
		var prefix := "left_" if side == 0 else "right_"
		var suffix := "L" if side == 0 else "R"
		var sig := -1.0 if side == 0 else 1.0
		var tint := LEFT if side == 0 else RIGHT
		var alloy := _material(tint, 0.20)
		var rubber := _material(Color("#27363e"), 0.34, 0.58)
		var highlight := _material(tint.lightened(0.26), 0.27)
		var arm := _joint("ArmUpper"+suffix, 0, Vector3(0.43 * sig, 0.80, 0.0))
		var elbow := _joint("Forearm"+suffix, arm, Vector3(0.035 * sig, -0.408, 0.0))
		var hand := _joint("Hand"+suffix, elbow, Vector3(0.016 * sig, -0.388, 0.0))
		var thigh := _joint("Thigh"+suffix, 0, Vector3(0.206 * sig, 0.0, 0.0))
		var shin := _joint("Shin"+suffix, thigh, Vector3(0.012 * sig, -0.516, 0.016))
		var foot := _joint("Foot"+suffix, shin, Vector3(0.0, -0.51, 0.0))
		for pair in [["upper_arm", arm], ["forearm", elbow], ["hand", hand], ["thigh", thigh], ["shin", shin], ["foot", foot]]:
			rig_map[prefix + pair[0]] = rig.get_bone_name(pair[1])
		_segment(arm, elbow, 4 + side, 0.121, alloy, rubber, highlight)
		_segment(elbow, hand, 8 + side, 0.104, alloy, rubber, highlight)
		_segment(thigh, shin, 10 + side, 0.144, alloy, rubber, highlight)
		_segment(shin, foot, 14 + side, 0.114, alloy, rubber, highlight)
		for node_data in [[arm, 0.175], [elbow, 0.133], [thigh, 0.175], [shin, 0.135]]:
			var ball := _model(_sphere(), dark)
			ball.scale = Vector3.ONE * float(node_data[1]) * 2.0
			markers.append({"bone": node_data[0],"model": ball,"offset": Vector3.ZERO})
		var hand_shape := _model(_sphere(), highlight, Vector3.ZERO, Vector3(0.124, 0.177, 0.094))
		markers.append({"bone": hand,"model": hand_shape,"offset": Vector3(0.0, -0.072, 0.014)})
		var foot_shape := _model(_sphere(), shell, Vector3.ZERO, Vector3(0.186, 0.118, 0.351))
		markers.append({"bone": foot,"model": foot_shape,"offset": Vector3(0.0, -0.045, 0.085)})
		var side_tag := Label3D.new()
		side_tag.text = suffix
		side_tag.font_size = 40
		side_tag.pixel_size = 0.005
		side_tag.modulate = tint
		side_tag.outline_size = 0
		side_tag.position = Vector3(sig * 0.71, 2.48, 0.10)
		side_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		stage.add_child(side_tag)

	rig.reset_bone_poses()
	camera3d = Camera3D.new()
	camera3d.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera3d.size = 3.46
	camera3d.current = true
	stage.add_child(camera3d)
	_update_camera()

func _floor_marks() -> void:
	var mesh := ImmediateMesh.new()
	var mat := _material(Color("#314c4f"), 0.0, 0.8)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(-14, 15):
		var q := float(i) * 0.55
		mesh.surface_add_vertex(Vector3(q, 0.002, -7.7))
		mesh.surface_add_vertex(Vector3(q, 0.002, 7.7))
		mesh.surface_add_vertex(Vector3(-7.7, 0.002, q))
		mesh.surface_add_vertex(Vector3(7.7, 0.002, q))
	mesh.surface_end()
	_model(mesh, mat)

func _platform_marks() -> void:
	var mesh := ImmediateMesh.new()
	var mat := _material(Color("#6a8683"))
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(72):
		var a := TAU * float(i) / 72.0
		var outer := Vector3(sin(a) * 1.32, 0.179, cos(a) * 1.32)
		var ratio := 0.94 if i % 6 == 0 else 0.974
		mesh.surface_add_vertex(outer)
		mesh.surface_add_vertex(Vector3(outer.x * ratio, outer.y, outer.z * ratio))
	mesh.surface_end()
	_model(mesh, mat)

func _joint(joint_name: String, parent: int, position: Vector3) -> int:
	var k := rig.get_bone_count()
	rig.add_bone(joint_name)
	if parent >= 0:
		rig.set_bone_parent(k, parent)
	rig.set_bone_rest(k, Transform3D(Basis.IDENTITY, position))
	return k

func _segment(a: int, b: int, tissue: int, radius: float, alloy: Material, rubber: Material, highlight: Material) -> void:
	var strut := _model(_cylinder(0.70, 0.83, 1.0), rubber)
	var case_shape := _model(_sphere(), alloy)
	var collar := _model(_cylinder(1.0, 1.0, 1.0), highlight)
	segments.append({"a": a,"b": b,"tissue": tissue,"radius": radius,
																		"strut": strut,"shell": case_shape,"collar": collar})

func _bind_motion() -> void:
	pilot = Motion.new()
	pilot.automatic = false
	add_child(pilot)
	bound = pilot.bind(rig, rig_map)
	status.text = "Bilateral rig  /  16 channels  /  60 Hz" if bound else "The motion solver could not bind this rig."
	if not bound:
		status.add_theme_color_override("font_color", RIGHT)
		mode_auto = false
		mode_button.text = "Play cycle"

func _update_camera() -> void:
	camera3d.position = Vector3(sin(drag_angle) * 5.9, 2.56, cos(drag_angle) * 5.9)
	camera3d.look_at(Vector3(0.0, 1.48, 0.0), Vector3.UP)

func _orbit_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		drag_angle = wrapf(drag_angle - event.relative.x * 0.008, -PI, PI)
		_update_camera()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			_toggle_cycle()
		if event.physical_keycode == KEY_R:
			_reset_lab()

func _process(delta: float) -> void:
	clock_bank += minf(delta, 0.10)
	while clock_bank >= 1.0/60.0:
		_sample(1.0/60.0)
		clock_bank -= 1.0/60.0
	_display_state()

func _toggle_cycle() -> void:
	mode_auto = not mode_auto
	mode_button.text = "Pause cycle" if mode_auto else "Play cycle"

func _reset_lab() -> void:
	mode_auto = false
	mode_button.text = "Play cycle"
	changing_controls = true
	for title in ["Elbow flex","Knee flex","Grip"]:
		for knob in levers[title]:
			knob.value = 0.0
	for knob in levers["Foot load"]:
		knob.value = 0.5
	changing_controls = false
	phase = 0.0
	rig.reset_bone_poses()
	if bound:
		pilot.reset()
	scope.clear()

func _cycle_sliders() -> void:
	changing_controls = true
	for i in range(2):
		var a := 0.5 + 0.5 * sin(phase * 1.28 + PI * float(i))
		var b := 0.5 + 0.5 * cos(phase * 1.28 + PI * float(i) + 0.62)
		levers["Elbow flex"][i].value = lerpf(14.0, 114.0, smoothstep(0.0, 1.0, a))
		levers["Knee flex"][i].value = lerpf(9.0, 91.0, smoothstep(0.0, 1.0, b))
		levers["Foot load"][i].value = lerpf(0.18, 0.87, 1.0-b)
		levers["Grip"][i].value = lerpf(0.12, 0.77, a)
	changing_controls = false

func _angles(label: String) -> Vector2:
	return Vector2(levers[label][0].value, levers[label][1].value)

func _rotate(joint: String, axis: Vector3, degrees: float) -> void:
	rig.set_bone_pose_rotation(rig.find_bone(rig_map[joint]), Quaternion(axis, deg_to_rad(degrees)))

func _sample(dt: float) -> void:
	if mode_auto:
		phase += dt
		_cycle_sliders()
	var elbows := _angles("Elbow flex")
	var knees := _angles("Knee flex")
	for side in range(2):
		var label := "left_" if side == 0 else "right_"
		var sig := -1.0 if side == 0 else 1.0
		_rotate(label+"upper_arm", Vector3.BACK, sig * (8.0+0.051 * elbows[side]))
		_rotate(label+"forearm", Vector3.RIGHT, -elbows[side])
		_rotate(label+"hand", Vector3.RIGHT, -0.12 * elbows[side])
		_rotate(label+"thigh", Vector3.RIGHT, -0.34 * knees[side])
		_rotate(label+"shin", Vector3.RIGHT, knees[side])
		_rotate(label+"foot", Vector3.RIGHT, -0.54 * knees[side])
	rig.force_update_all_bone_transforms()
	if bound:
		reading = pilot.step(dt, _angles("Foot load"), _angles("Grip"))
		var pair := _selected_values()
		scope.push(pair.x, pair.y)

func _selected_values() -> Vector2:
	var channel := REGIONS.find(region_picker.get_item_text(region_picker.selected)) * 2
	var mode = OUTPUTS[output_picker.selected].to_lower()
	if not reading.has(mode):
		return Vector2.ZERO
	var stream = reading[mode]
	if stream.size() < channel + 2:
		return Vector2.ZERO
	if mode == "inertia":
		return Vector2(stream[channel].length(), stream[channel + 1].length()) * 1000.0
	return Vector2(stream[channel], stream[channel + 1]) * 1000.0

func _fit_column(node: Node3D, at: Vector3, basis: Basis, radius: float, length: float) -> void:
	node.transform = Transform3D(basis.scaled_local(Vector3(radius, length, radius)), at)

func _display_state() -> void:
	for mark in markers:
		var bone = rig.get_bone_global_pose(mark.bone)
		var node: Node3D = mark.model
		node.position = bone * mark.offset
		node.quaternion = bone.basis.get_rotation_quaternion()
	for segment in segments:
		var start := rig.get_bone_global_pose(segment.a).origin
		var end := rig.get_bone_global_pose(segment.b).origin
		var direction := end - start
		var basis := Basis(Quaternion(Vector3.UP, direction.normalized()))
		var length := direction.length()
		var channel:int = segment.tissue
		var radius:float = segment.radius
		var pulse := 0.0
		var jiggle := Vector3.ZERO
		if reading.has("muscle") and reading["muscle"].size() > channel:
			pulse = clampf(reading["muscle"][channel] * PREVIEW_SCALE, -0.02, 0.066)
		if reading.has("inertia") and reading["inertia"].size() > channel:
			jiggle = (reading["inertia"][channel] * PREVIEW_SCALE).limit_length(0.039)
		_fit_column(segment.strut, start.lerp(end, 0.5), basis, radius * 0.75, length * 0.94)
		_fit_column(segment.shell, start.lerp(end, 0.44) + jiggle, basis, radius * 1.88 + pulse, length * 0.84)
		_fit_column(segment.collar, start.lerp(end, 0.78), basis, radius * 0.82, 0.044)
	var pair := _selected_values()
	values.text = "Left   %.2f mm      Right   %.2f mm"%[pair.x, pair.y]
