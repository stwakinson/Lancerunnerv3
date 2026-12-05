extends RefCounted
## Short-lived combat presentation state, independent of cameras and world nodes.

const HIT_TIME: float = 0.16
const KILL_TIME: float = 0.5
const INCOMING_TIME: float = 0.65
const MAX_INCOMING: int = 4
const MERGE_DISTANCE_SQUARED: float = 0.01

var hit_remaining: float = 0.0
var hit_kind: String = ""
var hit_position: Vector3 = Vector3.INF
var kill_remaining: float = 0.0
var kill_position: Vector3 = Vector3.INF
var incoming_events: Array[Dictionary] = []


func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	hit_remaining = maxf(0.0, hit_remaining - delta)
	if hit_remaining == 0.0:
		hit_kind = ""
		hit_position = Vector3.INF
	kill_remaining = maxf(0.0, kill_remaining - delta)
	if kill_remaining == 0.0:
		kill_position = Vector3.INF
	for index: int in range(incoming_events.size() - 1, -1, -1):
		var event: Dictionary = incoming_events[index]
		var remaining: float = maxf(0.0, float(event["remaining"]) - delta)
		if remaining == 0.0:
			incoming_events.remove_at(index)
		else:
			event["remaining"] = remaining


func outgoing(kind: String, at: Vector3, destroyed: bool = false) -> void:
	var canonical: String = _canonical_kind(kind)
	if canonical.is_empty() or not at.is_finite():
		return
	hit_kind = canonical
	hit_position = at
	hit_remaining = HIT_TIME
	if destroyed:
		kill_position = at
		kill_remaining = KILL_TIME


func incoming(kind: String, source: Vector3, strength: float = 1.0) -> void:
	var canonical: String = _canonical_kind(kind)
	if canonical.is_empty() or not source.is_finite() or not is_finite(strength) or strength <= 0.0:
		return
	for event: Dictionary in incoming_events:
		var previous_source: Vector3 = event["source"]
		if String(event["kind"]) == canonical and _near_source(source, previous_source):
			# Preserve the stronger visible impulse while refreshing this source.
			var old_strength: float = float(event["strength"]) * float(event["remaining"]) / INCOMING_TIME
			event["source"] = source
			event["strength"] = maxf(strength, old_strength)
			event["remaining"] = INCOMING_TIME
			return
	var next_event: Dictionary = {
		"kind": canonical,
		"source": source,
		"strength": strength,
		"remaining": INCOMING_TIME,
	}
	if incoming_events.size() < MAX_INCOMING:
		incoming_events.append(next_event)
		return
	# Prefer strong and recent directions; ties replace the oldest retained slot.
	var weakest_index: int = 0
	var weakest_score: float = INF
	var oldest_remaining: float = INF
	for index: int in incoming_events.size():
		var event: Dictionary = incoming_events[index]
		var remaining: float = float(event["remaining"])
		var score: float = clampf(float(event["strength"]), 0.0, 1.0) * remaining / INCOMING_TIME
		if score < weakest_score or (is_equal_approx(score, weakest_score) and remaining < oldest_remaining):
			weakest_index = index
			weakest_score = score
			oldest_remaining = remaining
	if clampf(strength, 0.0, 1.0) >= weakest_score:
		incoming_events[weakest_index] = next_event


func layer_flash(kind: String) -> float:
	var layer: String = _layer(_canonical_kind(kind))
	if layer.is_empty():
		return 0.0
	var strongest: float = 0.0
	for event: Dictionary in incoming_events:
		if _layer(String(event["kind"])) == layer:
			var fade: float = clampf(float(event["remaining"]) / INCOMING_TIME, 0.0, 1.0)
			strongest = maxf(strongest, clampf(float(event["strength"]), 0.0, 1.0) * fade)
	return strongest


func reset() -> void:
	hit_remaining = 0.0
	hit_kind = ""
	hit_position = Vector3.INF
	kill_remaining = 0.0
	kill_position = Vector3.INF
	incoming_events.clear()


func _canonical_kind(kind: String) -> String:
	match kind:
		"shield_block", "shield", "armour", "hull", "wardbreak":
			return kind
		"ward_break":
			return "wardbreak"
	return ""


func _layer(kind: String) -> String:
	match kind:
		"shield_block", "shield", "wardbreak":
			return "shield"
		"armour", "hull":
			return kind
	return ""


func _near_source(source: Vector3, previous: Vector3) -> bool:
	# Sources are world positions: only near-identical emitters can coalesce.
	# Directional grouping needs the listener position and belongs in the HUD.
	return source.distance_squared_to(previous) <= MERGE_DISTANCE_SQUARED
