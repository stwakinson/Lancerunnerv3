extends SceneTree
## Headless validates isolation and skips GPU waits. X11 additionally requires a
## real visible draw of every representative in the undisplayed warmup viewport.

const Warmup = preload("res://scripts/core/render_warmup.gd")
const Effects = preload("res://scripts/artois/artois_combat_effects.gd")
const Cargo = preload("res://scripts/artois/artois_cargo_loot.gd")

var failures: int = 0
var _host: Node3D
var _sources: Array[GeometryInstance3D] = []
var _inspected: bool = false
var _draw_frames: int = 0
var _visible_draw_calls: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _inspect_warm_view() -> void:
	var view: SubViewport = _host.get_node_or_null("LoadingRenderWarmup") as SubViewport
	if view == null or _inspected:
		return
	_inspected = true
	check(view.size == Vector2i(16, 16) and view.msaa_3d == Viewport.MSAA_2X,
		"Warmup uses a tiny MSAA viewport rather than a gameplay-sized target")
	check(view.own_world_3d and not view.use_taa and is_equal_approx(view.scaling_3d_scale, 1.0),
		"Warmup must use its own world and the same native, non-temporal 3D path")
	check(_host.find_children("*", "TextureRect", true, false).is_empty(),
		"Warmup texture must never be displayed")
	var clones: Array[Node] = view.find_children("*", "GeometryInstance3D", true, false)
	check(clones.size() == _sources.size(), "Every actual resource variant needs a representative")
	for index: int in range(mini(clones.size(), _sources.size())):
		var clone: GeometryInstance3D = clones[index] as GeometryInstance3D
		var source: GeometryInstance3D = _sources[index]
		check(clone.visible and clone.transform.basis.determinant() != 0.0,
			"Idle hidden or zero-scale source state must not hide its warmup representative")
		check(clone.material_override != source.material_override,
			"Warmup uniforms must use a private material")
		var material: StandardMaterial3D = clone.material_override as StandardMaterial3D
		var original: StandardMaterial3D = source.material_override as StandardMaterial3D
		check(material.albedo_color.a == 1.0 and material.transparency == original.transparency
			and material.blend_mode == original.blend_mode and material.shading_mode == original.shading_mode
			and material.vertex_color_use_as_albedo == original.vertex_color_use_as_albedo
			and material.emission_enabled == original.emission_enabled,
			"Private opacity must not change the actual shader feature variant")
		if source is MeshInstance3D:
			check((clone as MeshInstance3D).mesh == (source as MeshInstance3D).mesh,
				"Mesh representatives must share the real vertex buffers / surface format")
		else:
			var multimesh: MultiMesh = (clone as MultiMeshInstance3D).multimesh
			var original_multimesh: MultiMesh = (source as MultiMeshInstance3D).multimesh
			check(multimesh != original_multimesh and multimesh.mesh == original_multimesh.mesh,
				"Fragment transforms need private buffers while retaining the real mesh")
			check(multimesh.visible_instance_count == 1 and multimesh.instance_count >= 1
				and multimesh.get_instance_transform(0) == Transform3D.IDENTITY,
				"Warmup must draw one real fragment even when the idle pool draws none")
			check(multimesh.use_colors == original_multimesh.use_colors
				and multimesh.get_instance_color(0) == Color.WHITE,
				"Warmup must retain the instanced color format without a transparent instance")


func _record_draw() -> void:
	var view: SubViewport = _host.get_node_or_null("LoadingRenderWarmup") as SubViewport
	if view != null:
		_draw_frames += 1
		_visible_draw_calls = view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
			Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)


func run() -> void:
	_host = Node3D.new()
	root.add_child(_host)
	var effects: Node3D = Effects.new()
	_host.add_child(effects)
	var cargo: Node3D = Cargo.new()
	_host.add_child(cargo)
	cargo.call("configure", _host)
	_sources.assign(effects.call("warmup_sources"))
	_sources.append_array(cargo.call("warmup_sources"))
	check(_sources.size() == 4, "Actual sources must cover sphere, ring, fragment MultiMesh and vertex-color canister")
	var before: Array[Dictionary] = []
	for source: GeometryInstance3D in _sources:
		# Simulate reused idle state before taking the snapshot. The helper must
		# warm visible copies without changing these hidden / transparent originals.
		source.hide()
		source.scale = Vector3.ZERO
		var material: StandardMaterial3D = source.material_override as StandardMaterial3D
		material.albedo_color.a = 0.0
		var entry: Dictionary = {"transform": source.transform, "visible": source.visible,
			"material": material, "color": material.albedo_color}
		if source is MultiMeshInstance3D:
			var multimesh: MultiMesh = (source as MultiMeshInstance3D).multimesh
			entry["multimesh"] = multimesh
			entry["buffer"] = multimesh.buffer.duplicate()
			entry["visible_count"] = multimesh.visible_instance_count
		before.append(entry)
	var node_count: int = _host.get_child_count()
	var effects_count: int = effects.get_child_count()
	var cargo_count: int = cargo.get_child_count()
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_pre_draw.connect(_inspect_warm_view)
		RenderingServer.frame_post_draw.connect(_record_draw)
	var submitted: bool = await Warmup.prewarm(_host, _sources)
	if DisplayServer.get_name() == "headless":
		check(not submitted and not _inspected, "Headless must skip rendering and complete without a GPU frame wait")
	else:
		RenderingServer.frame_pre_draw.disconnect(_inspect_warm_view)
		RenderingServer.frame_post_draw.disconnect(_record_draw)
		check(_inspected and submitted and _visible_draw_calls >= _sources.size(),
			"The renderer must actually submit every representative, not merely create hidden resources")
		check(_draw_frames == 1, "Warmup must clean up after its one loading draw")
	check(_host.get_node_or_null("LoadingRenderWarmup") == null and _host.get_child_count() == node_count,
		"Warmup must free its temporary viewport and world")
	for index: int in range(_sources.size()):
		var source: GeometryInstance3D = _sources[index]
		var entry: Dictionary = before[index]
		check(source.transform == entry.transform and source.visible == entry.visible
			and source.material_override == entry.material
			and (source.material_override as StandardMaterial3D).albedo_color == entry.color,
			"Actual pooled transforms, visibility and material state must remain untouched")
		if source is MultiMeshInstance3D:
			var multimesh: MultiMesh = (source as MultiMeshInstance3D).multimesh
			check(multimesh == entry.multimesh and multimesh.buffer == entry.buffer
				and multimesh.visible_instance_count == entry.visible_count,
				"Actual fragment instance buffers and visible counts must remain untouched")
	check((effects.get("bursts") as Array).is_empty() and (cargo.get("canisters") as Dictionary).is_empty(),
		"Warmup must not emit an explosion or create gameplay cargo")
	check(effects.get_child_count() == effects_count and cargo.get_child_count() == cargo_count,
		"Warmup must not consume pool nodes")
	check(not await Warmup.prewarm(_host, []), "An empty source set needs no loading draw")
	_host.free()
	print("RENDER WARMUP: %s (%s; %d visible draw calls)" % [
		"PASS" if failures == 0 else "FAIL %d" % failures, DisplayServer.get_name(), _visible_draw_calls])
	quit(0 if failures == 0 else 1)
