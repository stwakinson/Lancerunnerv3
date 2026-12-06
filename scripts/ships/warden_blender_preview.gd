extends Control
## Native-resolution asset review. The displayed hull is the reusable GLB scene.

const MODEL_PATH := "res://scenes/ships/warden_blender_ship.tscn"
const ATLAS_PATH := "res://assets/models/warden_blender/warden_atlas.png"
const MENU_PATH := "res://scenes/menu.tscn"
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const LOGICAL_SIZE := Vector2(1280, 720)
const INK := Color("101925")
const PAPER := Color("e6e0cd")
const MUTED := Color("a5afba")
const GOLD := Color("c9a36a")
const PRESETS: Array[String] = ["front", "side", "rear", "top", "three_quarter"]

var model: Node3D
var world: Node3D
var camera: Camera3D
var ship_viewport: SubViewport
var mesh_instances: Array[MeshInstance3D] = []
var triangle_count: int = 0
var material_count: int = 0
var atlas_size := Vector2i.ZERO
var view_name := "three_quarter"
var clay_mode := false
var atlas_visible := false
var view_buttons: Dictionary[String, Button] = {}
var model_bounds := AABB()

var _interface: Control
var _environment: Environment
var _stats: Label
var _view_label: Label
var _clay_button: Button
var _atlas_button: Button
var _atlas_panel: Panel
var _clay_material: StandardMaterial3D
var _saved_overrides: Dictionary[int, Material] = {}
var _review_points := PackedVector3Array()
var _focus := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _distance := 65.0
var _zoom := 1.0
var _dragging := false
var _returning := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_viewport()
	_build_ui()
	resized.connect(_resize_render)
	get_window().size_changed.connect(_resize_render)
	_resize_render()
	set_view("three_quarter")
	_refresh_stats()


