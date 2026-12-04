extends Control
## Native Godot model viewer. Run scenes/ships/warden_pixel_preview.tscn.

const SHIP_MODEL = preload("res://scripts/ships/warden_pixel_ship.gd")
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const DEFAULT_PIXEL_SIZE := Vector2i(480, 270)
const SMALL_PIXEL_SIZE := Vector2i(320, 180)
const FOCUS := Vector3(0.0, 1.0, 0.0)
const DEFAULT_POSITION := Vector3(30.0, 22.0, -34.0)
const INK := Color("101b2b")
const PAPER := Color("e5e5d4")
const MUTED := Color("9eafba")
const ACCENT := Color("d8ad61")

var model: Node3D
var camera: Camera3D
var ship_viewport: SubViewport
var world: Node3D
var pixel_size: Vector2i = Vector2i.ZERO
var sharp_mode: bool = true
var view_name: String = "three_quarter"

var _environment: Environment
var _image: TextureRect
var _stats: Label
var _pixel_button: Button
var _clay_button: Button
var _view_buttons: Dictionary[String, Button] = {}
var _hull: MeshInstance3D
var _original_material: Material
var _clay_material: StandardMaterial3D
var _clay: bool = false
var _dragging: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _distance: float = 1.0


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
	ship_viewport.name = "ShipViewport"
	pixel_size = RenderQuality.native_resolution(self)
	RenderQuality.apply_3d(ship_viewport, pixel_size)
	ship_viewport.own_world_3d = true
	ship_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(ship_viewport)
	world = Node3D.new()
	world.name = "World"
	ship_viewport.add_child(world)

	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = INK
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("d4dbe0")
	_environment.ambient_light_energy = 0.48
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = _environment
	world.add_child(world_environment)
	_add_light("WarmKey", Vector3(-18.0, 26.0, -28.0), Color("ffe1b3"), 0.95)
	_add_light("CoolFill", Vector3(24.0, 12.0, 10.0), Color("b0d3ed"), 0.34)
	_add_light("WarmRim", Vector3(-18.0, 10.0, 24.0), Color("e6b06f"), 0.42)

	model = SHIP_MODEL.new()
	model.name = "Warden"
	world.add_child(model)
	_hull = model.get_node_or_null("Hull") as MeshInstance3D
	if _hull != null:
		_original_material = _hull.material_override
		_set_nearest(_original_material)
		if _hull.mesh != null:
			for surface_index: int in range(_hull.mesh.get_surface_count()):
				_set_nearest(_hull.mesh.surface_get_material(surface_index))
	_clay_material = StandardMaterial3D.new()
	_clay_material.albedo_color = Color("b5b5a6")
	_clay_material.roughness = 0.95
	_clay_material.metallic_specular = 0.0
	_clay_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 29.0
	camera.near = 0.1
	camera.far = 250.0
	camera.current = true
	world.add_child(camera)
	_distance = (DEFAULT_POSITION - FOCUS).length()

	_image = TextureRect.new()
	_image.name = "PixelRender"
	_image.texture = ship_viewport.get_texture()
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_image)
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.name = "Letterbox"
	background.color = INK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background, 0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _set_nearest(surface_material: Material) -> void:
	if surface_material is BaseMaterial3D:
		(surface_material as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


func _add_light(light_name: String, at: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.name = light_name
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = false
	world.add_child(light)
	light.position = at
	light.look_at(FOCUS, Vector3.UP)


func _build_ui() -> void:
	var header_margin := MarginContainer.new()
	header_margin.name = "Header"
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header_margin)
	header_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header_margin.offset_left = 32.0
	header_margin.offset_top = 26.0
	header_margin.offset_right = -32.0
	var heading := VBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 7)
	header_margin.add_child(heading)
	var title := Label.new()
	title.text = "WARDEN / GODOT PIXEL MODEL"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", PAPER)
	heading.add_child(title)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 15)
	_stats.add_theme_color_override("font_color", MUTED)
	heading.add_child(_stats)

	var footer := MarginContainer.new()
	footer.name = "Controls"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = 32.0
	footer.offset_right = -32.0
	footer.offset_top = -110.0
	footer.offset_bottom = -24.0
	var footer_stack := VBoxContainer.new()
	footer_stack.add_theme_constant_override("separation", 12)
	footer_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(footer_stack)
	var hint := Label.new()
	hint.text = "LMB drag: orbit   ·   Wheel: zoom   ·   P: render size   ·   C: clay   ·   Esc: menu"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", MUTED)
	footer_stack.add_child(hint)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 9)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_stack.add_child(buttons)
	_add_view_button(buttons, "Front", "front")
	_add_view_button(buttons, "Side", "side")
	_add_view_button(buttons, "Rear", "rear")
	_add_view_button(buttons, "3/4", "three_quarter")
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 18.0
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_child(spacer)
	_pixel_button = _button("SHARP [P]")
	_pixel_button.pressed.connect(toggle_pixel_resolution)
	buttons.add_child(_pixel_button)
	_clay_button = _button("Clay [C]")
	_clay_button.toggle_mode = true
	_clay_button.pressed.connect(toggle_clay)
	buttons.add_child(_clay_button)


