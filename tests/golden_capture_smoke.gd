extends SceneTree
## Real pooled geometry, moving endpoints, culling bounds and pause-safe time.
const Joining = preload("res://scripts/artois/artois_filament_join.gd")
var failures := 0
class HighwayFixture extends Node3D:
	var routes: Array[Dictionary] = [{"start": Vector3.ZERO, "axis": Vector3.RIGHT}]
	func lane_point(_index: int, distance: float, sign: float) -> Vector3:
		return Vector3(distance, 40.0 * sign, 0.0)
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func identities(joining: Node3D) -> Dictionary:
	var ids := {}
	for node: MeshInstance3D in joining.get_children():
		ids[node.get_instance_id()] = true
		ids[node.mesh.get_instance_id()] = true
		ids[node.material_override.get_instance_id()] = true
	return ids
func run() -> void:
	var highway := HighwayFixture.new()
	root.add_child(highway)
	var joining: Node3D = Joining.new()
	highway.add_child(joining)
	joining.highways = highway
	var original: Dictionary = identities(joining)
	check(joining.get_child_count() == joining.LIMIT, "Capture render instances must be prepared before entry")
	var ships: Array[Node3D] = []
	for index in 20:
		var ship := Node3D.new()
		highway.add_child(ship)
		ship.position = Vector3(float(index) * 5.0, 40, 0)
		ships.append(ship)
		joining.emit_join(ship, 0, 1.0)
	check(joining.branches.size() == joining.LIMIT, "Simultaneous captures must retain a fixed rendering budget")
	check(identities(joining) == original, "Entry must reuse prepared meshes, materials and nodes")
	var count: int = joining.branches.size()
	joining.emit_join(ships.back(), 0, 1.0)
	check(joining.branches.size() == count, "Repeated entry for the same ship must refresh its existing thread")
	for frame in 30:
		ships.back().position += Vector3(0.1, 0.02, 0)
		joining.advance(0.01)
	check(identities(joining) == original, "Following a moving ship must never rebuild a capture mesh")
	for branch: Dictionary in joining.branches:
		var node: MeshInstance3D = branch.node
		var finish: Vector3 = branch.ship.global_position + branch.ship.global_basis.x * 1.2
		var endpoint: Vector3 = node.to_local(finish)
		check(node.custom_aabb.has_point(Vector3.ZERO) and node.custom_aabb.has_point(endpoint), "Dynamic bounds must contain both animated endpoints")
		check(float(node.material_override.get_shader_parameter("clock")) == float(branch.age), "Shader time must follow paused simulation time")
		check(node.mesh.get_surface_count() == 1 and node.visible, "A capture must have actual visible render geometry")
	joining.clear_ship(ships.back())
	check(not joining.branches.any(func(branch: Dictionary) -> bool: return branch.ship == ships.back()), "Breakout must release the captured ship's thread")
	joining.advance(joining.LIFETIME + 1.0)
	check(joining.branches.is_empty() and joining.get_children().all(func(node: Node3D) -> bool: return not node.visible), "Expired threads return hidden to their pool")
	joining.emit_join(ships.back(), 0, -1.0)
	check(joining.branches.size() == 1 and joining.branches[0].sign == -1.0, "A pooled thread must work in the opposite lane after reuse")
	check(identities(joining) == original, "Expiry and opposite-lane reuse must preserve all rendering resources")
	highway.queue_free()
	await process_frame
	print("GOLDEN CAPTURE THREADS: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
