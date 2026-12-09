extends Control
## Title screen for the campaign, standalone demo, and settings.

const WORLD_SCENE := "res://scenes/world/game_world.tscn"
const DEMO_SCENE := "res://scenes/world/demo_world.tscn"
const TITLE_LOGO_TEXTURE: Texture2D = preload("res://assets/images/ECHO_title_white.png")

var _time := 0.0
var _blobs: Array = []  # [position, velocity, colour, radius]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for index in range(14):
		_blobs.append([
			Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720)),
			Vector2(rng.randf_range(-20, 20), rng.randf_range(-14, 14)),
			EchoNotes.color_for(index % 7), rng.randf_range(10, 26),
		])
	var game := get_node("/root/Game")
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.position = Vector2(-280, -185)
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var title_logo := TextureRect.new()
	title_logo.name = "TitleLogo"
	title_logo.texture = TITLE_LOGO_TEXTURE
	title_logo.custom_minimum_size = Vector2(560.0, 171.0)
	title_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	column.add_child(title_logo)
	column.add_child(Control.new())
	var continue_button: Button
	if game.has_save():
		continue_button = UiStyle.button("Continue")
		continue_button.pressed.connect(_continue)
		column.add_child(continue_button)
	var new_button := UiStyle.button("New Game")
	new_button.pressed.connect(_new_game)
	column.add_child(new_button)
	var resume_button: Button = null
	if game.suspended_demo != null and is_instance_valid(game.suspended_demo):
		resume_button = UiStyle.button("Resume Demo")
		resume_button.pressed.connect(_resume_demo)
		column.add_child(resume_button)
	var demo_button := UiStyle.button("Restart Demo" if resume_button != null else "Demo")
	demo_button.pressed.connect(_open_demo)
	column.add_child(demo_button)
	var options := UiStyle.button("Options")
	options.pressed.connect(func() -> void: add_child(OptionsMenu.new()))
	column.add_child(options)
	var quit := UiStyle.button("Quit")
	quit.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(quit)
	(continue_button if continue_button != null else new_button).grab_focus.call_deferred()

	# Test runs use in-memory progress so the normal save is safe.
	var test_box := VBoxContainer.new()
	test_box.anchor_left = 1.0
	test_box.anchor_right = 1.0
	test_box.anchor_top = 1.0
	test_box.anchor_bottom = 1.0
	test_box.offset_left = -300.0
	test_box.offset_top = -120.0
	test_box.offset_right = -16.0
	test_box.offset_bottom = -16.0
	test_box.visible = OS.is_debug_build()
	add_child(test_box)
	var test_label := Label.new()
	test_label.text = "Campaign testing · B opens debug menu"
	test_label.add_theme_font_size_override("font_size", 12)
	test_label.add_theme_color_override("font_color", Color(1, 0.7, 0.4, 0.8))
	test_box.add_child(test_label)
	var test_campaign := Button.new()
	test_campaign.text = "Test Campaign"
	test_campaign.pressed.connect(_start_test_campaign)
	test_box.add_child(test_campaign)
	var skip := Button.new()
	skip.text = "Skip the Clearing"
	skip.pressed.connect(_test_skip_clearing)
	test_box.add_child(skip)


func _new_game() -> void:
	if not get_node("/root/Game").has_save():
		_start_new_game()
		return
	var confirmation := ConfirmationDialog.new()
	confirmation.title = "Start a new game"
	confirmation.dialog_text = "Replace your current campaign save?"
	confirmation.confirmed.connect(_start_new_game)
	confirmation.canceled.connect(confirmation.queue_free)
	add_child(confirmation)
	confirmation.popup_centered()


func _start_new_game() -> void:
	var game := get_node("/root/Game")
	game.test_mode = false
	game.new_progress()
	game.save_game()
	get_tree().change_scene_to_file(WORLD_SCENE)


func _continue() -> void:
	var game := get_node("/root/Game")
	game.test_mode = false
	if game.load_game():
		get_tree().change_scene_to_file(WORLD_SCENE)


func _open_demo() -> void:
	var game := get_node("/root/Game")
	game.test_mode = false
	game.discard_suspended_demo()
	get_tree().change_scene_to_file(DEMO_SCENE)


## Back into the demo exactly where it was left.
func _resume_demo() -> void:
	var world: Node = get_node("/root/Game").take_suspended_demo()
	if world == null:
		_open_demo()
		return
	var tree := get_tree()
	tree.root.add_child(world)
	tree.current_scene = world
	world.call("resume_demo_from_menu")
	queue_free()


func _test_skip_clearing() -> void:
	_start_test_campaign(true)


func _start_test_campaign(skip_clearing := false) -> void:
	var game := get_node("/root/Game")
	game.new_progress()
	game.test_mode = true
	game.progress["clearing_awakened"] = true
	game.progress["clearing_done"] = skip_clearing
	game.progress["spring_seen"] = skip_clearing
	get_tree().change_scene_to_file(WORLD_SCENE)


func _process(delta: float) -> void:
	_time += delta
	for blob in _blobs:
		blob[0] += blob[1] * delta
		blob[0].x = fposmod(blob[0].x, size.x + 60.0)
		blob[0].y = fposmod(blob[0].y, size.y + 60.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.04, 0.055))
	for blob in _blobs:
		var center: Vector2 = blob[0] - Vector2(30, 30)
		var radius: float = blob[3]
		var color: Color = blob[2]
		var pulse := fposmod(_time * 0.3 + radius, 3.0) / 3.0
		draw_arc(center, radius * (1.5 + pulse * 3.0), 0.0, TAU, 40, Color(color, 0.25 * (1.0 - pulse)), 1.5, true)
		draw_circle(center, radius, Color(color, 0.55))
