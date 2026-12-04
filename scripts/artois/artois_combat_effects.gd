extends Node3D
## Bounded, warmed visual debris: no physics bodies, collisions or shadow lights.
const LIMIT := 32
const MAX_PARTICLES := 36
static var _sphere: SphereMesh
static var _torus: TorusMesh
static var _debris_mesh: BoxMesh
var bursts: Array[Dictionary] = []
var _idle: Array[Dictionary] = []
var _pool_ready: bool = false
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.randomize()


func _ready() -> void:
	warmup()


func warmup() -> void:
	## Prepare resources during scene loading, not on an NPC's death frame.
	## Hidden instances do not guarantee first-visible GPU pipeline compilation.
	if _pool_ready:
		return
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 12
		_sphere.rings = 4
		_torus = TorusMesh.new()
		_torus.inner_radius = 0.92
		_torus.outer_radius = 1.0
		_torus.rings = 24
		_torus.ring_segments = 6
		_debris_mesh = BoxMesh.new()
		_debris_mesh.size = Vector3.ONE
	for index: int in range(LIMIT):
		_idle.append(_make_slot(index))
	_pool_ready = true


func warmup_sources() -> Array[GeometryInstance3D]:
	## Representative geometry/materials for a loading-only offscreen draw.
	## Clone these nodes; never reparent them or modify their shared materials.
	warmup()
	var sample: Dictionary = _idle.back() if not _idle.is_empty() else bursts[0]
	return [sample.core as MeshInstance3D, sample.ring as MeshInstance3D,
		sample.particles as MultiMeshInstance3D]


func _make_slot(index: int) -> Dictionary:
	var node := Node3D.new()
	node.name = "BurstSlot%02d" % index
	node.hide()
	add_child(node)
	var core := MeshInstance3D.new()
	core.mesh = _sphere
	var flash: StandardMaterial3D = _material(Color.WHITE)
	core.material_override = flash
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(core)
	var ring := MeshInstance3D.new()
	ring.mesh = _torus
	var halo: StandardMaterial3D = _material(Color.WHITE)
	ring.material_override = halo
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring)
	var particles := MultiMeshInstance3D.new()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _debris_mesh
	multimesh.instance_count = MAX_PARTICLES
	multimesh.visible_instance_count = 0
	particles.multimesh = multimesh
	var debris: StandardMaterial3D = _material(Color.WHITE)
	particles.material_override = debris
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(particles)
	var vectors: Array[Vector3] = []
	var sizes: Array[float] = []
	vectors.resize(MAX_PARTICLES)
	sizes.resize(MAX_PARTICLES)
	return {"node": node, "core": core, "ring": ring, "particles": particles,
		"flash": flash, "halo": halo, "debris": debris, "vectors": vectors,
		"sizes": sizes, "particle_count": 0, "age": 0.0, "life": 0.0,
		"radius": 0.0, "kind": "", "drift": Vector3.ZERO}


func emit_burst(at: Vector3, kind := "destruction", radius := 5.5, drift := Vector3.ZERO) -> void:
	warmup()
	if bursts.size() >= LIMIT:
		_remove(0)
	var burst: Dictionary = _idle.pop_back()
	var major: bool = kind in ["destruction", "missile", "ward_missile", "disruptor"]
	var cool: bool = kind in ["shield", "ward_missile", "disruptor"]
	var colour := Color("8cecff") if cool else Color("ffae52")
	var count: int = MAX_PARTICLES if major else 10
	burst.age = 0.0
	burst.life = 2.8 if kind == "destruction" else (1.1 if major else 0.45)
	burst.radius = radius
	burst.kind = kind
	burst.drift = drift
	burst.particle_count = count
	var node: Node3D = burst.node
	node.position = at
	var flash: StandardMaterial3D = burst.flash
	var halo: StandardMaterial3D = burst.halo
	var debris: StandardMaterial3D = burst.debris
	flash.albedo_color = Color("e6faff") if cool else Color("fff0c5")
	flash.emission = flash.albedo_color
	halo.albedo_color = colour
	halo.emission = colour
	debris.albedo_color = colour
	debris.emission = colour
	var particles: MultiMeshInstance3D = burst.particles
	var multimesh: MultiMesh = particles.multimesh
	multimesh.visible_instance_count = count
	particles.custom_aabb = AABB(Vector3.ONE * -radius * 15.0, Vector3.ONE * radius * 30.0)
	var vectors: Array[Vector3] = burst.vectors
	var sizes: Array[float] = burst.sizes
	for index: int in range(count):
		var direction := Vector3(_random.randf_range(-1, 1), _random.randf_range(-1, 1), _random.randf_range(-1, 1)).normalized()
		vectors[index] = direction * radius * _random.randf_range(2.0, 5.0)
		sizes[index] = radius * _random.randf_range(0.035, 0.12)
		multimesh.set_instance_color(index, colour.lerp(Color("fff4dc"), _random.randf() * 0.8))
	bursts.append(burst)
	_update(burst)
	node.show()


func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = colour
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 2.0
	material.vertex_color_use_as_albedo = true
	return material


func advance(delta: float) -> void:
	for index: int in range(bursts.size() - 1, -1, -1):
		var burst: Dictionary = bursts[index]
		burst.age += delta
		if burst.age >= burst.life:
			_remove(index)
			continue
		var node: Node3D = burst.node
		node.position += (burst.drift as Vector3) * delta
		_update(burst)


func _update(burst: Dictionary) -> void:
	var age: float = burst.age
	var progress: float = age / burst.life
	var radius: float = burst.radius
	var core: MeshInstance3D = burst.core
	var ring: MeshInstance3D = burst.ring
	var flash: StandardMaterial3D = burst.flash
	var halo: StandardMaterial3D = burst.halo
	var debris: StandardMaterial3D = burst.debris
	if age < 0.28:
		core.show()
		core.scale = Vector3.ONE * maxf(0.01, radius * (0.35 + age * 4.5))
		flash.albedo_color.a = pow(maxf(0.0, 1.0 - age / 0.28), 2)
	elif core.visible:
		core.hide()
		flash.albedo_color.a = 0.0
	if age < 0.65:
		ring.show()
		ring.scale = Vector3.ONE * radius * (0.4 + age * 6.0)
		halo.albedo_color.a = maxf(0.0, 1.0 - age / 0.65) * 0.65
	elif ring.visible:
		ring.hide()
		halo.albedo_color.a = 0.0
	debris.albedo_color.a = pow(1.0 - progress, 1.5)
	var particles: MultiMeshInstance3D = burst.particles
	var mesh: MultiMesh = particles.multimesh
	var vectors: Array[Vector3] = burst.vectors
	var sizes: Array[float] = burst.sizes
	var count: int = burst.particle_count
	for index: int in range(count):
		var size: float = sizes[index] * maxf(0.05, 1.0 - progress)
		var orientation := Basis.from_euler(Vector3(age * (index + 1), age * 2.0, age * 0.7)).scaled(Vector3(size, size, size * 2.5))
		mesh.set_instance_transform(index, Transform3D(orientation, vectors[index] * age))


func _remove(index: int) -> void:
	var burst: Dictionary = bursts[index]
	(burst.node as Node3D).hide()
	bursts.remove_at(index)
	_idle.append(burst)
