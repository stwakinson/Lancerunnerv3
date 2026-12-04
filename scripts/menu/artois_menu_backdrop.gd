extends Node3D
## Bounded title-screen scenery. No simulation, market, combat, or save state.

const LocalModels = preload("res://scripts/artois/artois_local_models.gd")
const BATTLESHIP_TEXTURE := "res://assets/artois/menu/valois_battleship.png"
const BATTLESHIP_POSITION := Vector3(84.0, 39.0, -260.0)
const BATTLESHIP_WIDTH := 296.0
const TRAFFIC_COUNT := 26
const GATE_POINTS: Array[Vector3] = [
	Vector3(122.0, -64.0, -142.0),
	Vector3(131.0, -50.0, -210.0),
	Vector3(141.0, -34.0, -294.0),
	Vector3(152.0, -18.0, -390.0),
]

var camera: Camera3D
var battleship: Sprite3D
var planet: MeshInstance3D
var traffic: Array[Node3D] = []
var elapsed: float = 0.0
var gates: Array[Node3D] = []
var sky_material: ShaderMaterial

var _models: RefCounted = LocalModels.new()
var _routes: Array[Dictionary] = []
var _filament_material: ShaderMaterial
var _battleship_loaded: bool = false
var _asset_retry: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_planet()
	_build_battleship()
	_build_gates()
	_build_traffic()
	camera = Camera3D.new()
	camera.name = "MenuCamera"
	camera.fov = 55.0
	camera.near = 0.5
	camera.far = 1800.0
	camera.current = true
	add_child(camera)
	advance(0.0)


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/benchmark/nebula.gdshader")
	sky_material.set_shader_parameter("panorama", preload("res://assets/benchmark/artois_nebula.png"))
	sky_material.set_shader_parameter("longitude_offset", 0.22)
	sky_material.set_shader_parameter("brightness", 0.57)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8195b3")
	environment.ambient_light_energy = 0.46
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	environment.glow_intensity = 0.25
	environment.glow_hdr_threshold = 1.25
	var world_environment := WorldEnvironment.new()
	world_environment.name = "MenuEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.name = "DistantAmberSun"
	key.light_color = Color("ffe0ae")
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-28.0, -35.0, 0.0)
	key.shadow_enabled = false
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.name = "OrbitalBlueFill"
	fill.light_color = Color("6e95d1")
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(22.0, 125.0, 0.0)
	add_child(fill)


