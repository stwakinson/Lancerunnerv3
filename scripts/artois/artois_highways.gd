class_name ArtoisHighways
extends Node3D
## Bidirectional filament routes, swept gate capture and a damped magnetic pull.
const Joining = preload("res://scripts/artois/artois_filament_join.gd")
const Conduit = preload("res://scripts/effects/golden_conduit.gd")
const GateAperture = preload("res://scripts/effects/golden_gate_aperture.gd")
const TrialBridge = preload("res://scripts/artois/tradeway_bridge.gd")
const RiverShader = preload("res://shaders/artois/tradeway_river.gdshader")
const TRIAL_ROUTE := "caulers_junction"
const LANE_HEIGHT := 40.0
const ACCELERATION := 110.0
const EXIT_SPEED := 85.0
var joining: Node3D
const SPEED := 350.0 # Ten times standard 35 m/s thrust.
const ENTRY_RADIUS := 18.0
const REENTRY_DELAY := 1.4
var world: Node3D
var routes: Array[Dictionary] = []
var gates := {}
var active_route := -1
var travel_sign := 1.0
var lockout := 0.0
var conduits: Array[Node3D] = []
var apertures: Array[MeshInstance3D] = []
var visual_style := "hybrid"
var river_material: ShaderMaterial
var _time := 0.0


func configure(space: Node3D) -> void:
	world = space
	for entry in world.layout.highways:
		var start: Vector3 = world.layout.world({"map": entry.from})
		var end: Vector3 = world.layout.world({"map": entry.to})
		var axis := start.direction_to(end)
		var route := {"id": entry.id, "name": entry.name, "start": start, "end": end, "axis": axis, "length": start.distance_to(end)}
		routes.append(route)
		for endpoint in ["a", "b"]:
			for entrance in [true, false]:
				var id: String = "highway_" + str(entry.id) + "_" + endpoint + ("" if entrance else "_exit")
				var lane_sign := (1.0 if endpoint == "a" else -1.0) * (1.0 if entrance else -1.0)
				var at := (start if endpoint == "a" else end) + Vector3.UP * LANE_HEIGHT * lane_sign
				var inward := axis * lane_sign
				gates[id] = {"position": at, "axis": inward, "route": routes.size() - 1, "sign": lane_sign, "entrance": entrance}
				var gate := _gate(id, at, inward)
				world.landmarks[id] = gate
		for lane_sign in [1.0, -1.0]:
			var visual: Dictionary = route.duplicate()
			visual.start += Vector3.UP * LANE_HEIGHT * lane_sign
			visual.end += Vector3.UP * LANE_HEIGHT * lane_sign
			visual.sign = lane_sign
			_build_filament(visual)
	joining = Joining.new()
	add_child(joining)
	joining.highways = self



func attached() -> bool:
	return active_route >= 0


func direction() -> Vector3:
	return routes[active_route].axis * travel_sign if attached() else Vector3.ZERO


func approach_position(id: String) -> Vector3:
	var gate: Dictionary = gates[id]
	return gate.position - gate.axis * 90.0


func tick(delta: float) -> void:
	lockout = maxf(0.0, lockout - delta)
	_time += delta
	if river_material != null:
		river_material.set_shader_parameter("clock", _time)
	for conduit: Node3D in conduits:
		conduit.set_time(_time, world.ship.global_position, world.camera.global_position)
	for aperture in apertures:
		aperture.set_time(_time, world.camera.global_position)
	joining.advance(delta)


func set_style(style: String) -> void:
	if style not in ["braid", "cathedral", "hybrid"]: return
	visual_style = style
	for conduit: Node3D in conduits:
		conduit.set_style(style)


