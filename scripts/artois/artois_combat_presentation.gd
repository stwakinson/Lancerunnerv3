extends Node3D
## Combat cues follow confirmed gameplay events; sound and HUD never apply damage.
const Sound = preload("res://scripts/audio/artois_audio.gd")
const Feedback = preload("res://scripts/artois/artois_combat_feedback.gd")
const HIT_SOUNDS := {"shield_block": "shield_block", "shield": "shield_hit", "armour": "armour_hit", "hull": "hull_hit"}
var audio := Sound.new()
var feedback := Feedback.new()
var world: Node3D
var boosting := false
var incoming_missile := false
var _active := false
var _lock_tick := 0.0
var _ready_lock := ""
var _incoming_wait := 0.0
var _hull_wait := 0.0
var _was_cruise := false
var _was_spooling := false


func configure(space: Node3D) -> void:
	world = space
	if audio.get_parent() == null:
		audio.name = "CombatAudio"
		add_child(audio)
	audio.configure(space)


func set_active(enabled: bool) -> void:
	if enabled == _active: return
	_active = enabled
	audio.set_active(enabled)
	if not enabled:
		audio.stop_event("cruise_spool")
		_was_spooling = false


func reset() -> void:
	feedback.reset()
	_lock_tick = 0.0
	_ready_lock = ""
	_incoming_wait = 0.0
	_hull_wait = 0.0
	_was_cruise = false
	_was_spooling = false
	boosting = false
	incoming_missile = false


func shot(weapon: String, at: Vector3, player: bool) -> void:
	audio.play_event(weapon if weapon in ["pulse_laser", "autocannon"] else "pulse_laser", Vector3.INF if player else at, 1.0 if player else 0.7)


func hit(kind: String, at: Vector3, source: Vector3, player_victim: bool, player_attacker: bool, strength := 1.0, destroyed := false, ward_broken := false) -> void:
	if not HIT_SOUNDS.has(kind): return
	audio.play_event(HIT_SOUNDS[kind], Vector3.INF if player_victim else at, clampf(strength, 0.35, 1.2))
	if ward_broken: audio.play_event("shield_break", Vector3.INF if player_victim else at, 0.8)
	var visual_kind := "wardbreak" if ward_broken and kind == "shield" else kind
	if player_victim: feedback.incoming(visual_kind, source, strength)
	elif player_attacker: feedback.outgoing(visual_kind, at, destroyed)


static func damage_kind(blocked: float, ward: float, armour: float, hull_loss: float) -> String:
	# Use the largest actual damage component; prefer the deeper layer on ties.
	if hull_loss > 0.0 and hull_loss >= maxf(blocked, maxf(ward, armour)): return "hull"
	if armour > 0.0 and armour >= maxf(blocked, ward): return "armour"
	if ward > 0.0 and ward >= blocked: return "shield"
	return "shield_block" if blocked > 0.0 else "hull"


func advance(delta: float) -> void:
	feedback.advance(delta)
	_lock_tick = maxf(0.0, _lock_tick - delta)
	_incoming_wait = maxf(0.0, _incoming_wait - delta)
	_hull_wait = maxf(0.0, _hull_wait - delta)
	if not _active: return
	var combat: Node3D = world.combat
	if combat.dead:
		audio.advance(delta, 0.0, false, false, 0.0)
		return
	var spool: bool = world.cruise_spool > 0.0
	var cruise: bool = world.cruise or world.highways.attached()
	if _was_spooling and not spool: audio.stop_event("cruise_spool")
	if spool and not _was_spooling: audio.play_event("cruise_spool", Vector3.INF, 0.75)
	if cruise and not _was_cruise: audio.play_event("cruise_engage", Vector3.INF, 0.8)
	if (_was_spooling or _was_cruise) and not spool and not cruise: audio.play_event("cruise_cancel", Vector3.INF, 0.65)
	_was_spooling = spool
	_was_cruise = cruise
	audio.advance(delta, clampf(world.speed / world.NORMAL_SPEED, 0.0, 1.0), boosting, cruise, world.cruise_spool / world.CRUISE_SPOOL_TIME)
	_update_lock(combat.ordnance)
	if combat.hull > 0.0 and combat.hull <= combat.hull_max * 0.25 and _hull_wait == 0.0:
		audio.play_event("low_hull", Vector3.INF, 0.75)
		_hull_wait = 2.0
	incoming_missile = _has_incoming_seeker(combat.hostile_shots) or _has_incoming_seeker(world.traffic.shots)
	if _incoming_wait == 0.0 and incoming_missile:
		audio.play_event("incoming_missile", Vector3.INF, 0.85)
		_incoming_wait = 0.8


func _update_lock(ordnance: RefCounted) -> void:
	if ordnance.lock_id.is_empty() or ordnance.lock_progress <= 0.0:
		_ready_lock = ""
		return
	if ordnance.lock_progress >= ordnance.LOCK_TIME:
		if _ready_lock != ordnance.lock_id:
			audio.play_event("missile_lock", Vector3.INF, 0.65)
			_ready_lock = ordnance.lock_id
	elif _lock_tick == 0.0:
		_ready_lock = ""
		audio.play_event("missile_lock_tick", Vector3.INF, 0.45)
		_lock_tick = 0.28


func _has_incoming_seeker(shots: Array) -> bool:
	for projectile: Node3D in shots:
		if not projectile.has_meta("missile") or str(projectile.get_meta("target", "")) != "player": continue
		if world.ship.position.distance_squared_to(projectile.position) > 600.0 * 600.0: continue
		var direction: Vector3 = projectile.get_meta("velocity", Vector3.ZERO)
		var to_player: Vector3 = world.ship.position - projectile.position
		if to_player.length_squared() < 0.01 or direction.dot(to_player) > 0.0: return true
	return false
