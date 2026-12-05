class_name ArtoisTargetHud
extends Control

const Scanner = preload("res://scripts/artois/artois_scanner.gd")
const Feedback = preload("res://scripts/artois/artois_combat_feedback.gd")
const FEEDBACK_INK: Color = Color("0b1724")
var world: ArtoisSpace
var source_view: SubViewport
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font


func _draw() -> void:
	if world == null: return
	_draw_combat()
	Scanner.draw_scope(self, world, _font)
	draw_string(_font, Vector2(24, 280), "I / F2: CHARACTER & FACTIONS", HORIZONTAL_ALIGNMENT_LEFT, 340, 13, Color("edc38d"))
	if world.law.ledger_visible:
		draw_rect(Rect2(16, 294, 460, 220), Color(0.02, 0.04, 0.06, 0.95))
		var row := 0
		for id in world.law.Factions.data.factions:
			draw_string(_font, Vector2(28, 320 + row * 27), world.law.description(id), HORIZONTAL_ALIGNMENT_LEFT, 440, 14, Color("ff765f") if world.law.hostile(id) else Color("8ed4d7"))
			row += 1
		draw_string(_font, Vector2(28, 495), "Hostile at -50 / Assault -8 / Destruction -30", HORIZONTAL_ALIGNMENT_LEFT, 440, 13, Color("edc38d"))
	for crate in world.loot.canisters.values():
		if crate.id == world.selected_id or world.camera.is_position_behind(crate.node.position): continue
		if world.ship.position.distance_to(crate.node.position) > 500: continue
		var cargo_factor := maxf(size.x / source_view.size.x, size.y / source_view.size.y)
		var cargo_offset := (size - Vector2(source_view.size) * cargo_factor) * 0.5
		var at := world.camera.unproject_position(crate.node.position) * cargo_factor + cargo_offset
		draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color("b7e6a3"), false, 1)
	var target := world.target_position()
	var camera := world.camera
	var factor := maxf(size.x / source_view.size.x, size.y / source_view.size.y)
	var offset := (size - Vector2(source_view.size) * factor) * 0.5
	var point := camera.unproject_position(target) * factor + offset
	var safe := Rect2(30, 110, size.x - 60, size.y - 245)
	var colour := Color("f57059") if world.target_entry().kind == "hostile" else (Color("8ed4d7") if world.target_entry().kind == "local" else Color("f1c78b"))
	if camera.is_position_behind(target) or not safe.has_point(point):
		var local := camera.global_transform.affine_inverse() * target
		var direction := Vector2(local.x, -local.y)
		if direction.length_squared() < 0.01: direction = Vector2.DOWN
		direction = direction.normalized()
		var centre := safe.get_center()
		var kx := safe.size.x * 0.5 / absf(direction.x) if absf(direction.x) > 0.001 else INF
		var ky := safe.size.y * 0.5 / absf(direction.y) if absf(direction.y) > 0.001 else INF
		point = centre + direction * minf(kx, ky)
		var side := Vector2(-direction.y, direction.x)
		draw_colored_polygon(PackedVector2Array([point + direction * 8, point - direction * 6 + side * 6, point - direction * 6 - side * 6]), colour)
	else:
		draw_arc(point, 13, 0, TAU, 32, colour, 1.5, true)
		draw_line(point + Vector2(-20, 0), point + Vector2(-14, 0), colour)
		draw_line(point + Vector2(14, 0), point + Vector2(20, 0), colour)
	var entry := world.target_entry()
	var text := "%s  ·  %d m" % [entry.name, roundi(world.ship.position.distance_to(target))]
	if entry.kind == "hostile" and not entry.has("pilot"): text += "  /  " + str(entry.notes)
	if entry.kind == "cargo": text += "  /  %d units" % int(world.loot.canisters[world.selected_id].quantity)
	var label_x := clampf(point.x - 140, 12, maxf(12, size.x - 330))
	draw_string(_font, Vector2(label_x, point.y + 30), text, HORIZONTAL_ALIGNMENT_LEFT, 320, 14, colour)


