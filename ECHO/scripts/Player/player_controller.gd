class_name PlayerController
extends CharacterBody2D
## Reads player input, applies movement, and exposes collision data to the blob visuals.

signal current_dash_rejected(zone: AirCurrentZone)

const DASH_SWIPE_SOUND: AudioStream = preload("res://assets/audio/sfx/dash_swipe.wav")
const DASH_CURRENT_PREVIEW_DISTANCE := 145.0

## Reusable profile for maximum speed, acceleration, and deceleration.
@export var movement: TopDownMovement

@export_category("Unlockable Abilities")
## Disable until the dash is unlocked through game progression.
@export var dash_unlocked := true
## Disable until ping is unlocked through game progression.
@export var ping_unlocked := true

@export_category("Dash")
@export_range(0.1, 2.0, 0.05) var max_dash_charge_time: float = 0.7
@export_range(100.0, 1200.0, 10.0) var min_dash_speed: float = 430.0
@export_range(100.0, 1200.0, 10.0) var max_dash_speed: float = 900.0
@export_range(0.05, 0.5, 0.01) var min_dash_duration: float = 0.08
@export_range(0.05, 0.5, 0.005) var max_dash_duration: float = 0.36
@export_range(0.1, 10.0, 0.1) var dash_cooldown: float = 2.0
@export_range(0.05, 0.5, 0.01) var minimum_charge_cooldown_ratio := 0.12
@export_range(0.0, 4.0, 0.1) var dash_slide_duration := 2.0
@export_range(0.0, 0.8, 0.05) var dash_slide_fraction := 0.35

@export_category("Collision Feel")
@export_range(0.05, 0.8, 0.01) var impact_feedback_duration := 0.32
@export_range(0.0, 1.0, 0.05) var screen_shake_strength := 0.6
@export_range(0.0, 0.5, 0.01) var screen_shake_duration := 0.16
@export_range(1.0, 3.0, 0.1) var dash_impact_shake_multiplier := 1.7
@export_range(200.0, 900.0, 20.0) var blob_rejection_pushback_speed := 520.0
@export_range(0.1, 0.5, 0.01) var blob_rejection_pushback_duration := 0.26

@export_category("Camera Motion")
@export var camera_movement_effects_enabled := true
@export_range(0.0, 180.0, 1.0) var maximum_camera_lead := 72.0
@export_range(0.03, 1.0, 0.01) var camera_lead_response := 0.16
@export_range(0.0, 0.08, 0.002) var movement_zoom_out_strength := 0.025
@export_range(0.0, 0.12, 0.002) var ping_charge_zoom_in_strength := 0.06
@export_range(0.05, 1.0, 0.01) var camera_zoom_response := 0.24
@export_range(0.0, 0.05, 0.002) var ping_release_zoom_in_strength := 0.012
@export_range(0.0, 0.12, 0.002) var ping_full_charge_zoom_out_strength := 0.04
@export_range(0.8, 1.0, 0.01) var ping_full_charge_zoom_out_threshold := 0.98
var impact_feedback_strength := 0.0
var impact_feedback_direction := Vector2.ZERO
var impact_feedback_sequence := 0
var _impact_feedback_remaining := 0.0
var _impact_sound_cooldown := 0.0
var _impact_contact_active := false
var _impact_contact_normal := Vector2.ZERO
var _impact_audio_player: AudioStreamPlayer2D
var _dash_audio_player: AudioStreamPlayer2D
var _camera: Camera2D
var camera_focus_target: Node2D
var _camera_follow_offset := Vector2.ZERO
var _camera_base_zoom := Vector2.ONE
var _last_camera_zoom := Vector2.ONE
var _camera_zoom_multiplier := 1.0
var _camera_zoom_impulse := 0.0
var _camera_shake_remaining := 0.0
var _camera_shake_intensity := 0.0
var _dash_hit_blob_ids: Dictionary = {}
var _blob_pushback_remaining := 0.0
var _blob_pushback_speed := 520.0
var _blob_pushback_total := 0.26
var _blob_pushback_direction := Vector2.ZERO
var _dash_slide_duration_remaining := 0.0
var _dash_slide_initial_velocity := Vector2.ZERO
var _dash_slide_velocity := Vector2.ZERO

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
var dash_origin_position := Vector2.ZERO
var dash_barrier_zone: AirCurrentZone
var dash_target_current: AirCurrentZone
var dash_charge_ready := false

