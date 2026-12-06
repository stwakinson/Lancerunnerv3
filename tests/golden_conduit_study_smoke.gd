extends SceneTree
## Real UI, deterministic motion, stable render resources, and optional captures.

var failures: int = 0
var capture_dir: String = ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func geometry_snapshot(world: Node) -> Dictionary:
	var result: Dictionary = {}
	for child: Node in world.find_children("*", "GeometryInstance3D", true, false):
		if child is MeshInstance3D:
			var mesh: Mesh = (child as MeshInstance3D).mesh
			result[child.get_instance_id()] = mesh.get_instance_id() if mesh != null else 0
		elif child is MultiMeshInstance3D:
			var multimesh: MultiMesh = (child as MultiMeshInstance3D).multimesh
			result[child.get_instance_id()] = multimesh.get_instance_id() if multimesh != null else 0
	return result


func click(button: Button, held_frames: int = 2) -> void:
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.position = point
	down.global_position = point
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down, true)
	for frame: int in range(held_frames):
		await process_frame
	var up: InputEventMouseButton = down.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)
	await process_frame


func key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	await process_frame


func capture(scene: Control, filename: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(image.save_png(capture_dir.path_join(filename)) == OK, "Actual study capture must save")
	check(scene.source_view.size == Vector2i(1280, 720), "Review captures must use a real 1280x720 render target")


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var packed: PackedScene = load("res://scenes/studies/golden_conduit_study.tscn") as PackedScene
	var scene: Control = packed.instantiate() as Control
	root.add_child(scene)
	current_scene = scene
	scene.set_process(false)
	scene.toggle_pause()
	while root.get_node("SceneFader").get("busy"):
		await process_frame
	var world: Node3D = scene.world
	check(world.conduits.size() == 2 and world.traffic.size() == 6 and world.gates.size() == 6,
		"Study must construct exactly two lanes, six traffic ships and six gates")
	check(world.hero.get_node("Hull") is MeshInstance3D and world.hero.get("triangle_count") > 2000,
		"Hero must be the actual native medieval Warden")
	check(scene.source_view.size == Vector2i(1280, 720) and scene.source_view.msaa_3d == Viewport.MSAA_2X,
		"Study starts at physical native resolution with geometry MSAA")
	check(not scene.source_view.use_taa and is_equal_approx(scene.source_view.scaling_3d_scale, 1.0),
		"Study must not apply a second pixel grid or temporal upscale")
	var geometry: Dictionary = geometry_snapshot(world)
	var child_count: int = world.get_child_count()
	for style_name: String in ["braid", "cathedral", "hybrid"]:
		await click(scene.style_buttons[style_name])
		check(world.style == style_name and scene.style_buttons[style_name].button_pressed,
			"Held and released style buttons must change the real conduit material")
		world.set_view("overview")
		check(geometry_snapshot(world) == geometry, "Style switching must reuse the actual meshes and instance buffers")
		await capture(scene, "golden-conduit-%s-overview.png" % style_name)
	for view_name: String in ["approach", "ride", "breakout"]:
		await click(scene.view_buttons[view_name])
		check(world.view_name == view_name and world.camera.current,
			"View controls must select the actual study camera pose")
		await capture(scene, "golden-conduit-hybrid-%s.png" % view_name)
	world.set_view("ride")
	var before: float = world.elapsed
	scene._process(0.5)
	check(world.elapsed == before, "Pause freezes route motion and all shader clocks")
	await key(KEY_SPACE)
	check(not scene.paused, "Space must continue the study")
	scene._process(0.25)
	check(is_equal_approx(world.elapsed, before + 0.25), "Unpaused study advances analytical motion")
	await key(KEY_SPACE)
	check(scene.paused, "Space must pause the study again")
	for clock: float in [0.0, 3.62, 24.0, 10000.0]:
		world.set_time(clock)
		check(world.hero.position.is_finite() and world.camera.position.is_finite(), "Hero and camera must remain finite through route loops")
		for vessel: Node3D in world.traffic:
			check(vessel.position.is_finite() and vessel.position.length() < 1000.0, "Analytical traffic must remain bounded to its short route")
		check(world.get_child_count() == child_count and geometry_snapshot(world) == geometry,
			"Long study time must not spawn actors or rebuild conduit geometry")
	for dimensions: Vector2i in [Vector2i(1600, 900), Vector2i(800, 600)]:
		root.size = dimensions
		await process_frame
		check(scene.source_view.size == dimensions, "Physical window resize must resize the native study target")
		for button: Button in scene.style_buttons.values():
			var bounds: Rect2 = button.get_global_rect()
			check(bounds.position.x >= 0 and bounds.end.x <= scene.size.x and bounds.end.y <= scene.size.y,
				"Responsive style controls must remain on screen")
	root.size = Vector2i(1280, 720)
	await process_frame
	await key(KEY_R)
	check(world.style == "hybrid" and world.view_name == "overview" and not scene.paused
		and is_equal_approx(world.elapsed, 3.62), "Reset restores the opening composition and clock")
	scene.paused = true
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frozen: PackedByteArray = scene.source_view.get_texture().get_image().get_data()
		for frame: int in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		check(frozen == scene.source_view.get_texture().get_image().get_data(), "Paused rendered conduit must remain visually still")
	await key(KEY_ESCAPE)
	while current_scene == scene or root.get_node("SceneFader").get("busy"):
		await process_frame
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn",
		"Escape must return through SceneFader to the actual main menu")
	print("GOLDEN CONDUIT STUDY: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
