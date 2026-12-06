extends SceneTree
## Check the exported asset and the actual model-review controls.
const GLB_PATH := "res://assets/models/warden_blender/warden_patrol_fighter.glb"
const PREVIEW_PATH := "res://scenes/ships/warden_blender_preview.tscn"
const SHIP_PATH := "res://scenes/ships/warden_blender_ship.tscn"
var failures := 0
var capture_dir := ""


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="): capture_dir = arg.trim_prefix("--capture-dir=")
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func mesh_nodes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D and node.mesh != null: result.append(node as MeshInstance3D)
	for child: Node in node.get_children(): result.append_array(mesh_nodes(child))
	return result


func inspect_mesh(mesh: Mesh) -> int:
	var triangles := 0
	for surface: int in range(mesh.get_surface_count()):
		check(mesh.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES, "Export must use triangle surfaces")
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		check(not vertices.is_empty() and normals.size() == vertices.size() and uvs.size() == vertices.size(), "Every exported vertex needs a normal and a UV")
		check(colours.size() == vertices.size(), "Baked vertex occlusion must survive the export")
		var geometry_valid := true
		var attributes_valid := true
		for vertex: Vector3 in vertices: attributes_valid = attributes_valid and vertex.is_finite()
		for normal: Vector3 in normals:
			attributes_valid = attributes_valid and normal.is_finite() and normal.length_squared() > 0.8 and normal.length_squared() < 1.2
		for uv: Vector2 in uvs:
			attributes_valid = attributes_valid and uv.is_finite() and uv.x >= 0 and uv.y >= 0 and uv.x <= 1 and uv.y <= 1
		check(attributes_valid, "Exported positions, normals and atlas coordinates must remain finite and valid")
		var count: int = indices.size() if not indices.is_empty() else vertices.size()
		check(count % 3 == 0, "Every surface must contain complete triangles")
		triangles += count / 3
		for offset: int in range(0, count, 3):
			var a: int = indices[offset] if not indices.is_empty() else offset
			var b: int = indices[offset + 1] if not indices.is_empty() else offset + 1
			var c: int = indices[offset + 2] if not indices.is_empty() else offset + 2
			if a < 0 or b < 0 or c < 0 or a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
				geometry_valid = false
				continue
			var cross: Vector3 = (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
			geometry_valid = geometry_valid and cross.length_squared() > 0.000000001
			if normals.size() == vertices.size(): geometry_valid = geometry_valid and cross.dot(normals[a] + normals[b] + normals[c]) < 0.00001
		check(geometry_valid, "Export must not contain degenerate triangles or inward winding")
	return triangles


func click(button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
		await process_frame
		return
	var at: Vector2 = root.get_final_transform() * (button.get_global_transform_with_canvas() * (button.size * 0.5))
	Input.warp_mouse(at)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for frame: int in range(3): await process_frame


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func fade_finished() -> void:
	await process_frame
	while root.get_node("SceneFader").busy: await process_frame


func mouse(scene: Control, event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless": scene._unhandled_input(event)
	else:
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	for frame: int in range(3): await process_frame


func run() -> void:
	if not ResourceLoader.exists(GLB_PATH):
		check(false, "Blender GLB must exist before validation")
		quit(1)
		return
	var source_atlas := Image.new()
	check(source_atlas.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/models/warden_blender/warden_atlas.png")) == OK, "The authored atlas must decode")
	source_atlas.convert(Image.FORMAT_RGBA8)
	var raw: Node3D = (load(GLB_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(raw)
	var source_nodes := mesh_nodes(raw)
	check(source_nodes.size() == 1, "The optimized export must contain one hull mesh")
	var source_materials := {}
	var triangles := 0
	for node: MeshInstance3D in source_nodes:
		triangles += inspect_mesh(node.mesh)
		for surface: int in range(node.mesh.get_surface_count()):
			var material := node.get_active_material(surface)
			if material != null:
				source_materials[material.get_instance_id()] = true
				check(material is BaseMaterial3D and material.albedo_texture != null, "The portable GLB must retain its atlas albedo")
				if material is BaseMaterial3D and material.albedo_texture != null:
					var raw_atlas: Image = material.albedo_texture.get_image()
					raw_atlas.convert(Image.FORMAT_RGBA8)
					check(raw_atlas.get_data() == source_atlas.get_data(), "Raw GLB material texture must preserve the same complete atlas, including RGB under zero-alpha mask pixels")
	check(triangles > 0 and triangles <= 5000, "The real GLB must stay under the 5,000-triangle hard limit")
	check(source_materials.size() == 1, "The raw GLB must contain one material")
	for label: String in ["Gun_Port_Inner", "Gun_Port_Outer", "Gun_Starboard_Inner", "Gun_Starboard_Outer", "Engine_Port", "Engine_Starboard"]:
		var anchor := raw.find_child(label, true, false) as Node3D
		check(anchor != null, "The exported hull must retain its gun and engine anchors")
		if anchor != null:
			var position: Vector3 = raw.to_local(anchor.global_position)
			check(position.z < 0.0 if label.begins_with("Gun_") else position.z > 0.0, "The exported asset must use -Z forward, with guns ahead and engines aft")
			check(position.x < 0.0 if label.contains("Port") else position.x > 0.0, "Port and starboard anchor labels must match physical sides")
	raw.free()
	var scene: Control = (load(PREVIEW_PATH) as PackedScene).instantiate() as Control
	root.add_child(scene)
	current_scene = scene
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	await fade_finished()
	check(scene.triangle_count == triangles and scene.material_count == 1, "Review statistics must describe the actual imported asset")
	check(scene.atlas_size == Vector2i(256, 256), "The asset must use one 256×256 atlas")
	var imported_atlas := (load("res://assets/models/warden_blender/warden_atlas.png") as Texture2D).get_image()
	imported_atlas.convert(Image.FORMAT_RGBA8)
	check(source_atlas.get_data() == imported_atlas.get_data(), "Import must preserve RGB under the packed zero-alpha light mask without border bleeding or premultiplication")
	check(scene.ship_viewport.size == Vector2i(1280, 720) and scene.ship_viewport.scaling_3d_scale == 1.0 and not scene.ship_viewport.use_taa, "Review must render natively without pixelation or temporal blur")
	var first_material: Material = scene.mesh_instances[0].material_override
	check(first_material is ShaderMaterial, "The reusable asset must restore its packed-light atlas material")
	var clone: Node3D = (load(SHIP_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(clone)
	check(clone.triangle_count == triangles and clone.mesh_instances[0].mesh == scene.mesh_instances[0].mesh and clone.mesh_instances[0].material_override == first_material, "Repeated ships must share the imported mesh and material")
	clone.free()
	if not capture_dir.is_empty(): DirAccess.make_dir_recursive_absolute(capture_dir)
	for preset: String in ["front", "side", "rear", "top", "three_quarter"]:
		await click(scene.view_buttons[preset])
		check(scene.view_name == preset and scene.camera.transform.is_finite(), "Every review angle must respond to its button")
		await process_frame
		await process_frame
		if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
			check(await scene.capture_model_png(capture_dir.path_join("warden-blender-%s.png" % preset)) == OK, "The real model view must save")
	await key(KEY_C)
	check(scene.clay_mode and scene.mesh_instances[0].material_override != first_material, "Clay mode must expose geometry")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		check(await scene.capture_model_png(capture_dir.path_join("warden-blender-clay.png")) == OK, "The geometry-only review view must save")
	await key(KEY_C)
	check(not scene.clay_mode and scene.mesh_instances[0].material_override == first_material, "Textured mode must restore the same shared material")
	await key(KEY_A)
	check(scene.atlas_visible and scene.find_child("AtlasPanel", true, false).visible, "Atlas inspection must open")
	await key(KEY_A)
	check(not scene.atlas_visible, "Atlas inspection must close")
	var before_orbit: Transform3D = scene.camera.transform
	var at: Vector2 = root.get_final_transform() * (scene.get_global_transform_with_canvas() * (scene.size * 0.5))
	var press := InputEventMouseButton.new()
	press.position = at
	press.global_position = at
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	await mouse(scene, press)
	var motion := InputEventMouseMotion.new()
	motion.position = at + Vector2(48, -18)
	motion.global_position = motion.position
	motion.relative = Vector2(48, -18)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	await mouse(scene, motion)
	press.pressed = false
	await mouse(scene, press)
	check(scene.view_name == "orbit" and scene.camera.transform != before_orbit, "Dragging over the model must orbit the camera")
	var before_zoom: float = scene.camera.size
	var wheel := InputEventMouseButton.new()
	wheel.position = at
	wheel.global_position = at
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	await mouse(scene, wheel)
	check(scene.camera.size < before_zoom, "The wheel must zoom into the actual model")
	for dimensions: Vector2i in [Vector2i(800, 600), Vector2i(1600, 900), Vector2i(1280, 720)]:
		root.size = dimensions
		await process_frame
		await process_frame
		check(scene.ship_viewport.size == dimensions, "Resizing the window must resize the actual render target")
	await key(KEY_R)
	check(scene.view_name == "three_quarter", "Reset must restore the review angle")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture_dir.path_join("warden-blender-viewer.png")) == OK, "The complete viewer capture must save")
	await key(KEY_ESCAPE)
	await fade_finished()
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn", "Escape must return safely to the main menu")
	var studies := current_scene.find_child("StudiesButton", true, false) as Button
	check(studies != null, "The main menu must retain its visual studies entry")
	if studies != null: await click(studies)
	var entry := current_scene.find_child("WardenBlenderPreviewButton", true, false) as Button
	check(entry != null and entry.is_visible_in_tree(), "Visual studies must expose the Blender Warden")
	if entry != null:
		await click(entry)
		await fade_finished()
		check(current_scene.scene_file_path == PREVIEW_PATH, "The real menu button must open the Blender model viewer")
		await key(KEY_ESCAPE)
		await fade_finished()
		check(current_scene.scene_file_path == "res://scenes/menu.tscn", "The viewer must return to the menu after launch through visual studies")
	current_scene.queue_free()
	current_scene = null
	await process_frame
	print("BLENDER WARDEN: %s / %d triangles / %d source material" % ["PASS" if failures == 0 else "FAIL %d" % failures, triangles, source_materials.size()])
	quit(0 if failures == 0 else 1)