func try_enter(from: Vector3, to: Vector3) -> bool:
	if attached() or lockout > 0 or world.combat.dead or world.disruption_remaining > 0: return false
	var movement := to - from
	var best := INF
	var chosen := ""
	for id in gates:
		var candidate_gate: Dictionary = gates[id]
		if not candidate_gate.entrance: continue
		var towards: float = movement.dot(candidate_gate.axis)
		if towards <= 0.00001: continue
		var before: float = (from - candidate_gate.position).dot(candidate_gate.axis)
		var after: float = (to - candidate_gate.position).dot(candidate_gate.axis)
		if before > 0 or after < 0: continue
		if (-world.ship.basis.z).dot(candidate_gate.axis) < 0.2: continue
		var fraction := -before / towards
		var crossing := from.lerp(to, fraction)
		if not _inside_entrance(crossing, candidate_gate): continue
		if fraction < best:
			best = fraction
			chosen = id
	if chosen.is_empty(): return false
	var gate: Dictionary = gates[chosen]
	var aperture := world.landmarks[chosen].get_node_or_null("WarpEntrance") as MeshInstance3D
	if aperture != null: aperture.trigger()
	active_route = gate.route
	travel_sign = gate.sign
	world.cancel_cruise()
	world.autopilot = false
	world.cancel_dodge()
	world.reset_taps()
	var destination := "highway_" + str(routes[active_route].id) + ("_b_exit" if travel_sign > 0 else "_a_exit")
	world.select_target(destination)
	joining.emit_join(world.ship, active_route, travel_sign)
	world.arrival_message = "FILAMENT CAPTURE / TAB + DIRECTION TO BREAK FREE"
	return true


func _inside_entrance(crossing: Vector3, gate: Dictionary) -> bool:
	var offset: Vector3 = crossing - gate.position
	if routes[gate.route].id == TRIAL_ROUTE and gate.sign > 0:
		var across := _axis_basis(gate.axis).x
		return absf(offset.dot(across)) < TrialBridge.HALF_WIDTH and absf(offset.y) < TrialBridge.HALF_HEIGHT
	return offset.length() <= ENTRY_RADIUS


func advance(delta: float, steering: Vector2) -> void:
	if not attached(): return
	var route := routes[active_route]
	var axis := direction()
	# Small integration steps keep the spring stable during a slow frame.
	var steps := maxi(1, ceili(delta / (1.0 / 60.0)))
	var step := delta / steps
	for i in steps:
		var along: float = (world.ship.position - route.start).dot(route.axis)
		var centre := lane_point(active_route, along, travel_sign)
		var offset: Vector3 = world.ship.position - centre
		var forward_speed: float = world.velocity.dot(axis)
		var lateral: Vector3 = world.velocity - axis * forward_speed
		var input: Vector3 = world.ship.basis.x * steering.x + world.ship.basis.y * steering.y
		input -= axis * input.dot(axis)
		lateral += (-offset * 22.0 - lateral * 8.0 + input * 45.0) * step
		var remaining: float = route.length - along if travel_sign > 0 else along
		var desired_speed := minf(SPEED, sqrt(EXIT_SPEED * EXIT_SPEED + 2.0 * ACCELERATION * maxf(0, remaining)))
		forward_speed = move_toward(forward_speed, desired_speed, ACCELERATION * step)
		world.velocity = axis * forward_speed + lateral
		world.ship.position += world.velocity * step
		var progress: float = (world.ship.position - route.start).dot(route.axis)
		if (travel_sign > 0 and progress >= float(route.length)) or (travel_sign < 0 and progress <= 0):
			# Preserve the integrated position and velocity: manual thrust brakes from here.
			world.arrival_message = "FILAMENT ARRIVAL / MANUAL FLIGHT"
			reset()
			break
	var up := Vector3.RIGHT if absf(axis.y) > 0.98 else Vector3.UP
	world.ship.basis = Basis(world.ship.basis.get_rotation_quaternion().slerp(Basis.looking_at(axis, up).get_rotation_quaternion(), 1.0 - exp(-delta * 2.0)))
	world._sync_angles()


func escape(push: Vector3) -> void:
	if not attached(): return
	var axis := direction()
	reset()
	world.cancel_cruise()
	world.autopilot = false
	world.velocity = axis * 55.0 + push.normalized() * 125.0
	world.arrival_message = "FILAMENT BREAKOUT / MANUAL FLIGHT"


func reset() -> void:
	active_route = -1
	lockout = REENTRY_DELAY
	if joining != null: joining.clear_ship(world.ship)


