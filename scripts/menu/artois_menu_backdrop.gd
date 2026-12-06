extends Node3D
## Bounded title-screen scenery. No simulation, market, combat, or save state.

const LocalModels = preload("res://scripts/artois/artois_local_models.gd")
const LaneMotion = preload("res://scripts/menu/menu_orbital_lane.gd")
const Conduit = preload("res://scripts/effects/golden_conduit.gd")
const Capture = preload("res://scripts/effects/golden_conduit_capture.gd")
const GateAperture = preload("res://scripts/effects/golden_gate_aperture.gd")
const BATTLESHIP_TEXTURE := "res://assets/artois/menu/valois_battleship.png"
const BATTLESHIP_POSITION := Vector3(84.0, 39.0, -310.0)
const BATTLESHIP_WIDTH := 296.0
const TRAFFIC_COUNT := 26
const LANE_HEIGHT := 8.0
const GATE_POINTS: Array[Vector3] = [
	Vector3(122.0, -64.0, -142.0),
	Vector3(130.4, -51.12, -211.44),
	Vector3(140.3, -35.94, -293.28),
	Vector3(152.0, -18.0, -390.0),
]

var camera: Camera3D
var battleship: Sprite3D
var planet: MeshInstance3D
var traffic: Array[Node3D] = []
var elapsed: float = 0.0
var gates: Array[Node3D] = []
var sky_material: ShaderMaterial
var sun: MeshInstance3D
var lane_positions: Dictionary[int, PackedVector3Array] = {}
var traffic_state: Array[Dictionary] = []

var _models: RefCounted = LocalModels.new()
var _lane_motion: Array[RefCounted] = []
var _traffic_offsets: Array[float] = []
var conduits: Array[Node3D] = []
var _capture_threads: Array[MeshInstance3D] = []
var apertures: Array[MeshInstance3D] = []
var _entry_apertures: Dictionary[int, MeshInstance3D] = {}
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
	camera.look_at(Vector3(20.0, 7.0, -500.0), Vector3.UP)
	_build_sun()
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
	battleship.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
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


func _build_sun() -> void:
	sun = MeshInstance3D.new()
	sun.name = "ValoisRightSunCorona"
	var quad := QuadMesh.new()
	quad.size = Vector2(260.0, 260.0)
	sun.mesh = quad
	var corona := ShaderMaterial.new()
	corona.shader = preload("res://shaders/benchmark/sun.gdshader")
	sun.material_override = corona
	sun.position = Vector3(650.0, 88.0, -760.0)
	sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun)
	sun.look_at(camera.global_position, Vector3.UP)
	var core := MeshInstance3D.new()
	core.name = "VisibleWarmSolarDisc"
	var sphere := SphereMesh.new()
	sphere.radius = 11.0
	sphere.height = 22.0
	sphere.radial_segments = 40
	sphere.rings = 20
	core.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("fff0c4")
	material.emission_enabled = true
	material.emission = Color("fff0c4")
	material.emission_energy_multiplier = 1.5
	core.material_override = material
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sun.add_child(core)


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
	var axis: Vector3 = GATE_POINTS[0].direction_to(GATE_POINTS[-1])
	var bronze: StandardMaterial3D = _metal(Color("6b553b"))
	var iron: StandardMaterial3D = _metal(Color("263445"))
	var torus := TorusMesh.new()
	torus.inner_radius = 5.4
	torus.outer_radius = 6.1
	torus.rings = 48
	torus.ring_segments = 8
	var outer := TorusMesh.new()
	outer.inner_radius = 6.5
	outer.outer_radius = 7.2
	outer.rings = 48
	outer.ring_segments = 8
	var brace_mesh := BoxMesh.new()
	brace_mesh.size = Vector3(1.4, 1.9, 1.4)
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(0.6, 0.3, 1.5)
	for lane_sign: int in [1, -1]:
		var colour := Color("efbc67") if lane_sign > 0 else Color("c4d8b5")
		var gold: StandardMaterial3D = _metal(colour, 1.3)
		var points := PackedVector3Array()
		for index: int in range(GATE_POINTS.size()):
			var gate := Node3D.new()
			gate.name = "OrbitalGate_%s_%02d" % ["Outbound" if lane_sign > 0 else "Inbound", index]
			gate.position = GATE_POINTS[index] + Vector3.UP * LANE_HEIGHT * float(lane_sign)
			gate.basis = _axis_basis(axis * float(lane_sign))
			gate.set_meta("lane_sign", lane_sign)
			gate.set_meta("gate_index", index)
			gate.set_meta("travel_index", index if lane_sign > 0 else 3 - index)
			gate.set_meta("entrance", index == (0 if lane_sign > 0 else 3))
			add_child(gate)
			gates.append(gate)
			if bool(gate.get_meta("entrance")):
				var aperture: MeshInstance3D = GateAperture.new()
				aperture.name = "WarpEntrance"
				gate.add_child(aperture)
				aperture.configure(5.1)
				apertures.append(aperture)
				_entry_apertures[lane_sign] = aperture
			points.append(gate.position)
			var ring := MeshInstance3D.new()
			ring.mesh = torus
			ring.material_override = gold
			gate.add_child(ring)
			var frame := MeshInstance3D.new()
			frame.mesh = outer
			frame.material_override = bronze
			frame.position.y = 0.8
			gate.add_child(frame)
			for arm: int in range(4):
				var angle: float = float(arm) * PI / 2.0
				var at := Vector3(cos(angle), 0.0, sin(angle)) * 6.8
				var brace := MeshInstance3D.new()
				brace.mesh = brace_mesh
				brace.material_override = iron
				brace.position = at
				brace.rotation.y = -angle
				gate.add_child(brace)
				var beacon := MeshInstance3D.new()
				beacon.mesh = beacon_mesh
				beacon.material_override = gold
				beacon.position = at - Vector3(0.0, 0.98, 0.0)
				beacon.rotation.y = -angle
				gate.add_child(beacon)
		if lane_sign < 0:
			points.reverse()
		lane_positions[lane_sign] = points
		var start: Vector3 = GATE_POINTS[0] + Vector3.UP * LANE_HEIGHT * float(lane_sign)
		var finish: Vector3 = GATE_POINTS[-1] + Vector3.UP * LANE_HEIGHT * float(lane_sign)
		var conduit: Node3D = Conduit.new()
		conduit.name = "MenuGoldenConduit_%s" % lane_sign
		add_child(conduit)
		var gate_alongs: Array[float] = []
		for gate_point in GATE_POINTS: gate_alongs.append(GATE_POINTS[0].distance_to(gate_point))
		conduit.configure(start, finish, float(lane_sign), {"width_scale": 0.25, "weave": false,
			"particle_density": 0.3, "intensity": 0.75, "gate_alongs": gate_alongs})
		conduit.set_style("hybrid")
		conduits.append(conduit)
	for index in 4:
		var capture: MeshInstance3D = Capture.new()
		capture.name = "MenuCaptureThread%02d" % index
		add_child(capture)
		_capture_threads.append(capture)


