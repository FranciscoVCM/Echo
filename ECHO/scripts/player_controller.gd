class_name PlayerController
extends CharacterBody2D
## Reads player input, applies movement, and exposes collision data to the blob visuals.

## Reusable profile for maximum speed, acceleration, and deceleration.
@export var movement: TopDownMovement

@export_category("Unlockable Abilities")
## Disable until the dash is unlocked through game progression.
@export var dash_unlocked := true
## Disable until ping is unlocked through game progression.
@export var ping_unlocked := true

@export_category("Dash")
@export_range(0.1, 2.0, 0.05) var max_dash_charge_time: float = 1.05
@export_range(100.0, 1200.0, 10.0) var min_dash_speed: float = 430.0
@export_range(100.0, 1200.0, 10.0) var max_dash_speed: float = 900.0
@export_range(0.05, 0.5, 0.01) var min_dash_duration: float = 0.08
@export_range(0.05, 0.5, 0.005) var max_dash_duration: float = 0.36
@export_range(0.1, 10.0, 0.1) var dash_cooldown: float = 2.0
@export_range(0.05, 0.5, 0.01) var minimum_charge_cooldown_ratio := 0.12

@export_category("Collision Feel")
@export_range(0.05, 0.8, 0.01) var impact_feedback_duration := 0.32
var impact_feedback_strength := 0.0
var impact_feedback_direction := Vector2.ZERO
var impact_feedback_sequence := 0
var _impact_feedback_remaining := 0.0
var _impact_sound_cooldown := 0.0
var _impact_audio_player: AudioStreamPlayer2D

@export_category("Slow Walk")
## Speed multiplier while the "echo_slow" action is held (careful approaches).
@export_range(0.1, 1.0, 0.05) var slow_walk_factor: float = 0.28
## When false, input is ignored (dialogue moments, cutscenes).
var controls_enabled := true
var slow_walking := false

# The visual reads these values to orient deformation and surface squashing.
var input_direction := Vector2.ZERO
var wall_pressure_direction := Vector2.ZERO
var dash_active := false
var dash_charging := false
var dash_fully_charged := false
var dash_charge := 0.0
var dash_time_remaining := 0.0
var dash_cooldown_remaining := 0.0
var dash_cooldown_duration := 0.0
var dash_direction := Vector2.DOWN
var charge_direction := Vector2.DOWN
var current_dash_duration := 0.16
var current_dash_speed := 850.0
var dash_sequence := 0

var _last_direction := Vector2.DOWN
var _space_was_pressed := false
var _dash_charge_time := 0.0
var _dash_log_started := false
var _last_logged_tone_index := -1
@onready var _ping_emitter: PingEmitter = $PingEmitter


func _ready() -> void:
	_ping_emitter.listen_for_input = ping_unlocked
	_last_logged_tone_index = _ping_emitter.ping_tone_index
	_ping_emitter.ping_tone_changed.connect(_on_ping_tone_changed)
	_ping_emitter.ping_charge_started.connect(_on_ping_charge_started)
	_ping_emitter.player_ping_released.connect(_on_player_ping_released)
	_impact_audio_player = AudioStreamPlayer2D.new()
	_impact_audio_player.name = "BodyImpact"
	_impact_audio_player.max_distance = 700.0
	_impact_audio_player.attenuation = 1.5
	_impact_audio_player.stream = _create_impact_stream()
	add_child(_impact_audio_player)