var _last_direction := Vector2.DOWN
var _dash_charge_time := 0.0
var _dash_log_started := false
var _last_logged_tone_index := -1
@onready var _ping_emitter: PingEmitter = $PingEmitter


func _ready() -> void:
	add_to_group("player")
	_ping_emitter.listen_for_input = ping_unlocked
	_last_logged_tone_index = _ping_emitter.ping_tone_index
	_ping_emitter.ping_tone_changed.connect(_on_ping_tone_changed)
	_ping_emitter.ping_charge_started.connect(_on_ping_charge_started)
	_ping_emitter.player_ping_released.connect(_on_player_ping_released)
	_ping_emitter.ping_emitted.connect(_on_ping_emitted)
	_impact_audio_player = AudioStreamPlayer2D.new()
	_impact_audio_player.name = "BodyImpact"
	_impact_audio_player.max_distance = 700.0
	_impact_audio_player.attenuation = 1.5
	_impact_audio_player.stream = _create_impact_stream()
	add_child(_impact_audio_player)
	_dash_audio_player = AudioStreamPlayer2D.new()
	_dash_audio_player.name = "DashSwipe"
	_dash_audio_player.stream = DASH_SWIPE_SOUND
	_dash_audio_player.volume_db = -4.0
	add_child(_dash_audio_player)


