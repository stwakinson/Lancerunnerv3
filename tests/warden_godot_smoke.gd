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
func run() -> void:
	var generator: Script = load("res://scripts/ships/warden_pixel_ship.gd")
	var ship: Node3D = generator.new()
	root.add_child(ship)
	var hull: MeshInstance3D = ship.get_node("Hull")
	var mesh := hull.mesh
	check(ship.triangle_count > 2000 and ship.triangle_count <= 5000 and mesh.get_surface_count() == 1, "Native Warden must fit its budget with one surface")
	check(ship.atlas_image.get_width() == 256 and ship.atlas_image.get_height() == 256, "Atlas is one 256px Image")
	check(ship.removed_faces > 0, "Generator removes buried faces")
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		check((b - a).cross(c - a).length_squared() > 0.00000001, "No degenerate geometry")
		check((b - a).cross(c - a).dot(normals[indices[i]]) < 0, "Godot faces must use clockwise winding with outward normals")
	for uv in uvs: check(uv.is_finite() and uv.x > 0 and uv.y > 0 and uv.x < 1 and uv.y < 1, "UVs must lie inside atlas")
	var clone: Node3D = generator.new()
	root.add_child(clone)
	check(clone.get_node("Hull").mesh == mesh, "Repeated ships share the native mesh/material")
	check(ship.get_node("Gun_Port_Outer").position.z < 0 and ship.get_node("Engine_Port").position.z > 0, "Gun and engine anchors match -Z forward")
	clone.free()
	ship.free()
	var baked: Node3D = load("res://scenes/ships/warden_pixel_baked.tscn").instantiate()
	root.add_child(baked)
	check(baked.get_node("Hull").mesh.surface_get_array_index_len(0) == indices.size(), "Baked game asset matches generator triangles")
	baked.free()
	var scene: Control = load("res://scenes/ships/warden_pixel_preview.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	root.size = Vector2i(1280, 720)
	while root.get_node("SceneFader").busy: await process_frame
	check(scene.sharp_mode and scene.ship_viewport.size == Vector2i(1280, 720), "Preview starts SHARP at native window resolution")
	check(scene.ship_viewport.scaling_3d_scale == 1.0 and not scene.ship_viewport.use_taa, "Preview preserves source pixel art without fullscreen upscaling or temporal blur")
	for view in ["front", "side", "rear", "three_quarter"]:
		scene.set_view(view)
		await process_frame
		await process_frame
		if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
			check(await scene.capture_model_png(capture_dir.path_join("warden-" + view + ".png"), false) == OK, "Model view must save")
	scene.set_pixel_resolution(Vector2i(320, 180))
	check(scene.ship_viewport.size == Vector2i(320, 180), "Chunkier pixel setting changes the actual render resolution")
	scene.toggle_clay()
	check(scene.model.get_node("Hull").material_override != null, "Clay mode exposes true geometry")
	scene.toggle_clay()
	check(scene.model.get_node("Hull").material_override == null, "Texturing restores exact shared material")
	scene.set_native_resolution()
	scene.set_view("three_quarter")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_dir.path_join("warden-viewer.png"))
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	scene._unhandled_input(escape)
	await process_frame
	while root.get_node("SceneFader").busy: await process_frame
	while current_scene == null: await process_frame
	var button := current_scene.find_child("WardenPixelPreviewButton", true, false) as Button
	check(button != null, "Main menu exposes pixel Warden viewer")
	if button != null:
		button.pressed.emit()
		await process_frame
		while root.get_node("SceneFader").busy: await process_frame
		check(current_scene.scene_file_path == "res://scenes/ships/warden_pixel_preview.tscn", "Menu opens actual model viewer")
	print("NATIVE PIXEL WARDEN: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
