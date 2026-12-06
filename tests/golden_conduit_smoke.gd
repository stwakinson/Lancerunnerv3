extends SceneTree
## Geometry, centreline, and resource-lifetime checks for the conduit study.

var failures: int = 0
var _logger: SmokeLogger


class SmokeLogger extends Logger:
	var error_count: int = 0
	var _mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, _code: String,
		_rationale: String, _editor_notify: bool, error_type: int,
		_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			_mutex.lock()
			error_count += 1
			_mutex.unlock()

	func count() -> int:
		_mutex.lock()
		var result: int = error_count
		_mutex.unlock()
		return result


func _initialize() -> void:
	_logger = SmokeLogger.new()
	OS.add_logger(_logger)
	ProjectSettings.set_setting("debug/gdscript/warnings/treat_warnings_as_errors", true)
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func axis_basis(axis: Vector3) -> Basis:
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
	var right: Vector3 = helper.cross(axis).normalized()
	return Basis(right, axis, right.cross(axis)).orthonormalized()


func expected_center(start: Vector3, finish: Vector3, along: float, clock: float) -> Vector3:
	var length: float = start.distance_to(finish)
	var distance: float = clampf(along, 0.0, length)
	var envelope: float = sin(PI * distance / length)
	var x: float = (sin(distance * 0.025 + clock * 0.65) * 3.0
		+ sin(distance * 0.061 - clock * 0.8) * 1.1) * envelope
	var z: float = cos(distance * 0.019 - clock * 0.5) * 2.3 * envelope
	return start + axis_basis(start.direction_to(finish)) * Vector3(x, distance, z)


func identities(conduit: Node3D) -> Dictionary:
	var result: Dictionary[int, bool] = {}
	for item: Node in conduit.find_children("*", "GeometryInstance3D", true, false):
		result[item.get_instance_id()] = true
		if item is MeshInstance3D:
			var mesh_node := item as MeshInstance3D
			if mesh_node.mesh != null:
				result[mesh_node.mesh.get_instance_id()] = true
		elif item is MultiMeshInstance3D:
			var particles := item as MultiMeshInstance3D
			if particles.multimesh != null:
				result[particles.multimesh.get_instance_id()] = true
				if particles.multimesh.mesh != null:
					result[particles.multimesh.mesh.get_instance_id()] = true
	for material: ShaderMaterial in conduit.get("materials"):
		result[material.get_instance_id()] = true
		if material.shader != null:
			result[material.shader.get_instance_id()] = true
	return result


func spark_snapshot(conduit: Node3D) -> Array:
	var result: Array = []
	for spark: MultiMeshInstance3D in conduit.get("sparks"):
		var multimesh: MultiMesh = spark.multimesh
		result.append(multimesh.instance_count)
		if DisplayServer.get_name() != "headless":
			for index: int in range(mini(8, multimesh.instance_count)):
				result.append(multimesh.get_instance_transform(index))
				result.append(multimesh.get_instance_custom_data(index))
	return result


func check_bounds(conduit: Node3D, start: Vector3, finish: Vector3) -> void:
	var chunks: Array = conduit.get("chunks")
	check(not chunks.is_empty(), "Conduit must build actual ribbon meshes")
	for chunk: MeshInstance3D in chunks:
		var bounds: AABB = chunk.custom_aabb
		check(bounds.position.is_finite() and bounds.size.is_finite()
			and bounds.size.x > 0.0 and bounds.size.y > 0.0 and bounds.size.z > 0.0,
			"Every deformed ribbon chunk needs finite expanded bounds")
		check(chunk.mesh != null and chunk.mesh.get_surface_count() > 0,
			"Ribbon chunks must contain actual mesh geometry")
	for time: float in [0.0, 2.0, 8.0]:
		for index: int in range(21):
			var along: float = start.distance_to(finish) * float(index) / 20.0
			var at: Vector3 = conduit.call("sample_center", along, time)
			var margin: float = 6.0 * float(conduit.get("width_scale"))
			for offset: Vector3 in [Vector3.ZERO, Vector3(margin, 0.0, 0.0), Vector3(-margin, 0.0, 0.0),
				Vector3(0.0, 0.0, margin), Vector3(0.0, 0.0, -margin)]:
				var probe: Vector3 = at + conduit.basis * offset
				var contained: bool = false
				for chunk: MeshInstance3D in chunks:
					if chunk.custom_aabb.grow(0.01).has_point(chunk.to_local(probe)):
						contained = true
						break
				check(contained, "Expanded chunk bounds must retain the animated centreline and braid margin")
	for spark: MultiMeshInstance3D in conduit.get("sparks"):
		check(spark.custom_aabb.position.is_finite() and spark.custom_aabb.size.is_finite()
			and spark.custom_aabb.size.length() > 0.0,
			"Shader-driven glitter must have explicit deformation bounds")
		check(spark.multimesh != null and spark.multimesh.instance_count > 0
			and spark.multimesh.use_custom_data,
			"Glitter must use a populated GPU-instanced custom-data source")


