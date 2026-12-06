extends Node3D
## Brief, pooled branching light from a lane ahead to a joining ship.
const Capture = preload("res://scripts/effects/golden_conduit_capture.gd")
const LIFETIME := 1.0
const LIMIT := 16
var highways: Node3D
var branches: Array[Dictionary] = []
var _available: Array[MeshInstance3D] = []


func _ready() -> void:
	for index in LIMIT:
		var node: MeshInstance3D = Capture.new()
		node.name = "CaptureThread%02d" % index
		add_child(node)
		_available.append(node)


func emit_join(ship: Node3D, route: int, lane_sign: float) -> void:
	for branch in branches:
		if branch.ship == ship:
			branch.route = route
			branch.sign = lane_sign
			branch.age = 0.0
			_update(branch)
			return
	if branches.size() >= LIMIT: _remove(0)
	var node: MeshInstance3D = _available.pop_back()
	var branch := {"ship": ship, "route": route, "sign": lane_sign, "age": 0.0, "node": node}
	branches.append(branch)
	_update(branch)


func advance(delta: float) -> void:
	for index in range(branches.size() - 1, -1, -1):
		var branch: Dictionary = branches[index]
		branch.age += delta
		if not is_instance_valid(branch.ship) or branch.age >= LIFETIME:
			_remove(index)
			continue
		_update(branch)


func clear_ship(ship: Node3D) -> void:
	for index in range(branches.size() - 1, -1, -1):
		if branches[index].ship == ship: _remove(index)


func _remove(index: int) -> void:
	var node: MeshInstance3D = branches[index].node
	node.hide()
	_available.append(node)
	branches.remove_at(index)


func _update(branch: Dictionary) -> void:
	var route: Dictionary = highways.routes[branch.route]
	var ship: Node3D = branch.ship
	var along: float = (ship.global_position - route.start).dot(route.axis)
	var origin: Vector3 = highways.lane_point(branch.route, along + branch.sign * 48.0, branch.sign)
	var finish := ship.global_position + ship.global_basis.x * 1.2
	var fade := minf(1.0, (LIFETIME - float(branch.age)) * 4.0)
	branch.node.update_ends(origin, finish, float(branch.age), fade)
