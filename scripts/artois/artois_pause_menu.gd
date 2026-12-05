extends ColorRect
signal character_requested
signal resumed
signal quit_requested
var audio: Node
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.015, 0.025, 0.045, 0.92)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.position = Vector2(-180, -225)
	column.name = "MenuOptions"
	column.custom_minimum_size = Vector2(360, 450)
	column.add_theme_constant_override("separation", 18)
	add_child(column)
	var title := Label.new()
	title.text = "LANCERUNNER / PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for caption in ["RESUME", "CHARACTER / FACTIONS", "QUIT TO MAIN MENU"]:
		var button := Button.new()
		button.text = caption
		button.name = {"RESUME": "Resume", "CHARACTER / FACTIONS": "Character", "QUIT TO MAIN MENU": "Quit"}[caption]
		button.custom_minimum_size = Vector2(360, 52)
		button.pressed.connect(func() -> void:
			if caption == "RESUME": resumed.emit()
			elif caption == "CHARACTER / FACTIONS": character_requested.emit()
			else: quit_requested.emit())
		column.add_child(button)
	var sound_label := Label.new()
	sound_label.name = "SoundLabel"
	sound_label.text = "SOUND EFFECTS / %d%%" % roundi(float(audio.volume) * 100.0) if audio != null else "SOUND EFFECTS"
	column.add_child(sound_label)
	var sound_volume := HSlider.new()
	sound_volume.name = "SoundVolume"
	sound_volume.min_value = 0.0
	sound_volume.max_value = 100.0
	sound_volume.step = 1.0
	sound_volume.value = float(audio.volume) * 100.0 if audio != null else 70.0
	sound_volume.custom_minimum_size = Vector2(360, 28)
	sound_volume.editable = audio != null
	sound_volume.value_changed.connect(func(value: float) -> void:
		if audio != null: audio.set_volume(value / 100.0)
		sound_label.text = "SOUND EFFECTS / %d%%" % roundi(value))
	column.add_child(sound_volume)
	var mute := Button.new()
	mute.name = "SoundMute"
	mute.toggle_mode = true
	mute.text = "SOUND MUTED" if audio != null and audio.muted else "SOUND ON"
	mute.set_pressed_no_signal(audio != null and audio.muted)
	mute.custom_minimum_size = Vector2(360, 40)
	mute.disabled = audio == null
	mute.toggled.connect(func(enabled: bool) -> void:
		if audio != null: audio.set_muted(enabled)
		mute.text = "SOUND MUTED" if enabled else "SOUND ON")
	column.add_child(mute)
	resized.connect(_resize_options.bind(column))
	_resize_options(column)
	hide()


func _resize_options(column: Control) -> void:
	var factor := minf(size.x / 1280.0, size.y / 720.0)
	column.scale = Vector2.ONE * factor
	column.position = (size - column.get_combined_minimum_size() * factor) * 0.5
