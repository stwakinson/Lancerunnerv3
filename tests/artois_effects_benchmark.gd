extends SceneTree
## CPU/resource benchmark, not a claim about a player's GPU frame rate.

const Effects = preload("res://scripts/artois/artois_combat_effects.gd")
var report_path: String = ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			report_path = argument.trim_prefix("--report=")
	run.call_deferred()


func summary(samples: Array[int]) -> Dictionary:
	samples.sort()
	var total: int = 0
	for value: int in samples:
		total += value
	return {"samples": samples.size(), "mean_us": float(total) / float(samples.size()),
		"median_us": samples[samples.size() >> 1],
		"p95_us": samples[mini(samples.size() - 1, floori(float(samples.size()) * 0.95))],
		"max_us": samples[-1]}


func resource_count(effects: Node3D) -> int:
	# Performance's global resource monitor is frame-delayed. Count actual held
	# render-resource identities so same-frame impact allocations are visible.
	var resources: Dictionary[int, bool] = {}
	for burst: Node in effects.get_children():
		for visual: Node in burst.get_children():
			if visual is MeshInstance3D:
				var mesh_instance := visual as MeshInstance3D
				resources[mesh_instance.mesh.get_instance_id()] = true
				resources[mesh_instance.material_override.get_instance_id()] = true
			elif visual is MultiMeshInstance3D:
				var particles := visual as MultiMeshInstance3D
				resources[particles.multimesh.get_instance_id()] = true
				resources[particles.multimesh.mesh.get_instance_id()] = true
				resources[particles.material_override.get_instance_id()] = true
	return resources.size()


func run() -> void:
	var started: int = Time.get_ticks_usec()
	var effects: Node3D = Effects.new()
	root.add_child(effects)
	var setup_us: int = Time.get_ticks_usec() - started
	var setup_resources: int = resource_count(effects)
	(effects.get("_random") as RandomNumberGenerator).seed = 1887
	var first_resources: int = resource_count(effects)
	started = Time.get_ticks_usec()
	effects.call("emit_burst", Vector3.ZERO, "destruction", 14.0)
	var first_emit_us: int = Time.get_ticks_usec() - started
	var first_resource_delta: int = resource_count(effects) - first_resources
	effects.call("advance", 4.0)
	await process_frame
	var emit_samples: Array[int] = []
	var before_emits: int = resource_count(effects)
	for index: int in range(128):
		started = Time.get_ticks_usec()
		effects.call("emit_burst", Vector3(float(index), 0.0, -80.0), "destruction", 14.0)
		emit_samples.append(Time.get_ticks_usec() - started)
	var emit_resource_delta: int = resource_count(effects) - before_emits
	var burst_parent_count: int = effects.get_child_count()
	await process_frame
	effects.call("advance", 0.8)
	var visible_geometry: int = 0
	var bursts: Array = effects.get("bursts")
	var late_active_count: int = bursts.size()
	for burst: Dictionary in bursts:
		for key: String in ["core", "ring", "particles"]:
			if (burst[key] as Node3D).visible:
				visible_geometry += 1
	var update_samples: Array[int] = []
	for frame: int in range(600):
		started = Time.get_ticks_usec()
		effects.call("advance", 1.0 / 600.0)
		update_samples.append(Time.get_ticks_usec() - started)
	started = Time.get_ticks_usec()
	effects.call("advance", 4.0)
	var expire_us: int = Time.get_ticks_usec() - started
	await process_frame
	var report: Dictionary = {"engine": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"scope": "CPU calls and live Godot resources; excludes user GPU and cargo/save work",
		"setup_us": setup_us, "setup_resource_delta": setup_resources,
		"first_emit_us": first_emit_us, "first_emit_resource_delta": first_resource_delta,
		"128_emit_calls": summary(emit_samples), "128_emit_live_resource_delta": emit_resource_delta,
		"burst_roots_before_frame_flush": burst_parent_count,
		"late_active_bursts": late_active_count, "late_visible_geometry": visible_geometry,
		"32_burst_update": summary(update_samples), "expire_32_us": expire_us,
		"idle_burst_roots": effects.get_child_count()}
	if not report_path.is_empty():
		var file: FileAccess = FileAccess.open(report_path, FileAccess.WRITE)
		if file == null:
			push_error("Cannot write benchmark report: " + report_path)
			quit(1)
			return
		file.store_string(JSON.stringify(report, "\t") + "\n")
	print(JSON.stringify(report))
	effects.queue_free()
	await process_frame
	quit()
