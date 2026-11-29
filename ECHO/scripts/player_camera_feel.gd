class_name PlayerCameraFeel
extends Camera2D
## Composes movement lead, charge zoom and short impact impulses on one camera.

@export_category("Movement Camera")
@export_range(0.0, 180.0, 1.0) var maximum_lead := 72.0
@export_range(0.03, 1.0, 0.01) var lead_response := 0.16
@export_range(0.0, 0.08, 0.002) var speed_zoom_out := 0.025
@export_range(0.0, 0.08, 0.002) var ping_charge_zoom_in := 0.018
@export_range(0.05, 1.0, 0.01) var zoom_response := 0.24

@export_category("Camera Impacts")
@export_range(0.0, 24.0, 0.5) var maximum_impact_shake := 11.0
@export_range(0.0, 12.0, 0.5) var ping_release_shake := 3.0
@export_range(0.05, 0.5, 0.01) var shake_duration := 0.16
@export_range(0.0, 0.05, 0.002) var ping_release_zoom := 0.012

var _player: PlayerController
var _emitter: PingEmitter
var _base_zoom := Vector2.ONE
var _last_zoom_output := Vector2.ONE
var _zoom_multiplier := 1.0
var _lead_offset := Vector2.ZERO
var _shake_strength := 0.0
var _shake_remaining := 0.0
var _shake_phase := 0.0
var _zoom_impulse := 0.0


func _ready() -> void:
	_player = get_parent() as PlayerController
	_base_zoom = zoom
	_last_zoom_output = zoom
	if _player != null:
		_emitter = _player.get_node_or_null("PingEmitter") as PingEmitter
	if _emitter != null:
		_emitter.ping_emitted.connect(_on_ping_emitted)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_parent() as PlayerController
	if _player == null:
		return

	var maximum_speed := 1.0
	if _player.movement != null:
		maximum_speed = maxf(_player.movement.max_speed, 1.0)
	if _player.dash_active:
		maximum_speed = maxf(maximum_speed, _player.current_dash_speed)
	var speed_ratio := clampf(_player.velocity.length() / maximum_speed, 0.0, 1.0)
	var lead_amount := smoothstep(0.04, 0.78, speed_ratio) * maximum_lead
	var lead_target := _player.velocity.normalized() * lead_amount
	_lead_offset = _lead_offset.lerp(lead_target, 1.0 - exp(-delta / lead_response))

	_shake_remaining = maxf(_shake_remaining - delta, 0.0)
	_shake_phase += delta
	var shake_envelope := 0.0
	if _shake_remaining > 0.0:
		shake_envelope = _shake_remaining / maxf(shake_duration, 0.001)
	var shake_offset := Vector2(
		sin(_shake_phase * 79.0) + 0.35 * sin(_shake_phase * 113.0),
		cos(_shake_phase * 67.0) + 0.3 * sin(_shake_phase * 97.0)
	) * _shake_strength * shake_envelope
	offset = _lead_offset + shake_offset

	_zoom_impulse = move_toward(_zoom_impulse, 0.0, delta * 0.055)
	var charge := _emitter.ping_charge if _emitter != null and _emitter.ping_charging else 0.0
	var target_multiplier := 1.0 - speed_zoom_out * speed_ratio + ping_charge_zoom_in * charge + _zoom_impulse
	_zoom_multiplier = lerpf(_zoom_multiplier, target_multiplier, 1.0 - exp(-delta / zoom_response))
	_sync_external_zoom()
	zoom = _base_zoom * _zoom_multiplier
	_last_zoom_output = zoom


func register_impact(impact_speed: float, reference_speed: float, was_dash: bool) -> void:
	var threshold := reference_speed * (0.28 if was_dash else 0.38)
	if impact_speed <= threshold:
		return
	var strength := clampf((impact_speed - threshold) / maxf(reference_speed - threshold, 1.0), 0.0, 1.0)
	_shake_strength = maxf(_shake_strength * (_shake_remaining / maxf(shake_duration, 0.001)), strength * maximum_impact_shake)
	_shake_remaining = shake_duration


func _on_ping_emitted(_origin: Vector2, is_echo: bool, charge: float, _tone_index: int, _frequency: float) -> void:
	if is_echo:
		return
	_zoom_impulse = maxf(_zoom_impulse, ping_release_zoom * clampf(charge, 0.0, 1.0))
	_shake_strength = maxf(_shake_strength, ping_release_shake * clampf(charge, 0.0, 1.0))
	_shake_remaining = maxf(_shake_remaining, shake_duration * 0.72)


func _sync_external_zoom() -> void:
	if not zoom.is_equal_approx(_last_zoom_output):
		_base_zoom = zoom / maxf(_zoom_multiplier, 0.001)
