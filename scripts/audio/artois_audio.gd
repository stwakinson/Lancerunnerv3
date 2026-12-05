extends Node
## Original preloaded SFX and fixed voices. The scene controls flight/pause state.

const BUS_NAME := "ArtoisSFX"
const SPATIAL_VOICES := 12
const UI_VOICES := 6
const MAX_DISTANCE := 800.0
const BANK: Dictionary[String, AudioStreamWAV] = {
	"pulse_laser": preload("res://assets/audio/artois/pulse_laser.wav"),
	"autocannon": preload("res://assets/audio/artois/autocannon.wav"),
	"shield_block": preload("res://assets/audio/artois/shield_block.wav"),
	"shield_hit": preload("res://assets/audio/artois/shield_hit.wav"),
	"shield_break": preload("res://assets/audio/artois/shield_break.wav"),
	"armour_hit": preload("res://assets/audio/artois/armour_hit.wav"),
	"hull_hit": preload("res://assets/audio/artois/hull_hit.wav"),
	"destruction": preload("res://assets/audio/artois/destruction.wav"),
	"missile_launch": preload("res://assets/audio/artois/missile_launch.wav"),
	"missile_impact": preload("res://assets/audio/artois/missile_impact.wav"),
	"missile_lock_tick": preload("res://assets/audio/artois/missile_lock_tick.wav"),
	"missile_lock": preload("res://assets/audio/artois/missile_lock.wav"),
	"incoming_missile": preload("res://assets/audio/artois/incoming_missile.wav"),
	"energy_empty": preload("res://assets/audio/artois/energy_empty.wav"),
	"low_hull": preload("res://assets/audio/artois/low_hull.wav"),
	"recovery": preload("res://assets/audio/artois/recovery.wav"),
	"cruise_spool": preload("res://assets/audio/artois/cruise_spool.wav"),
	"cruise_engage": preload("res://assets/audio/artois/cruise_engage.wav"),
	"cruise_cancel": preload("res://assets/audio/artois/cruise_cancel.wav"),
	"dodge": preload("res://assets/audio/artois/dodge.wav"),
	"engine_idle": preload("res://assets/audio/artois/engine_idle.wav"),
	"engine_thrust": preload("res://assets/audio/artois/engine_thrust.wav"),
	"afterburner": preload("res://assets/audio/artois/afterburner.wav"),
}
# Trim dB, base pitch, priority, cooldown seconds, simultaneous voices per pool.
const EVENTS := {
	"pulse_laser": [-7.0, 1.0, 1, 0.055, 3],
	"autocannon": [-8.0, 1.0, 1, 0.045, 3],
	"shield_block": [-4.0, 1.0, 5, 0.10, 2],
	"shield_hit": [-5.0, 1.0, 4, 0.075, 2],
	"shield_break": [-2.0, 1.0, 8, 0.25, 2],
	"armour_hit": [-5.0, 1.0, 3, 0.08, 2],
	"hull_hit": [-4.0, 1.0, 5, 0.10, 2],
	"destruction": [0.0, 1.0, 9, 0.12, 3],
	"missile_launch": [-5.0, 1.0, 4, 0.12, 2],
	"missile_impact": [-1.0, 1.0, 8, 0.12, 3],
	"missile_lock_tick": [-10.0, 1.0, 2, 0.12, 1],
	"missile_lock": [-6.0, 1.0, 5, 0.30, 1],
	"incoming_missile": [-5.0, 1.0, 9, 0.65, 1],
	"energy_empty": [-9.0, 1.0, 6, 0.50, 1],
	"low_hull": [-5.0, 1.0, 8, 1.80, 1],
	"recovery": [-6.0, 1.0, 6, 0.50, 1],
	"cruise_spool": [-6.0, 1.0, 3, 0.30, 1],
	"cruise_engage": [-3.0, 1.0, 4, 0.30, 1],
	"cruise_cancel": [-5.0, 1.0, 4, 0.30, 1],
	"dodge": [-4.0, 1.0, 5, 0.10, 2],
}
const ENGINE_IDS: Array[String] = ["engine_idle", "engine_thrust", "afterburner"]
static var _loops_configured: bool = false

var spatial_players: Array[AudioStreamPlayer3D] = []
var ui_players: Array[AudioStreamPlayer] = []
var engine_players: Array[AudioStreamPlayer] = []
var volume: float = 0.7
var muted: bool = false
var active: bool = false
var settings_path: String = "user://lancerunner_audio.cfg"
var event_counts: Dictionary[String, int] = {}
var last_settings_error: Error = OK

var _world: Node3D
var _configured: bool = false
var _settings_loaded: bool = false
var _clock: float = 0.0
var _serial: int = 0
var _ui_state: Array[Dictionary] = []
var _spatial_state: Array[Dictionary] = []
var _ui_cooldowns: Dictionary[String, float] = {}
var _spatial_cooldowns: Dictionary[String, float] = {}
var _engine_levels: Array[float] = [0.0, 0.0, 0.0]