func _build_viewport() -> void:
	ship_viewport = SubViewport.new()
	ship_viewport.name = "WardenViewport"
	ship_viewport.own_world_3d = true
	ship_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	RenderQuality.apply_3d(ship_viewport, RenderQuality.native_resolution(self))
	add_child(ship_viewport)
	world = Node3D.new()
	world.name = "Studio"
	ship_viewport.add_child(world)
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = INK
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("bac5ce")
	_environment.ambient_light_energy = 0.38
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var environment_node := WorldEnvironment.new()
	environment_node.environment = _environment
	world.add_child(environment_node)
	_add_light("WarmKey", Vector3(-20, 30, -25), Color("ffdfb8"), 1.05)
	_add_light("BlueFill", Vector3(25, 9, -5), Color("a0bfd8"), 0.42)
	_add_light("RearRim", Vector3(10, 18, 30), Color("e6b778"), 0.72)
	if ResourceLoader.exists(MODEL_PATH):
		var packed := load(MODEL_PATH) as PackedScene
		if packed != null:
			model = packed.instantiate() as Node3D
			world.add_child(model)
			_collect_model(model)
			_measure_model()
			_focus = model_bounds.get_center()
			_distance = maxf(50.0, model_bounds.size.length() * 2.0)
	else:
		push_error("Warden Blender model is missing: " + MODEL_PATH)
	_clay_material = StandardMaterial3D.new()
	_clay_material.albedo_color = Color("919b9b")
	_clay_material.roughness = 0.92
	_clay_material.metallic_specular = 0.15
	_clay_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	camera = Camera3D.new()
	camera.name = "ReviewCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 500.0
	camera.current = true
	world.add_child(camera)
	var image := TextureRect.new()
	image.name = "NativeModelImage"
	image.texture = ship_viewport.get_texture()
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _collect_model(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null:
			mesh_instances.append(mesh_node)
			_saved_overrides[mesh_node.get_instance_id()] = mesh_node.material_override
	for child: Node in node.get_children():
		_collect_model(child)


func _measure_model() -> void:
	triangle_count = 0
	_review_points.clear()
	var materials := {}
	var first := true
	for mesh_node: MeshInstance3D in mesh_instances:
		var box: AABB = mesh_node.global_transform * mesh_node.mesh.get_aabb()
		model_bounds = box if first else model_bounds.merge(box)
		first = false
		for surface: int in range(mesh_node.mesh.get_surface_count()):
			var indices: int = mesh_node.mesh.surface_get_array_index_len(surface)
			triangle_count += (indices if indices > 0 else mesh_node.mesh.surface_get_array_len(surface)) / 3
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				_review_points.append(mesh_node.global_transform * vertex)
			var material := mesh_node.get_active_material(surface)
			if material != null: materials[material.get_instance_id()] = true
	material_count = materials.size()
	if ResourceLoader.exists(ATLAS_PATH):
		var atlas := load(ATLAS_PATH) as Texture2D
		if atlas != null: atlas_size = Vector2i(atlas.get_width(), atlas.get_height())


func _add_light(label: String, at: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.name = label
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = false
	world.add_child(light)
	light.position = at
	light.look_at(Vector3.ZERO, Vector3.UP)


func _panel(parent: Control, at: Vector2, dimensions: Vector2) -> Panel:
	var panel := Panel.new()
	panel.position = at
	panel.size = dimensions
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0b131e", 0.93)
	style.border_color = Color("3c4651")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _label(parent: Control, text: String, at: Vector2, dimensions: Vector2, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = dimensions
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, at: Vector2, dimensions: Vector2, action: Callable, toggle := false) -> Button:
	var button := Button.new()
	button.text = text
	button.position = at
	button.size = dimensions
	button.toggle_mode = toggle
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", PAPER)
	button.add_theme_color_override("font_pressed_color", Color("f0d5a1"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("182434")
	normal.border_color = Color("485563")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	var selected := normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color("39332a")
	selected.border_color = GOLD
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_ui() -> void:
	_interface = Control.new()
	_interface.name = "ReviewInterface"
	_interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interface.size = LOGICAL_SIZE
	add_child(_interface)
	var header := _panel(_interface, Vector2(24, 20), Vector2(1232, 79))
	_label(header, "LANCERUNNER / WARDEN", Vector2(18, 9), Vector2(650, 27), 23, PAPER)
	_label(header, "PATROL FIGHTER   /   BLENDER MODEL", Vector2(19, 41), Vector2(600, 20), 13, GOLD)
	_view_label = _label(header, "", Vector2(820, 17), Vector2(390, 23), 14, PAPER)
	_view_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(header, "IVORY · TIMBER · IRON · AMBER", Vector2(820, 45), Vector2(390, 20), 12, MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var footer := _panel(_interface, Vector2(24, 601), Vector2(1232, 99))
	_stats = _label(footer, "", Vector2(18, 10), Vector2(940, 20), 13, MUTED)
	_label(footer, "Drag to orbit · Wheel to zoom · C clay · A atlas · R reset · Esc menu", Vector2(18, 37), Vector2(900, 20), 12, MUTED)
	for index: int in PRESETS.size():
		var preset: String = PRESETS[index]
		var caption := "3/4" if preset == "three_quarter" else preset.capitalize()
		var button := _button(footer, caption, Vector2(18 + index * 86, 63), Vector2(78, 27), set_view.bind(preset), true)
		button.name = preset.capitalize()
		view_buttons[preset] = button
	_clay_button = _button(footer, "Clay [C]", Vector2(496, 63), Vector2(100, 27), toggle_clay, true)
	_clay_button.name = "Clay"
	_atlas_button = _button(footer, "Atlas [A]", Vector2(606, 63), Vector2(100, 27), toggle_atlas, true)
	_atlas_button.name = "Atlas"
	_button(footer, "Reset", Vector2(716, 63), Vector2(78, 27), set_view.bind("three_quarter"))
	_button(footer, "Menu / Esc", Vector2(1085, 57), Vector2(130, 34), _return_to_menu)
	_atlas_panel = _panel(_interface, Vector2(938, 125), Vector2(318, 352))
	_atlas_panel.name = "AtlasPanel"
	_label(_atlas_panel, "256 × 256 / NEAREST", Vector2(16, 12), Vector2(286, 22), 14, PAPER)
	var atlas := TextureRect.new()
	atlas.position = Vector2(31, 48)
	atlas.size = Vector2(256, 256)
	atlas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	atlas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(ATLAS_PATH): atlas.texture = load(ATLAS_PATH) as Texture2D
	# Packed light masks are not display transparency; show the complete RGB atlas.
	var atlas_shader := Shader.new()
	atlas_shader.code = "shader_type canvas_item; render_mode unshaded; void fragment() { COLOR = vec4(texture(TEXTURE, UV).rgb, 1.0); }"
	var atlas_material := ShaderMaterial.new()
	atlas_material.shader = atlas_shader
	atlas.material = atlas_material
	_atlas_panel.add_child(atlas)
	_label(_atlas_panel, "One atlas shared by the whole hull", Vector2(16, 318), Vector2(286, 18), 12, MUTED)
	_atlas_panel.hide()


func _resize_render() -> void:
	if ship_viewport != null:
		RenderQuality.apply_3d(ship_viewport, RenderQuality.native_resolution(self))
	if _interface != null:
		var fit := maxf(0.01, minf(size.x / LOGICAL_SIZE.x, size.y / LOGICAL_SIZE.y))
		_interface.scale = Vector2.ONE * fit
		_interface.position = (size - LOGICAL_SIZE * fit) * 0.5
	if camera != null: update_camera()
	_refresh_stats()


func set_view(preset: String) -> void:
	view_name = preset if preset in PRESETS else "three_quarter"
	_zoom = 1.0
	match view_name:
		"front":
			_yaw = 0.0
			_pitch = 0.0
		"side":
			_yaw = PI * 0.5
			_pitch = 0.0
		"rear":
			_yaw = PI
			_pitch = 0.0
		"top":
			_yaw = 0.0
			_pitch = PI * 0.499
		_:
			_yaw = 0.70
			_pitch = 0.47
	update_camera()
	for name: String in view_buttons:
		view_buttons[name].set_pressed_no_signal(name == view_name)
	_refresh_stats()


func update_camera() -> void:
	if camera == null: return
	camera.position = _focus + Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch)) * _distance
	camera.look_at(_focus, Vector3.UP)
	var projected_lo := Vector2(INF, INF)
	var projected_hi := Vector2(-INF, -INF)
	# Project the actual silhouette, rather than the empty upper corners of a
	# bounding box, so a low ship with a tall keep fills the review frame.
	for point: Vector3 in _review_points:
		var offset: Vector3 = point - _focus
		var plane := Vector2(offset.dot(camera.basis.x), offset.dot(camera.basis.y))
		projected_lo = projected_lo.min(plane)
		projected_hi = projected_hi.max(plane)
	if _review_points.is_empty():
		projected_lo = Vector2(-5, -5)
		projected_hi = Vector2(5, 5)
	var dimensions: Vector2 = projected_hi - projected_lo
	var center: Vector2 = (projected_lo + projected_hi) * 0.5
	camera.position += camera.basis.x * center.x + camera.basis.y * center.y
	var aspect := float(ship_viewport.size.x) / maxf(float(ship_viewport.size.y), 1.0)
	camera.size = maxf(6.0, maxf(dimensions.y / 0.64, dimensions.x / (aspect * 0.82))) * _zoom


func toggle_clay() -> void:
	clay_mode = not clay_mode
	for mesh_node: MeshInstance3D in mesh_instances:
		mesh_node.material_override = _clay_material if clay_mode else _saved_overrides[mesh_node.get_instance_id()]
	if _clay_button != null: _clay_button.set_pressed_no_signal(clay_mode)
	_refresh_stats()


func toggle_atlas() -> void:
	atlas_visible = not atlas_visible
	_atlas_panel.visible = atlas_visible
	_atlas_button.set_pressed_no_signal(atlas_visible)


func _refresh_stats() -> void:
	if _stats != null:
		_stats.text = "%s triangles   ·   %d material%s   ·   %d × %d atlas   ·   SHARP %d × %d" % [String.num_int64(triangle_count), material_count, "" if material_count == 1 else "s", atlas_size.x, atlas_size.y, ship_viewport.size.x, ship_viewport.size.y]
	if _view_label != null:
		_view_label.text = view_name.replace("_", " ").to_upper() + (" / CLAY" if clay_mode else " / TEXTURED")


func capture_model_png(path: String, transparent := false) -> Error:
	var status := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if status != OK: return status
	var old_transparency := ship_viewport.transparent_bg
	var old_background := _environment.background_mode
	ship_viewport.transparent_bg = transparent
	if transparent: _environment.background_mode = Environment.BG_CLEAR_COLOR
	await RenderingServer.frame_post_draw
	var image := ship_viewport.get_texture().get_image()
	var result := image.save_png(path) if image != null and not image.is_empty() else ERR_CANT_CREATE
	ship_viewport.transparent_bg = old_transparency
	_environment.background_mode = old_background
	return result


func _return_to_menu() -> void:
	if _returning or not ResourceLoader.exists(MENU_PATH): return
	var fader := get_tree().root.get_node_or_null("SceneFader")
	if fader != null and bool(fader.get("busy")): return
	_returning = true
	if fader != null and fader.has_method("change_scene"):
		fader.call("change_scene", MENU_PATH)
	else:
		get_tree().change_scene_to_file(MENU_PATH)


func _input(event: InputEvent) -> void:
	# Releasing over a button must end a drag begun over the model.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_dragging = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT: _dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.48, 2.0)
			update_camera()
	if event is InputEventMouseMotion and _dragging:
		_yaw -= event.relative.x * 0.006
		_pitch = clampf(_pitch + event.relative.y * 0.006, -1.30, 1.30)
		view_name = "orbit"
		for button: Button in view_buttons.values(): button.set_pressed_no_signal(false)
		update_camera()
		_refresh_stats()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C: toggle_clay()
			KEY_A: toggle_atlas()
			KEY_R: set_view("three_quarter")
			KEY_ESCAPE: _return_to_menu()
