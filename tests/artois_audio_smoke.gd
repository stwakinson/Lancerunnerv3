extends SceneTree
## Authored bank quality and fixed-voice lifecycle checks. No audio device needed.

const EVENT_IDS: Array[String] = [
	"pulse_laser", "autocannon", "shield_block", "shield_hit", "shield_break",
	"armour_hit", "hull_hit", "destruction", "missile_launch", "missile_impact",
	"missile_lock_tick", "missile_lock", "incoming_missile", "energy_empty",
	"recovery", "cruise_spool", "cruise_engage", "cruise_cancel", "dodge", "low_hull",
]
const LOOP_IDS: Array[String] = ["engine_idle", "engine_thrust", "afterburner"]
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func voices(manager: Node) -> Array[Node]:
	var result: Array[Node] = []
	for player: AudioStreamPlayer3D in manager.get("spatial_players"):
		result.append(player)
	for player: AudioStreamPlayer in manager.get("ui_players"):
		result.append(player)
	for player: AudioStreamPlayer in manager.get("engine_players"):
		result.append(player)
	return result


func voice_ids(manager: Node) -> Array[int]:
	var result: Array[int] = []
	for player: Node in voices(manager):
		result.append(player.get_instance_id())
	return result


func stopped(manager: Node) -> bool:
	for player: Node in voices(manager):
		if bool(player.get("playing")):
			return false
	return true


func signal_stats(bytes: PackedByteArray) -> Dictionary:
	var samples: int = bytes.size() >> 1
	var energy: float = 0.0
	var sum: float = 0.0
	var peak: float = 0.0
	var step_energy: float = 0.0
	var tail_energy: float = 0.0
	var previous: float = 0.0
	for index: int in range(samples):
		var value: float = float(bytes.decode_s16(index * 2)) / 32768.0
		energy += value * value
		sum += value
		peak = maxf(peak, absf(value))
		if index > 0:
			step_energy += (value - previous) * (value - previous)
		if index >= samples - 441:
			tail_energy += value * value
		previous = value
	var first: float = float(bytes.decode_s16(0)) / 32768.0
	var last: float = float(bytes.decode_s16((samples - 1) * 2)) / 32768.0
	return {"rms": sqrt(energy / float(samples)), "peak": peak,
		"dc": sum / float(samples), "first": first, "last": last,
		"seam": absf(first - last), "step_rms": sqrt(step_energy / float(maxi(1, samples - 1))),
		"tail_rms": sqrt(tail_energy / float(mini(441, samples)))}


func check_bank(bank: Dictionary) -> void:
	check(bank.size() == EVENT_IDS.size() + LOOP_IDS.size(), "Bank must preload all 23 authored sounds")
	var hashes: Dictionary[String, bool] = {}
	var rms_levels: Dictionary[int, bool] = {}
	var total_bytes: int = 0
	var measurements: Dictionary = {}
	var ids: Array[String] = EVENT_IDS.duplicate()
	ids.append_array(LOOP_IDS)
	for id: String in ids:
		check(bank.has(id) and bank[id] is AudioStreamWAV, "Sound must be a preloaded WAV: " + id)
		if not bank.has(id) or not bank[id] is AudioStreamWAV:
			continue
		var stream: AudioStreamWAV = bank[id] as AudioStreamWAV
		check(stream.mix_rate == 44100 and not stream.stereo and stream.format == AudioStreamWAV.FORMAT_16_BITS,
			"Sound must retain mono 44.1k PCM16 data: " + id)
		var bytes: PackedByteArray = stream.data
		check(bytes.size() >= 2646 and bytes.size() % 2 == 0, "Sound must contain a usable PCM signal: " + id)
		if bytes.size() < 2:
			continue
		total_bytes += bytes.size()
		var stats: Dictionary = signal_stats(bytes)
		measurements[id] = {"seconds": stream.get_length(), "rms": stats.rms,
			"peak": stats.peak, "tail_rms": stats.tail_rms, "seam": stats.seam}
		check(float(stats.rms) > 0.004 and float(stats.peak) < 0.96,
			"Sound needs audible energy and unclipped headroom: " + id)
		check(absf(float(stats.dc)) < 0.025, "Sound must avoid a DC offset: " + id)
		rms_levels[roundi(float(stats.rms) * 1000.0)] = true
		var hashing := HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(bytes)
		var digest: String = hashing.finish().hex_encode()
		check(not hashes.has(digest), "Each sound must be authored independently: " + id)
		hashes[digest] = true
		if id in LOOP_IDS:
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0
				and stream.loop_end == roundi(stream.get_length() * float(stream.mix_rate)),
				"Engine must use an explicit valid looping WAV region: " + id)
			check(float(stats.seam) <= float(stats.step_rms) * 6.0 + 0.002,
				"Engine loop boundary must not contain an exceptional jump: " + id)
		else:
			check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Events must not loop: " + id)
			check(absf(float(stats.first)) < 0.0001 and absf(float(stats.last)) < 0.0001,
				"Events must fade cleanly at their endpoints: " + id)
	check(total_bytes <= 3 * 1024 * 1024, "The complete mono bank must fit its 3 MiB budget")
	check(rms_levels.size() >= 10, "The bank needs varied authored dynamics")
	print("ARTOIS AUDIO BANK: bytes=%d measurements=%s" % [total_bytes, JSON.stringify(measurements)])


