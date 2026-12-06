extends SceneTree
## The new study must be reachable through the real menu and return safely.
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func click(button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
		await process_frame
		return
	var at := root.get_final_transform() * (button.get_global_transform_with_canvas() * (button.size * 0.5))
	Input.warp_mouse(at)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for frame in 3: await process_frame
func fade_finished() -> void:
	await process_frame
	while root.get_node("SceneFader").busy: await process_frame
func run() -> void:
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	await fade_finished()
	await click(menu.find_child("StudiesButton", true, false))
	var entry: Button = menu.find_child("GoldenConduitStudyButton", true, false)
	check(entry != null and entry.is_visible_in_tree(), "Model and Visual Studies must expose the conduit study")
	if entry == null:
		quit(1)
		return
	await click(entry)
	await fade_finished()
	check(current_scene.scene_file_path == "res://scenes/studies/golden_conduit_study.tscn", "Real menu button must launch the native conduit study")
	check(current_scene.world.apertures.size() == 2, "The study must show one curved entrance for each direction")
	await click(current_scene.style_buttons["cathedral"])
	check(current_scene.world.style == "cathedral", "The launched study must respond to style selection")
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_ESCAPE
		event.keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await fade_finished()
	check(current_scene.scene_file_path == "res://scenes/menu.tscn", "Escape returns from the study to the normal main menu")
	current_scene.queue_free()
	current_scene = null
	await process_frame
	print("GOLDEN CONDUIT MENU ROUTE: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
