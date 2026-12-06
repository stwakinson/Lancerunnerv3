extends Control
## Startup menu over an isolated living Artois vista. No player/save-world simulation.
const RenderQuality = preload("res://scripts/core/render_quality.gd")
const Backdrop = preload("res://scripts/menu/artois_menu_backdrop.gd")
const GAME_SCENE := "res://scenes/loading.tscn"
const INK := Color("0a1421")
const PAPER := Color("e8e0cf")
const GOLD := Color("dab579")
const MUTED := Color("a3b7c1")
var backdrop: Node3D
var space_view: SubViewport
var _ui: Control
var _picker: Control
var _studies: Control
var _start_button: Button
var _launching := false
var _primary: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	space_view = SubViewport.new()
	space_view.name = "ArtoisMenuViewport"
	RenderQuality.apply_3d(space_view, RenderQuality.native_resolution(self))
	space_view.own_world_3d = true
	space_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(space_view)
	backdrop = Backdrop.new()
	space_view.add_child(backdrop)
	var image := TextureRect.new()
	image.name = "ArtoisVista"
	image.texture = space_view.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade_material := ShaderMaterial.new()
	shade_material.shader = preload("res://shaders/menu/menu_shade.gdshader")
	shade.material = shade_material
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui = Control.new()
	_ui.name = "MenuInterface"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.size = Vector2(1280, 720)
	_build_home()
	_build_picker()
	_build_studies()
	get_window().size_changed.connect(_resize_ui)
	resized.connect(_resize_ui)
	_resize_ui()

func _resize_ui() -> void:
	if space_view != null: RenderQuality.apply_3d(space_view, RenderQuality.native_resolution(self))
	var factor := minf(size.x / 1280.0, size.y / 720.0)
	_ui.scale = Vector2.ONE * factor
	_ui.position = (size - Vector2(1280, 720) * factor) * 0.5

