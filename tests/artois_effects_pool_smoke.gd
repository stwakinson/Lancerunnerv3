extends SceneTree
## Resource reuse, bounded lifetime, and visual-state regression for death effects.

const Effects = preload("res://scripts/artois/artois_combat_effects.gd")
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func identities(effects: Node3D) -> Dictionary:
	var ids: Dictionary[int, bool] = {}
	for slot: Node in effects.get_children():
		ids[slot.get_instance_id()] = true
		for visual: Node in slot.get_children():
			ids[visual.get_instance_id()] = true
			if visual is MeshInstance3D:
				var mesh := visual as MeshInstance3D
				ids[mesh.mesh.get_instance_id()] = true
				ids[mesh.material_override.get_instance_id()] = true
			elif visual is MultiMeshInstance3D:
				var particles := visual as MultiMeshInstance3D
				ids[particles.multimesh.get_instance_id()] = true
				ids[particles.multimesh.mesh.get_instance_id()] = true
				ids[particles.material_override.get_instance_id()] = true
	return ids


func run() -> void:
	var effects: Node3D = Effects.new()
	root.add_child(effects)
	var original_ids: Dictionary = identities(effects)
	check(effects.get_child_count() == Effects.LIMIT, "Effect slots must be built before the first hit")
	effects.warmup()
	check(identities(effects) == original_ids, "Warmup must be idempotent")
	var sources: Array[GeometryInstance3D] = effects.warmup_sources()
	check(sources.size() == 3 and sources[0] is MeshInstance3D and sources[1] is MeshInstance3D and sources[2] is MultiMeshInstance3D,
		"Renderer warmup must expose the actual core, ring, and debris sources")
	check(identities(effects) == original_ids, "Exposing warmup sources must not allocate another pool")
	(effects.get("_random") as RandomNumberGenerator).seed = 1887
	var kinds: Array[String] = ["destruction", "missile", "ward_missile", "disruptor", "shield", "hull"]
	var material_ids: Dictionary[int, bool] = {}
	for kind: String in kinds:
		effects.emit_burst(Vector3(3, 4, -20), kind, 5.5, Vector3(2, 1, -3))
		var burst: Dictionary = effects.bursts.back()
		var major: bool = kind in ["destruction", "missile", "ward_missile", "disruptor"]
		var cool: bool = kind in ["shield", "ward_missile", "disruptor"]
		var expected_life: float = 2.8 if kind == "destruction" else (1.1 if major else 0.45)
		check(burst.kind == kind and is_equal_approx(burst.life, expected_life), "Pooling must retain every effect kind and lifetime")
		check(burst.node.position == Vector3(3, 4, -20) and burst.core.visible and burst.ring.visible, "Reused slots must reset their pose and flash visibility")
		check(burst.particles.multimesh.visible_instance_count == (36 if major else 10), "Effective fragment counts must remain unchanged")
		check(burst.halo.emission == (Color("8cecff") if cool else Color("ffae52")), "Reused materials must reset warm and cool palettes")
		material_ids[(burst.flash as Material).get_instance_id()] = true
		material_ids[(burst.halo as Material).get_instance_id()] = true
		material_ids[(burst.debris as Material).get_instance_id()] = true
	check(material_ids.size() == kinds.size() * 3, "Simultaneous bursts must not share mutable alpha materials")
	effects.advance(4.0)
	check(effects.bursts.is_empty(), "Every effect must expire")
	for slot: Node3D in effects.get_children():
		check(not slot.visible and not slot.is_queued_for_deletion(), "Expired slots must be hidden and retained")

	for index: int in range(128):
		effects.emit_burst(Vector3(float(index), 0, -50), "destruction", 14.0)
	check(effects.bursts.size() == Effects.LIMIT and effects.get_child_count() == Effects.LIMIT, "Same-frame destruction spam must remain bounded")
	check(effects.bursts[0].node.position.x == 96.0, "Overflow must replace the oldest burst")
	check(identities(effects) == original_ids, "Repeated death frames must create no new render resources or nodes")
	effects.advance(4.0)
	effects.emit_burst(Vector3.ZERO, "destruction", 14.0, Vector3(2, 1, -3))
	var burst: Dictionary = effects.bursts.back()
	effects.advance(0.12)
	check(is_equal_approx(burst.core.scale.x, 14.0 * (0.35 + 0.12 * 4.5)), "Visible flash expansion must match the original curve")
	check(is_equal_approx(burst.flash.albedo_color.a, pow(1.0 - 0.12 / 0.28, 2)), "Visible flash fade must match the original curve")
	check(is_equal_approx(burst.ring.scale.x, 14.0 * (0.4 + 0.12 * 6.0)), "Visible ring expansion must match the original curve")
	effects.advance(0.29)
	check(not burst.core.visible and burst.ring.visible and burst.flash.albedo_color.a == 0.0, "Spent flash must stop drawing while its ring still fades")
	effects.advance(0.39)
	check(not burst.core.visible and not burst.ring.visible and burst.halo.albedo_color.a == 0.0, "Zero-alpha flash and ring must not draw during late debris")
	check(burst.node.position.distance_to(Vector3(2, 1, -3) * 0.8) < 0.0001, "Debris drift must retain its original motion")
	if DisplayServer.get_name() != "headless":
		# The dummy RenderingServer cannot read back MultiMesh transforms.
		var fragment: Transform3D = burst.particles.multimesh.get_instance_transform(0)
		check(fragment.origin.distance_to((burst.vectors[0] as Vector3) * 0.8) < 0.0001, "Fragment velocities must retain the original motion")
	check(burst.debris.albedo_color.a > 0.0 and burst.node.visible, "Late debris must remain visible until its normal lifetime")
	effects.advance(4.0)
	effects.emit_burst(Vector3.ZERO, "shield")
	burst = effects.bursts.back()
	check(burst.core.visible and burst.ring.visible and burst.particles.multimesh.visible_instance_count == 10,
		"Reusing an expired destruction slot for a small impact must reset all visual state")
	check(identities(effects) == original_ids, "Recycling across kinds must preserve all resource identities")
	effects.queue_free()
	await process_frame
	print("COMBAT EFFECT POOL: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