func _build_planet() -> void:
	planet = MeshInstance3D.new()
	planet.name = "ArtoisPlanet"
	var sphere := SphereMesh.new()
	sphere.radius = 260.0
	sphere.height = 520.0
	sphere.radial_segments = 112
	sphere.rings = 56
	planet.mesh = sphere
	planet.position = Vector3(0.0, -245.0, -510.0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/benchmark/planet.gdshader")
	material.set_shader_parameter("surface_map", preload("res://assets/textures/planet/Planet_Jupiter_4k.jpg"))
	material.set_shader_parameter("sunlight", Vector3(0.7, 0.5, 0.32))
	planet.material_override = material
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(planet)
	var atmosphere := MeshInstance3D.new()
	atmosphere.name = "AtmosphericLimb"
	atmosphere.mesh = sphere
	atmosphere.scale = Vector3.ONE * 1.014
	var rim := ShaderMaterial.new()
	rim.shader = preload("res://shaders/benchmark/atmosphere.gdshader")
	atmosphere.material_override = rim
	atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.add_child(atmosphere)


func _build_battleship() -> void:
	battleship = Sprite3D.new()
	battleship.name = "ValoisBattleship"
	battleship.position = BATTLESHIP_POSITION
	battleship.centered = true
	battleship.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	battleship.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	battleship.shaded = false
	battleship.double_sided = true
	battleship.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	battleship.alpha_scissor_threshold = 0.15
	battleship.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	battleship.modulate = Color(0.92, 0.94, 1.0, 1.0)
	battleship.visible = false
	add_child(battleship)
	load_battleship_texture()


func load_battleship_texture() -> bool:
	## Missing art is safe during composition. Once available it loads only once.
	if _battleship_loaded:
		return true
	if not ResourceLoader.exists(BATTLESHIP_TEXTURE):
		return false
	var texture: Texture2D = load(BATTLESHIP_TEXTURE) as Texture2D
	if texture == null or texture.get_width() == 0:
		return false
	battleship.texture = texture
	battleship.pixel_size = BATTLESHIP_WIDTH / float(texture.get_width())
	battleship.visible = true
	_battleship_loaded = true
	return true


func _metal(colour: Color, emission: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.74
	material.metallic = 0.35
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = emission
	return material


func _axis_basis(axis: Vector3) -> Basis:
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
	var right: Vector3 = helper.cross(axis).normalized()
	return Basis(right, axis, right.cross(axis)).orthonormalized()


func _build_gates() -> void:
	var gold: StandardMaterial3D = _metal(Color("efbc67"), 1.3)
	var bronze: StandardMaterial3D = _metal(Color("6b553b"))
	var iron: StandardMaterial3D = _metal(Color("263445"))
	var torus := TorusMesh.new()
	torus.inner_radius = 13.7
	torus.outer_radius = 15.0
	torus.rings = 40
	torus.ring_segments = 6
	var outer := TorusMesh.new()
	outer.inner_radius = 16.0
	outer.outer_radius = 17.0
	outer.rings = 40
	outer.ring_segments = 6
	var brace_mesh := BoxMesh.new()
	brace_mesh.size = Vector3(3.0, 4.0, 2.7)
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(1.3, 0.6, 2.9)
	for index: int in range(GATE_POINTS.size()):
		var gate := Node3D.new()
		gate.name = "GoldenGate%02d" % index
		gate.position = GATE_POINTS[index]
		var tangent: Vector3 = Vector3(0.11, 0.17, -0.98).normalized()
		gate.basis = _axis_basis(tangent)
		add_child(gate)
		gates.append(gate)
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = gold
		ring.position.y = -0.9
		gate.add_child(ring)
		var frame := MeshInstance3D.new()
		frame.mesh = outer
		frame.material_override = bronze
		frame.position.y = 0.9
		gate.add_child(frame)
		for arm: int in range(4):
			var angle: float = float(arm) * PI / 2.0
			var at := Vector3(cos(angle), 0.0, sin(angle)) * 16.0
			var brace := MeshInstance3D.new()
			brace.mesh = brace_mesh
			brace.material_override = iron
			brace.position = at
			brace.rotation.y = -angle
			gate.add_child(brace)
			var beacon := MeshInstance3D.new()
			beacon.mesh = beacon_mesh
			beacon.material_override = gold
			beacon.position = at - Vector3(0.0, 2.05, 0.0)
			beacon.rotation.y = -angle
			gate.add_child(beacon)
	_filament_material = ShaderMaterial.new()
	_filament_material.shader = preload("res://shaders/menu/orbital_filament.gdshader")
	var core: StandardMaterial3D = _metal(Color("e9c27e"), 1.15)
	var path: Array[Vector3] = [Vector3(118.0, -100.0, -65.0)]
	path.append_array(GATE_POINTS)
	path.append(Vector3(170.0, 8.0, -535.0))
	for index: int in range(path.size() - 1):
		var start: Vector3 = path[index]
		var finish: Vector3 = path[index + 1]
		_add_filament_segment(start, finish, 0.16, core)
		_add_filament_segment(start, finish, 1.2, _filament_material)


func _add_filament_segment(start: Vector3, finish: Vector3, radius: float, material: Material) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = start.distance_to(finish)
	cylinder.radial_segments = 8
	cylinder.rings = 1
	var beam := MeshInstance3D.new()
	beam.name = "OrbitalFilament"
	beam.mesh = cylinder
	beam.material_override = material
	beam.position = (start + finish) * 0.5
	beam.basis = _axis_basis((finish - start).normalized())
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


func _build_traffic() -> void:
	var profiles: Array[String] = ["cog", "valois", "borderlander", "britannian", "cog", "freebooter"]
	for index: int in range(TRAFFIC_COUNT):
		var profile: String = profiles[index % profiles.size()]
		var vessel: MeshInstance3D = _models.call("make", profile) as MeshInstance3D
		vessel.name = "MenuTraffic%02d_%s" % [index, profile]
		var size: float = 0.3 + float(index % 5) * 0.045
		if index >= 12:
			size *= 0.78
		vessel.scale = Vector3.ONE * size
		vessel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(vessel)
		traffic.append(vessel)
		_routes.append({
			"kind": 0 if index < 12 else (1 if index < 20 else 2),
			"offset": fmod(float(index) * 0.381966, 1.0),
			"period": 76.0 + float(index % 7) * 11.0,
			"direction": -1.0 if index % 3 == 0 else 1.0,
			"lane": -3.6 if index % 2 == 0 else 3.6,
			"phase": float(index) * 1.618,
		})


func _route_point(route: Dictionary, progress: float) -> Vector3:
	var lane: float = float(route["lane"])
	var phase: float = float(route["phase"])
	match int(route["kind"]):
		0:
			var start := Vector3(118.0 + lane, -100.0, -65.0)
			var control_a := Vector3(124.0 + lane, -59.0, -155.0)
			var control_b := Vector3(149.0 + lane, -23.0, -355.0)
			var finish := Vector3(220.0 + lane, 42.0, -650.0)
			return start.bezier_interpolate(control_a, control_b, finish, progress)
		1:
			var start := Vector3(-570.0, 24.0 + lane, -510.0)
			var control_a := Vector3(-120.0, 30.0 + lane, -440.0)
			var control_b := Vector3(170.0, 39.0 + lane, -450.0)
			var finish := Vector3(620.0, 15.0 + lane, -570.0)
			return start.bezier_interpolate(control_a, control_b, finish, progress)
		_:
			var angle: float = progress * TAU
			return Vector3(143.0 + cos(angle) * 102.0,
				-18.0 + sin(angle * 2.0 + phase) * 15.0,
				-290.0 + sin(angle) * 85.0)


func advance(delta: float) -> void:
	elapsed += maxf(delta, 0.0)
	if not _battleship_loaded:
		_asset_retry += maxf(delta, 0.0)
		if _asset_retry >= 0.75:
			_asset_retry = 0.0
			load_battleship_texture()
	for index: int in range(traffic.size()):
		var route: Dictionary = _routes[index]
		var travel_sign: float = float(route["direction"])
		var progress: float = fposmod(float(route["offset"]) + elapsed * travel_sign / float(route["period"]), 1.0)
		var at: Vector3 = _route_point(route, progress)
		var ahead: Vector3 = _route_point(route, clampf(progress + 0.001 * travel_sign, 0.0, 1.0))
		traffic[index].position = at
		if at.distance_squared_to(ahead) > 0.000001:
			traffic[index].look_at(ahead, Vector3.UP)
	battleship.position = BATTLESHIP_POSITION + Vector3(0.28 * sin(elapsed * 0.071), 0.45 * sin(elapsed * 0.13), 0.0)
	planet.rotation.y = elapsed * 0.00045
	_filament_material.set_shader_parameter("elapsed", elapsed)
	# Subpixel drift at 640 x 360; camera stays aimed straight down -Z.
	camera.position = Vector3(0.18 * sin(elapsed * 0.045), 0.12 * sin(elapsed * 0.031), 0.0)


func _process(delta: float) -> void:
	advance(delta)
