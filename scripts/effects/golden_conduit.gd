extends Node3D
## Golden conduit study: static local geometry, explicit-clock GPU animation.

const MAX_CHUNKS := 12
# Keep the longest live route near 4 m sampling; 8 strips cap at ~66k vertices.
const TOTAL_SEGMENTS_CAP := 4096
const MAX_SPARKS := 512
const MAX_FAN_STATIONS := 4
const SPARK_DISTANCE := 1250.0
const FAN_DISTANCE := 1550.0
const RIBBON_DETAIL_DISTANCE := 2200.0
const LOCAL_GLITTER_THRESHOLD := 1300.0
const LOCAL_GLITTER_SPAN := 620.0
const CORE_SHADER = preload("res://shaders/conduit/core.gdshader")
const RIBBON_SHADER = preload("res://shaders/conduit/ribbon.gdshader")
const GLITTER_SHADER = preload("res://shaders/conduit/glitter.gdshader")
const FAN_SHADER = preload("res://shaders/conduit/gate_fan.gdshader")

var route_length: float = 0.0
var flow_sign: float = 1.0
var width_scale: float = 1.0
var clock: float = 0.0
var style: String = "hybrid"
var chunks: Array[MeshInstance3D] = []
var sparks: Array[MultiMeshInstance3D] = []
var fans: Array[MeshInstance3D] = []
var materials: Array[ShaderMaterial] = []

var _weave: bool = true
var _intensity: float = 1.0
var _local_glitter: bool = false
var _last_ship := Vector3.INF
var _last_camera := Vector3.INF
var _ship_valid: bool = false
var _camera_valid: bool = false


func configure(start: Vector3, finish: Vector3, direction: float = 1.0, options: Dictionary = {}) -> void:
	for child: Node in get_children():
		child.free()
	chunks.clear()
	sparks.clear()
	fans.clear()
	materials.clear()
	position = start
	route_length = start.distance_to(finish)
	flow_sign = -1.0 if direction < 0.0 else 1.0
	width_scale = clampf(float(options.get("width_scale", 1.0)), 0.1, 4.0)
	_weave = bool(options.get("weave", true))
	_intensity = clampf(float(options.get("intensity", 1.0)), 0.0, 2.0)
	_last_ship = Vector3.INF
	_last_camera = Vector3.INF
	_ship_valid = false
	_camera_valid = false
	if route_length <= 0.001:
		basis = Basis.IDENTITY
		return
	var axis: Vector3 = start.direction_to(finish)
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
	var right: Vector3 = helper.cross(axis).normalized()
	basis = Basis(right, axis, right.cross(axis)).orthonormalized()
	var core: ShaderMaterial = _make_material(CORE_SHADER)
	var braid: ShaderMaterial = _make_material(RIBBON_SHADER)
	braid.set_shader_parameter("veil", 0.0)
	var veil: ShaderMaterial = _make_material(RIBBON_SHADER)
	veil.set_shader_parameter("veil", 1.0)
	var glitter: ShaderMaterial = _make_material(GLITTER_SHADER)
	var fan: ShaderMaterial = _make_material(FAN_SHADER)
	var count: int = clampi(ceili(route_length / 220.0), 1, MAX_CHUNKS)
	var total_segments: int = clampi(ceili(route_length / 4.0), 12, TOTAL_SEGMENTS_CAP)
	var density: float = clampf(float(options.get("particle_density", 1.0)), 0.0, 2.0)
	var total_sparks: int = clampi(roundi(route_length * 0.85 * density), 0, MAX_SPARKS)
	_local_glitter = route_length > LOCAL_GLITTER_THRESHOLD
	# Long routes move one static GPU field around the camera instead of diluting
	# the same particle budget over kilometres of almost invisible empty space.
	glitter.set_shader_parameter("local_field", _local_glitter)
	glitter.set_shader_parameter("field_length", LOCAL_GLITTER_SPAN)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var margin: float = 5.5 + width_scale * 22.0
	for index: int in range(count):
		var begin: float = route_length * float(index) / float(count)
		var end: float = route_length * float(index + 1) / float(count)
		var segments: int = maxi(2, floori(float(total_segments) / float(count)) + (1 if index < total_segments % count else 0))
		var bounds := AABB(Vector3(-margin, -4.0, -margin), Vector3(margin * 2.0, end - begin + 8.0, margin * 2.0))
		_add_ribbons(begin, end, segments, 2, 0.16 * width_scale, 0.0, core, bounds, "WhiteGoldCore")
		_add_ribbons(begin, end, segments, 3, 4.1 * width_scale, 0.1, braid, bounds, "GildedBraid")
		_add_ribbons(begin, end, segments, 3, 8.8 * width_scale, 0.37, veil, bounds, "AiryVeils")
		var particles: int = floori(float(total_sparks) / float(count)) + (1 if index < total_sparks % count else 0)
		if particles > 0 and not _local_glitter:
			_add_sparks(begin, end, index, particles, quad, glitter, bounds)
	if _local_glitter and total_sparks > 0:
		var field_bounds := AABB(Vector3(-margin, -4.0, -margin), Vector3(margin * 2.0, route_length + 8.0, margin * 2.0))
		_add_sparks(0.0, route_length, 0, total_sparks, quad, glitter, field_bounds)
	var gate_alongs: Array = options.get("gate_alongs", [0.0, route_length])
	for index: int in range(mini(gate_alongs.size(), MAX_FAN_STATIONS)):
		var along: float = clampf(float(gate_alongs[index]), 0.0, route_length)
		_add_fan(along, -1.0 if along > route_length * 0.5 else 1.0, fan)
	set_style(style)
	set_time(clock)