func _draw_combat() -> void:
	var combat := world.combat
	var origin := Vector2(size.x - 280, 122)
	draw_rect(Rect2(origin + Vector2(-12, -20), Vector2(272, 298)), Color(0.025, 0.06, 0.09, 0.7))
	var values := [combat.shield, combat.defence.armour, combat.hull, combat.defence.energy]
	var maxima := [combat.shield_max, combat.defence.armour_max, combat.hull_max, combat.defence.ENERGY_MAX]
	var names := ["WARD", "ARMOUR", "HULL", "ENERGY"]
	for i in 4:
		var colour := Color("78c9e9") if i == 0 else (Color("85dfbf") if i == 3 else Color("e8b879"))
		var at := origin + Vector2(0, i * 28)
		var caption := "%s %d / %d" % [names[i], roundi(values[i]), roundi(maxima[i])]
		if i == 3: caption += "   HOLD %d / %d" % [combat.ordnance.market.cargo_used(), combat.ordnance.market.capacity()]
		draw_string(_font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, 240, 13, colour)
		draw_rect(Rect2(at + Vector2(0, 7), Vector2(230, 5)), Color("182c38"))
		draw_rect(Rect2(at + Vector2(0, 7), Vector2(230 * values[i] / maxima[i], 5)), colour)
		_draw_layer_flash(i, at)
	draw_string(_font, origin + Vector2(0, 119), "RMB / KNIGHT SHIELD " + ("RAISED" if combat.defence.guard_active else "LOWERED"), HORIZONTAL_ALIGNMENT_LEFT, 260, 12, Color("edc38d"))
	var fitted := PackedStringArray()
	for id in combat.weapons:
		if not str(id).is_empty() and id != "missile_rack": fitted.append(str(id).replace("_", " ").to_upper())
	var weapon_text := "WEAPONS LOCKED / TRANSIT" if world.cruise or world.cruise_spool > 0 or world.highways.attached() else "LMB / " + (" + ".join(fitted) if not fitted.is_empty() else "NO GUNS FITTED")
	draw_string(_font, origin + Vector2(0, 152), weapon_text, HORIZONTAL_ALIGNMENT_LEFT, 260, 12, Color("bdd4dc"))
	var factor := maxf(size.x / source_view.size.x, size.y / source_view.size.y)
	var offset := (size - Vector2(source_view.size) * factor) * 0.5
	var aim: Vector3 = combat.ordnance.aim_point()
	var cross := world.camera.unproject_position(aim) * factor + offset
	draw_line(cross - Vector2(14, 0), cross + Vector2(14, 0), Color("eeb76b") if combat.ordnance.aim_clamped else Color("8de4e5"))
	draw_line(cross - Vector2(0, 14), cross + Vector2(0, 14), Color("eeb76b") if combat.ordnance.aim_clamped else Color("8de4e5"))
	draw_arc(cross, 10, 0, TAU, 32, Color("8de4e5"), 1.5, true)
	if combat.defence.guard_active:
		var guard_at := world.camera.unproject_position(world.ship.position + combat.defence.guard_direction * 350) * factor + offset
		draw_arc(guard_at, 20, 0, TAU, 40, Color("ffd18a"), 2.0, true)
	var ordnance := combat.ordnance
	var count := ordnance.market.owned(ordnance.selected_missile)
	draw_string(_font, origin + Vector2(0, 174), "F / %s  x%d     Z: CYCLE" % [ordnance.MISSILES[ordnance.selected_missile].name, count], HORIZONTAL_ALIGNMENT_LEFT, 270, 12, Color("edc38d"))
	var lock_text := "NO MISSILE RACK" if not combat.weapons.has("missile_rack") else ("LOCKED / F TO LAUNCH" if ordnance.lock_progress >= ordnance.LOCK_TIME else ("ACQUIRING %.1f / 1.5s" % ordnance.lock_progress if ordnance.lock_progress > 0 else "SELECT HOSTILE / WITHIN 20°"))
	draw_string(_font, origin + Vector2(0, 194), lock_text, HORIZONTAL_ALIGNMENT_LEFT, 270, 12, Color("8de4e5"))
	draw_rect(Rect2(origin + Vector2(0, 202), Vector2(230, 4)), Color("182c38"))
	draw_rect(Rect2(origin + Vector2(0, 202), Vector2(230 * ordnance.lock_progress / ordnance.LOCK_TIME, 4)), Color("8de4e5"))
	draw_string(_font, origin + Vector2(0, 228), "B / MITES %d    N / PHIALS %d" % [ordnance.market.owned("armourer_mites"), ordnance.market.owned("ward_phial")], HORIZONTAL_ALIGNMENT_LEFT, 270, 12, Color("edc38d"))
	if ordnance.recovery_cooldown > 0:
		draw_string(_font, origin + Vector2(0, 247), "RECOVERY READY IN %.1fs" % ordnance.recovery_cooldown, HORIZONTAL_ALIGNMENT_LEFT, 270, 12, Color("8babb9"))
	if world.disruption_remaining > 0:
		draw_string(_font, origin + Vector2(0, 268), "FETTERED / %.1fs" % world.disruption_remaining, HORIZONTAL_ALIGNMENT_LEFT, 270, 12, Color("ff926c"))
	if world.traffic != null:
		for actor in world.traffic.actors.values():
			if not actor.alive or not actor.node.visible or world.camera.is_position_behind(actor.node.position): continue
			if world.ship.position.distance_to(actor.node.position) > 1000: continue
			var at := world.camera.unproject_position(actor.node.position) * factor + offset
			if Rect2(origin + Vector2(-12, -20), Vector2(272, 298)).has_point(at): continue
			var colour := Color("e28262") if world.law.enemy(actor) else Color("8ed4d7")
			draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), colour, false, 1)
	for fighter in combat.enemies:
		if world.camera.is_position_behind(fighter.position): continue
		if world.ship.position.distance_to(fighter.position) > 900: continue
		var at := world.camera.unproject_position(fighter.position) * factor + offset
		if Rect2(origin + Vector2(-12, -20), Vector2(272, 298)).has_point(at): continue
		var captain := bool(fighter.get_meta("bounty_target", false))
		var colour := Color("edc38d") if captain else Color("ef715b")
		if captain: draw_string(_font, at + Vector2(-65, -19), str(fighter.get_meta("display_name")), HORIZONTAL_ALIGNMENT_LEFT, 240, 12, colour)
		draw_rect(Rect2(at - Vector2(10, 10), Vector2(20, 20)), colour, false, 1)
		draw_rect(Rect2(at + Vector2(-14, 15), Vector2(28 * float(fighter.get_meta("hull")) / float(fighter.get_meta("hull_max", 65.0)), 3)), colour)
		draw_rect(Rect2(at + Vector2(-14, 20), Vector2(28 * float(fighter.get_meta("shield")) / float(fighter.get_meta("shield_max", 20.0)), 2)), Color("78c9e9"))
	_draw_feedback(cross)


