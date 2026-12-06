extends Control
## A self-contained material and motion study; no game or save state is used.

const StudyWorld = preload("res://scripts/studies/golden_conduit_study_world.gd")
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const MENU_SCENE: String = "res://scenes/menu.tscn"
const LOGICAL_SIZE: Vector2 = Vector2(1280.0, 720.0)
const START_TIME: float = 3.62
const STYLES: Array[String] = ["braid", "cathedral", "hybrid"]
const VIEWS: Array[String] = ["overview", "approach", "ride", "breakout"]
const VIEW_HINTS: Dictionary[String, String] = {
	"overview": "The paired routes, drawn together as one continuous golden form.",
	"approach": "A curved golden threshold gathers the braid into the entrance gate.",
	"ride": "Follow the moving strands along the length of the conduit.",
	"breakout": "A passing ship leaves the ribbon and returns to open space.",
}
const PAPER: Color = Color("e0e5e7")
const MUTED: Color = Color("95a7ba")
const GOLD: Color = Color("d6b675")
const INK: Color = Color("0c1324")

var world: Node3D
var source_view: SubViewport
var paused: bool = false
var style_buttons: Dictionary[String, Button] = {}
var view_buttons: Dictionary[String, Button] = {}

var _interface: Control
var _image: TextureRect
var _hint: Label
var _stats: Label
var _view_title: Label
var _pause_button: Button
var _regular_font: Font
var _semibold_font: Font
var _style_name: String = "hybrid"
var _view_name: String = "overview"
var _returning: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_regular_font = _make_font(400)
	_semibold_font = _make_font(600)
	_build_viewport()
	_build_interface()
	resized.connect(_resize_render)
	get_window().size_changed.connect(_resize_render)
	_resize_render()
	reset_study()


func _build_viewport() -> void:
	source_view = SubViewport.new()
	source_view.name = "ConduitViewport"
	source_view.own_world_3d = true
	source_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	RenderQuality.apply_3d(source_view, RenderQuality.native_resolution(self))
	add_child(source_view)
	world = StudyWorld.new()
	world.name = "GoldenConduitWorld"
	source_view.add_child(world)
	_image = TextureRect.new()
	_image.name = "ConduitImage"
	_image.texture = source_view.get_texture()
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_image)
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _make_font(weight: int) -> SystemFont:
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["DejaVu Sans", "Liberation Sans", "sans-serif"])
	font.font_weight = weight
	return font


func _panel(parent: Control, at: Vector2, dimensions: Vector2) -> Panel:
	var panel: Panel = Panel.new()
	panel.position = at
	panel.size = dimensions
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.88)
	style.border_color = Color("3b465e")
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	style.shadow_size = 9
	style.shadow_offset = Vector2(0.0, 3.0)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _label(parent: Control, text: String, at: Vector2, dimensions: Vector2, font_size: int, colour: Color, bold: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.size = dimensions
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _semibold_font if bold else _regular_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _button(parent: Control, caption: String, at: Vector2, dimensions: Vector2, action: Callable, selectable: bool = false) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.position = at
	button.size = dimensions
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.toggle_mode = selectable
	button.add_theme_font_override("font", _semibold_font)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", MUTED)
	button.add_theme_color_override("font_hover_color", PAPER)
	button.add_theme_color_override("font_pressed_color", Color("f1d79b"))
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color("151f35")
	normal.border_color = Color("3d4b65")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("25324a")
	hover.border_color = Color("78849b")
	var selected: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	selected.bg_color = Color("38342e")
	selected.border_color = Color("b59760")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_interface() -> void:
	_interface = Control.new()
	_interface.name = "StudyInterface"
	_interface.size = LOGICAL_SIZE
	_interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_interface)
	var header: Panel = _panel(_interface, Vector2(20.0, 18.0), Vector2(1240.0, 58.0))
	header.name = "StudyHeader"
	_label(header, "LANCERUNNER / GOLDEN CONDUIT", Vector2(18.0, 10.0), Vector2(620.0, 24.0), 16, PAPER, true)
	_label(header, "ARTOIS  /  LIGHT, BRAID & MOTION", Vector2(19.0, 34.0), Vector2(600.0, 16.0), 10, MUTED)
	_label(header, "FORM", Vector2(790.0, 23.0), Vector2(52.0, 16.0), 10, GOLD, true)
	for index: int in STYLES.size():
		var style_name: String = STYLES[index]
		var button: Button = _button(header, style_name.capitalize(), Vector2(850.0 + float(index) * 120.0, 13.0), Vector2(112.0, 32.0), set_style.bind(style_name), true)
		button.name = style_name.capitalize()
		style_buttons[style_name] = button
	for index: int in VIEWS.size():
		var view_name: String = VIEWS[index]
		var button: Button = _button(_interface, view_name.capitalize(), Vector2(20.0 + float(index) * 112.0, 90.0), Vector2(104.0, 30.0), set_view.bind(view_name), true)
		button.name = view_name.capitalize()
		view_buttons[view_name] = button
	var caption: Panel = _panel(_interface, Vector2(20.0, 622.0), Vector2(754.0, 78.0))
	caption.name = "ViewCaption"
	_view_title = _label(caption, "OVERVIEW", Vector2(16.0, 10.0), Vector2(600.0, 18.0), 11, GOLD, true)
	_hint = _label(caption, "", Vector2(16.0, 31.0), Vector2(722.0, 20.0), 12, PAPER)
	_stats = _label(caption, "", Vector2(16.0, 56.0), Vector2(722.0, 16.0), 10, MUTED)
	_label(_interface, "SPACE  PAUSE     R  RESET     ESC  MENU", Vector2(861.0, 625.0), Vector2(396.0, 18.0), 10, MUTED)
	_pause_button = _button(_interface, "Pause", Vector2(972.0, 660.0), Vector2(92.0, 32.0), toggle_pause, true)
	_pause_button.name = "Pause"
	_pause_button.tooltip_text = "Space · Pause or continue the study"
	var reset_button: Button = _button(_interface, "Reset", Vector2(1072.0, 660.0), Vector2(84.0, 32.0), reset_study)
	reset_button.name = "Reset"
	reset_button.tooltip_text = "R · Return to the opening composition"
	var menu_button: Button = _button(_interface, "Menu", Vector2(1164.0, 660.0), Vector2(96.0, 32.0), _return_to_menu)
	menu_button.name = "Menu"
	menu_button.tooltip_text = "Esc · Return to the main menu"