func check_uniforms(conduit: Node3D, expected_clock: float, flow_sign: float, weave: bool,
	ship_position: Vector3 = Vector3.INF, camera_position: Vector3 = Vector3.INF) -> void:
	for material: ShaderMaterial in conduit.get("materials"):
		check(is_equal_approx(float(material.get_shader_parameter("clock")), expected_clock),
			"Every visual layer must follow the explicit simulation clock")
		check(is_equal_approx(float(material.get_shader_parameter("flow_sign")), flow_sign),
			"Every visual layer must retain its lane's flow direction")
		check(is_equal_approx(float(material.get_shader_parameter("span")), float(conduit.get("route_length"))),
			"Shader phase must receive cumulative route distance in metres")
		check(is_equal_approx(float(material.get_shader_parameter("width_scale")), float(conduit.get("width_scale")))
			and material.get_shader_parameter("weave") == weave,
			"Menu width and weave settings must reach every shader layer")
		check((material.get_shader_parameter("ship_valid") == true) == ship_position.is_finite()
			and (material.get_shader_parameter("camera_valid") == true) == camera_position.is_finite(),
			"Silhouette fades must distinguish actual world positions from absent sentinels")
		if ship_position.is_finite():
			var local_ship: Vector3 = material.get_shader_parameter("ship_position")
			check(local_ship.distance_to(conduit.to_local(ship_position)) < 0.002,
				"Ship fade position must be transformed into route-local coordinates")
		if camera_position.is_finite():
			var local_camera: Vector3 = material.get_shader_parameter("camera_position")
			check(local_camera.distance_to(conduit.to_local(camera_position)) < 0.002,
				"Camera fade position must be transformed into route-local coordinates")


func shader_source(code: String, path: String, visited: Dictionary) -> String:
	var result: String = code
	var includes := RegEx.new()
	includes.compile("#include\\s+\"([^\"]+)\"")
	for match: RegExMatch in includes.search_all(code):
		var include_path: String = match.get_string(1)
		if not include_path.begins_with("res://"):
			include_path = path.get_base_dir().path_join(include_path)
		if not visited.has(include_path) and FileAccess.file_exists(include_path):
			visited[include_path] = true
			result += "\n" + shader_source(FileAccess.get_file_as_string(include_path), include_path, visited)
	return result


func check_explicit_shader_time(conduit: Node3D) -> void:
	var comments := RegEx.new()
	comments.compile("(?s)/\\*.*?\\*/|//[^\\n]*")
	var builtin_time := RegEx.new()
	builtin_time.compile("\\bTIME\\b")
	for material: ShaderMaterial in conduit.get("materials"):
		var source: String = shader_source(material.shader.code, material.shader.resource_path, {})
		source = comments.sub(source, "", true)
		check(builtin_time.search(source) == null,
			"Shaders must not advance independently through built-in TIME while paused")


func check_route_math(conduit: Node3D, start: Vector3, finish: Vector3) -> void:
	var length: float = start.distance_to(finish)
	check(is_equal_approx(float(conduit.get("route_length")), length), "Route length must remain measured in world metres")
	check(conduit.position.distance_to(start) < 0.0001, "Conduit origin must remain at the route start")
	check(conduit.basis.y.dot(start.direction_to(finish)) > 0.9999,
		"Local Y must follow the existing lane axis")
	for time: float in [0.0, 1.3, 12.0]:
		for fraction: float in [0.0, 0.13, 0.5, 0.89, 1.0]:
			var distance: float = length * fraction
			var actual: Vector3 = conduit.call("sample_center", distance, time)
			check(actual.distance_to(expected_center(start, finish, distance, time)) < 0.002,
				"CPU centreline must match the established world-space lane weave")
	check((conduit.call("sample_center", 0.0, 7.0) as Vector3).distance_to(start) < 0.001
		and (conduit.call("sample_center", length, 7.0) as Vector3).distance_to(finish) < 0.001,
		"Weave must converge exactly at both gate apertures")