func feedback_direction(source: Vector3) -> Vector2:
	## Bearings start at the ship, then use camera axes. Projecting a behind-camera
	## world point directly would mirror its direction and report the wrong side.
	if world == null or world.camera == null or not source.is_finite():
		return Vector2.ZERO
	var relative: Vector3 = source - world.ship.global_position
	if relative.length_squared() < 0.0001:
		return Vector2.ZERO
	var local: Vector3 = world.camera.global_basis.orthonormalized().inverse() * relative
	var bearing: Vector2 = Vector2(local.x, -local.y)
	if local.z > 0.0:
		bearing.y += local.z
	if bearing.length_squared() < 0.0001:
		return Vector2.DOWN if local.z > 0.0 else Vector2.UP
	return bearing.normalized()


func feedback_hit_point(position: Vector3) -> Vector2:
	var safe: Rect2 = _feedback_safe_rect()
	if world == null or source_view == null or not position.is_finite():
		return safe.get_center()
	var point: Vector2
	if world.camera.is_position_behind(position):
		var direction: Vector2 = feedback_direction(position)
		point = safe.get_center() + direction * maxf(size.x, size.y)
	else:
		var dimensions: Vector2 = Vector2(source_view.size)
		var factor: float = maxf(size.x / maxf(1.0, dimensions.x), size.y / maxf(1.0, dimensions.y))
		var offset: Vector2 = (size - dimensions * factor) * 0.5
		point = world.camera.unproject_position(position) * factor + offset
	return point.clamp(safe.position, safe.end).round()


func _feedback_safe_rect() -> Rect2:
	var inset: Vector2 = Vector2(minf(26.0, size.x * 0.1), minf(108.0, size.y * 0.2))
	return Rect2(inset, Vector2(maxf(1.0, size.x - inset.x * 2.0), maxf(1.0, size.y - inset.y - minf(124.0, size.y * 0.2))))


func _feedback_state() -> Feedback:
	return world.combat.get("feedback") as Feedback


func _feedback_color(kind: String) -> Color:
	match kind:
		"shield_block": return Color("c4e7db")
		"shield": return Color("78c9e9")
		"wardbreak", "ward_break": return Color("b2e9f0")
		"armour": return Color("e8b879")
		_: return Color("f47560")


func _feedback_caption(kind: String) -> String:
	match kind:
		"shield_block": return "BLOCK"
		"shield": return "WARD"
		"wardbreak", "ward_break": return "WARD BREAK"
		"armour": return "ARMOUR"
		_: return "HULL"


func _primary_incoming(state: Feedback) -> Dictionary:
	var strongest: Dictionary = {}
	var best: float = -1.0
	for event: Dictionary in state.incoming_events:
		var score: float = float(event.strength) * float(event.remaining)
		if score > best:
			best = score
			strongest = event
	return strongest