func _make_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("span", route_length)
	material.set_shader_parameter("flow_sign", flow_sign)
	material.set_shader_parameter("width_scale", width_scale)
	material.set_shader_parameter("weave", _weave)
	material.set_shader_parameter("intensity", _intensity)
	material.set_shader_parameter("clock", clock)
	material.set_shader_parameter("ship_position", Vector3.ZERO)
	material.set_shader_parameter("camera_position", Vector3.ZERO)
	material.set_shader_parameter("ship_valid", false)
	material.set_shader_parameter("camera_valid", false)
	materials.append(material)
	return material


func _add_ribbons(begin: float, end: float, segments: int, strands: int, half_width: float, phase_offset: float, material: ShaderMaterial, bounds: AABB, label: String) -> void:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for strand: int in range(strands):
		var offset: int = vertices.size()
		# The two fine cores cross at 90 degrees; opposite phases coincide.
		var phase: float = (float(strand) * 0.25 if label == "WhiteGoldCore" else float(strand) / float(strands)) + phase_offset
		for step: int in range(segments + 1):
			var along: float = lerpf(begin, end, float(step) / float(segments))
			for side: int in [-1, 1]:
				vertices.append(Vector3(float(side) * half_width, along - begin, 0.0))
				uvs.append(Vector2(0.0 if side < 0 else 1.0, along))
				colours.append(Color(fposmod(phase, 1.0), 0.0, 0.0, 1.0))
		for step: int in range(segments):
			var a: int = offset + step * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = label + "%02d" % chunks.size()
	node.mesh = mesh
	node.material_override = material
	node.position.y = begin
	node.custom_aabb = bounds
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	chunks.append(node)


func _add_sparks(begin: float, end: float, chunk_index: int, count: int, mesh: QuadMesh, material: ShaderMaterial, bounds: AABB) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = count
	for index: int in range(count):
		var seed: float = fposmod(float(index) * 0.61803398875 + float(chunk_index) * 0.381966, 1.0)
		var variety: float = fposmod(float(index) * 0.754877666 + float(chunk_index) * 0.131, 1.0)
		instances.set_instance_transform(index, Transform3D.IDENTITY)
		instances.set_instance_custom_data(index, Color(seed, begin, end - begin, variety))
	var node := MultiMeshInstance3D.new()
	node.name = "StreamingGlitter%02d" % chunk_index
	node.multimesh = instances
	node.material_override = material
	node.position.y = begin
	node.custom_aabb = bounds
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	sparks.append(node)


