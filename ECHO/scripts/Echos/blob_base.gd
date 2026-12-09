class_name BlobBase
extends CharacterBody2D
## Shared ping response, visibility, and interaction feedback for Echo blobs.

const POINT_COUNT := 40

@export_category("Appearance")
@export_range(8.0, 64.0, 1.0) var body_radius := 24.0
@export var body_color := Color(0.88, 0.28, 0.26, 1.0)
@export var outline_color := Color(0.38, 0.10, 0.12, 1.0)
@export_range(0.5, 8.0, 0.5) var outline_width := 2.5

@export_category("Collision")
@export_range(20.0, 48.0, 1.0) var collision_radius := 35.0

@export_category("Field of View")
@export_range(0.05, 1.0, 0.05) var fov_fade_duration := 0.24

@export_category("Interaction Feel")
@export_range(0.05, 1.0, 0.05) var interaction_feedback_duration := 0.48
@export_range(0.05, 0.6, 0.05) var interaction_core_radius_factor := 0.3
@export_range(0.0, 1.0, 0.05) var interaction_feedback_opacity := 0.42
@export_range(0.1, 1.5, 0.05) var interaction_voice_delay := 0.7

@onready var _ping_emitter: PingEmitter = $PingEmitter
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
var _was_pinging := false
var _fov_visibility_initialized := false
var _fov_target_visible := true
var _fov_tween: Tween
var _interaction_feedback_kind := 0
var _interaction_feedback_time := 0.0
var _interaction_feedback_duration := 0.48
var _interaction_feedback_strength := 0.0
var _interaction_voice_timer := -1.0
var _interaction_voice_volume := -12.0
var _interaction_voice: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group("ping_blob_sources")
	add_to_group("ping_blob_receivers")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var collision_circle := _collision_shape.shape as CircleShape2D
	if collision_circle != null:
		var instance_shape := collision_circle.duplicate() as CircleShape2D
		instance_shape.radius = collision_radius
		_collision_shape.shape = instance_shape
	queue_redraw()


func _process(delta: float) -> void:
	var is_animating := not is_zero_approx(_ping_emitter.ping_squash)
	if _interaction_feedback_time > 0.0:
		_interaction_feedback_time = maxf(_interaction_feedback_time - delta, 0.0)
		queue_redraw()
	if _interaction_voice_timer >= 0.0:
		_interaction_voice_timer -= delta
		if _interaction_voice_timer <= 0.0:
			_play_interaction_voice()
	if is_animating or _was_pinging or _ping_emitter.cooldown_opacity < 0.999:
		queue_redraw()
	_was_pinging = is_animating


## Plays one short internal body reaction; higher-priority reactions replace lower ones.
func play_interaction_feedback(kind: String, strength: float = 1.0, with_voice: bool = false) -> void:
	var next_kind := 0
	match kind:
		"progress":
			next_kind = 1
		"negative":
			next_kind = 2
		"completed":
			next_kind = 3
	if next_kind == 0:
		return
	if _interaction_feedback_time > 0.0 and next_kind < _interaction_feedback_kind:
		return
	_interaction_feedback_kind = next_kind
	_interaction_feedback_duration = interaction_feedback_duration * (1.25 if next_kind == 3 else 1.0)
	_interaction_feedback_time = _interaction_feedback_duration
	_interaction_feedback_strength = clampf(strength, 0.0, 1.0)
	_interaction_voice_timer = interaction_voice_delay if with_voice else -1.0
	_interaction_voice_volume = -12.0 if next_kind == 1 else (-9.0 if next_kind == 2 else -6.0)
	queue_redraw()


func _play_interaction_voice() -> void:
	_interaction_voice_timer = -1.0
	if _interaction_voice == null:
		_interaction_voice = AudioStreamPlayer2D.new()
		_interaction_voice.name = "InteractionVoice"
		_interaction_voice.max_distance = 650.0
		_interaction_voice.attenuation = 1.5
		add_child(_interaction_voice)
	_interaction_voice.stream = EchoNotes.voice_stream(_ping_emitter.ping_tone_index)
	_interaction_voice.volume_db = _interaction_voice_volume
	_interaction_voice.play()


