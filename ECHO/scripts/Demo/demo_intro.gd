
extends CanvasLayer
class_name DemoIntro

signal awakening_started
signal awakening_finished

@export var hint_delay := 5.0
@export var charge_duration := 0.1
@export var reveal_duration := 0.1

var emitter: Node
var player: Node

var _waiting_for_start := true
var _start_screen: ColorRect
var _controls_hint: Label
var _hint_timer: Timer


func setup(target_player: Node, target_emitter: Node) -> void:
	player = target_player
	emitter = target_emitter


func _ready() -> void:
	layer = 100

	_start_screen = ColorRect.new()
	_start_screen.color = Color(0, 0, 0, 0.9)
	_start_screen.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)
	_start_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_start_screen)

	_controls_hint = Label.new()
	_controls_hint.text = "PRESS %s TO AWAKEN" % get_node("/root/Game").key_label("echo_ping")
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint.set_anchors_preset(Control.PRESET_CENTER)
	_controls_hint.position = Vector2(-150, 45)
	_controls_hint.size = Vector2(300, 40)
	_controls_hint.modulate.a = 0.0
	_controls_hint.add_theme_font_size_override("font_size", 18)
	add_child(_controls_hint)

	_hint_timer = Timer.new()
	_hint_timer.wait_time = hint_delay
	_hint_timer.one_shot = true
	_hint_timer.timeout.connect(_show_controls_hint)
	add_child(_hint_timer)
	_hint_timer.start()


func _show_controls_hint() -> void:
	if not _waiting_for_start:
		return

	var tween := create_tween()
	tween.tween_property(_controls_hint, "modulate:a", 1.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not _waiting_for_start:
		return

	if event.is_action_pressed("echo_ping"):
		_waiting_for_start = false
		get_viewport().set_input_as_handled()
		_hint_timer.stop()
		_begin_awakening()


func _begin_awakening() -> void:
	awakening_started.emit()

	emitter.start_scripted_charge()

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)

	tween.tween_property(
		emitter,
		"ping_charge",
		1.0,
		charge_duration
	)

	tween.tween_callback(_release_starter_ping)


func _release_starter_ping() -> void:
	emitter.ping_charging = false
	emitter.emit_ping(false, emitter.maximum_ping_range, 1.0)

	var reveal := create_tween()
	reveal.set_trans(Tween.TRANS_SINE)
	reveal.set_ease(Tween.EASE_OUT)

	reveal.tween_property(
		_start_screen,
		"color:a",
		0.0,
		reveal_duration
	)

	reveal.tween_callback(_finish_awakening)


func _finish_awakening() -> void:
	player.controls_enabled = true
	emitter.input_enabled = true

	awakening_finished.emit()
	queue_free()
