extends SceneTree
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	while root.get_node("SceneFader").busy: await process_frame
	for index in 2:
		change_scene_to_file("res://scenes/menu.tscn")
		await process_frame
		await process_frame
		var menu: Control = current_scene
		menu._show_picker(true)
		var play: Button = menu._picker.get_node("Play%d" % index)
		play.pressed.emit()
		var expected: GameMode.Mode = GameMode.Mode.INFINITE if index == 0 else GameMode.Mode.CLASSIC
		check(GameMode.current == expected, "Mode selection sets requested skirmish rules")
		var deadline := Time.get_ticks_msec() + 25000
		while Time.get_ticks_msec() < deadline:
			if current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn" and not root.get_node("SceneFader").busy: break
			await process_frame
		check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn", "Skirmish must reach actual game via loading scene")
		print("MENU MODE: %s launched" % ("INFINITE" if index == 0 else "CLASSIC"))
	change_scene_to_file("res://scenes/menu.tscn")
	for frame in 5: await process_frame
	print("ARTOIS MENU SKIRMISH ROUTES: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