func _add_fan(along: float, direction: float, material: ShaderMaterial) -> void:
	var length: float = minf(110.0 * width_scale, route_length * 0.28)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for card: int in range(5):
		var angle: float = float(card) * TAU / 5.0
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var across := Vector3(-sin(angle), 0.0, cos(angle))
		var offset: int = vertices.size()
		for step: int in range(6):
			var t: float = float(step) / 5.0
			var radius: float = lerpf(10.5, 1.1, t) * width_scale
			var half_width: float = lerpf(4.0, 0.20, t) * width_scale
			for side: int in [-1, 1]:
				vertices.append(radial * radius + across * half_width * float(side) + Vector3.UP * direction * t * length)
				uvs.append(Vector2(0.0 if side < 0 else 1.0, along + direction * t * length))
				uv2s.append(Vector2(t, 0.0))
				colours.append(Color(float(card) / 5.0, 0.0, 0.0, 1.0))
		for step: int in range(5):
			var a: int = offset + step * 2
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = "CathedralGateFan%02d" % fans.size()
	node.mesh = mesh
	node.material_override = material
	node.position.y = along
	var margin: float = 5.5 + 16.0 * width_scale
	node.custom_aabb = AABB(Vector3(-margin, minf(0.0, direction * length) - 4.0, -margin), Vector3(margin * 2.0, length + 8.0, margin * 2.0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	fans.append(node)


func sample_center(along: float, at_clock: float) -> Vector3:
	var distance: float = clampf(along, 0.0, route_length)
	var local := Vector3(0.0, distance, 0.0)
	if _weave and route_length > 0.001:
		var envelope: float = sin(PI * distance / route_length)
		local.x = (sin(distance * 0.025 + at_clock * 0.65) * 3.0 + sin(distance * 0.061 - at_clock * 0.8) * 1.1) * envelope
		local.z = cos(distance * 0.019 - at_clock * 0.5) * 2.3 * envelope
	return global_transform * local if is_inside_tree() else transform * local


func set_style(value: String) -> void:
	style = value if value in ["braid", "cathedral", "hybrid"] else "hybrid"
	var weights := Vector3(0.85, 1.0, 1.1)
	if style == "braid":
		weights = Vector3(0.9, 1.25, 0.25)
	elif style == "cathedral":
		weights = Vector3(0.62, 0.42, 1.65)
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("style_weights", weights)


func set_time(value: float, ship_position: Vector3 = Vector3.INF, camera_position: Vector3 = Vector3.INF) -> void:
	clock = value
	var inverse: Transform3D = global_transform.affine_inverse() if is_inside_tree() else transform.affine_inverse()
	var ship: Vector3 = inverse * ship_position if ship_position.is_finite() else Vector3.INF
	var camera: Vector3 = inverse * camera_position if camera_position.is_finite() else Vector3.INF
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("clock", clock)
		if ship != _last_ship:
			material.set_shader_parameter("ship_position", ship if ship.is_finite() else Vector3.ZERO)
		if camera != _last_camera:
			material.set_shader_parameter("camera_position", camera if camera.is_finite() else Vector3.ZERO)
		if ship.is_finite() != _ship_valid:
			material.set_shader_parameter("ship_valid", ship.is_finite())
		if camera.is_finite() != _camera_valid:
			material.set_shader_parameter("camera_valid", camera.is_finite())
	_last_ship = ship
	_last_camera = camera
	_ship_valid = ship.is_finite()
	_camera_valid = camera.is_finite()
	for node: MeshInstance3D in chunks:
		if not node.name.begins_with("WhiteGoldCore"):
			node.visible = not _camera_valid or _bounds_distance_squared(node, camera) < RIBBON_DETAIL_DISTANCE * RIBBON_DETAIL_DISTANCE
	for node: MultiMeshInstance3D in sparks:
		node.visible = not _camera_valid or _bounds_distance_squared(node, camera) < SPARK_DISTANCE * SPARK_DISTANCE
	for node: MeshInstance3D in fans:
		node.visible = not _camera_valid or _bounds_distance_squared(node, camera) < FAN_DISTANCE * FAN_DISTANCE


func _bounds_distance_squared(node: GeometryInstance3D, camera: Vector3) -> float:
	var box: AABB = node.custom_aabb
	var p: Vector3 = camera - node.position
	var nearest := Vector3(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y), clampf(p.z, box.position.z, box.end.z))
	return p.distance_squared_to(nearest)