func run() -> void:
	var script: Script = load("res://scripts/effects/golden_conduit.gd")
	if script == null or not script.can_instantiate():
		check(false, "Golden conduit implementation must load")
		finish()
		return
	var conduit: Node3D = script.new()
	root.add_child(conduit)
	var start := Vector3(35.0, 140.0, -60.0)
	var finish := Vector3(135.0, 170.0, -750.0)
	conduit.call("configure", start, finish, 1.0, {"width_scale": 1.0, "weave": true})
	check_route_math(conduit, start, finish)
	check_bounds(conduit, start, finish)
	var original_ids: Dictionary = identities(conduit)
	var original_sparks: Array = spark_snapshot(conduit)
	var original_count: int = conduit.get_child_count()
	for clock: float in [0.0, 3.0, 19.5, 10000.0]:
		conduit.call("set_time", clock, Vector3(60.0, 140.0, -300.0), Vector3(40.0, 145.0, -280.0))
		check(is_equal_approx(float(conduit.get("clock")), clock), "Scene time must be supplied explicitly")
		check_uniforms(conduit, clock, 1.0, true,
			Vector3(60.0, 140.0, -300.0), Vector3(40.0, 145.0, -280.0))
	var style_weights: Array = []
	for style: String in ["braid", "cathedral", "hybrid"]:
		conduit.call("set_style", style)
		check(conduit.get("style") == style, "Style changes must select the requested visual layer mix")
		check(identities(conduit) == original_ids and conduit.get_child_count() == original_count,
			"Changing visual style must not rebuild meshes, materials, or nodes")
		var materials: Array = conduit.get("materials")
		if not materials.is_empty():
			style_weights.append((materials[0] as ShaderMaterial).get_shader_parameter("style_weights"))
	check(style_weights.size() == 3 and style_weights[0] != style_weights[1]
		and style_weights[1] != style_weights[2], "Styles must actually change layer weights")
	check(spark_snapshot(conduit) == original_sparks, "Time changes must animate glitter on the GPU without rewriting instance transforms")
	conduit.call("set_time", 7.25)
	var paused_center: Vector3 = conduit.call("sample_center", 220.0, 7.25)
	await process_frame
	await process_frame
	check(is_equal_approx(float(conduit.get("clock")), 7.25)
		and (conduit.call("sample_center", 220.0, 7.25) as Vector3) == paused_center,
		"A paused simulation clock must keep conduit motion deterministic")
	check(identities(conduit) == original_ids, "Ticking and pausing must not allocate rendering resources")
	check_uniforms(conduit, 7.25, 1.0, true)
	check_explicit_shader_time(conduit)

	var straight: Node3D = script.new()
	root.add_child(straight)
	straight.call("configure", start + Vector3.UP * 40.0, finish + Vector3.UP * 40.0,
		-1.0, {"width_scale": 0.25, "weave": false})
	straight.call("set_time", 3.0)
	check_uniforms(straight, 3.0, -1.0, false)
	for time: float in [0.0, 3.0]:
		for fraction: float in [0.0, 0.3, 0.8, 1.0]:
			var expected: Vector3 = (start + Vector3.UP * 40.0).lerp(finish + Vector3.UP * 40.0, fraction)
			var actual: Vector3 = straight.call("sample_center", start.distance_to(finish) * fraction, time)
			check(actual.distance_to(expected) < 0.002, "Menu-scale straight lanes must disable centreline weave")
	var lower: Node3D = script.new()
	root.add_child(lower)
	lower.call("configure", start - Vector3.UP * 40.0, finish - Vector3.UP * 40.0,
		1.0, {"width_scale": 0.25, "weave": false})
	for fraction: float in [0.0, 0.4, 1.0]:
		var upper_at: Vector3 = straight.call("sample_center", start.distance_to(finish) * fraction, 3.0)
		var lower_at: Vector3 = lower.call("sample_center", start.distance_to(finish) * fraction, 3.0)
		check((upper_at - lower_at).distance_to(Vector3.UP * 80.0) < 0.002,
			"Opposing lanes must retain their existing 80-metre separation")
	check_long_route(script)
	check_live_route_resolution(script)
	await check_edge_cases(script)
	conduit.queue_free()
	straight.queue_free()
	lower.queue_free()
	await process_frame
	finish()


func finish() -> void:
	var logged_errors: int = _logger.count()
	OS.remove_logger(_logger)
	var passed: bool = failures == 0 and logged_errors == 0
	print("GOLDEN CONDUIT: %s" % ("PASS" if passed else "FAIL %d checks / %d logged errors" % [failures, logged_errors]))
	quit(0 if passed else 1)