func _physics_process(delta: float) -> void:
	input_direction = _read_direction() if controls_enabled else Vector2.ZERO
	slow_walking = controls_enabled and _action_or_key("echo_slow", KEY_SHIFT)
	if slow_walking:
		input_direction *= slow_walk_factor
	if input_direction != Vector2.ZERO:
		_last_direction = input_direction

	var space_pressed := dash_unlocked and controls_enabled and _action_or_key("echo_dash", KEY_SPACE)
	if not dash_unlocked:
		dash_charging = false
		dash_fully_charged = false
		dash_charge = 0.0
	elif space_pressed and not _space_was_pressed and dash_cooldown_remaining <= 0.0 and not dash_active:
		dash_charging = true
		_dash_charge_time = 0.0
		dash_charge = 0.0
		charge_direction = input_direction if input_direction != Vector2.ZERO else _last_direction
		_log_dash_pressed()
	elif dash_charging and space_pressed:
		_dash_charge_time = minf(_dash_charge_time + delta, max_dash_charge_time)
		dash_charge = _dash_charge_time / max_dash_charge_time
		if input_direction != Vector2.ZERO:
			charge_direction = input_direction
		elif velocity.length_squared() > 16.0:
			charge_direction = velocity.normalized()
		else:
			charge_direction = _last_direction
		dash_fully_charged = dash_charge >= 0.999
	elif dash_charging and not space_pressed:
		dash_charging = false
		_start_dash()
	_space_was_pressed = space_pressed
	dash_cooldown_remaining = maxf(dash_cooldown_remaining - delta, 0.0)
	_impact_sound_cooldown = maxf(_impact_sound_cooldown - delta, 0.0)
	_impact_feedback_remaining = maxf(_impact_feedback_remaining - delta, 0.0)
	impact_feedback_strength = _impact_feedback_remaining / maxf(impact_feedback_duration, 0.001)

	if movement == null:
		wall_pressure_direction = Vector2.ZERO
		return
	if dash_active:
		DashMechanics.set_dash_velocity(self, dash_direction, current_dash_speed)
	else:
		# Outside a dash, the movement profile controls motion as usual.
		velocity = movement.calculate_velocity(velocity, input_direction, delta)

	# Keep pre-slide velocity so camera and body feedback use the actual impact speed.
	var incoming_velocity := velocity
	# CharacterBody2D continues to resolve collisions during a dash.
	move_and_slide()
	_register_collision_impacts(incoming_velocity)
	wall_pressure_direction = _calculate_wall_pressure()

	if dash_active:
		dash_time_remaining = DashMechanics.time_after_step(dash_time_remaining, delta)
		if DashMechanics.should_end_after_step(self, dash_time_remaining):
			var hit_wall := get_slide_collision_count() > 0
			var completed_dash_duration := current_dash_duration - maxf(dash_time_remaining, 0.0)
			dash_active = false
			velocity = DashMechanics.recovery_velocity(velocity, hit_wall, 0.3, 0.55)
			_log_dash_released(completed_dash_duration)


func _register_collision_impacts(incoming_velocity: Vector2) -> void:
	if get_slide_collision_count() == 0:
		return
	var camera := get_node_or_null("Camera2D")
	if camera == null or not camera.has_method("register_impact"):
		return
	var reference_speed := movement.max_speed if movement != null else 340.0
	var strongest_impact := 0.0
	var was_dash := dash_active
	if was_dash:
		reference_speed = maxf(reference_speed, current_dash_speed)
	for index in range(get_slide_collision_count()):
		var collision := get_slide_collision(index)
		var impact_speed := maxf(-incoming_velocity.dot(collision.get_normal()), 0.0)
		strongest_impact = maxf(strongest_impact, impact_speed)
		if impact_speed > reference_speed * 0.16:
			impact_feedback_direction = -collision.get_normal()
			impact_feedback_strength = maxf(impact_feedback_strength, clampf(impact_speed / maxf(reference_speed, 1.0), 0.0, 1.0))
			_impact_feedback_remaining = impact_feedback_duration
			impact_feedback_sequence += 1
		if impact_speed > 0.0:
			camera.call("register_impact", impact_speed, reference_speed, was_dash)
	if strongest_impact > reference_speed * 0.35 and _impact_sound_cooldown <= 0.0:
		_play_impact_sound(strongest_impact, reference_speed)
		_impact_sound_cooldown = 0.16


func _play_impact_sound(impact_speed: float, reference_speed: float) -> void:
	if _impact_audio_player == null:
		return
	var strength := clampf(impact_speed / maxf(reference_speed, 1.0), 0.0, 1.0)
	_impact_audio_player.volume_db = lerpf(-26.0, -11.0, strength)
	_impact_audio_player.play()