func configure(world: Node3D) -> void:
	_world = world
	if not _loops_configured:
		for id: String in ENGINE_IDS:
			var stream: AudioStreamWAV = BANK[id]
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * float(stream.mix_rate))
		_loops_configured = true
	_ensure_bus()
	if ui_players.is_empty():
		_build_players()
	if not _settings_loaded:
		_load_settings()
	_apply_bus_settings()
	_configured = true


func _ensure_bus() -> void:
	var index: int = AudioServer.get_bus_index(BUS_NAME)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS_NAME)
		AudioServer.set_bus_send(index, "Master")
	var has_compressor: bool = false
	var has_limiter: bool = false
	for effect_index: int in range(AudioServer.get_bus_effect_count(index)):
		var effect: AudioEffect = AudioServer.get_bus_effect(index, effect_index)
		has_compressor = has_compressor or effect is AudioEffectCompressor
		has_limiter = has_limiter or effect is AudioEffectHardLimiter or effect is AudioEffectLimiter
	if not has_compressor:
		var compressor := AudioEffectCompressor.new()
		compressor.threshold = -12.0
		compressor.ratio = 4.0
		compressor.attack_us = 1500.0
		compressor.release_ms = 90.0
		compressor.gain = 0.0
		AudioServer.add_bus_effect(index, compressor)
	if not has_limiter:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		limiter.pre_gain_db = 0.0
		limiter.release = 0.025
		AudioServer.add_bus_effect(index, limiter)


func _build_players() -> void:
	for id: String in EVENTS:
		_ui_cooldowns[id] = 0.0
		_spatial_cooldowns[id] = 0.0
		event_counts[id] = 0
	for index: int in range(UI_VOICES):
		var player := AudioStreamPlayer.new()
		player.name = "UIVoice%02d" % index
		player.bus = BUS_NAME
		player.max_polyphony = 1
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		player.finished.connect(_voice_finished.bind(false, index))
		ui_players.append(player)
		_ui_state.append({"until": 0.0, "priority": -1, "id": ""})
	for index: int in range(SPATIAL_VOICES):
		var player := AudioStreamPlayer3D.new()
		player.name = "SpatialVoice%02d" % index
		player.bus = BUS_NAME
		player.max_polyphony = 1
		player.unit_size = 50.0
		player.max_distance = MAX_DISTANCE
		player.panning_strength = 0.8
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		player.finished.connect(_voice_finished.bind(true, index))
		spatial_players.append(player)
		_spatial_state.append({"until": 0.0, "priority": -1, "id": ""})
	for index: int in range(ENGINE_IDS.size()):
		var player := AudioStreamPlayer.new()
		player.name = "EngineLayer%02d" % index
		player.stream = BANK[ENGINE_IDS[index]]
		player.bus = BUS_NAME
		player.volume_db = -80.0
		player.max_polyphony = 1
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		engine_players.append(player)


func _listener_position() -> Vector3:
	if is_instance_valid(_world):
		var ship: Node3D = _world.get("ship") as Node3D
		if is_instance_valid(ship):
			return ship.global_position
		return _world.global_position
	return Vector3.ZERO


func _pick_voice(states: Array[Dictionary], id: String, priority: int, limit: int) -> int:
	var free: int = -1
	var replacement: int = -1
	var oldest_same: int = -1
	var same_count: int = 0
	for index: int in range(states.size()):
		var state: Dictionary = states[index]
		if float(state["until"]) <= _clock:
			if free < 0:
				free = index
			continue
		if state["id"] == id:
			same_count += 1
			if oldest_same < 0 or float(state["until"]) < float(states[oldest_same]["until"]):
				oldest_same = index
		if replacement < 0 or int(state["priority"]) < int(states[replacement]["priority"]) or (state["priority"] == states[replacement]["priority"] and float(state["until"]) < float(states[replacement]["until"])):
			replacement = index
	if same_count >= limit:
		return oldest_same
	if free >= 0:
		return free
	if replacement >= 0 and int(states[replacement]["priority"]) <= priority:
		return replacement
	return -1


func play_event(id: String, at: Vector3 = Vector3.INF, strength: float = 1.0) -> bool:
	if not _configured or not active or muted or volume <= 0.0001 or not EVENTS.has(id) or strength <= 0.0:
		return false
	var spatial: bool = at.is_finite()
	if spatial and at.distance_squared_to(_listener_position()) > MAX_DISTANCE * MAX_DISTANCE:
		return false
	var cooldowns: Dictionary[String, float] = _spatial_cooldowns if spatial else _ui_cooldowns
	if _clock < cooldowns[id]:
		return false
	var spec: Array = EVENTS[id]
	var states: Array[Dictionary] = _spatial_state if spatial else _ui_state
	var index: int = _pick_voice(states, id, int(spec[2]), int(spec[4]))
	if index < 0:
		return false
	_serial += 1
	var pitch: float = float(spec[1]) * (0.97 + float((_serial * 37) % 101) * 0.0006)
	var gain_db: float = float(spec[0]) + linear_to_db(clampf(strength, 0.05, 1.25))
	if spatial:
		var player: AudioStreamPlayer3D = spatial_players[index]
		player.stop()
		player.stream = BANK[id]
		player.global_position = at
		player.pitch_scale = pitch
		player.volume_db = gain_db
		player.play()
	else:
		var player: AudioStreamPlayer = ui_players[index]
		player.stop()
		player.stream = BANK[id]
		player.pitch_scale = pitch
		player.volume_db = gain_db
		player.play()
	states[index]["until"] = _clock + BANK[id].get_length() / pitch
	states[index]["priority"] = int(spec[2])
	states[index]["id"] = id
	cooldowns[id] = _clock + float(spec[3])
	event_counts[id] += 1
	return true