func _process(delta: float) -> void:
	# Find the camera lazily because GameWorld adds it after the player enters the tree.
	if not is_instance_valid(_camera):
		_camera = get_node_or_null("Camera2D") as Camera2D
		if _camera != null:
			_camera_follow_offset = _camera.offset
			_camera_base_zoom = _camera.zoom
			_last_camera_zoom = _camera.zoom
	if _camera == null:
		return

	_camera_shake_remaining = maxf(_camera_shake_remaining - delta, 0.0)
	var shake := Vector2.ZERO
	if _camera_shake_remaining > 0.0:
		var strength := _camera_shake_intensity * _camera_shake_remaining / maxf(screen_shake_duration, 0.001)
		shake = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength

	var maximum_speed := movement.max_speed if movement != null else 1.0
	if dash_active:
		maximum_speed = maxf(maximum_speed, current_dash_speed)
	var speed_ratio := clampf(velocity.length() / maxf(maximum_speed, 1.0), 0.0, 1.0)
	var lead_target := Vector2.ZERO
	if camera_movement_effects_enabled:
		var lead_amount := smoothstep(0.04, 0.78, speed_ratio) * maximum_camera_lead
		lead_target = velocity.normalized() * lead_amount
	if is_instance_valid(camera_focus_target):
		lead_target = camera_focus_target.global_position - global_position
	_camera_follow_offset = _camera_follow_offset.lerp(
		lead_target,
		1.0 - exp(-delta / maxf(camera_lead_response, 0.001))
	)
	_camera.offset = _camera_follow_offset + shake

	_sync_external_camera_zoom()
	_camera_zoom_impulse = move_toward(_camera_zoom_impulse, 0.0, delta * 0.055)
	var ping_charge := _ping_emitter.ping_charge if _ping_emitter.ping_charging else 0.0
	var target_zoom := 1.0 - movement_zoom_out_strength * speed_ratio
	target_zoom += ping_charge_zoom_in_strength * ping_charge + _camera_zoom_impulse
	_camera_zoom_multiplier = lerpf(
		_camera_zoom_multiplier,
		target_zoom,
		1.0 - exp(-delta / maxf(camera_zoom_response, 0.001))
	)
	_camera.zoom = _camera_base_zoom * _camera_zoom_multiplier
	_last_camera_zoom = _camera.zoom
	_camera.force_update_scroll()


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
	elif space_pressed and not dash_charging and dash_cooldown_remaining <= 0.0 and not dash_active and _blob_pushback_remaining <= 0.0:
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
	if dash_charging:
		var current := _dash_current_ahead(charge_direction, DASH_CURRENT_PREVIEW_DISTANCE)
		dash_charge_ready = dash_fully_charged if current == null else _charge_can_cross(current)
	dash_cooldown_remaining = maxf(dash_cooldown_remaining - delta, 0.0)
	_impact_sound_cooldown = maxf(_impact_sound_cooldown - delta, 0.0)
	_impact_feedback_remaining = maxf(_impact_feedback_remaining - delta, 0.0)
	impact_feedback_strength = _impact_feedback_remaining / maxf(impact_feedback_duration, 0.001)

	if movement == null:
		wall_pressure_direction = Vector2.ZERO
		return
	if dash_active:
		DashMechanics.set_dash_velocity(self, dash_direction, current_dash_speed)
	elif _blob_pushback_remaining > 0.0:
		_clear_dash_slide()
		var pushback_progress := _blob_pushback_remaining / maxf(_blob_pushback_total, 0.001)
		velocity = _blob_pushback_direction * _blob_pushback_speed * pushback_progress
	else:
		# Keep post-dash glide separate so normal steering remains direct and predictable.
		var previous_slide := _dash_slide_velocity
		var controlled_velocity := movement.calculate_velocity(velocity - previous_slide, input_direction, delta)
		_dash_slide_duration_remaining = maxf(_dash_slide_duration_remaining - delta, 0.0)
		var slide_progress := 1.0 - _dash_slide_duration_remaining / maxf(dash_slide_duration, 0.001)
		var slide_fade := pow(1.0 - clampf(slide_progress, 0.0, 1.0), 1.4)
		_dash_slide_velocity = _dash_slide_initial_velocity * slide_fade
		if _dash_slide_duration_remaining <= 0.0:
			_dash_slide_initial_velocity = Vector2.ZERO
			_dash_slide_velocity = Vector2.ZERO
		velocity = controlled_velocity + _dash_slide_velocity

	# Keep pre-slide velocity so camera and body feedback use the actual impact speed.
	var incoming_velocity := velocity
	if is_instance_valid(dash_barrier_zone):
		var can_cross := dash_active and dash_charge >= dash_barrier_zone.minimum_dash_charge_to_pass
		set_collision_mask_value(AirCurrentZone.DASH_BARRIER_LAYER, not can_cross)
	# CharacterBody2D continues to resolve collisions during a dash.
	var before_slide := global_position
	move_and_slide()
	_register_collision_impacts(incoming_velocity)
	if dash_active and is_instance_valid(dash_target_current):
		if dash_charge < dash_target_current.minimum_dash_charge_to_pass:
			if dash_target_current.contains(before_slide) or dash_target_current.contains(global_position):
				_reject_current_dash(dash_target_current)
	wall_pressure_direction = _calculate_wall_pressure()
	if _blob_pushback_remaining > 0.0:
		_blob_pushback_remaining = maxf(_blob_pushback_remaining - delta, 0.0)
		if _blob_pushback_remaining <= 0.0:
			_blob_pushback_direction = Vector2.ZERO

	if dash_active:
		dash_time_remaining = DashMechanics.time_after_step(dash_time_remaining, delta)
		if DashMechanics.should_end_after_step(self, dash_time_remaining):
			var hit_wall := get_slide_collision_count() > 0
			var completed_dash_duration := current_dash_duration - maxf(dash_time_remaining, 0.0)
			dash_active = false
			velocity = DashMechanics.recovery_velocity(velocity, hit_wall, 0.3, 0.55)
			if hit_wall:
				_clear_dash_slide()
			else:
				_begin_dash_slide()
			_log_dash_released(completed_dash_duration)