func _draw_layer_flash(index: int, at: Vector2) -> void:
	if index > 2:
		return
	var state: Feedback = _feedback_state()
	if state == null:
		return
	var event: Dictionary = _primary_incoming(state)
	if event.is_empty():
		return
	var kind: String = str(event.kind)
	var layer: int = 0 if kind in ["shield", "shield_block", "wardbreak", "ward_break"] else (1 if kind == "armour" else 2)
	if layer != index:
		return
	var intensity: float = state.layer_flash("shield" if index == 0 else ("armour" if index == 1 else "hull"))
	var color: Color = _feedback_color(kind)
	color.a = intensity * 0.9
	draw_rect(Rect2(at + Vector2(-3, 4), Vector2(236, 11)), color, false, 2.0)


func _draw_feedback(cross: Vector2) -> void:
	var state: Feedback = _feedback_state()
	if state == null:
		return
	var combat: ArtoisCombat = world.combat
	if combat.hull_max > 0.0 and combat.hull / combat.hull_max <= 0.25 and not combat.dead:
		var danger: float = 1.0 - clampf(combat.hull / (combat.hull_max * 0.25), 0.0, 1.0)
		var red: Color = Color("cf594c")
		red.a = 0.16 + danger * 0.16
		draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), red, false, 3.0)
		red.a = 0.95
		_feedback_label(Vector2(size.x * 0.5, size.y - 134.0), "HULL CRITICAL", red)
	var presentation: Node = combat.get("presentation") as Node
	if presentation != null and bool(presentation.get("incoming_missile")):
		_feedback_label(Vector2(size.x * 0.5, size.y - 158.0), "INCOMING MISSILE", Color("ef8067"))
	var safe: Rect2 = _feedback_safe_rect()
	var anchor: Vector2 = cross.clamp(safe.position + Vector2(78, 78), safe.end - Vector2(78, 78)).round()
	var primary: Dictionary = _primary_incoming(state)
	for index: int in range(state.incoming_events.size()):
		var event: Dictionary = state.incoming_events[index]
		var direction: Vector2 = feedback_direction(event.source as Vector3)
		if direction == Vector2.ZERO:
			continue
		var radius: float = 41.0 + float(index) * 4.0
		var angle: float = direction.angle()
		var color: Color = _feedback_color(str(event.kind))
		color.a = clampf(float(event.remaining) / Feedback.INCOMING_TIME * 2.0, 0.0, 1.0) * 0.88
		draw_arc(anchor, radius, angle - 0.25, angle + 0.25, 10, Color(FEEDBACK_INK, color.a), 5.0)
		draw_arc(anchor, radius, angle - 0.25, angle + 0.25, 10, color, 2.0)
		for edge: float in [-0.25, 0.25]:
			var tip: Vector2 = Vector2.from_angle(angle + edge)
			draw_line((anchor + tip * (radius - 3.0)).round(), (anchor + tip * (radius + 4.0)).round(), color, 2.0)
	if not primary.is_empty():
		var color: Color = _feedback_color(str(primary.kind))
		color.a = clampf(float(primary.remaining) / Feedback.INCOMING_TIME * 2.0, 0.0, 1.0)
		var relative: Vector3 = (primary.source as Vector3) - world.ship.global_position
		var behind: bool = (world.camera.global_basis.orthonormalized().inverse() * relative).z > 0.0
		var caption: String = ("REAR / " if behind else "") + _feedback_caption(str(primary.kind))
		_feedback_label(anchor + Vector2(0, 82), caption, color)
	var killed: bool = state.kill_remaining > 0.0
	if killed or state.hit_remaining > 0.0:
		var point: Vector2 = feedback_hit_point(state.kill_position if killed else state.hit_position)
		var color: Color = Color("f2ce83") if killed else _feedback_color(state.hit_kind)
		var remaining: float = state.kill_remaining if killed else state.hit_remaining
		var duration: float = Feedback.KILL_TIME if killed else Feedback.HIT_TIME
		color.a = clampf(remaining / duration * 2.0, 0.0, 1.0)
		for diagonal: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var start: Vector2 = point + diagonal * 5.0
			var end: Vector2 = point + diagonal * (11.0 if killed else 9.0)
			draw_line(start, end, Color(FEEDBACK_INK, color.a), 4.0)
			draw_line(start, end, color, 2.0)
		if killed:
			_feedback_label(point + Vector2(0, 28), "DESTROYED", color)


func _feedback_label(at: Vector2, caption: String, color: Color) -> void:
	var text_size: Vector2 = _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	var baseline: Vector2 = (at - Vector2(text_size.x * 0.5, 0.0)).round()
	draw_rect(Rect2(baseline + Vector2(-6, -14), text_size + Vector2(12, 5)), Color(FEEDBACK_INK, minf(0.94, color.a * 1.35)))
	draw_string(_font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