func status() -> String:
	if not attached(): return ""
	var route := routes[active_route]
	var end: Vector3 = (route.end if travel_sign > 0 else route.start) + Vector3.UP * LANE_HEIGHT * travel_sign
	return "FILAMENT 10x / %s / %d m TO EXIT / TAB + DIRECTION TO BREAK FREE" % [route.name, roundi(world.ship.position.distance_to(end))]


func _axis_basis(axis: Vector3) -> Basis:
	var helper := Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
	var right := helper.cross(axis).normalized()
	return Basis(right, axis, right.cross(axis)).orthonormalized()


func _gate(id: String, at: Vector3, axis: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = id
	add_child(root)
	root.position = at
	root.basis = _axis_basis(axis)
	var gate: Dictionary = gates[id]
	if routes[gate.route].id == TRIAL_ROUTE and gate.sign > 0:
		var bridge := TrialBridge.new()
		bridge.basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
		root.add_child(bridge)
		return root
	if not id.ends_with("_exit"):
		var aperture: MeshInstance3D = GateAperture.new()
		aperture.name = "WarpEntrance"
		root.add_child(aperture)
		aperture.configure(18.5)
		apertures.append(aperture)
	for i in 2:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 19.5 if i == 0 else 23.5
		torus.outer_radius = 21.0 if i == 0 else 24.5
		torus.rings = 48
		torus.ring_segments = 10
		ring.mesh = torus
		ring.material_override = world._material(("f6b84f" if not id.ends_with("_exit") else "a2deec") if i == 0 else "756043", i == 0)
		ring.position.y = -2 if i == 0 else 2
		root.add_child(ring)
	for i in 4:
		var brace := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(6, 5, 2.5)
		brace.mesh = box
		brace.position = Vector3(cos(i * PI / 2), 0, sin(i * PI / 2)) * 22
		brace.rotation.y = -i * PI / 2
		brace.material_override = world._material("a78a53", false)
		root.add_child(brace)
	return root


func _build_filament(route: Dictionary) -> void:
	if route.id == TRIAL_ROUTE and route.sign > 0:
		_build_river(route)
	var conduit: Node3D = Conduit.new()
	conduit.name = "GoldenConduit_%s_%s" % [str(route.id), "Upper" if float(route.sign) > 0 else "Lower"]
	add_child(conduit)
	conduit.configure(route.start, route.end, float(route.sign), {"width_scale": 1.0, "weave": true})
	conduit.set_style(visual_style)
	conduit.set_time(_time, world.ship.global_position, world.camera.global_position)
	conduits.append(conduit)


func _build_river(route: Dictionary) -> void:
	var material := ShaderMaterial.new()
	river_material = material
	material.shader = RiverShader
	material.set_shader_parameter("route_length", route.length)
	var surface := QuadMesh.new()
	surface.size = Vector2(TrialBridge.HALF_WIDTH * 2, route.length)
	var ribbon := MeshInstance3D.new()
	ribbon.name = "CaulersGoldenRiver"
	ribbon.mesh = surface
	ribbon.material_override = material
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# QuadMesh UV.y increases from local +Y to -Y.
	var frame := _axis_basis(route.axis)
	ribbon.basis = Basis(frame.x, -frame.y, -frame.z)
	ribbon.position = (route.start + route.end) * 0.5 - Vector3.UP * 2.5
	add_child(ribbon)


func lane_point(route_index: int, along: float, lane_sign: float) -> Vector3:
	var route := routes[route_index]
	var distance := clampf(along, 0, route.length)
	var envelope := sin(PI * distance / float(route.length))
	var lane_basis := _axis_basis(route.axis)
	var weave_x := (sin(distance * 0.025 + _time * 0.65) * 3.0 + sin(distance * 0.061 - _time * 0.8) * 1.1) * envelope
	var weave_z := cos(distance * 0.019 - _time * 0.5) * 2.3 * envelope
	return route.start + route.axis * distance + Vector3.UP * LANE_HEIGHT * lane_sign + lane_basis.x * weave_x + lane_basis.z * weave_z