func check_bus(manager: Node) -> void:
	var players: Array[Node] = voices(manager)
	var bus: StringName = players[0].get("bus")
	var index: int = AudioServer.get_bus_index(bus)
	check(bus != &"Master" and index >= 0, "Combat sounds must use a dedicated effects bus")
	for player: Node in players:
		check(player.get("bus") == bus, "All combat voices must share the controlled effects bus")
		check(player.process_mode == Node.PROCESS_MODE_ALWAYS, "Voice tails must not inherit a disabled flight world's processing mode")
	var protected: bool = false
	for slot: int in range(AudioServer.get_bus_effect_count(index)):
		var effect: AudioEffect = AudioServer.get_bus_effect(index, slot)
		if effect is AudioEffectCompressor or effect is AudioEffectLimiter:
			protected = true
	check(protected, "The effects bus must protect against overlapping gunfire peaks")


func run() -> void:
	var audio_script: Script = load("res://scripts/audio/artois_audio.gd")
	if audio_script == null or not audio_script.can_instantiate():
		check(false, "Audio manager must load after importing its WAV bank")
		quit(1)
		return
	var manager: Node = audio_script.new()
	var path: String = "user://artois_audio_smoke_%d.cfg" % OS.get_process_id()
	manager.set("settings_path", path)
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(manager)
	manager.call("configure", world)
	var bank: Dictionary = audio_script.get_script_constant_map()["BANK"]
	check_bank(bank)
	check((manager.get("spatial_players") as Array).size() == 12
		and (manager.get("ui_players") as Array).size() == 6
		and (manager.get("engine_players") as Array).size() == 3,
		"All 21 voices must be allocated during configuration")
	check_bus(manager)
	var original_ids: Array[int] = voice_ids(manager)
	var child_count: int = manager.get_child_count()
	manager.call("configure", world)
	check(voice_ids(manager) == original_ids and manager.get_child_count() == child_count,
		"Reconfiguration must not allocate another voice pool")
	check(not manager.call("play_event", "pulse_laser"), "Inactive scenes must reject sounds")
	manager.call("set_active", true)
	manager.call("set_muted", false)
	check(not manager.call("play_event", "missing_sound"), "Unknown event IDs must fail safely")
	check(not manager.call("play_event", "destruction", Vector3(0, 0, -801)), "Events beyond 800 units must be culled")
	check(manager.call("play_event", "pulse_laser"), "An active player event must play")
	check(not manager.call("play_event", "pulse_laser"), "Immediate repeated gunfire must be cooldown gated")
	manager.call("advance", 1.0, 0.5, false, false, 0.0)
	check(manager.call("play_event", "pulse_laser"), "Gunfire must recover after its cooldown")
	check(manager.call("play_event", "armour_hit", Vector3(0, 0, -799), 0.8), "Audible nearby world events must use the spatial pool")
	for index: int in range(512):
		manager.call("advance", 0.05, 0.7, index % 13 == 0, false, 0.0)
		manager.call("play_event", EVENT_IDS[index % EVENT_IDS.size()],
			Vector3.INF if index % 2 == 0 else Vector3(12, 0, -40), 0.7)
	check(voice_ids(manager) == original_ids and manager.get_child_count() == child_count,
		"Sustained event spam must reuse the exact fixed voice pool")
	var bank_ids: Dictionary[int, bool] = {}
	for stream: AudioStreamWAV in bank.values():
		bank_ids[stream.get_instance_id()] = true
	for player: Node in voices(manager):
		var stream: AudioStream = player.get("stream")
		check(stream == null or bank_ids.has(stream.get_instance_id()), "Playback must reuse bank resources instead of allocating streams on impact")
	manager.call("stop_all")
	manager.call("advance", 3.0, 0.7, true, false, 0.0)
	for id: String in ["destruction", "incoming_missile", "low_hull", "shield_break", "missile_impact", "energy_empty"]:
		check(manager.call("play_event", id), "A free UI voice must accept an important cue: " + id)
	manager.call("advance", 0.13, 0.7, false, false, 0.0)
	check(not manager.call("play_event", "pulse_laser"), "Gunfire must not evict a full pool of higher-priority warnings and impacts")
	check(manager.call("play_event", "destruction"), "A high-priority destruction cue must replace the least important occupied voice")
	manager.call("stop_all")
	manager.call("advance", 3.0, 0.7, false, false, 0.0)
	check(manager.call("play_event", "pulse_laser"), "Pitch variation check needs a first accepted gunshot")
	manager.call("advance", 0.06, 0.7, false, false, 0.0)
	check(manager.call("play_event", "pulse_laser"), "Pitch variation check needs a second accepted gunshot")
	var pitches: Dictionary[int, bool] = {}
	for player: AudioStreamPlayer in manager.get("ui_players"):
		if player.playing and player.stream == bank["pulse_laser"]:
			pitches[roundi(player.pitch_scale * 100000.0)] = true
	check(pitches.size() >= 2, "Repeated accepted gunfire must use distinct subtle pitch variations")
	manager.call("set_muted", true)
	check(bool(manager.get("muted")) and not manager.call("play_event", "incoming_missile"), "Mute must reject new warning and combat sounds")
	for engine: AudioStreamPlayer in manager.get("engine_players"):
		check(not engine.playing, "Mute must stop engine loops")
	manager.call("advance", 10.0, 1.0, true, true, 1.0)
	for engine: AudioStreamPlayer in manager.get("engine_players"):
		check(not engine.playing, "Advance must not restart a muted engine")
	manager.call("set_muted", false)
	check(manager.call("play_event", "destruction"), "Player destruction must have an audible tail")
	manager.call("set_active", false)
	var tail_playing: bool = false
	for player: AudioStreamPlayer in manager.get("ui_players"):
		tail_playing = tail_playing or player.playing
	check(tail_playing, "Leaving flight must preserve an existing destruction tail")
	world.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	tail_playing = false
	for player: AudioStreamPlayer in manager.get("ui_players"):
		tail_playing = tail_playing or player.playing
	check(tail_playing, "An existing destruction tail must survive disabling the flight world")
	world.process_mode = Node.PROCESS_MODE_INHERIT
	for engine: AudioStreamPlayer in manager.get("engine_players"):
		check(not engine.playing, "Docking must stop engine loops immediately")
	manager.call("advance", 10.0, 1.0, true, true, 1.0)
	for engine: AudioStreamPlayer in manager.get("engine_players"):
		check(not engine.playing, "Inactive scenes must not restart engine loops")
	check(not manager.call("play_event", "pulse_laser"), "Inactive scenes must reject new events")
	manager.call("stop_all")
	check(stopped(manager), "Pause, chart, and quit must be able to stop every source explicitly")
	manager.call("set_volume", -2.0)
	check(is_zero_approx(float(manager.get("volume"))), "Volume must clamp at zero")
	manager.call("set_volume", 2.0)
	check(is_equal_approx(float(manager.get("volume")), 1.0), "Volume must clamp at one")
	manager.call("set_volume", 0.37)
	manager.call("set_muted", true)
	var bus_count: int = AudioServer.bus_count
	var restored: Node = audio_script.new()
	restored.set("settings_path", path)
	world.add_child(restored)
	restored.call("configure", world)
	check(is_equal_approx(float(restored.get("volume")), 0.37) and bool(restored.get("muted")), "Audio preferences must survive manager recreation")
	check(AudioServer.bus_count == bus_count, "Reconfiguration must reuse the dedicated audio bus")
	world.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("ARTOIS AUDIO: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