func _register_collision_impacts(incoming_velocity: Vector2) -> void:
	if get_slide_collision_count() == 0:
		_impact_contact_active = false
		return
	var reference_speed := movement.max_speed if movement != null else 340.0
	var strongest_impact := 0.0
	var strongest_normal := Vector2.ZERO
	var was_dash := dash_active
	if was_dash:
		reference_speed = maxf(reference_speed, current_dash_speed)
	for index in range(get_slide_collision_count()):
		var collision := get_slide_collision(index)
		var normal := collision.get_normal()
		var impact_speed := maxf(-incoming_velocity.dot(normal), 0.0)
		var collider := collision.get_collider()
		if collider is EchoBlob:
			var blob := collider as EchoBlob
			if was_dash and impact_speed >= current_dash_speed * 0.08:
				var blob_id := blob.get_instance_id()
				if not _dash_hit_blob_ids.has(blob_id):
					_dash_hit_blob_ids[blob_id] = true
					var exhausted_patience := blob.react_to_player_dash(
						incoming_velocity.normalized(),
						clampf(impact_speed / maxf(current_dash_speed, 1.0), 0.25, 1.0)
					)
					if exhausted_patience:
						_bounced_by_blob(blob, incoming_velocity)
			elif not was_dash:
				blob.react_to_player_contact(incoming_velocity.normalized(), impact_speed)
		if impact_speed > strongest_impact:
			strongest_impact = impact_speed
			strongest_normal = normal
		if impact_speed > reference_speed * 0.16:
			impact_feedback_direction = -normal
			impact_feedback_strength = maxf(impact_feedback_strength, clampf(impact_speed / maxf(reference_speed, 1.0), 0.0, 1.0))
			_impact_feedback_remaining = impact_feedback_duration
			impact_feedback_sequence += 1

	var new_surface := not _impact_contact_active or strongest_normal.dot(_impact_contact_normal) < 0.8
	var top_speed := movement.max_speed if movement != null else 340.0
	if slow_walking:
		top_speed *= slow_walk_factor
	var moving_at_top_speed := incoming_velocity.length() >= top_speed * 0.98
	var impact_reference_speed := current_dash_speed if was_dash else top_speed
	var minimum_contact_speed := impact_reference_speed * 0.08
	var qualifies_for_shake := strongest_impact >= minimum_contact_speed
	if not was_dash:
		qualifies_for_shake = moving_at_top_speed and qualifies_for_shake
	if new_surface and qualifies_for_shake:
		_impact_contact_active = true
		_impact_contact_normal = strongest_normal
		var intensity := clampf(strongest_impact / maxf(impact_reference_speed, 1.0), 0.0, 1.0)
		var shake := screen_shake_strength * intensity
		if was_dash:
			shake *= dash_impact_shake_multiplier
		_request_camera_shake(shake)
	if strongest_impact > reference_speed * 0.35 and _impact_sound_cooldown <= 0.0:
		_play_impact_sound(strongest_impact, reference_speed)
		_impact_sound_cooldown = 0.16


func _request_camera_shake(strength: float) -> void:
	_camera_shake_intensity = maxf(_camera_shake_intensity, strength * 30.0)
	_camera_shake_remaining = maxf(_camera_shake_remaining, screen_shake_duration)


func _on_ping_emitted(_origin: Vector2, is_echo: bool, charge: float, _tone_index: int, _frequency: float) -> void:
	if is_echo:
		return
	var normalized_charge := clampf(charge, 0.0, 1.0)
	if normalized_charge >= ping_full_charge_zoom_out_threshold:
		var pullback := inverse_lerp(ping_full_charge_zoom_out_threshold, 1.0, normalized_charge)
		_camera_zoom_impulse = -ping_full_charge_zoom_out_strength * pullback
	else:
		_camera_zoom_impulse = maxf(
			_camera_zoom_impulse,
			ping_release_zoom_in_strength * normalized_charge
		)


func _sync_external_camera_zoom() -> void:
	if not _camera.zoom.is_equal_approx(_last_camera_zoom):
		_camera_base_zoom = _camera.zoom / maxf(_camera_zoom_multiplier, 0.001)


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
	_clear_dash_slide()
	_dash_hit_blob_ids.clear()
	dash_origin_position = global_position
	dash_direction = input_direction
	if dash_direction == Vector2.ZERO:
		dash_direction = charge_direction
	dash_direction = dash_direction.normalized()
	current_dash_speed = get_dash_speed_for_charge(dash_charge)
	current_dash_duration = get_dash_duration_for_charge(dash_charge)
	dash_target_current = _dash_current_ahead(dash_direction, current_dash_speed * current_dash_duration + 18.0)
	dash_active = true
	dash_sequence += 1
	dash_time_remaining = current_dash_duration
	dash_cooldown_duration = get_dash_cooldown_for_charge(dash_charge)
	dash_cooldown_remaining = dash_cooldown_duration
	velocity = dash_direction * current_dash_speed
	_dash_audio_player.play()


