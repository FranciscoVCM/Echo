extends CanvasLayer
## End-of-demo card shown after the world colour-return animation finishes.

signal continue_pressed

var message := "End of Demo. Thank you for playing our game! You have unlocked chord mode."


func _ready() -> void:
	layer = 220
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.5)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-290.0, -160.0)
	panel.custom_minimum_size = Vector2(580.0, 340.0)
	var panel_style := UiStyle.panel()
	panel_style.bg_color = Color(0.055, 0.07, 0.09, 0.98)
	panel_style.border_color = Color(0.52, 0.62, 0.68, 0.9)
	panel_style.set_corner_radius_all(22)
	panel_style.content_margin_left = 36.0
	panel_style.content_margin_right = 36.0
	panel_style.content_margin_top = 30.0
	panel_style.content_margin_bottom = 26.0
	panel.add_theme_stylebox_override("panel", panel_style)
	root.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)

	var message_label := Label.new()
	message_label.text = message
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size = Vector2(500.0, 100.0)
	message_label.add_theme_font_size_override("font_size", 22)
	message_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	column.add_child(message_label)

	var continue_button := UiStyle.button("Keep playing")
	continue_button.custom_minimum_size = Vector2(420.0, 48.0)
	continue_button.pressed.connect(_continue_to_demo)
	column.add_child(continue_button)

	var menu_button := Button.new()
	menu_button.text = "Back to Main Menu"
	menu_button.flat = true
	menu_button.custom_minimum_size = Vector2(240.0, 28.0)
	menu_button.add_theme_font_size_override("font_size", 14)
	menu_button.add_theme_color_override("font_color", Color(0.64, 0.7, 0.75, 0.8))
	menu_button.add_theme_color_override("font_hover_color", Color(0.9, 0.93, 0.96, 1.0))
	menu_button.pressed.connect(_confirm_return_to_menu)
	column.add_child(menu_button)
	continue_button.grab_focus.call_deferred()


func _continue_to_demo() -> void:
	get_tree().paused = false
	continue_pressed.emit()
	queue_free()


func _confirm_return_to_menu() -> void:
	var confirmation := ConfirmationDialog.new()
	confirmation.dialog_text = "Are you sure you wish to return to the main menu?"
	confirmation.ok_button_text = "Yes"
	confirmation.cancel_button_text = "No"
	confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
	confirmation.confirmed.connect(_return_to_menu)
	add_child(confirmation)
	confirmation.popup_centered()


func _return_to_menu() -> void:
	get_tree().paused = false
	var world := get_tree().get_first_node_in_group("game_world")
	if world != null and world.has_method("leave_demo_to_menu") and bool(world.get("demo_mode")):
		# Keep the demo as it is: the title screen can resume it.
		continue_pressed.emit()
		queue_free()
		world.call("leave_demo_to_menu")
		return
	get_tree().change_scene_to_file("res://scenes/ui/title_screen.tscn")
