extends RefCounted
## Loading-only draw of real material / mesh variants in a private, undisplayed
## viewport. This prepares renderer pipelines; it does not emit gameplay effects.

const Quality = preload("res://scripts/core/render_quality.gd")
const VIEW_SIZE: Vector2i = Vector2i(16, 16)


static func prewarm(parent: Node, sources: Array[GeometryInstance3D]) -> bool:
	## True means the renderer submitted at least one visible draw per source.
	## Headless has no GPU to warm and must never await frame_post_draw.
	if DisplayServer.get_name() == "headless" or not is_instance_valid(parent) or not parent.is_inside_tree():
		return false
	var clones: Array[GeometryInstance3D] = []
	for source: GeometryInstance3D in sources:
		if not is_instance_valid(source):
			continue
		var clone: GeometryInstance3D = _clone_visual(source)
		if clone != null:
			clones.append(clone)
	if clones.is_empty():
		return false

	var view: SubViewport = SubViewport.new()
	view.name = "LoadingRenderWarmup"
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	Quality.apply_3d(view, VIEW_SIZE)
	parent.add_child(view)
	var world: Node3D = Node3D.new()
	view.add_child(world)
	_add_lighting(world)
	var columns: int = ceili(sqrt(float(clones.size())))
	var rows: int = ceili(float(clones.size()) / float(columns))
	for index: int in range(clones.size()):
		var clone: GeometryInstance3D = clones[index]
		world.add_child(clone)
		var column: int = index % columns
		var row: int = floori(float(index) / float(columns))
		var position: Vector3 = Vector3((float(column) - float(columns - 1) * 0.5) * 2.2,
			(float(row) - float(rows - 1) * 0.5) * 2.2, 0.0)
		var bounds: AABB = _mesh_bounds(clone)
		var extent: float = maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var scale_factor: float = 1.6 / maxf(extent, 0.001)
		var basis: Basis = Basis.from_euler(Vector3(0.45, 0.35, 0.0)).scaled(Vector3.ONE * scale_factor)
		clone.transform = Transform3D(basis, position - basis * bounds.get_center())
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(maxi(columns, rows)) * 2.2 + 1.0
	camera.near = 0.1
	camera.far = 20.0
	camera.position = Vector3(0.0, 0.0, 8.0)
	camera.current = true
	world.add_child(camera)
	# UPDATE_ONCE draws even though nobody samples this viewport's texture.
	# No TextureRect, sprite, or visible game-world instance is ever attached.
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_instance_valid(view):
		return false
	var draw_calls: int = view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
		Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var submitted: bool = draw_calls >= clones.size()
	view.free()
	return submitted


static func _clone_visual(source: GeometryInstance3D) -> GeometryInstance3D:
	var clone: GeometryInstance3D
	if source is MeshInstance3D:
		var original: MeshInstance3D = source as MeshInstance3D
		if original.mesh == null:
			return null
		var mesh_instance: MeshInstance3D = MeshInstance3D.new()
		mesh_instance.mesh = original.mesh
		for surface: int in range(original.mesh.get_surface_count()):
			var material: Material = original.get_surface_override_material(surface)
			if material == null:
				material = original.mesh.surface_get_material(surface)
			if material != null:
				mesh_instance.set_surface_override_material(surface, _warm_material(material))
		clone = mesh_instance
	elif source is MultiMeshInstance3D:
		var original: MultiMeshInstance3D = source as MultiMeshInstance3D
		if original.multimesh == null or original.multimesh.mesh == null:
			return null
		var particles: MultiMeshInstance3D = MultiMeshInstance3D.new()
		# Private instance buffers: idle pool data may contain zero-scale transforms,
		# zero visible instances, and transparent colors. Never edit that live data.
		var multimesh: MultiMesh = original.multimesh.duplicate(false) as MultiMesh
		multimesh.instance_count = maxi(1, multimesh.instance_count)
		multimesh.visible_instance_count = 1
		if multimesh.transform_format == MultiMesh.TRANSFORM_3D:
			multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		else:
			multimesh.set_instance_transform_2d(0, Transform2D.IDENTITY)
		if multimesh.use_colors:
			multimesh.set_instance_color(0, Color.WHITE)
		if multimesh.use_custom_data:
			multimesh.set_instance_custom_data(0, Color.WHITE)
		particles.multimesh = multimesh
		clone = particles
	else:
		return null
	clone.material_override = _warm_material(source.material_override)
	clone.material_overlay = _warm_material(source.material_overlay)
	clone.cast_shadow = source.cast_shadow
	clone.gi_mode = source.gi_mode
	clone.layers = 1
	clone.visible = true
	return clone


static func _warm_material(source: Material) -> Material:
	if source == null:
		return null
	var material: Material = source.duplicate(false) as Material
	if material is BaseMaterial3D:
		# Alpha is a uniform; changing it leaves all transparency, blend, emission
		# and vertex-color shader features identical to the actual pooled material.
		var standard: BaseMaterial3D = material as BaseMaterial3D
		var original: BaseMaterial3D = source as BaseMaterial3D
		# Godot omits some inspector-hidden properties when duplicating an
		# unshaded material (notably emission_enabled). Restore the real features.
		standard.transparency = original.transparency
		standard.blend_mode = original.blend_mode
		standard.shading_mode = original.shading_mode
		standard.vertex_color_use_as_albedo = original.vertex_color_use_as_albedo
		standard.emission_enabled = original.emission_enabled
		standard.emission = original.emission
		standard.emission_energy_multiplier = original.emission_energy_multiplier
		var color: Color = standard.albedo_color
		color.a = 1.0
		standard.albedo_color = color
	return material


static func _mesh_bounds(instance: GeometryInstance3D) -> AABB:
	if instance is MeshInstance3D:
		return (instance as MeshInstance3D).mesh.get_aabb()
	return (instance as MultiMeshInstance3D).multimesh.mesh.get_aabb()


static func _add_lighting(world: Node3D) -> void:
	# Match the lit cargo's Artois material path; additive unshaded effects use
	# their own unchanged material features in this same MSAA viewport.
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8da9e5")
	environment.ambient_light_energy = 0.3
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	environment.glow_intensity = 0.45
	environment.glow_hdr_threshold = 1.1
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)
	var key: DirectionalLight3D = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25.0, -25.0, 0.0)
	key.light_color = Color("ffd3b5")
	key.light_energy = 1.25
	key.shadow_enabled = true
	world.add_child(key)
	var rim: DirectionalLight3D = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20.0, 25.0, 0.0)
	rim.light_color = Color("809be6")
	rim.light_energy = 0.55
	world.add_child(rim)