func _dash_current_ahead(direction: Vector2, distance: float) -> AirCurrentZone:
	var nearest: AirCurrentZone
	var nearest_entry := distance
	for zone: AirCurrentZone in get_tree().get_nodes_in_group("air_currents"):
		if zone.minimum_dash_charge_to_pass <= 0.0:
			continue
		var travel := direction.normalized()
		if absf(travel.dot(zone.direction)) < 0.3:
			continue
		var origin := zone.to_local(global_position)
		var local_travel := zone.to_local(global_position + travel) - origin
		if origin.y * local_travel.y > 0.0:
			continue
		var half := zone.size * 0.5
		var entry := maxf((absf(origin.y) - half.y) / absf(local_travel.y), 0.0)
		if entry <= nearest_entry and absf(origin.x + local_travel.x * entry) <= half.x:
			nearest = zone
			nearest_entry = entry
	return nearest


func _charge_can_cross(zone: AirCurrentZone) -> bool:
	if dash_charge < zone.minimum_dash_charge_to_pass:
		return false
	var distance := get_dash_speed_for_charge(dash_charge) * get_dash_duration_for_charge(dash_charge)
	var origin := zone.to_local(global_position)
	var travel := zone.to_local(global_position + charge_direction.normalized() * distance) - origin
	var exit_y := signf(travel.y) * zone.size.y * 0.5
	var exit_fraction := (exit_y - origin.y) / travel.y
	return exit_fraction <= 1.0 and absf(origin.x + travel.x * exit_fraction) <= zone.size.x * 0.5


func _reject_current_dash(zone: AirCurrentZone) -> void:
	impact_feedback_direction = dash_direction
	_impact_feedback_remaining = impact_feedback_duration
	impact_feedback_strength = 0.85
	impact_feedback_sequence += 1
	_request_camera_shake(screen_shake_strength * dash_impact_shake_multiplier)
	if _impact_sound_cooldown <= 0.0:
		_play_impact_sound(current_dash_speed * 0.8, current_dash_speed)
		_impact_sound_cooldown = 0.16
	apply_pushback(-dash_direction, 310.0, 0.18)
	current_dash_rejected.emit(zone)


func _bounced_by_blob(blob: EchoBlob, incoming_velocity: Vector2) -> void:
	var away := (global_position - blob.global_position).normalized()
	if away == Vector2.ZERO:
		away = -incoming_velocity.normalized()
	if away == Vector2.ZERO:
		away = Vector2.UP
	apply_pushback(away)


## `speed` / `duration` override the usual short blob-rejection shove (e.g. M throws you across its arena).
func apply_pushback(direction: Vector2, speed: float = -1.0, duration: float = -1.0) -> void:
	var away := direction.normalized()
	_blob_pushback_speed = blob_rejection_pushback_speed if speed < 0.0 else speed
	_blob_pushback_total = blob_rejection_pushback_duration if duration < 0.0 else duration
	if dash_active:
		var completed_dash_duration := current_dash_duration - maxf(dash_time_remaining, 0.0)
		dash_active = false
		dash_time_remaining = 0.0
		dash_fully_charged = false
		_log_dash_released(completed_dash_duration)
	_clear_dash_slide()
	velocity = away * _blob_pushback_speed
	_blob_pushback_direction = away
	_blob_pushback_remaining = _blob_pushback_total


func _begin_dash_slide() -> void:
	_clear_dash_slide()
	if dash_slide_duration <= 0.0 or dash_slide_fraction <= 0.0:
		return
	_dash_slide_initial_velocity = velocity * dash_slide_fraction
	_dash_slide_velocity = _dash_slide_initial_velocity
	_dash_slide_duration_remaining = dash_slide_duration


func _clear_dash_slide() -> void:
	_dash_slide_duration_remaining = 0.0
	_dash_slide_initial_velocity = Vector2.ZERO
	_dash_slide_velocity = Vector2.ZERO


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
	wave_id: int,
	origin_kind: int = PingWave.Origin.PLAYER,
	can_trigger_blob_replies: bool = true,
	relay_chain_id: int = 0,
	relay_hop_count: int = 0,
	relay_source_ids: PackedInt64Array = PackedInt64Array()
) -> void:
	_ping_emitter.receive_ping_details(
		source_position, is_echo, charge, tone_index, frequency, wave_id,
		origin_kind, can_trigger_blob_replies, relay_chain_id, relay_hop_count, relay_source_ids
	)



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
