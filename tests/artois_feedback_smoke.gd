extends SceneTree
## Bounded presentation state plus actual damage hooks, camera projection and GUI input.

const Feedback = preload("res://scripts/artois/artois_combat_feedback.gd")
var failures: int = 0
var capture_dir: String = ""
var _clicks: int = 0


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_dir = argument.trim_prefix("--capture-dir=")
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func check_model() -> void:
	var state: Feedback = Feedback.new()
	state.outgoing("miss", Vector3.ZERO)
	state.incoming("hull", Vector3.RIGHT, 0.0)
	state.incoming("shield", Vector3.INF)
	check(state.hit_remaining == 0.0 and state.incoming_events.is_empty(), "Invalid or zero-strength events must stay silent")
	state.outgoing("shield", Vector3(10, 20, -30))
	check(state.hit_position == Vector3(10, 20, -30) and state.hit_remaining > 0.0, "Confirmed hits retain the actual impact point")
	state.advance(0.2)
	check(state.hit_remaining == 0.0, "Ordinary hit confirmation expires quickly")
	state.outgoing("hull", Vector3.FORWARD, true)
	state.advance(0.2)
	check(state.hit_remaining == 0.0 and state.kill_remaining > 0.0, "Kill confirmation lasts longer than an ordinary hit")
	state.advance(0.31)
	check(state.kill_remaining == 0.0, "Kill confirmation must expire")
	for index: int in range(100):
		state.incoming("armour", Vector3(float(index) * 20.0, 0, -100), 0.2 + float(index % 5) * 0.2)
	check(state.incoming_events.size() == 4, "Incoming spam must remain bounded to four useful directions")
	check(state.layer_flash("armour") > 0.0 and state.layer_flash("hull") == 0.0, "Layer flashes must identify the struck defence")
	state.advance(0.66)
	check(state.incoming_events.is_empty() and state.layer_flash("armour") == 0.0, "All directional and bar cues expire")
	state.incoming("shield_block", Vector3.RIGHT)
	state.incoming("shield_block", Vector3.LEFT)
	check(state.incoming_events.size() == 2, "Opposite nearby world sources must not merge into a false bearing")
	state.outgoing("hull", Vector3.ZERO, true)
	state.reset()
	check(state.incoming_events.is_empty() and state.hit_remaining == 0.0 and state.kill_remaining == 0.0,
		"Reset clears all combat presentation")


func _count_click() -> void:
	_clicks += 1


func click_through_hud(scene: Control, hud: ArtoisTargetHud) -> void:
	var button: Button = Button.new()
	button.position = Vector2(570, 440)
	button.size = Vector2(140, 44)
	button.pressed.connect(_count_click)
	scene.add_child(button)
	scene.move_child(button, hud.get_index())
	await process_frame
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	check(_clicks == 1, "Active HUD feedback must allow GUI clicks to reach a button beneath it")
	button.free()


