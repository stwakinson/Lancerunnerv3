extends Node3D
## A deterministic art stage: shared native ships, six fixed traffic actors,
## two conduits, and one hero. No combat, inventory, saves, or physics state.

const Conduit = preload("res://scripts/effects/golden_conduit.gd")
const Warden = preload("res://scripts/ships/warden_pixel_ship.gd")
const LocalModels = preload("res://scripts/artois/artois_local_models.gd")
const LaneMotion = preload("res://scripts/menu/menu_orbital_lane.gd")
const GateAperture = preload("res://scripts/effects/golden_gate_aperture.gd")
const ROUTE_START: Vector3 = Vector3.ZERO
const ROUTE_END: Vector3 = Vector3(0, 0, -650)
const LANE_HEIGHT: float = 40.0
const DEFAULT_TIME: float = 3.62
const VIEW_TIMES: Dictionary[String, float] = {"overview": 3.62, "approach": 1.55, "ride": 3.95, "breakout": 3.95}

var route_length_m: float = 650.0
var lane_separation_m: float = 80.0
var elapsed: float = DEFAULT_TIME
var style: String = "hybrid"
var view_name: String = "overview"
var hero: Node3D
var camera: Camera3D
var conduits: Array[Node3D] = []
var traffic: Array[Node3D] = []
var gates: Array[MeshInstance3D] = []
var apertures: Array[MeshInstance3D] = []
var hero_state: Dictionary = {}

var _hero_motion: RefCounted = LaneMotion.new()
var _traffic_motion: Array[RefCounted] = []
var _models: RefCounted = LocalModels.new()
var _gate_mesh: ArrayMesh
var _capture: Node3D
var _hero_phase := ""


func _ready() -> void:
	_build_environment()
	_build_planet()
	_build_conduits()
	_build_gates()
	_build_ships()
	_build_camera()
	var capture_path: String = "res://scripts/effects/golden_conduit_capture.gd"
	if ResourceLoader.exists(capture_path):
		var capture_script: Script = load(capture_path) as Script
		_capture = capture_script.new() as Node3D
		_capture.name = "HeroCaptureThread"
		add_child(_capture)
	set_time(DEFAULT_TIME)


func _build_environment() -> void:
	var sky_material: ShaderMaterial = ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/benchmark/nebula.gdshader")
	sky_material.set_shader_parameter("panorama", preload("res://assets/benchmark/artois_nebula.png"))
	sky_material.set_shader_parameter("brightness", 0.24)
	sky_material.set_shader_parameter("longitude_offset", 0.68)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("829ac2")
	environment.ambient_light_energy = 0.52
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	environment.glow_intensity = 0.3
	environment.glow_hdr_threshold = 1.1
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.name = "IndigoVault"
	world_environment.environment = environment
	add_child(world_environment)
	var key: DirectionalLight3D = DirectionalLight3D.new()
	key.name = "AmberKey"
	key.rotation_degrees = Vector3(-28, -36, 0)
	key.light_color = Color("ffe2af")
	key.light_energy = 1.5
	key.shadow_enabled = false
	add_child(key)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.name = "BlueFill"
	fill.rotation_degrees = Vector3(20, 130, 0)
	fill.light_color = Color("8da9e0")
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)


func _build_planet() -> void:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 650.0
	sphere.height = 1300.0
	sphere.radial_segments = 80
	sphere.rings = 40
	var planet: MeshInstance3D = MeshInstance3D.new()
	planet.name = "DistantArtoisLimb"
	planet.mesh = sphere
	planet.position = Vector3(-720, -850, -560)
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://shaders/benchmark/planet.gdshader")
	material.set_shader_parameter("surface_map", preload("res://assets/textures/planet/Planet_Jupiter_4k.jpg"))
	material.set_shader_parameter("sunlight", Vector3(0.5, 0.6, 0.3))
	planet.material_override = material
	add_child(planet)
	var atmosphere: MeshInstance3D = MeshInstance3D.new()
	atmosphere.name = "BlueAtmosphericRim"
	atmosphere.mesh = sphere
	atmosphere.scale = Vector3.ONE * 1.009
	atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim: ShaderMaterial = ShaderMaterial.new()
	rim.shader = preload("res://shaders/benchmark/atmosphere.gdshader")
	atmosphere.material_override = rim
	planet.add_child(atmosphere)


func _build_conduits() -> void:
	for sign_value: float in [1.0, -1.0]:
		var conduit: Node3D = Conduit.new()
		conduit.name = "OutboundGold" if sign_value > 0.0 else "InboundGold"
		add_child(conduit)
		conduit.call("configure", ROUTE_START + Vector3.UP * LANE_HEIGHT * sign_value,
			ROUTE_END + Vector3.UP * LANE_HEIGHT * sign_value, sign_value,
			{"width_scale": 1.2, "weave": true, "particle_density": 1.0, "gate_alongs": [0.0, 325.0, 650.0]})
		conduit.call("set_style", style)
		conduits.append(conduit)