func _voice_finished(spatial: bool, index: int) -> void:
	var playing: bool = spatial_players[index].playing if spatial else ui_players[index].playing
	if not playing:
		var state: Dictionary = _spatial_state[index] if spatial else _ui_state[index]
		state["until"] = 0.0
		state["priority"] = -1
		state["id"] = ""


func set_active(value: bool) -> void:
	active = value
	if not active:
		_stop_engines()


func _stop_engines() -> void:
	for index: int in range(engine_players.size()):
		engine_players[index].stop()
		engine_players[index].volume_db = -80.0
		_engine_levels[index] = 0.0


func stop_all() -> void:
	_stop_engines()
	for index: int in range(ui_players.size()):
		ui_players[index].stop()
		_ui_state[index]["until"] = 0.0
	for index: int in range(spatial_players.size()):
		spatial_players[index].stop()
		_spatial_state[index]["until"] = 0.0


func stop_event(id: String) -> void:
	if not EVENTS.has(id): return
	for index: int in range(ui_players.size()):
		if _ui_state[index]["id"] != id: continue
		ui_players[index].stop()
		_ui_state[index]["until"] = 0.0
		_ui_state[index]["id"] = ""
	for index: int in range(spatial_players.size()):
		if _spatial_state[index]["id"] != id: continue
		spatial_players[index].stop()
		_spatial_state[index]["until"] = 0.0
		_spatial_state[index]["id"] = ""
	_ui_cooldowns[id] = _clock
	_spatial_cooldowns[id] = _clock


func advance(delta: float, speed_fraction: float, boost: bool, cruise: bool, spool_fraction: float) -> void:
	_clock += maxf(delta, 0.0)
	if not _configured or not active or muted or volume <= 0.0001:
		_stop_engines()
		return
	var speed: float = clampf(speed_fraction, 0.0, 1.0)
	var spool: float = clampf(spool_fraction, 0.0, 1.0)
	var targets: Array[float] = [0.055 + (1.0 - speed) * 0.02,
		0.15 * pow(speed, 0.7), 0.18 if boost else (0.13 if cruise else spool * 0.055)]
	var pitches: Array[float] = [0.88 + speed * 0.10,
		0.80 + speed * 0.45 + spool * 0.10, 1.12 if boost else (1.08 if cruise else 0.94 + spool * 0.12)]
	var blend: float = 1.0 - exp(-maxf(delta, 0.0) * 8.0)
	for index: int in range(engine_players.size()):
		var player: AudioStreamPlayer = engine_players[index]
		_engine_levels[index] = lerpf(_engine_levels[index], targets[index], blend)
		player.pitch_scale = lerpf(player.pitch_scale, pitches[index], blend)
		if _engine_levels[index] > 0.001:
			player.volume_db = linear_to_db(_engine_levels[index])
			if not player.playing:
				player.play()
		else:
			player.stop()
			player.volume_db = -80.0


func set_volume(value: float) -> void:
	if not _settings_loaded:
		_load_settings()
	var next_volume: float = clampf(value, 0.0, 1.0)
	if is_equal_approx(volume, next_volume):
		return
	volume = next_volume
	_ensure_bus()
	_apply_bus_settings()
	if volume <= 0.0001:
		stop_all()
	_save_settings()


func set_muted(value: bool) -> void:
	if not _settings_loaded:
		_load_settings()
	if muted == value:
		return
	muted = value
	_ensure_bus()
	_apply_bus_settings()
	if muted:
		stop_all()
	_save_settings()


func _apply_bus_settings() -> void:
	var index: int = AudioServer.get_bus_index(BUS_NAME)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, muted)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		var saved_volume: Variant = config.get_value("sfx", "volume", 0.7)
		if saved_volume is float or saved_volume is int:
			volume = clampf(float(saved_volume), 0.0, 1.0)
		var saved_mute: Variant = config.get_value("sfx", "muted", false)
		if saved_mute is bool:
			muted = saved_mute
	_settings_loaded = true


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("sfx", "volume", volume)
	config.set_value("sfx", "muted", muted)
	last_settings_error = config.save(settings_path)


func _exit_tree() -> void:
	stop_all()
	# Drop playback references before scene destruction, including spatial tails
	# that were allowed to finish during an ordinary docking transition.
	for player: AudioStreamPlayer in ui_players:
		player.stream = null
	for player: AudioStreamPlayer3D in spatial_players:
		player.stream = null
	for player: AudioStreamPlayer in engine_players:
		player.stream = null
	_world = null
