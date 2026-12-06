extends SceneTree
## Production-route visual contract: the new light must follow the existing lanes
## without changing travel physics or rebuilding render resources on a frame.
var failures: int = 0
var capture_dir: String = ""

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="): capture_dir = argument.trim_prefix("--capture-dir=")
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func remember_material(material: Material, identities: Dictionary) -> void:
	if material == null: return
	identities[material.get_instance_id()] = true
	if material is ShaderMaterial:
		var shader: Shader = (material as ShaderMaterial).shader
		if shader != null: identities[shader.get_instance_id()] = true

func remember_mesh(mesh: Mesh, identities: Dictionary) -> void:
	if mesh == null: return
	identities[mesh.get_instance_id()] = true
	for surface: int in range(mesh.get_surface_count()):
		remember_material(mesh.surface_get_material(surface), identities)

func record_visuals(node: Node, identities: Dictionary, buffers: Dictionary) -> void:
	identities[node.get_instance_id()] = true
	if node is MeshInstance3D:
		var visual := node as MeshInstance3D
		remember_mesh(visual.mesh, identities)
		remember_material(visual.material_override, identities)
		for surface: int in range(visual.mesh.get_surface_count() if visual.mesh != null else 0):
			remember_material(visual.get_surface_override_material(surface), identities)
	elif node is MultiMeshInstance3D:
		var visual := node as MultiMeshInstance3D
		var mesh: MultiMesh = visual.multimesh
		if mesh != null:
			identities[mesh.get_instance_id()] = true
			remember_mesh(mesh.mesh, identities)
			buffers[mesh.get_instance_id()] = mesh.buffer.duplicate()
		remember_material(visual.material_override, identities)
	for child: Node in node.get_children(): record_visuals(child, identities, buffers)

func snapshot(conduits: Array[Node3D]) -> Dictionary:
	var identities := {}
	var buffers := {}
	for conduit: Node3D in conduits: record_visuals(conduit, identities, buffers)
	return {"identities": identities, "buffers": buffers}

func run() -> void:
	var began: int = Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/artois.tscn") as PackedScene
	var scene: Control = packed.instantiate() as Control
	root.add_child(scene)
	current_scene = scene
	scene.set_process(false)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var setup_us: int = Time.get_ticks_usec() - began
	while root.get_node("SceneFader").busy: await process_frame
	var world: ArtoisSpace = scene.space_world as ArtoisSpace
	var highway: ArtoisHighways = world.highways
	check(highway.routes.size() == 9 and highway.gates.size() == 36 and highway.conduits.size() == 18,
		"The actual system must retain nine paired routes and thirty-six gate rings")
	check(highway.visual_style == "hybrid", "Production routes start with the combined braid/cathedral style")
	var before: Dictionary = snapshot(highway.conduits)
	check(not (before.buffers as Dictionary).is_empty(), "The actual network must contain GPU-instanced glitter")
	var ship_position: Vector3 = world.ship.position
	var ship_velocity: Vector3 = world.velocity
	var active_route: int = highway.active_route
	for clock: float in [0.0, 2.75, 71.0]:
		highway._time = clock
		highway.tick(0.0)
		for index: int in range(highway.routes.size()):
			var route: Dictionary = highway.routes[index]
			for lane: int in range(2):
				var sign: float = 1.0 if lane == 0 else -1.0
				var conduit: Node3D = highway.conduits[index * 2 + lane]
				check(is_equal_approx(float(conduit.get("clock")), clock), "Every visual must receive the simulation clock")
				check(is_equal_approx(float(conduit.get("flow_sign")), sign), "Opposite lanes must receive opposite visual flow")
				for fraction: float in [0.0, 0.13, 0.5, 0.91, 1.0]:
					var along: float = float(route.length) * fraction
					var expected: Vector3 = highway.lane_point(index, along, sign)
					var actual: Vector3 = conduit.call("sample_center", along, clock)
					check(actual.distance_to(expected) < 0.005,
						"The new light must stay centred on the existing magnetic lane at every time and endpoint")
			var upper: Vector3 = highway.conduits[index * 2].call("sample_center", float(route.length) * 0.5, clock)
			var lower: Vector3 = highway.conduits[index * 2 + 1].call("sample_center", float(route.length) * 0.5, clock)
			check(is_equal_approx(upper.distance_to(lower), 80.0), "New art must preserve opposing travel separation")
	for style: String in ["braid", "cathedral", "hybrid"]:
		highway.set_style(style)
		for conduit: Node3D in highway.conduits:
			check(String(conduit.get("style")) == style, "Every production lane must receive the selected visual style")
		for _frame: int in range(120): highway.tick(1.0 / 60.0)
		var after: Dictionary = snapshot(highway.conduits)
		check(after.identities == before.identities, "Clock/style changes must reuse all prepared nodes, meshes and materials")
		check(after.buffers == before.buffers, "Spark transforms and custom data must remain static while the GPU animates them")
	check(world.ship.position == ship_position and world.velocity == ship_velocity and highway.active_route == active_route,
		"Updating the visual component must not move the ship, change velocity or capture a route")
	var frozen: float = highway._time
	scene.toggle_chart()
	scene._process(0.5)
	check(highway._time == frozen, "Map pause must also freeze the conduit animation clock")
	scene.toggle_chart()
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(capture_dir)
		var route: Dictionary = highway.routes[-1]
		world.ship.position = highway.lane_point(highway.routes.size() - 1, float(route.length) * 0.5, 1.0)
		world.ship.basis = Basis.looking_at(route.axis, Vector3.UP)
		world._sync_angles()
		var right: Vector3 = Vector3.UP.cross(route.axis).normalized()
		world.camera.position = world.ship.position - (route.axis as Vector3) * 40.0 + Vector3.UP * 10.0 + right * 6.0
		world.camera.look_at(world.ship.position + (route.axis as Vector3) * 100.0)
		highway.tick(0.0)
		await RenderingServer.frame_post_draw
		check(scene.space_view.get_texture().get_image().save_png(capture_dir.path_join("artois-golden-long-route-ride.png")) == OK, "Longest-route flight view must save")
		world.camera.position = world.ship.position - (route.axis as Vector3) * 190.0 + Vector3.UP * 130.0 + right * 240.0
		world.camera.look_at(world.ship.position + (route.axis as Vector3) * 70.0)
		highway.tick(0.0)
		await RenderingServer.frame_post_draw
		check(scene.space_view.get_texture().get_image().save_png(capture_dir.path_join("artois-golden-long-route-side.png")) == OK, "Longest-route side view must save")
	world.combat.audio.stop_all()
	print("ARTOIS GOLDEN CONDUIT: setup_us=%d render_identities=%d spark_batches=%d" % [
		setup_us, (before.identities as Dictionary).size(), (before.buffers as Dictionary).size()])
	current_scene = null
	scene.queue_free()
	await create_timer(0.1).timeout
	print("ARTOIS GOLDEN CONDUIT: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