func _material(color: String, glow: bool = false) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = 0.84
	material.metallic = 0.15
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		material.emission = Color(color)
		material.emission_energy_multiplier = 1.3
	return material


func _build_gates() -> void:
	_gate_mesh = _make_gate_mesh()
	for sign_value: float in [1.0, -1.0]:
		for along: float in [0.0, 325.0, 650.0]:
			var gate: MeshInstance3D = MeshInstance3D.new()
			gate.name = "Gate_%s_%03d" % ["Upper" if sign_value > 0.0 else "Lower", roundi(along)]
			gate.mesh = _gate_mesh
			gate.position = Vector3(0, LANE_HEIGHT * sign_value, -along)
			# Torus normal is local Y; face the direction of the paired stream.
			gate.rotation_degrees.x = -90.0 if sign_value > 0.0 else 90.0
			gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(gate)
			gates.append(gate)
			if is_equal_approx(along, 0.0 if sign_value > 0.0 else route_length_m):
				var aperture: MeshInstance3D = GateAperture.new()
				aperture.name = "WarpEntrance"
				gate.add_child(aperture)
				aperture.configure(20.3)
				apertures.append(aperture)


func _make_gate_mesh() -> ArrayMesh:
	# All buttresses and rivets share four surfaces, rather than separate draws.
	var surfaces: Array[SurfaceTool] = []
	for index: int in range(4):
		var surface: SurfaceTool = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces.append(surface)
	var iron_ring: TorusMesh = TorusMesh.new()
	iron_ring.inner_radius = 22.0
	iron_ring.outer_radius = 26.0
	iron_ring.rings = 48
	iron_ring.ring_segments = 8
	surfaces[0].append_from(iron_ring, 0, Transform3D.IDENTITY)
	var brass_ring: TorusMesh = TorusMesh.new()
	brass_ring.inner_radius = 24.0
	brass_ring.outer_radius = 25.25
	brass_ring.rings = 48
	brass_ring.ring_segments = 6
	for depth: float in [-2.2, 2.2]:
		surfaces[1].append_from(brass_ring, 0, Transform3D(Basis.IDENTITY, Vector3(0, depth, 0)))
	var light_ring: TorusMesh = TorusMesh.new()
	light_ring.inner_radius = 20.6
	light_ring.outer_radius = 21.2
	light_ring.rings = 48
	light_ring.ring_segments = 5
	for depth: float in [-2.0, 2.0]:
		surfaces[2].append_from(light_ring, 0, Transform3D(Basis.IDENTITY, Vector3(0, depth, 0)))
	var buttress: BoxMesh = BoxMesh.new()
	buttress.size = Vector3(7, 8, 5)
	var plate: BoxMesh = BoxMesh.new()
	plate.size = Vector3(7.3, 1, 5.3)
	var rivet: BoxMesh = BoxMesh.new()
	rivet.size = Vector3(0.9, 0.9, 0.9)
	for index: int in range(8):
		var angle: float = float(index) * TAU / 8.0
		var part_basis: Basis = Basis(Vector3.UP, -angle)
		var radial: Vector3 = Vector3(cos(angle), 0, sin(angle))
		surfaces[0].append_from(buttress, 0, Transform3D(part_basis, radial * 25.0))
		for depth: float in [-4.2, 4.2]:
			surfaces[1].append_from(plate, 0, Transform3D(part_basis, radial * 25.0 + Vector3.UP * depth))
			for offset: float in [-1.8, 1.8]:
				var tangent: Vector3 = Vector3(-radial.z, 0, radial.x)
				surfaces[3].append_from(rivet, 0, Transform3D(Basis.IDENTITY, radial * 25.0 + Vector3.UP * depth + tangent * offset))
	var finial: PrismMesh = PrismMesh.new()
	finial.size = Vector3(8.0, 7.0, 13.0)
	for index: int in range(4):
		var angle: float = float(index) * PI * 0.5
		var radial: Vector3 = Vector3(sin(angle), 0, cos(angle))
		surfaces[1].append_from(finial, 0, Transform3D(Basis(Vector3.UP, angle), radial * 29.0))
	var materials: Array[StandardMaterial3D] = [
		_material("253244"), _material("ab8048"), _material("f4c875", true), _material("ead8ae")]
	var result: ArrayMesh = ArrayMesh.new()
	for index: int in range(surfaces.size()):
		surfaces[index].set_material(materials[index])
		surfaces[index].commit(result)
	return result