func run() -> void:
	check_model()
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var packed: PackedScene = load("res://scenes/artois.tscn") as PackedScene
	var scene: Control = packed.instantiate() as Control
	scene.set("free_mouse", true)
	root.add_child(scene)
	current_scene = scene
	scene.set_process(false)
	while root.get_node("SceneFader").get("busy"):
		await process_frame
	var world: ArtoisSpace = scene.space_world as ArtoisSpace
	var combat: ArtoisCombat = world.combat
	var state: Feedback = combat.get("feedback") as Feedback
	if state == null:
		check(false, "Actual combat must own the feedback state")
		quit(1)
		return
	var hud: ArtoisTargetHud = scene.target_hud as ArtoisTargetHud
	check(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD feedback must remain input transparent")
	state.reset()
	combat.fire()
	check(state.hit_remaining == 0.0 and state.kill_remaining == 0.0, "Firing or missing must never confirm a hit")
	combat.damage_player(0.0, -1.0, world.ship.position + Vector3.RIGHT * 100.0)
	check(state.incoming_events.is_empty(), "Zero player damage must not create a directional cue")
	combat.spawn_patrol(world.ship.position + Vector3.FORWARD * 100.0)
	var enemy: Node3D = combat.enemies.back()
	var enemy_id: String = str(enemy.get_meta("id"))
	combat.damage_enemy(enemy_id, 0.0)
	check(state.hit_remaining == 0.0, "Zero enemy damage must not confirm a hit")
	combat.damage_enemy(enemy_id, 2.0, -1.0, world.ship.position)
	check(state.hit_remaining > 0.0, "Actual player damage must confirm its hit")
	state.reset()
	var actor_id: String = str(world.traffic.actors.keys()[0])
	world.traffic.damage(actor_id, 1.0, 1.0, "npc", 0.0, world.ship.position + Vector3.RIGHT * 100.0)
	check(state.hit_remaining == 0.0 and state.kill_remaining == 0.0, "NPC combat must not produce player hit confirmations")
	combat.damage_player(2.0, -1.0, world.ship.position + Vector3.RIGHT * 100.0)
	check(not state.incoming_events.is_empty(), "Actual incoming damage must produce a cue")
	combat.clear_encounter()
	state.reset()
	world.ship.position = Vector3(2000, 3000, -1000)
	world.ship.rotation = Vector3.ZERO
	world.camera.position = world.ship.position + Vector3(0, 0, 30)
	world.camera.look_at(world.ship.position, Vector3.UP)
	var ship_at: Vector3 = world.ship.global_position
	check(hud.feedback_direction(ship_at + Vector3.RIGHT * 100).x > 0.95, "Starboard attackers must indicate right")
	check(hud.feedback_direction(ship_at + Vector3.LEFT * 100).x < -0.95, "Port attackers must indicate left")
	check(hud.feedback_direction(ship_at + Vector3.BACK * 100).y > 0.95, "An attacker directly behind must remain a rear cue")
	check(hud.feedback_direction(ship_at + Vector3.FORWARD * 100).y < -0.95, "A forward attacker must remain a forward cue")
	world.camera.position = ship_at + Vector3(30, 0, 0)
	world.camera.look_at(ship_at, Vector3.UP)
	check(hud.feedback_direction(ship_at + world.camera.global_basis.x * 100.0).x > 0.95,
		"Bearings must follow the camera when its view rotates")
	world.camera.position = ship_at + Vector3(0, 0, 30)
	world.camera.look_at(ship_at, Vector3.UP)
	var impact: Vector3 = ship_at + Vector3(25, 5, -100)
	var native_point: Vector2 = hud.feedback_hit_point(impact)
	scene.toggle_pixels()
	check(hud.feedback_hit_point(impact).distance_to(native_point) <= 1.5,
		"Optional low-resolution rendering must not move the actual impact indicator")
	scene.toggle_pixels()
	for dimensions: Vector2i in [Vector2i(1600, 900), Vector2i(800, 600)]:
		root.size = dimensions
		await process_frame
		var point: Vector2 = hud.feedback_hit_point(ship_at + Vector3(100000, 0, -100))
		check(point.is_finite() and point.x >= 0.0 and point.y >= 0.0 and point.x <= hud.size.x and point.y <= hud.size.y,
			"Offscreen impact markers must remain inside the resized HUD")
		check(hud.feedback_direction(ship_at + Vector3.BACK * 100).y > 0.95, "Resizing must not invert rear bearings")
	root.size = Vector2i(1280, 720)
	await process_frame
	combat.ordnance.set_cursor(Vector2(scene.space_view.size) * 0.5)
	state.outgoing("shield", impact)
	var frozen: float = state.hit_remaining
	scene.chart.visible = true
	scene._process(0.25)
	check(state.hit_remaining == frozen, "The map must freeze feedback timers with combat")
	scene.chart.visible = false
	scene.pause_menu.show()
	scene._process(0.25)
	check(state.hit_remaining == frozen, "Pause must freeze feedback timers with combat")
	scene.pause_menu.hide()
	combat.advance(0.3)
	check(state.hit_remaining == 0.0, "Combat advancement must expire hit feedback")
	state.outgoing("hull", impact, true)
	state.incoming("hull", ship_at + Vector3(-100, 0, 100), 1.0)
	state.incoming("shield", ship_at + Vector3(100, 20, -100), 0.65)
	state.incoming("armour", ship_at + Vector3(-100, 0, -50), 0.5)
	combat.hull = combat.hull_max * 0.2
	hud.queue_redraw()
	await click_through_hud(scene, hud)
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await scene._capture(capture_dir, "artois-combat-feedback.png")
	state.reset()
	check(state.incoming_events.is_empty() and state.kill_remaining == 0.0, "Post-combat reset must remove cues")
	(combat.get("audio") as Node).call("stop_all")
	current_scene = null
	scene.free()
	await create_timer(0.1).timeout
	print("COMBAT FEEDBACK: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