func _label(parent: Control, text: String, at: Vector2, dimensions: Vector2, font_size: int, colour := PAPER) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.size = dimensions
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiStyle.font(false))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, at: Vector2, dimensions: Vector2, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.position = at
	button.size = dimensions
	button.add_theme_font_override("font", UiStyle.font(true))
	button.add_theme_font_size_override("font_size", 15)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.035, 0.075, 0.11, 0.88 if state == "normal" else 0.98)
		style.border_color = GOLD if primary or state != "normal" else Color("47616e")
		style.set_border_width_all(1)
		style.content_margin_left = 15
		style.content_margin_right = 15
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", GOLD if primary else PAPER)
	button.add_theme_color_override("font_hover_color", Color("fff1d4"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _build_home() -> void:
	_label(_ui, "1415  /  THE ROAD TO AGINCOURT", Vector2(48, 101), Vector2(370, 22), 12, GOLD)
	var title := _label(_ui, "LANCERUNNER", Vector2(45, 136), Vector2(420, 65), 44)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Liberation Serif", "serif"])
	title.add_theme_font_override("font", serif)
	_label(_ui, "ARTOIS / A BORDERLAND AT WAR", Vector2(48, 209), Vector2(380, 24), 13, MUTED)
	var rule := ColorRect.new()
	rule.color = GOLD
	rule.position = Vector2(48, 251)
	rule.size = Vector2(68, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(rule)
	_primary = _button(_ui, "ARTOIS SYSTEM  /  EXPLORE", Vector2(48, 292), Vector2(350, 54), _open_scene.bind("res://scenes/artois.tscn"), true)
	_primary.name = "ArtoisSystemButton"
	_start_button = _button(_ui, "SKIRMISH MODES", Vector2(48, 361), Vector2(350, 46), _show_picker.bind(true))
	_start_button.name = "SkirmishModesButton"
	var studies := _button(_ui, "MODEL & VISUAL STUDIES", Vector2(48, 419), Vector2(350, 46), _show_studies.bind(true))
	studies.name = "StudiesButton"
	var quit_button := _button(_ui, "QUIT", Vector2(48, 486), Vector2(118, 36), func() -> void: get_tree().quit())
	quit_button.name = "QuitButton"
	_label(_ui, "ARTOIS / PLANETARY APPROACH", Vector2(48, 656), Vector2(440, 22), 12, MUTED)
	var ship_label := _label(_ui, "MONTJOIE / VALOIS BATTLESHIP", Vector2(887, 656), Vector2(345, 22), 12, MUTED)
	ship_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _modal(title: String) -> Control:
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.size = Vector2(1280, 720)
	_ui.add_child(panel)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.03, 0.05, 0.95)
	dim.size = panel.size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(dim)
	_label(panel, title, Vector2(240, 105), Vector2(800, 50), 31, GOLD)
	panel.hide()
	return panel

func _build_picker() -> void:
	_picker = _modal("SKIRMISH / CHOOSE YOUR MISSION")
	for i in 2:
		var x := 240.0 + i * 420
		var infinite := i == 0
		_label(_picker, "INFINITE" if infinite else "CLASSIC", Vector2(x, 220), Vector2(380, 40), 26)
		var text := "Survive successive enemy forces. The fighting grows harder as you hold out." if infinite else "Defeat a fixed force of fighters and ground robots. Destroyed units stay destroyed."
		var description := _label(_picker, text, Vector2(x, 285), Vector2(360, 130), 18, MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var mode: GameMode.Mode = GameMode.Mode.INFINITE if infinite else GameMode.Mode.CLASSIC
		var play := _button(_picker, "PLAY INFINITE" if infinite else "PLAY CLASSIC", Vector2(x, 435), Vector2(360, 48), _start_mission.bind(mode), true)
		play.name = "Play%d" % i
	_button(_picker, "BACK / ESC", Vector2(240, 547), Vector2(180, 42), _show_picker.bind(false))

func _build_studies() -> void:
	_studies = _modal("ARTOIS / MODEL & VISUAL STUDIES")
	var entries := [
		["GOLDEN CONDUIT / LIGHT STUDY", "GoldenConduitStudyButton", "res://scenes/studies/golden_conduit_study.tscn"],
		["ARTOIS  /  VISUAL BENCHMARK", "BenchmarkButton", "res://scenes/benchmark/artois_visual.tscn"],
		["WARDEN / BLENDER MODEL", "WardenBlenderPreviewButton", "res://scenes/ships/warden_blender_preview.tscn"],
		["PILGRIM / MODEL PREVIEW", "PilgrimPreviewButton", "res://scenes/ships/pilgrim_preview.tscn"],
		["WARDEN / PIXEL MODEL", "WardenPixelPreviewButton", "res://scenes/ships/warden_pixel_preview.tscn"]]
	for i in entries.size():
		var entry: Array = entries[i]
		var button := _button(_studies, entry[0], Vector2(240, 218 + i * 71), Vector2(550, 52), _open_scene.bind(entry[2]))
		button.name = entry[1]
	_button(_studies, "BACK / ESC", Vector2(240, 629), Vector2(180, 42), _show_studies.bind(false))

func _show_picker(on: bool) -> void:
	if _launching or SceneFader.busy: return
	_studies.hide()
	_picker.visible = on
	_set_home_focus(not on)
	if on: (_picker.get_node("Play0") as Button).grab_focus()
	else: _start_button.grab_focus()

func _show_studies(on: bool) -> void:
	if _launching or SceneFader.busy: return
	_picker.hide()
	_studies.visible = on
	_set_home_focus(not on)
	if on: (_studies.get_node("GoldenConduitStudyButton") as Button).grab_focus()
	else: _primary.grab_focus()

func _set_home_focus(enabled: bool) -> void:
	for child in _ui.get_children():
		if child is Button: child.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

func _open_scene(path: String) -> void:
	if _launching or SceneFader.busy: return
	_launching = true
	SceneFader.change_scene(path)

func _start_mission(mode: GameMode.Mode) -> void:
	if _launching or SceneFader.busy: return
	GameMode.current = mode
	_open_scene(GAME_SCENE)

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or _launching or SceneFader.busy: return
	if event.physical_keycode == KEY_ESCAPE:
		if _picker.visible: _show_picker(false)
		elif _studies.visible: _show_studies(false)
	elif event.physical_keycode == KEY_ENTER and not (_picker.visible or _studies.visible):
		_open_scene("res://scenes/artois.tscn")