func _create_impact_stream() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const DURATION := 0.2
	var frame_count := int(SAMPLE_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(frame_count * 2)
	for frame in range(frame_count):
		var time := float(frame) / SAMPLE_RATE
		var phase := TAU * (92.0 * time - 100.0 * time * time)
		var envelope := (1.0 - exp(-time * 160.0)) * exp(-time * 16.0)
		var thump := sin(phase) + sin(phase * 2.0) * 0.24 + sin(phase * 3.0) * 0.07
		var transient := sin(TAU * 280.0 * time) * exp(-time * 35.0) * 0.12
		var sample := roundi(clampf((thump + transient) * envelope * 0.42, -1.0, 1.0) * 32767.0)
		if sample < 0:
			sample += 65536
		data[frame * 2] = sample & 0xFF
		data[frame * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream


func _start_dash() -> void:
	dash_fully_charged = false
	dash_direction = input_direction
	if dash_direction == Vector2.ZERO:
		dash_direction = charge_direction
	current_dash_speed = get_dash_speed_for_charge(dash_charge)
	current_dash_duration = get_dash_duration_for_charge(dash_charge)
	dash_active = true
	dash_sequence += 1
	dash_time_remaining = current_dash_duration
	dash_cooldown_duration = get_dash_cooldown_for_charge(dash_charge)
	dash_cooldown_remaining = dash_cooldown_duration
	velocity = dash_direction * current_dash_speed


func _log_dash_pressed() -> void:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	_dash_log_started = true
	logger.call("record_action", "dashpressed", {})


func _log_dash_released(duration: float) -> void:
	if not _dash_log_started:
		return
	_dash_log_started = false
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger != null:
		logger.call("record_action", "dashreleased", {
		"dash_duration": maxf(duration, 0.0),
		"time_pressed": maxf(duration, 0.0),
		"charge_percent": dash_charge * 100.0,
		})


func _on_ping_tone_changed(tone_index: int, note_name: String, _frequency: float) -> void:
	if tone_index == _last_logged_tone_index:
		return
	_last_logged_tone_index = tone_index
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger != null:
		logger.call("record_action", "tunechange", {
			"selected_tune": tone_index + 1,
			"note": note_name,
		})


func _on_ping_charge_started(tone_index: int) -> void:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger != null:
		logger.call("record_action", "pingpressed", {
			"current_tune": tone_index + 1,
			"note": PingEmitter.tone_name_for_index(tone_index),
		})


func _on_player_ping_released(tone_index: int, tone_indices: PackedInt32Array, charge: float, hold_seconds: float) -> void:
	var tone_names: Array[String] = []
	for degree in tone_indices:
		tone_names.append(EchoNotes.name_for(degree))
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger != null:
		logger.call("record_action", "pingreleased", {
			"selected_tune": tone_index + 1,
			"note": PingEmitter.tone_name_for_index(tone_index),
			"tones": tone_names,
			"time_pressed": hold_seconds,
			"charge_percent": charge * 100.0,
		})


func get_dash_speed_for_charge(charge: float) -> float:
	return DashMechanics.speed_for_charge(min_dash_speed, max_dash_speed, charge)


func get_dash_duration_for_charge(charge: float) -> float:
	return DashMechanics.duration_for_charge(min_dash_duration, max_dash_duration, charge)


func get_dash_cooldown_for_charge(charge: float) -> float:
	return DashMechanics.cooldown_for_charge(dash_cooldown, minimum_charge_cooldown_ratio, charge)

func receive_ping(source_position: Vector2, is_echo: bool) -> void:
	_ping_emitter.receive_ping(source_position, is_echo)


func receive_ping_details(
	source_position: Vector2,
	is_echo: bool,
	charge: float,
	tone_index: int,
	frequency: float,
	wave_id: int
) -> void:
	_ping_emitter.receive_ping_details(source_position, is_echo, charge, tone_index, frequency, wave_id)



func _calculate_wall_pressure() -> Vector2:
	var pressure := Vector2.ZERO
	for index in range(get_slide_collision_count()):
		var normal := get_slide_collision(index).get_normal()
		# Squash the blob only when input pushes into a collision surface.
		var intensity := -input_direction.dot(normal)
		if intensity > 0.0:
			pressure += -normal * intensity
	return pressure.limit_length(1.0)


## Uses the rebindable input action when the game registered it, else the original key.
func _action_or_key(action: String, fallback_key: Key) -> bool:
	if InputMap.has_action(action):
		return Input.is_action_pressed(action)
	return Input.is_physical_key_pressed(fallback_key)


func _read_direction() -> Vector2:
	if InputMap.has_action("echo_left"):
		return Input.get_vector("echo_left", "echo_right", "echo_up", "echo_down")
	var arrow_direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	# Physical key codes keep WASD consistent across keyboard layouts.
	var wasd_direction := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	)
	return (arrow_direction + wasd_direction).limit_length(1.0)
