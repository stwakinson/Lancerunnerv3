extends MeshInstance3D
## A reusable capture ribbon. Endpoints and time change; the mesh never rebuilds.
const CAPTURE_SHADER = preload("res://shaders/conduit/capture_thread.gdshader")
static var _ribbons: ArrayMesh
var _material: ShaderMaterial


func _ready() -> void:
	_prepare()
	hide()


func _prepare() -> void:
	if mesh != null: return
	if _ribbons == null:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for strand in 5:
			var segments := 48 if strand < 3 else 20
			for segment in segments:
				var a := float(segment) / float(segments)
				var b := float(segment + 1) / float(segments)
				for point in [Vector2(a, -1), Vector2(b, -1), Vector2(b, 1), Vector2(a, -1), Vector2(b, 1), Vector2(a, 1)]:
					surface.set_normal(Vector3.BACK)
					surface.set_color(Color(float(strand) / 4.0, 1, 1, 1))
					surface.set_uv(Vector2(point.x, point.y * 0.5 + 0.5))
					surface.add_vertex(Vector3(point.y, point.x, 0))
		_ribbons = surface.commit()
	mesh = _ribbons
	_material = ShaderMaterial.new()
	_material.shader = CAPTURE_SHADER
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func update_ends(start: Vector3, finish: Vector3, time: float, amount := 1.0, scale_factor := 1.0) -> void:
	_prepare()
	if not start.is_finite() or not finish.is_finite() or start.distance_squared_to(finish) < 0.0001 or amount <= 0.0:
		hide()
		return
	global_transform = Transform3D(Basis.IDENTITY, start)
	var delta := finish - start
	var width := maxf(0.05, scale_factor)
	custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).expand(delta).grow(12.0 * width)
	_material.set_shader_parameter("end_delta", delta)
	_material.set_shader_parameter("clock", time)
	_material.set_shader_parameter("strength", clampf(amount, 0, 1))
	_material.set_shader_parameter("width_scale", width)
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera != null: _material.set_shader_parameter("camera_local", camera.global_position - start)
	show()