func _build_traffic() -> void:
	var profiles: Array[String] = ["cog", "valois", "borderlander", "britannian", "cog", "freebooter"]
	for index: int in range(TRAFFIC_COUNT):
		var profile: String = profiles[index % profiles.size()]
		var vessel: MeshInstance3D = _models.call("make", profile) as MeshInstance3D
		vessel.name = "MenuTraffic%02d_%s" % [index, profile]
		vessel.scale = Vector3.ONE * (0.24 + float(index % 4) * 0.035)
		vessel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lane_sign: int = 1 if index % 2 == 0 else -1
		vessel.set_meta("lane_sign", lane_sign)
		add_child(vessel)
		traffic.append(vessel)
		var points: PackedVector3Array = lane_positions[lane_sign]
		var motion: RefCounted = LaneMotion.new()
		motion.call("configure", points[0], points[-1], 8.0 + float(index % 5) * 0.35)
		_lane_motion.append(motion)
		var offset: float = fposmod(float(index >> 1) / 13.0 + (0.07 if lane_sign < 0 else 0.0), 1.0)
		_traffic_offsets.append(offset * float(motion.get("cycle_seconds")))
		traffic_state.append({})


func sample_lane(lane_sign: int, distance: float) -> Vector3:
	## Distance is measured along this direction from its entrance gate.
	var points: PackedVector3Array = lane_positions[lane_sign]
	return points[0] + points[0].direction_to(points[-1]) * distance


func sample_traffic(index: int, at_elapsed: float) -> Dictionary:
	var state: Dictionary = _lane_motion[index].call("sample", at_elapsed + _traffic_offsets[index])
	state["lane_sign"] = int(traffic[index].get_meta("lane_sign"))
	return state


func advance(delta: float) -> void:
	elapsed += maxf(delta, 0.0)
	if not _battleship_loaded:
		_asset_retry += maxf(delta, 0.0)
		if _asset_retry >= 0.75:
			_asset_retry = 0.0
			load_battleship_texture()
	var capture_count := 0
	for aperture in apertures: aperture.set_time(elapsed, camera.global_position)
	for index: int in range(traffic.size()):
		var state: Dictionary = sample_traffic(index, elapsed)
		if state["phase"] == "capturing" and traffic_state[index].get("phase", "") != "capturing":
			_entry_apertures[int(state["lane_sign"])].trigger()
		traffic_state[index] = state
		traffic[index].position = state["position"]
		traffic[index].look_at(traffic[index].position + (state["direction"] as Vector3), Vector3.UP)
		(traffic[index] as GeometryInstance3D).transparency = 1.0 - float(state["opacity"])
		for key: String in ["lane_sign", "along", "speed", "normal_speed", "highway_speed", "phase", "travel_phase", "cruising", "captured"]:
			traffic[index].set_meta(key, state[key])
		if state["phase"] == "capturing" and capture_count < _capture_threads.size():
			var at: Vector3 = state["position"]
			var forward: Vector3 = state["direction"]
			_capture_threads[capture_count].update_ends(at + forward * 12.0,
				at + traffic[index].basis.x * 0.5, elapsed, 0.8, 0.35)
			capture_count += 1
	for index in range(capture_count, _capture_threads.size()): _capture_threads[index].hide()
	planet.rotation.y = elapsed * 0.00045
	for conduit in conduits:
		conduit.set_time(elapsed, Vector3.INF, camera.global_position)
	# Camera and painted battleship remain fixed to avoid texture crawl.


func _process(delta: float) -> void:
	advance(delta)
