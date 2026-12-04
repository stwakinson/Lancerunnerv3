extends SceneTree
var failures := 0
var capture_dir := ""
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
	run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
func click(button: Control) -> void:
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
func run() -> void:
	check(str(ProjectSettings.get_setting("application/run/main_scene")).contains("menu.tscn"), "Startup must open the new menu scene")
	var scene: Control = load("res://scenes/menu.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	while root.get_node("SceneFader").busy: await process_frame
	var world: Node3D = scene.backdrop
	check(world.battleship.visible and world.battleship.texture != null, "Real Valois billboard must load at startup")
	var cutout: Image = world.battleship.texture.get_image()
	check(cutout.get_pixel(0, 0).a < 0.1 and cutout.detect_alpha() != Image.ALPHA_NONE, "Battleship art must have actual transparent alpha")
	check(scene.space_view.size == Vector2i(1280, 720), "Background must render at native window resolution")
	check(scene.space_view.scaling_3d_scale == 1.0 and not scene.space_view.use_taa, "Source art must not receive a fullscreen upscale or temporal blur")
	check(world.traffic.size() == 26 and world.gates.size() == 8, "Menu traffic and gate population must stay bounded")
	check(world.battleship.position.z < -300.0, "Battleship is set farther back")
	check(world.camera.unproject_position(world.sun.global_position).x > world.camera.unproject_position(world.battleship.global_position).x, "Sun must be visible to the right of the battleship")
	var camera_pose: Transform3D = world.camera.transform
	var battleship_pose: Transform3D = world.battleship.transform
	var positions := []
	for ship in world.traffic: positions.append(ship.position)
	var count := world.get_child_count()
	world.advance(11.0)
	var moved := 0
	for i in positions.size():
		if not world.traffic[i].position.is_equal_approx(positions[i]): moved += 1
	check(moved > 20, "Traffic must genuinely move along its routes")
	world.advance(6000)
	check(world.traffic.size() == 26 and world.get_child_count() == count, "Background routes must loop without spawning unbounded ships")
	check(world.camera.transform.is_equal_approx(camera_pose) and world.battleship.transform.is_equal_approx(battleship_pose), "Fixed camera and billboard avoid subpixel bobbing")
	var studies: Button = scene.find_child("StudiesButton", true, false)
	if DisplayServer.get_name() == "headless": studies.pressed.emit()
	else: await click(studies)
	check(scene._studies.visible and not scene._picker.visible, "Studies service opens its own panel")
	await key(KEY_ESCAPE)
	check(not scene._studies.visible, "Escape closes studies before leaving menu")
	if DisplayServer.get_name() == "headless": scene._start_button.pressed.emit()
	else: await click(scene._start_button)
	check(scene._picker.visible and not scene._studies.visible and scene._picker.has_node("Play0") and scene._picker.has_node("Play1"), "Both legacy modes must remain available")
	check(scene._primary.focus_mode == Control.FOCUS_NONE, "Modal panels must exclude background actions from keyboard focus")
	var elapsed: float = world.elapsed
	await create_timer(0.1).timeout
	check(world.elapsed > elapsed, "Scenery keeps moving while choosing a mode")
	await key(KEY_ESCAPE)
	check(not scene._picker.visible, "Escape closes skirmish modes")
	for dimensions in [Vector2i(1280, 720), Vector2i(800, 600), Vector2i(1920, 1080)]:
		scene.size = Vector2(dimensions)
		scene._resize_ui()
		var button_rect: Rect2 = scene._primary.get_global_rect()
		check(button_rect.position.x >= 0 and button_rect.end.x <= dimensions.x and button_rect.end.y <= dimensions.y, "Primary action must remain within window")
	scene.size = Vector2(1280, 720)
	scene._resize_ui()
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(capture_dir)
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture_dir.path_join("artois-main-menu.png")) == OK, "Menu capture saves")
		var interface: Control = scene._ui
		interface.hide()
		await RenderingServer.frame_post_draw
		check(scene.space_view.get_texture().get_image().save_png(capture_dir.path_join("artois-orbital-vista.png")) == OK, "Vista capture saves")
		interface.show()
	if DisplayServer.get_name() == "headless": scene._primary.pressed.emit()
	else: await click(scene._primary)
	await process_frame
	while root.get_node("SceneFader").busy: await process_frame
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/artois.tscn", "Primary menu action must launch Artois")
	print("ARTOIS CINEMATIC MENU: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