func _build_ships() -> void:
	hero = Warden.new()
	hero.name = "HeroWarden"
	add_child(hero)
	_disable_ship_shadows(hero)
	_hero_motion.call("configure", Vector3(0, LANE_HEIGHT, 0), Vector3(0, LANE_HEIGHT, -650), 35.0)
	var profiles: Array[String] = ["cog", "valois", "britannian", "cog", "borderlander", "valois_guard"]
	for index: int in range(6):
		var sign_value: float = 1.0 if index % 2 == 0 else -1.0
		var vessel: Node3D = _models.call("make", profiles[index]) as Node3D
		vessel.name = "Traffic%02d" % index
		vessel.set_meta("lane_sign", sign_value)
		vessel.set_meta("time_offset", float(index) * 1.43 + 0.8)
		add_child(vessel)
		_disable_ship_shadows(vessel)
		traffic.append(vessel)
		var motion: RefCounted = LaneMotion.new()
		var entry: Vector3 = Vector3(0, LANE_HEIGHT * sign_value, 0 if sign_value > 0.0 else -650)
		var finish: Vector3 = Vector3(0, LANE_HEIGHT * sign_value, -650 if sign_value > 0.0 else 0)
		motion.call("configure", entry, finish, 22.0 + float(index % 3) * 3.0)
		_traffic_motion.append(motion)


func _disable_ship_shadows(ship: Node3D) -> void:
	if ship is GeometryInstance3D:
		(ship as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for visual: Node in ship.find_children("*", "GeometryInstance3D", true, false):
		(visual as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "StudyCamera"
	camera.near = 0.3
	camera.far = 4500.0
	camera.fov = 47.0
	camera.current = true
	add_child(camera)


func set_style(value: String) -> void:
	if value not in ["braid", "cathedral", "hybrid"]:
		return
	style = value
	for conduit: Node3D in conduits:
		conduit.call("set_style", style)


func set_view(value: String) -> void:
	if not VIEW_TIMES.has(value):
		return
	view_name = value
	set_time(VIEW_TIMES[value])


func advance(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	set_time(elapsed + delta)


func set_time(value: float) -> void:
	if not is_finite(value):
		return
	elapsed = maxf(0.0, value)
	hero_state = _hero_motion.call("sample", elapsed)
	_place_ship(hero, hero_state, 0, 1.0)
	if view_name == "breakout":
		hero.position += Vector3(62.0 + sin(elapsed * 0.8) * 9.0, 9.0, -4.0)
		hero.look_at(hero.position + Vector3(0.8, 0.12, -0.6), Vector3.UP)
	for index: int in range(traffic.size()):
		var vessel: Node3D = traffic[index]
		var state: Dictionary = _traffic_motion[index].call("sample", elapsed + float(vessel.get_meta("time_offset")))
		_place_ship(vessel, state, 0 if float(vessel.get_meta("lane_sign")) > 0.0 else 1, float(vessel.get_meta("lane_sign")))
	_update_camera()
	for conduit: Node3D in conduits:
		conduit.call("set_time", elapsed, hero.global_position, camera.global_position)
	for aperture in apertures: aperture.set_time(elapsed, camera.global_position)
	if str(hero_state.phase) == "capturing" and _hero_phase != "capturing": apertures[0].trigger()
	_hero_phase = str(hero_state.phase)
	if _capture != null:
		var phase: String = str(hero_state.phase)
		var capturing: bool = phase == "capturing" or view_name == "breakout"
		_capture.visible = capturing
		if capturing:
			var ahead: float = clampf(float(hero_state.along) + 45.0, 0.0, route_length_m)
			var origin: Vector3 = conduits[0].call("sample_center", ahead, elapsed)
			_capture.call("update_ends", origin, hero.global_position + Vector3(0, 2, 0), elapsed,
				0.85 if view_name == "breakout" else 0.6, 1.0)


func _place_ship(ship: Node3D, state: Dictionary, lane: int, sign_value: float) -> void:
	var along: float = float(state.along)
	var source_along: float = along if sign_value > 0.0 else route_length_m - along
	var travel_direction: Vector3 = state.direction
	var ship_at: Vector3 = state.position
	if along >= 0.0 and along <= route_length_m:
		ship_at = conduits[lane].call("sample_center", source_along, elapsed)
		var ahead: float = clampf(source_along + sign_value * 2.0, 0.0, route_length_m)
		var next: Vector3 = conduits[lane].call("sample_center", ahead, elapsed)
		if ship_at.distance_squared_to(next) > 0.001:
			travel_direction = ship_at.direction_to(next)
	ship.position = ship_at
	ship.look_at(ship_at + travel_direction, Vector3.UP)
	ship.visible = float(state.opacity) > 0.025


func _update_camera() -> void:
	match view_name:
		"approach":
			camera.fov = 53.0
			camera.position = Vector3(56, 76, 122)
			camera.look_at(Vector3(-5, 35, -100), Vector3.UP)
		"ride":
			camera.fov = 56.0
			camera.position = hero.position + Vector3(14, 10, 36)
			camera.look_at(hero.position + Vector3(0, 2, -55), Vector3.UP)
		"breakout":
			camera.fov = 52.0
			camera.position = hero.position + Vector3(55, 28, 78)
			camera.look_at(hero.position + Vector3(-32, -3, -40), Vector3.UP)
		_:
			camera.fov = 47.0
			camera.position = Vector3(270, 145, 125)
			camera.look_at(Vector3(0, -1, -270), Vector3.UP)