func get_ping_collision_radius() -> float:
	return collision_radius * maxf(absf(global_scale.x), absf(global_scale.y))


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


func set_fov_visible(is_in_view: bool) -> void:
	var interaction := get_node_or_null("Interaction")
	if interaction != null and interaction.has_method("fov_visibility_override"):
		var override: int = interaction.call("fov_visibility_override")
		if override >= 0:
			is_in_view = override == 1
	# Keep physics and ping handling active while fading only the rendered node.
	if not _fov_visibility_initialized:
		_fov_visibility_initialized = true
		_fov_target_visible = is_in_view
		visible = is_in_view
		modulate.a = 1.0
		return
	if _fov_target_visible == is_in_view:
		return

	_fov_target_visible = is_in_view
	if _fov_tween != null and _fov_tween.is_running():
		_fov_tween.kill()
	if is_in_view:
		visible = true
	_fov_tween = create_tween()
	_fov_tween.tween_property(self, "modulate:a", 1.0 if is_in_view else 0.0, fov_fade_duration)
	if not is_in_view:
		_fov_tween.tween_callback(hide)


func _draw() -> void:
	var contour := PackedVector2Array()
	for index in range(POINT_COUNT):
		var angle := TAU * float(index) / float(POINT_COUNT)
		var irregularity := 1.0 + sin(angle * 3.0 + 0.4) * 0.035 + sin(angle * 5.0 - 1.0) * 0.018
		var horizontal_scale := 1.0 + _ping_emitter.ping_squash * 0.035
		var vertical_scale := 1.0 - _ping_emitter.ping_squash * 0.07
		var point := Vector2.RIGHT.rotated(angle) * body_radius * irregularity
		contour.append(Vector2(point.x * horizontal_scale, point.y * vertical_scale))
	var fill_color := body_color
	fill_color.a *= _ping_emitter.cooldown_opacity
	draw_colored_polygon(contour, fill_color)
	_draw_interaction_feedback()
	contour.append(contour[0])
	draw_polyline(contour, outline_color, outline_width, true)


func _draw_interaction_feedback() -> void:
	if _interaction_feedback_kind == 0 or _interaction_feedback_time <= 0.0:
		return
	var progress := 1.0 - _interaction_feedback_time / maxf(_interaction_feedback_duration, 0.001)
	var envelope := sin(PI * clampf(progress, 0.0, 1.0))
	var center := Vector2.ZERO
	var core_scale := 1.0
	var core_color := Color.WHITE
	match _interaction_feedback_kind:
		1: # Interest travels from the upper body toward the lower body.
			center.y = lerpf(-body_radius * 0.32, body_radius * 0.32, progress)
			center.x = sin(progress * PI) * body_radius * 0.05
			core_color = Color(0.86, 0.98, 1.0, 1.0)
		2: # Discomfort moves the inner mass left, right, then back to centre.
			center.x = sin(progress * TAU) * body_radius * 0.3
			core_scale = 1.0 - sin(progress * PI) * 0.22
			core_color = Color(1.0, 0.64, 0.56, 1.0)
		3: # The inner mass makes a small victory lap without moving the creature.
			var orbit_angle := progress * TAU
			center = Vector2.RIGHT.rotated(orbit_angle) * body_radius * 0.24
			core_color = Color(1.0, 0.96, 0.74, 1.0)
	var alpha := interaction_feedback_opacity * envelope * _interaction_feedback_strength
	var core_radius := body_radius * interaction_core_radius_factor * core_scale
	if _interaction_feedback_kind == 3:
		draw_arc(Vector2.ZERO, body_radius * 0.29, 0.0, TAU, 32, Color(core_color, alpha * 0.45), 1.4, true)
	var core := PackedVector2Array()
	for index in range(20):
		var angle := TAU * float(index) / 20.0
		var ellipse := Vector2(cos(angle) * core_radius * 0.74, sin(angle) * core_radius * 0.42)
		core.append(center + ellipse)
	draw_colored_polygon(core, Color(core_color, alpha))


