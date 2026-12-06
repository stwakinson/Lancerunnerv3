extends MeshInstance3D
## A shallow, bowed entrance lens. Geometry is shared; only its shader clock moves.
const APERTURE_SHADER = preload("res://shaders/conduit/gate_aperture.gdshader")
const RADIAL_STEPS := 12
const ANGULAR_STEPS := 64
const BOW_DEPTH := 0.18
const PULSE_TIME := 0.32
static var _unit_lens: ArrayMesh
var radius: float = 18.5
var clock: float = 0.0
var _pulse_at: float = -INF
var _material: ShaderMaterial


func _ready() -> void:
	configure(radius)


func configure(value: float = 18.5) -> void:
	radius = clampf(value, 0.1, 1000.0) if is_finite(value) else 18.5
	if _unit_lens == null:
		_unit_lens = _build_lens()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = APERTURE_SHADER
	mesh = _unit_lens
	material_override = _material
	scale = Vector3.ONE * radius
	custom_aabb = AABB(Vector3(-1.02, -0.215, -1.02), Vector3(2.04, 0.26, 2.04))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_time(clock)


func set_time(value: float, observer_world: Vector3 = Vector3.INF) -> void:
	if not is_finite(value): return
	if _material == null: configure(radius)
	if value < clock: _pulse_at = -INF
	clock = value
	_material.set_shader_parameter("clock", clock)
	var pulse := clampf(1.0 - (clock - _pulse_at) / PULSE_TIME, 0.0, 1.0) if is_finite(_pulse_at) and clock >= _pulse_at else 0.0
	_material.set_shader_parameter("capture_pulse", pulse)
	var valid := observer_world.is_finite() and is_inside_tree()
	_material.set_shader_parameter("observer_valid", valid)
	if valid: _material.set_shader_parameter("observer_local", to_local(observer_world))


func trigger() -> void:
	_pulse_at = clock
	if _material == null: configure(radius)
	_material.set_shader_parameter("capture_pulse", 1.0)


static func _build_lens() -> ArrayMesh:
	var vertices := PackedVector3Array([Vector3(0, -BOW_DEPTH, 0)])
	var normals := PackedVector3Array([Vector3.DOWN])
	var uvs := PackedVector2Array([Vector2(0.5, 0.5)])
	var indices := PackedInt32Array()
	for ring in range(1, RADIAL_STEPS + 1):
		var r := float(ring) / float(RADIAL_STEPS)
		for segment in range(ANGULAR_STEPS):
			var angle := TAU * float(segment) / float(ANGULAR_STEPS)
			var x := cos(angle) * r
			var z := sin(angle) * r
			vertices.append(Vector3(x, -BOW_DEPTH * (1.0 - r * r), z))
			normals.append(Vector3(2.0 * BOW_DEPTH * x, -1.0, 2.0 * BOW_DEPTH * z).normalized())
			uvs.append(Vector2(x, z) * 0.5 + Vector2(0.5, 0.5))
	for segment in range(ANGULAR_STEPS):
		var next := (segment + 1) % ANGULAR_STEPS
		indices.append_array(PackedInt32Array([0, 1 + next, 1 + segment]))
	for ring in range(1, RADIAL_STEPS):
		var inner := 1 + (ring - 1) * ANGULAR_STEPS
		var outer := inner + ANGULAR_STEPS
		for segment in range(ANGULAR_STEPS):
			var next := (segment + 1) % ANGULAR_STEPS
			indices.append_array(PackedInt32Array([inner + segment, outer + next, outer + segment,
				inner + segment, inner + next, outer + next]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
