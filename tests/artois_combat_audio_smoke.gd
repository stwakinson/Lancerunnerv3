extends SceneTree
## Exercise sound cues through real combat, ordnance, flight and menu paths.
var failures := 0
var capture_dir := ""
func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="): capture_dir = argument.trim_prefix("--capture-dir=")
	run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func count(audio: Node, event: String) -> int:
	return int(audio.event_counts.get(event, 0))
func click(control: Control) -> void:
	var point := root.get_final_transform() * (control.get_global_transform_with_canvas() * (control.size * 0.5))
	Input.warp_mouse(point)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for frame in 3: await process_frame
func run() -> void:
	var scene: Control = load("res://scenes/artois.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.set_process(false)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	while root.get_node("SceneFader").busy: await process_frame
	var world: ArtoisSpace = scene.space_world
	var combat := world.combat
	var presentation: Node3D = combat.presentation
	var audio: Node = combat.audio
	var market := LandingMarketState.new()
	market.save_path = "user://combat_audio_%d.json" % OS.get_process_id()
	scene.market_state = market
	scene.shop_panel.configure(market)
	scene.contract_panel.market = market
	combat.configure(world, market)
	audio.settings_path = "user://combat_audio_%d.cfg" % OS.get_process_id()
	audio.set_muted(false)
	audio.set_volume(0.7)
	presentation.set_active(true)
	world.ship.position = Vector3(0, 7000, 0)
	world.ship.basis = Basis.IDENTITY
	world.brake()
	var fixed_nodes: int = audio.get_child_count()
	check(scene.space_view.audio_listener_enable_3d, "Flight viewport must listen to spatial sound")
	combat.fire()
	check(count(audio, "pulse_laser") == 1 and combat.feedback.hit_remaining == 0.0, "A shot reports its weapon without falsely confirming a hit")
	world.engage_cruise()
	combat.fire()
	presentation.advance(0.05)
	check(count(audio, "pulse_laser") == 1 and count(audio, "cruise_spool") == 1, "Transit prevents gun sound and starts the spool cue once")
	world.cancel_cruise()
	presentation.advance(0.05)
	check(count(audio, "cruise_cancel") == 1, "Aborting spool has a cancellation cue")
	check(audio.ui_players.all(func(player: AudioStreamPlayer) -> bool: return not player.playing or player.stream != audio.BANK.cruise_spool), "Cancelling cruise must stop the charge instead of overlapping the cancel cue")
	combat._cooldowns = [0.0, 0.0]
	combat.defence.energy = 0
	for index in 30: combat.fire()
	check(count(audio, "energy_empty") == 1, "Holding an empty weapon must rate-limit the dry cue")
	combat.repair()
	var front: Vector3 = world.ship.position + Vector3.FORWARD * 100
	combat.damage_player(5.0, -1.0, front)
	check(count(audio, "shield_hit") == 1, "Passive ward absorption has its own sound")
	combat.shield = 0
	combat.damage_player(5.0, -1.0, front)
	check(count(audio, "armour_hit") == 1, "Armour strikes have a metal impact cue")
	combat.defence.armour = 0
	combat.damage_player(5.0, -1.0, front)
	check(count(audio, "hull_hit") == 1, "Exposed hull strikes have a separate cue")
	combat.repair()
	combat.defence.guard_active = true
	combat.defence.guard_direction = Vector3.FORWARD
	combat.damage_player(10.0, -1.0, front)
	check(count(audio, "shield_block") == 1 and combat.feedback.incoming_events.back().kind == "shield_block", "A directional block produces the knight-shield clang and bearing")
	combat.defence.guard_active = false
	combat.shield = 1
	combat.damage_player(3.0, -1.0, front)
	check(count(audio, "shield_break") == 1 and combat.feedback.incoming_events.back().kind == "armour", "Ward depletion sounds independently while larger armour damage keeps its own cue")
	combat.repair()
	combat.shield = 0
	combat.defence.armour = 0
	combat.defence.energy = 8
	combat.defence.guard_active = true
	combat.defence.guard_direction = Vector3.FORWARD
	combat.damage_player(50.0, -1.0, front)
	check(combat.feedback.incoming_events.back().kind == "hull", "A weak block must not mask greater hull damage")
	combat.repair()
	combat.shield = 1
	combat.defence.armour = 0
	combat.damage_player(26.0, -1.0, front)
	check(combat.feedback.incoming_events.back().kind == "hull", "Depleting one ward point must not mask 25 hull damage")
	combat.repair()
	combat.shield = 3
	combat.damage_player(3.0, -1.0, front)
	check(combat.feedback.incoming_events.back().kind == "wardbreak", "A hit absorbed entirely by the last ward points shows ward break")
	combat.repair()
	combat.hull = combat.hull_max * 0.2
	presentation.advance(0.05)
	presentation.advance(0.05)
	check(count(audio, "low_hull") == 1, "Critical hull warning must not sound every frame")
	combat.repair()
	market.weapons = ["missile_rack", ""]
	market.locker["pavise_missile"] = 3
	market.locker["armourer_mites"] = 1
	combat.configure(world, market)
	combat.spawn_patrol(world.ship.position + Vector3.FORWARD * 130)
	var fighter: Node3D = combat.enemies[2]
	world.select_target(str(fighter.get_meta("id")))
	var arms := combat.ordnance
	arms.advance(0.5)
	presentation.advance(0.5)
	check(count(audio, "missile_lock_tick") == 1, "A valid acquisition produces a quiet tick")
	arms.advance(1.0)
	presentation.advance(1.0)
	presentation.advance(0.05)
	check(count(audio, "missile_lock") == 1, "Completed lock is confirmed once")
	check(arms.launch() and count(audio, "missile_launch") == 1, "A successful missile launch plays its release cue")
	var fired: int = count(audio, "missile_launch")
	check(not arms.launch() and count(audio, "missile_launch") == fired, "A rejected launch must remain silent")
	combat.hull -= 15
	check(arms.use_recovery("armourer_mites") and count(audio, "recovery") == 1, "Supplies confirm only a successful recovery")
	# No new hostile weapons are granted: the alert watches real incoming seekers.
	var seeker: MeshInstance3D = combat._projectile(world.ship.position + Vector3(0, 0, -90), Vector3(0, 0, 100), 1.0, "ff7059", 3)
	seeker.set_meta("missile", "bodkin_missile")
	seeker.set_meta("target", "player")
	combat.hostile_shots.append(seeker)
	presentation.advance(0.05)
	check(presentation.incoming_missile and count(audio, "incoming_missile") == 1, "A real approaching seeker produces the warning")
	seeker.set_meta("velocity", Vector3(0, 0, -100))
	presentation.advance(0.05)
	check(not presentation.incoming_missile, "A receding missile must not warn as incoming")
	combat.clear_projectiles()
	combat.clear_encounter()
	check(not world.target_entry().is_empty(), "Clearing selected encounter ships must leave a valid chart target")
	world.tap_direction(KEY_A, 10.0)
	world.tap_direction(KEY_A, 10.1)
	check(count(audio, "dodge") == 1, "An accepted physical dodge produces its thruster cue")
	presentation.advance(0.1)
	check(audio.engine_players.any(func(player: AudioStreamPlayer) -> bool: return player.playing), "Flight drives an engine layer")
	scene._menu()
	check(scene.pause_menu.visible and not audio.active, "Pause must deactivate flight sound")
	check(audio.engine_players.all(func(player: AudioStreamPlayer) -> bool: return not player.playing), "Pause must stop engine drones immediately")
	var slider: HSlider = scene.pause_menu.get_node("MenuOptions/SoundVolume")
	var mute: Button = scene.pause_menu.get_node("MenuOptions/SoundMute")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		await scene._capture(capture_dir, "artois-sound-options.png")
	slider.value = 35
	if DisplayServer.get_name() == "headless": mute.button_pressed = true
	else: await click(mute)
	var config := ConfigFile.new()
	check(config.load(audio.settings_path) == OK and is_equal_approx(float(config.get_value("sfx", "volume")), 0.35) and bool(config.get_value("sfx", "muted")), "Pause sound controls must persist separately from the market save")
	if DisplayServer.get_name() == "headless": mute.button_pressed = false
	else: await click(mute)
	slider.value = 70
	scene._resume_game()
	check(audio.active, "Resume must reactivate flight sound")
	scene.toggle_chart()
	check(not audio.active, "Opening the chart must silence combat")
	scene.toggle_chart()
	check(audio.active, "Closing the chart must restore flight sound")
	world.ship.position = world.target_position("planet_dock") + Vector3(0, 0, 65)
	world.select_target("planet_dock")
	world.brake()
	await scene.toggle_docking()
	check(scene.landed and not audio.active and audio.engine_players.all(func(player: AudioStreamPlayer) -> bool: return not player.playing), "Docking must stop all engine layers")
	check(audio.get_child_count() == fixed_nodes, "Combat and menu events must reuse the fixed voice pool")
	audio.stop_all()
	var settings_path: String = audio.settings_path
	current_scene = null
	scene.queue_free()
	for frame in 4: await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(market.save_path))
	print("COMBAT AUDIO INTEGRATION: %s" % ("PASS" if failures == 0 else "FAIL %d" % failures))
	quit(0 if failures == 0 else 1)
