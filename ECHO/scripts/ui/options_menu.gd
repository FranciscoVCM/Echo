class_name OptionsMenu
extends CanvasLayer
## Options: volume, fullscreen, note names, and key rebinding. Usable from the title screen
## and from the pause menu.

signal closed

var _rows: Dictionary = {}
var _waiting_action := ""
var _root: Control
var _music_preview_player: AudioStreamPlayer
var _music_preview_timer: Timer
var _ducked_music_player: AudioStreamPlayer
var _ducked_music_original_volume_db := 0.0


func _ready() -> void:
	# Options can be opened over the pause menu and must stay above world effects.
	layer = 210
	process_mode = Node.PROCESS_MODE_ALWAYS
	var game := get_node("/root/Game")
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 640)
	panel.position = Vector2(-320, -320)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	column.add_child(UiStyle.title("Options", 28))

	var volume_row := HBoxContainer.new()
	var volume_label := Label.new()
	volume_label.text = "Master Volume"
	volume_label.custom_minimum_size = Vector2(220, 0)
	volume_row.add_child(volume_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(game.settings["master_volume"])
	slider.custom_minimum_size = Vector2(320, 24)
	slider.value_changed.connect(func(value: float) -> void:
		game.settings["master_volume"] = value
		game.apply_audio_and_video()
		game.save_settings())
	volume_row.add_child(slider)
	column.add_child(volume_row)

	var music_row := HBoxContainer.new()
	var music_label := Label.new()
	music_label.text = "Music Volume"
	music_label.custom_minimum_size = Vector2(220, 0)
	music_row.add_child(music_label)
	var music_slider := HSlider.new()
	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.05
	music_slider.value = float(game.settings["music_volume"])
	music_slider.custom_minimum_size = Vector2(320, 24)
	_create_music_preview()
	music_slider.value_changed.connect(func(value: float) -> void:
		game.settings["music_volume"] = value
		game.apply_audio_and_video()
		game.save_settings()
		_play_music_preview())
	music_row.add_child(music_slider)
	column.add_child(music_row)

	var fullscreen := CheckBox.new()
	fullscreen.text = "Fullscreen"
	fullscreen.button_pressed = bool(game.settings["fullscreen"])
	fullscreen.toggled.connect(func(on: bool) -> void:
		game.settings["fullscreen"] = on
		game.apply_audio_and_video()
		game.save_settings())
	column.add_child(fullscreen)

	var names := CheckBox.new()
	names.text = "Always show note names below blobs (accessibility)"
	names.button_pressed = bool(game.settings["note_names_always"])
	names.toggled.connect(func(on: bool) -> void:
		game.settings["note_names_always"] = on
		EchoBlob.always_show_note_names = on
		game.save_settings())
	column.add_child(names)

	var keys_title := Label.new()
	keys_title.text = "Controls (click, then press a key)"
	keys_title.add_theme_font_size_override("font_size", 16)
	column.add_child(keys_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	scroll.add_child(grid)
	for entry in game.ACTIONS:
		var label := Label.new()
		label.text = entry[1]
		label.custom_minimum_size = Vector2(300, 0)
		grid.add_child(label)
		var button := Button.new()
		button.custom_minimum_size = Vector2(200, 30)
		button.pressed.connect(_start_rebind.bind(entry[0]))
		grid.add_child(button)
		_rows[entry[0]] = button
	_refresh_keys()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	var reset := Button.new()
	reset.text = "Reset Keys"
	reset.pressed.connect(func() -> void:
		game.reset_bindings()
		_refresh_keys())
	buttons.add_child(reset)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(140, 36)
	back.pressed.connect(_close)
	buttons.add_child(back)
	column.add_child(buttons)
	back.grab_focus.call_deferred()


func _create_music_preview() -> void:
	var source := load("res://assets/audio/music/placeholder_ost.mp3") as AudioStreamMP3
	if source == null:
		return
	var sample := source.duplicate() as AudioStreamMP3
	sample.loop = false
	_music_preview_player = AudioStreamPlayer.new()
	_music_preview_player.name = "MusicSliderPreview"
	_music_preview_player.bus = "Music"
	_music_preview_player.volume_db = -11.7
	_music_preview_player.stream = sample
	add_child(_music_preview_player)
	_music_preview_timer = Timer.new()
	_music_preview_timer.one_shot = true
	_music_preview_timer.wait_time = 1.4
	_music_preview_timer.timeout.connect(_stop_music_preview)
	add_child(_music_preview_timer)


func _play_music_preview() -> void:
	if _music_preview_player == null:
		return
	var live_music := get_tree().get_first_node_in_group("game_music_player") as AudioStreamPlayer
	if live_music != null and live_music.playing and _ducked_music_player == null:
		_ducked_music_player = live_music
		_ducked_music_original_volume_db = live_music.volume_db
		live_music.volume_db = -50.0
	_music_preview_player.stop()
	_music_preview_player.play()
	_music_preview_timer.start()


func _stop_music_preview() -> void:
	if _music_preview_player != null:
		_music_preview_player.stop()
	if is_instance_valid(_ducked_music_player):
		_ducked_music_player.volume_db = _ducked_music_original_volume_db
	_ducked_music_player = null


func _exit_tree() -> void:
	if _music_preview_timer != null:
		_music_preview_timer.stop()
	_stop_music_preview()


func _refresh_keys() -> void:
	var game := get_node("/root/Game")
	for action in _rows:
		_rows[action].text = "..." if action == _waiting_action else game.key_label(action)


func _start_rebind(action: String) -> void:
	_waiting_action = action
	_refresh_keys()


func _input(event: InputEvent) -> void:
	if _waiting_action.is_empty():
		if event.is_action_pressed("echo_pause"):
			_close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var game := get_node("/root/Game")
		game.rebind(_waiting_action, (event as InputEventKey).physical_keycode)
		_waiting_action = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()


func _close() -> void:
	closed.emit()
	queue_free()
