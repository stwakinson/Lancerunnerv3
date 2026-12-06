extends SceneTree
## Bowed shared geometry, simulation-time shimmer, stable resources and GPU draw.
const Aperture = preload("res://scripts/effects/golden_gate_aperture.gd")
var failures := 0
var capture_dir := ""
func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="): capture_dir = argument.trim_prefix("--capture-dir=")
	run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func changed_bytes(a: PackedByteArray, b: PackedByteArray) -> int:
	var result := 0
	for index in mini(a.size(), b.size()):
		if a[index] != b[index]: result += 1
	return result
func frame_image() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	root.size = Vector2i(800, 600)
	root.content_scale_size = Vector2i(800, 600)
	var aperture: MeshInstance3D = Aperture.new()
	world.add_child(aperture)
	aperture.configure(18.5)
	var second: MeshInstance3D = Aperture.new()
	world.add_child(second)
	second.configure(5.0)
	second.hide()
	check(aperture.mesh == second.mesh and aperture.material_override != second.material_override,
		"Gate apertures must share geometry and retain independent shader state")
	check(aperture.scale == Vector3.ONE * 18.5 and second.scale == Vector3.ONE * 5.0,
		"The same mesh must fit full-size and small scenic gates")
	var arrays: Array = aperture.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check(is_equal_approx(vertices[0].y, -0.18) and is_zero_approx(vertices[-1].y),
		"The entry threshold must be a real curved bowl with its rim fixed to the gate plane")
	for vertex in vertices:
		check(vertex.is_finite() and aperture.custom_aabb.has_point(vertex), "Expanded culling bounds must contain the curved lens")
	for index in range(0, indices.size(), 3):
		var a := vertices[indices[index]]
		var b := vertices[indices[index + 1]]
		var c := vertices[indices[index + 2]]
		var cross := (b - a).cross(c - a)
		check(cross.length_squared() > 0.00000001 and cross.dot(normals[indices[index]]) < 0.0,
			"Lens triangles must be nondegenerate and use Godot clockwise winding")
	var mesh_id: int = aperture.mesh.get_instance_id()
	var material_id: int = aperture.material_override.get_instance_id()
	for index in 40:
		aperture.set_time(float(index) * 0.1, Vector3(0, -50, 0))
	check(aperture.mesh.get_instance_id() == mesh_id and aperture.material_override.get_instance_id() == material_id,
		"Shimmer animation must not rebuild meshes or materials")
	aperture.set_time(4.0)
	aperture.trigger()
	check(float(aperture.material_override.get_shader_parameter("capture_pulse")) == 1.0,
		"Entering a gate must start its bounded ripple")
	aperture.set_time(4.0)
	check(float(aperture.material_override.get_shader_parameter("capture_pulse")) == 1.0,
		"A paused simulation must freeze the capture ripple")
	aperture.set_time(4.4)
	check(float(aperture.material_override.get_shader_parameter("capture_pulse")) == 0.0,
		"The capture ripple must expire without a fullscreen flash")
	aperture.set_time(0.0)
	check(float(aperture.material_override.get_shader_parameter("capture_pulse")) == 0.0,
		"Rewinding the study must not revive an old capture ripple")
	aperture.set_time(4.0)
	check(float(aperture.material_override.get_shader_parameter("capture_pulse")) == 0.0,
		"A rewound capture ripple must stay cleared when the clock catches up")
	if DisplayServer.get_name() != "headless":
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("08111f")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_energy = 0.65
		var environment := WorldEnvironment.new()
		environment.environment = env
		world.add_child(environment)
		var camera := Camera3D.new()
		camera.position = Vector3(25, -43, 24)
		camera.current = true
		camera.fov = 49
		world.add_child(camera)
		camera.look_at(Vector3.ZERO, Vector3.UP)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 19.1
		torus.outer_radius = 20.5
		torus.rings = 64
		torus.ring_segments = 8
		ring.mesh = torus
		var gold := StandardMaterial3D.new()
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gold.albedo_color = Color("bc8f45")
		ring.material_override = gold
		world.add_child(ring)
		for index in 3:
			var marker := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(2.0, 4.0, 2.0)
			marker.mesh = box
			marker.position = Vector3(float(index - 1) * 6.0, 5.0, 0.0)
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color("628ca0")
			marker.material_override = material
			world.add_child(marker)
		while root.get_node("SceneFader").busy: await process_frame
		aperture.set_time(0.0, camera.global_position)
		var before: Image = await frame_image()
		aperture.set_time(1.0, camera.global_position)
		var after: Image = await frame_image()
		check(changed_bytes(before.get_data(), after.get_data()) > 80,
			"The real shader must visibly animate its curved shimmer")
		var paused: Image = await frame_image()
		check(changed_bytes(after.get_data(), paused.get_data()) == 0,
			"A fixed custom clock must stop the real rendered shimmer")
		if not capture_dir.is_empty():
			DirAccess.make_dir_recursive_absolute(capture_dir)
			after.save_png(capture_dir.path_join("golden-aperture-slant.png"))
			camera.position = Vector3(0, -53, 0)
			camera.look_at(Vector3.ZERO, Vector3.FORWARD)
			aperture.set_time(1.0, camera.global_position)
			var front: Image = await frame_image()
			front.save_png(capture_dir.path_join("golden-aperture-front.png"))
	world.queue_free()
	await process_frame
	print("GOLDEN GATE APERTURE: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