func _resize_render() -> void:
	if source_view != null:
		RenderQuality.apply_3d(source_view, RenderQuality.native_resolution(self))
	if _interface == null:
		return
	var fit: float = minf(size.x / LOGICAL_SIZE.x, size.y / LOGICAL_SIZE.y)
	fit = maxf(fit, 0.01)
	_interface.scale = Vector2.ONE * fit
	_interface.position = (size - LOGICAL_SIZE * fit) * 0.5


func set_style(style_name: String) -> void:
	var canonical: String = style_name.to_lower()
	if canonical not in STYLES:
		return
	_style_name = canonical
	if world != null:
		world.call("set_style", canonical)
	_refresh_interface()


func set_view(view_name: String) -> void:
	var canonical: String = view_name.to_lower()
	if canonical not in VIEWS:
		return
	_view_name = canonical
	if world != null:
		world.call("set_view", canonical)
	_refresh_interface()


func toggle_pause() -> void:
	paused = not paused
	_refresh_interface()


func reset_study() -> void:
	paused = false
	set_style("hybrid")
	set_view("overview")
	if world != null:
		world.call("set_time", START_TIME)
	_refresh_interface()


func _refresh_interface() -> void:
	for style_name: String in style_buttons:
		style_buttons[style_name].set_pressed_no_signal(style_name == _style_name)
	for view_name: String in view_buttons:
		view_buttons[view_name].set_pressed_no_signal(view_name == _view_name)
	if _pause_button != null:
		_pause_button.set_pressed_no_signal(paused)
		_pause_button.text = "Continue" if paused else "Pause"
	if _view_title != null:
		_view_title.text = _view_name.to_upper() + (" / PAUSED" if paused else "")
	if _hint != null:
		_hint.text = VIEW_HINTS[_view_name]
	if _stats != null and world != null:
		_stats.text = _route_stats()


func _route_stats() -> String:
	if world.has_method("study_stats"):
		return String(world.call("study_stats"))
	var details: Array[String] = ["SHARP"]
	var conduit_list: Variant = world.get("conduits")
	if conduit_list is Array:
		details.append("%d CONDUITS" % (conduit_list as Array).size())
	var length_m: float = float(world.get("route_length_m"))
	if length_m > 0.0:
		details.append("%.1f km ROUTE" % (length_m / 1000.0) if length_m >= 1000.0 else "%d m ROUTE" % roundi(length_m))
	var separation_m: float = float(world.get("lane_separation_m"))
	if separation_m > 0.0:
		details.append("%d m LANE SPACING" % roundi(separation_m))
	var traffic_list: Variant = world.get("traffic")
	var ship_count: int = 0
	if traffic_list is Array:
		ship_count = (traffic_list as Array).size()
	var hero: Node3D = world.get("hero") as Node3D
	if is_instance_valid(hero):
		ship_count += 1
	details.append("%d SHIPS" % ship_count)
	return "   ·   ".join(details)


func _process(delta: float) -> void:
	if not paused and not _returning and world != null:
		world.call("advance", delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_R:
			reset_study()
		KEY_ESCAPE:
			_return_to_menu()
		_:
			return
	get_viewport().set_input_as_handled()


func _return_to_menu() -> void:
	if _returning or not ResourceLoader.exists(MENU_SCENE):
		return
	var fader: Node = get_tree().root.get_node_or_null("SceneFader")
	if fader != null and bool(fader.get("busy")):
		return
	_returning = true
	if fader != null and fader.has_method("change_scene"):
		fader.call("change_scene", MENU_SCENE)
	else:
		get_tree().change_scene_to_file(MENU_SCENE)
