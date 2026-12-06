extends CanvasLayer
## Pause menu (Esc): continue, options, back to the title screen.

var _root: Control
var _resume_button: Button
var _main_menu_button: Button
var _confirmation_root: Control
var _confirmation_no_button: Button


func _ready() -> void:
	# Keep the pause UI above fog, world grading, the HUD and debug overlays.
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-250, -150)
	panel.custom_minimum_size = Vector2(500, 300)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.07, 0.09, 0.98)
	panel_style.border_color = Color(0.52, 0.62, 0.68, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(22)
	panel_style.content_margin_left = 36.0
	panel_style.content_margin_right = 36.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var title_label := UiStyle.title("Paused", 34)
	title_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	column.add_child(title_label)
	_resume_button = _make_button("Resume")
	_resume_button.pressed.connect(close)
	column.add_child(_resume_button)
	var options := _make_button("Options")
	options.pressed.connect(_open_options)
	column.add_child(options)
	_main_menu_button = _make_button("Back to Main Menu")
	_main_menu_button.pressed.connect(_show_main_menu_confirmation)
	column.add_child(_main_menu_button)
	_build_confirmation()


func open() -> void:
	_root.visible = true
	get_tree().paused = true
	_resume_button.grab_focus()


func close() -> void:
	_root.visible = false
	get_tree().paused = false


func _open_options() -> void:
	var options := OptionsMenu.new()
	add_child(options)


func _build_confirmation() -> void:
	_confirmation_root = Control.new()
	_confirmation_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirmation_root.visible = false
	_root.add_child(_confirmation_root)
	var confirmation_shade := ColorRect.new()
	confirmation_shade.color = Color(0.0, 0.0, 0.0, 0.46)
	confirmation_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirmation_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirmation_root.add_child(confirmation_shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-250, -125)
	panel.custom_minimum_size = Vector2(500, 250)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.07, 0.09, 1.0)
	panel_style.border_color = Color(0.62, 0.7, 0.76, 0.95)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(20)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_right = 30.0
	panel_style.content_margin_top = 26.0
	panel_style.content_margin_bottom = 26.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_confirmation_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	panel.add_child(column)
	var message := Label.new()
	message.text = "Are you sure you wish to return to the main menu?"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(420, 58)
	message.add_theme_font_size_override("font_size", 20)
	message.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	column.add_child(message)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	var yes := _make_button("Yes")
	yes.custom_minimum_size = Vector2(175, 48)
	yes.pressed.connect(_return_to_main_menu)
	buttons.add_child(yes)
	_confirmation_no_button = _make_button("No")
	_confirmation_no_button.custom_minimum_size = Vector2(175, 48)
	_confirmation_no_button.pressed.connect(_cancel_main_menu_confirmation)
	buttons.add_child(_confirmation_no_button)


func _show_main_menu_confirmation() -> void:
	_confirmation_root.visible = true
	_confirmation_no_button.grab_focus()


func _cancel_main_menu_confirmation() -> void:
	_confirmation_root.visible = false
	_main_menu_button.grab_focus()


func _return_to_main_menu() -> void:
	get_tree().paused = false
	var world := get_tree().get_first_node_in_group("game_world")
	if world != null and world.has_method("leave_demo_to_menu") and bool(world.get("demo_mode")):
		# Demo: keep it as it is, so "Resume Demo" on the title screen picks it up again.
		_cancel_main_menu_confirmation()
		close()
		world.call("leave_demo_to_menu")
		return
	get_tree().change_scene_to_file("res://scenes/ui/title_screen.tscn")


func _make_button(text: String) -> Button:
	var button := UiStyle.button(text)
	_apply_button_contrast(button)
	button.custom_minimum_size = Vector2(400, 48)
	return button


func _apply_button_contrast(button: Button) -> void:
	button.add_theme_color_override("font_color", Color(0.91, 0.94, 0.97))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", Color.WHITE)


func _unhandled_input(event: InputEvent) -> void:
	if _root.visible and event.is_action_pressed("echo_pause"):
		if _confirmation_root.visible:
			_cancel_main_menu_confirmation()
		else:
			close()
		get_viewport().set_input_as_handled()