func check_long_route(script: Script) -> void:
	var conduit: Node3D = script.new()
	root.add_child(conduit)
	var start := Vector3(250000.0, 30000.0, -240000.0)
	var finish: Vector3 = start + Vector3(0.0, 0.0, -100000.0)
	conduit.call("configure", start, finish, 1.0, {"particle_density": 1.0})
	var chunks: Array = conduit.get("chunks")
	var sparks: Array = conduit.get("sparks")
	var fans: Array = conduit.get("fans")
	check(chunks.size() <= 36 and sparks.size() <= 12 and fans.size() <= 4,
		"Long routes must retain bounded draw-node budgets")
	var instances: int = 0
	for spark: MultiMeshInstance3D in sparks:
		instances += spark.multimesh.instance_count
	check(instances <= 512, "Long routes must cap the number of shader-driven sparks")
	var vertices: int = 0
	for chunk: MeshInstance3D in chunks:
		var mesh: ArrayMesh = chunk.mesh as ArrayMesh
		check(mesh != null, "Long-route ribbons must retain their built static meshes")
		if mesh != null:
			for surface: int in range(mesh.get_surface_count()):
				vertices += mesh.surface_get_array_len(surface)
		check(chunk.position.length() < 110000.0 and chunk.mesh.get_aabb().position.length() < 110000.0,
			"Long-route geometry must stay local instead of baking the large world origin")
	check(vertices <= 66000, "High-resolution ribbon vertex memory must remain bounded even on 100-kilometre routes")
	conduit.call("set_time", 100000.0)
	check((conduit.call("sample_center", 50000.0, 100000.0) as Vector3).is_finite(),
		"Large cumulative distances and clocks must remain finite")
	conduit.queue_free()


func check_edge_cases(script: Script) -> void:
	var conduit: Node3D = script.new()
	root.add_child(conduit)
	var start := Vector3(20.0, -40.0, 30.0)
	var finish: Vector3 = start + Vector3.UP * 700.0
	conduit.call("configure", start, finish, 1.0, {"particle_density": 0.1})
	check(conduit.basis.is_finite() and absf(conduit.basis.determinant()) > 0.99,
		"Near-vertical routes must retain a valid fallback basis")
	check_route_math(conduit, start, finish)
	conduit.call("configure", start, start, 1.0)
	conduit.call("set_time", 5.0)
	check(is_zero_approx(float(conduit.get("route_length")))
		and (conduit.get("chunks") as Array).is_empty()
		and (conduit.get("sparks") as Array).is_empty()
		and (conduit.get("fans") as Array).is_empty(),
		"A zero-length route must clear its previous graph safely")
	check((conduit.call("sample_center", 40.0, 5.0) as Vector3).distance_to(start) < 0.001,
		"A zero-length route must sample its origin without division by zero")
	conduit.queue_free()
	await process_frame


func check_live_route_resolution(script: Script) -> void:
	var conduit: Node3D = script.new()
	root.add_child(conduit)
	conduit.call("configure", Vector3.ZERO, Vector3(0, 0, -13504), 1.0)
	var chunks: Array = conduit.get("chunks")
	var greatest_step: float = 0.0
	for chunk: MeshInstance3D in chunks:
		var mesh: ArrayMesh = chunk.mesh as ArrayMesh
		var arrays: Array = mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for index: int in range(2, uvs.size(), 2):
			var step: float = uvs[index].y - uvs[index - 2].y
			if step > 0.0: greatest_step = maxf(greatest_step, step)
		if chunk.name.begins_with("WhiteGoldCore"):
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var phase_difference: float = (colors[colors.size() / 2].r - colors[0].r) * TAU
			check(absf(sin(phase_difference)) > 0.99,
				"The two hot core sheets must cross at right angles instead of coinciding")
	check(greatest_step <= 4.01, "The live 13.5 km route needs close-view smooth tessellation")
	var spark_nodes: Array = conduit.get("sparks")
	check(spark_nodes.size() == 1 and spark_nodes[0].multimesh.instance_count == 512,
		"Long routes must reuse one fixed dense camera-local glitter population")
	var glitter: ShaderMaterial = spark_nodes[0].material_override
	check(glitter.get_shader_parameter("local_field") == true
		and float(glitter.get_shader_parameter("field_length")) <= 650.0,
		"Long-route glitter must concentrate near the camera instead of thinning over kilometres")
	var before: Array = spark_snapshot(conduit)
	conduit.call("set_time", 2.0, Vector3.INF, Vector3(5, 0, -6500))
	conduit.call("set_time", 3.0, Vector3.INF, Vector3(5, 0, -7000))
	check(spark_snapshot(conduit) == before,
		"Moving the close-detail field must only update shader uniforms, not particle buffers")
	conduit.queue_free()
