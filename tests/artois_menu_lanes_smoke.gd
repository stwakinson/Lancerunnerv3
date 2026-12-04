extends SceneTree
## Deterministic geometry and motion checks; does not require a display server.

var failures: int = 0


func _initialize() -> void:
	ProjectSettings.set_setting("debug/gdscript/warnings/treat_warnings_as_errors", true)
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	var script: Script = load("res://scripts/menu/artois_menu_backdrop.gd")
	var backdrop: Node3D = script.new()
	root.add_child(backdrop)
	backdrop.set_process(false)
	var camera: Camera3D = backdrop.get("camera") as Camera3D
	var ship: Sprite3D = backdrop.get("battleship") as Sprite3D
	var sun: MeshInstance3D = backdrop.get("sun") as MeshInstance3D
	var traffic: Array = backdrop.get("traffic")
	var gates: Array = backdrop.get("gates")
	var lanes: Dictionary = backdrop.get("lane_positions")
	check(traffic.size() == 26 and gates.size() == 8, "Menu must keep 26 ships and four paired gate stations")
	check(ship.position.z >= -320.0 and ship.position.z <= -300.0, "Battleship must sit farther from the camera")
	check(ship.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, "Painted battleship must use nearest mipmap sampling")
	check(camera.unproject_position(sun.position).x > camera.unproject_position(ship.position).x, "Visible sun must project to the right of the battleship")
	var camera_pose: Transform3D = camera.transform
	var ship_pose: Transform3D = ship.transform
	var child_count: int = backdrop.get_child_count()
	for gate: Node3D in gates:
		var lane_sign: int = gate.get_meta("lane_sign")
		var travel_index: int = gate.get_meta("travel_index")
		var points: PackedVector3Array = lanes[lane_sign]
		check(gate.position.distance_to(points[travel_index]) < 0.0001, "Every gate must sit exactly on its travel lane")
		check(gate.basis.y.dot(points[0].direction_to(points[-1])) > 0.9999, "Gate opening must face its lane direction")
	var upper: PackedVector3Array = lanes[1]
	var lower: PackedVector3Array = lanes[-1]
	for index: int in range(upper.size()):
		var separation: Vector3 = upper[index] - lower[lower.size() - 1 - index]
		check(absf(separation.x) < 0.0001 and absf(separation.z) < 0.0001 and separation.y >= 15.0,
			"Opposing lanes must stay vertically separated at every station")
	check_lane_crossings(lanes)

	var initial_positions: Array[Vector3] = []
	for vessel: Node3D in traffic:
		initial_positions.append(vessel.position)
	backdrop.call("advance", 5.0)
	var moved: int = 0
	for index: int in range(traffic.size()):
		var vessel: Node3D = traffic[index]
		if vessel.position.distance_to(initial_positions[index]) > 0.01:
			moved += 1
	check(moved == 26, "Every visual ship must actually move")

	backdrop.set("elapsed", 0.0)
	backdrop.call("advance", 100.0)
	var positions: Array[Vector3] = []
	for vessel: Node3D in traffic:
		positions.append(vessel.position)
	backdrop.set("elapsed", 0.0)
	backdrop.call("advance", 0.0)
	for step: int in range(1000):
		backdrop.call("advance", 0.1)
	for index: int in range(traffic.size()):
		var vessel: Node3D = traffic[index]
		check(vessel.position.distance_to(positions[index]) < 0.0001, "One large advance must match small time steps")
		var at: Vector3 = backdrop.call("sample_lane", vessel.get_meta("lane_sign"), vessel.get_meta("along"))
		check(vessel.position.distance_to(at) < 0.0001, "Traffic must remain on the exact gate centerline")
		check(is_equal_approx(float(vessel.get_meta("highway_speed")), float(vessel.get_meta("normal_speed")) * 10.0),
			"Highway speed metadata must retain the tenfold speed limit")
	check(camera.transform == camera_pose and ship.transform == ship_pose, "Camera and painted ship must stay fixed")
	backdrop.call("advance", 100000.0)
	check(traffic.size() == 26 and gates.size() == 8 and backdrop.get_child_count() == child_count,
		"Long-running traffic must loop without spawning more nodes")
	check(camera.transform == camera_pose and ship.transform == ship_pose, "Long-running menu must not reintroduce camera or sprite bob")
	backdrop.queue_free()
	await process_frame
	print("ARTOIS MENU LANES: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)


func check_lane_crossings(lanes: Dictionary) -> void:
	var helper_script: Script = load("res://scripts/menu/menu_orbital_lane.gd")
	var helper: RefCounted = helper_script.new()
	for lane_sign: int in [1, -1]:
		var points: PackedVector3Array = lanes[lane_sign]
		helper.call("configure", points[0], points[-1], 8.0)
		var begin: float = helper.get("approach_seconds")
		var ramp: float = helper.get("ramp_seconds")
		var cruise: float = helper.get("cruise_seconds")
		var finish: float = begin + ramp * 2.0 + cruise
		for point: Vector3 in points:
			var target_distance: float = points[0].distance_to(point)
			var low: float = begin
			var high: float = finish
			for step: int in range(55):
				var middle: float = (low + high) * 0.5
				var state: Dictionary = helper.call("sample", middle)
				if float(state["along"]) < target_distance:
					low = middle
				else:
					high = middle
			var crossing: Dictionary = helper.call("sample", (low + high) * 0.5)
			check((crossing["position"] as Vector3).distance_to(point) < 0.0001,
				"Both travel directions must pass through every gate center")
		var cruising: Dictionary = helper.call("sample", begin + ramp + cruise * 0.5)
		check(cruising["cruising"] and cruising["speed"] == cruising["normal_speed"] * 10.0,
			"Captured traffic must reach ten times its normal speed")
		for boundary: float in [begin, begin + ramp, begin + ramp + cruise, finish]:
			var before: Dictionary = helper.call("sample", boundary - 0.000001)
			var after: Dictionary = helper.call("sample", boundary + 0.000001)
			check(absf(float(after["speed"]) - float(before["speed"])) < 0.001,
				"Entry acceleration and exit braking must keep speed continuous")
			check(absf(float(after["along"]) - float(before["along"])) < 0.001,
				"Capture and release must not jump ship positions")