func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(94.0, 38.0)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", PAPER)
	button.add_theme_color_override("font_pressed_color", ACCENT)
	button.focus_mode = Control.FOCUS_NONE
	return button


func _add_view_button(parent: HBoxContainer, caption: String, preset: String) -> void:
	var button: Button = _button(caption)
	button.toggle_mode = true
	button.pressed.connect(set_view.bind(preset))
	parent.add_child(button)
	_view_buttons[preset] = button


func set_view(preset: String) -> void:
	view_name = preset
	match preset:
		"front":
			_yaw = 0.0
			_pitch = 0.0
		"side":
			_yaw = PI / 2.0
			_pitch = 0.0
		"rear":
			_yaw = PI
			_pitch = 0.0
		_:
			view_name = "three_quarter"
			var offset: Vector3 = DEFAULT_POSITION - FOCUS
			_yaw = atan2(offset.x, -offset.z)
			_pitch = asin(offset.y / offset.length())
	camera.size = 29.0
	update_camera()
	for preset_name: String in _view_buttons:
		_view_buttons[preset_name].set_pressed_no_signal(preset_name == view_name)


func update_camera() -> void:
	camera.position = FOCUS + Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch)) * _distance
	camera.look_at(FOCUS, Vector3.UP)


func set_pixel_resolution(resolution: Vector2i) -> void:
	if resolution != DEFAULT_PIXEL_SIZE and resolution != SMALL_PIXEL_SIZE:
		return
	sharp_mode = false
	pixel_size = resolution
	_resize_render()


func set_native_resolution() -> void:
	sharp_mode = true
	_resize_render()


func _resize_render() -> void:
	if sharp_mode:
		pixel_size = RenderQuality.native_resolution(self)
	RenderQuality.apply_3d(ship_viewport, pixel_size)
	if not sharp_mode:
		ship_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pixel_button.text = "SHARP [P]" if sharp_mode else "%d × %d [P]" % [pixel_size.x, pixel_size.y]
	_refresh_stats()


func toggle_pixel_resolution() -> void:
	if sharp_mode:
		set_pixel_resolution(DEFAULT_PIXEL_SIZE)
	elif pixel_size == DEFAULT_PIXEL_SIZE:
		set_pixel_resolution(SMALL_PIXEL_SIZE)
	else:
		set_native_resolution()


func toggle_clay() -> void:
	_clay = not _clay
	if _hull != null:
		_hull.material_override = _clay_material if _clay else _original_material
	_clay_button.set_pressed_no_signal(_clay)
	_refresh_stats()


func _refresh_stats() -> void:
	var triangles: int = int(model.get("triangle_count"))
	_stats.text = "%s tris   /   1 atlas · 256 × 256   /   %s · %d × %d   /   %s" % [
		String.num_int64(triangles), "SHARP" if sharp_mode else "PIXEL", pixel_size.x, pixel_size.y, "CLAY" if _clay else "TEXTURED"]


func capture_model_png(path: String, transparent: bool = true) -> Error:
	## Captures only the native 3D viewport at its current pixel resolution.
	var directory_error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if directory_error != OK: return directory_error
	var old_transparency: bool = ship_viewport.transparent_bg
	var old_background: int = _environment.background_mode
	ship_viewport.transparent_bg = transparent
	if transparent:
		_environment.background_mode = Environment.BG_CLEAR_COLOR
	await RenderingServer.frame_post_draw
	var image: Image = ship_viewport.get_texture().get_image()
	var result: Error = ERR_CANT_CREATE
	if image != null and not image.is_empty():
		result = image.save_png(path)
	ship_viewport.transparent_bg = old_transparency
	_environment.background_mode = old_background as Environment.BGMode
	return result


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mouse_button.pressed
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.size = maxf(18.0, camera.size - 1.5)
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.size = minf(45.0, camera.size + 1.5)
	if event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * 0.006
		_pitch = clampf(_pitch + motion.relative.y * 0.006, -1.15, 1.15)
		view_name = "orbit"
		for button: Button in _view_buttons.values():
			button.set_pressed_no_signal(false)
		update_camera()
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			match key.physical_keycode:
				KEY_P:
					toggle_pixel_resolution()
				KEY_C:
					toggle_clay()
				KEY_ESCAPE:
					if ResourceLoader.exists("res://scenes/menu.tscn"):
						get_tree().change_scene_to_file("res://scenes/menu.tscn")
					else:
						get_tree().quit()


func _input(event: InputEvent) -> void:
	# A release over a UI button must also finish an orbit started over the ship.
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and not mouse_button.pressed:
			_dragging = false
