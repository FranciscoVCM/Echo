class_name BlobLongPingInteraction
extends BlobInteraction
## A blob asks for and recognizes a fully charged Ping.

const CueRing := preload("res://scripts/Entities/InteractionsFeedback/cue_ring.gd")
const RING_MARGIN := 100.0

@export_range(2.0, 15.0, 0.5) var call_interval := 6.5
@export_range(0.9, 1.0, 0.01) var minimum_charge := 0.95

var _call_timer := 2.0
var _listen_cue: Node2D
var _player_emitter: PingEmitter
var _mime_remaining := 0.0
var _has_listening_path := false
var _cue_radius := -1.0
var _cue_alpha := -1.0
var _cue_flash := 0.0
var _cue_target_radius := -1.0


func _ready() -> void:
	super._ready()
	if blob == null:
		return
	_listen_cue = CueRing.make_overlay(self, "ListeningRings", _draw_listening_rings)
	_listen_cue.hide()
	if player != null:
		_player_emitter = player.get_node_or_null("PingEmitter") as PingEmitter
		if _player_emitter != null:
			_player_emitter.player_ping_sent.connect(_on_player_ping_sent)


func _process(delta: float) -> void:
	if blob == null:
		return
	if not is_instance_valid(_listen_cue):
		# The overlay lives on the ping layer, which can be freed first (demo reset / scene change).
		_listen_cue = CueRing.make_overlay(self, "ListeningRings", _draw_listening_rings)
		if not is_instance_valid(_listen_cue):
			return
	if is_completed or blob.is_freed() or blob.dormant:
		_listen_cue.hide()
		if not blob.dormant:
			set_process(false)
			set_physics_process(false)
		return
	_mime_remaining = maxf(_mime_remaining - delta, 0.0)
	if _player_emitter != null:
		_listen_cue.visible = _has_listening_path
		if _listen_cue.visible:
			_listen_cue.global_position = blob.global_position
			_update_listening_rings()
	_call_timer -= delta
	if _call_timer <= 0.0 and emitter != null:
		_call_timer = call_interval
		emitter.emit_ping(true, emitter.maximum_ping_range, 1.0)


func _physics_process(_delta: float) -> void:
	_has_listening_path = false
	if _player_emitter == null or blob.dormant:
		return
	var origin := _player_emitter.global_position
	var distance := _distance_to_receiver(origin)
	if distance > _player_emitter.range_for_charge(1.0) + RING_MARGIN:
		return
	if distance <= 0.0:
		_has_listening_path = true
		return
	var toward_blob := origin.direction_to(blob.global_position)
	# Match PingWave's wall mask. The lake only blocks movement.
	var query := PhysicsRayQueryParameters2D.create(origin, origin + toward_blob * distance, 2)
	_has_listening_path = blob.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _on_ping_wave(wave: PingWave) -> void:
	if is_completed or blob.is_freed() or wave == null:
		return
	_start_interaction_tracking()
	if wave.get_charge() >= minimum_charge:
		_complete_interaction()
	else:
		_react_negative(0.35)


func _on_player_ping_sent(origin: Vector2, radius: float) -> void:
	if not accept_player_pings or is_completed or blob.is_freed() or blob.dormant or not _has_listening_path:
		return
	var distance := _distance_to_receiver(origin)
	if radius < distance and distance <= _player_emitter.range_for_charge(1.0) + RING_MARGIN:
		_start_interaction_tracking()
		_react_negative(0.55)
		if not blob.visible:
			blob.reveal_ping_echo(1.3)


func _distance_to_receiver(origin: Vector2) -> float:
	return maxf(origin.distance_to(blob.global_position) - blob.get_ping_collision_radius(), 0.0)


func _show_interaction_mime() -> void:
	_mime_remaining = 1.7
	blob.play_creature_voice(blob.note, -10.0)


func _update_listening_rings() -> void:
	var distance := _distance_to_receiver(_player_emitter.global_position)
	var charge := _player_emitter.ping_charge
	var reaches := _player_emitter.has_charge_preview() and _player_emitter.range_for_charge(charge) >= distance
	var ready := reaches and charge >= minimum_charge
	var mime_flash := 0.0
	if _mime_remaining > 0.0:
		mime_flash = (0.5 + 0.5 * cos(_mime_remaining * TAU * 2.0)) * minf(_mime_remaining * 3.0, 1.0)
	var alpha := 0.58 if ready else (0.33 if reaches else 0.15)
	var reach_radius := _player_emitter.range_for_charge(minimum_charge) + blob.get_ping_collision_radius()
	var target_radius := blob.get_ping_collision_radius() * 1.52
	if reach_radius != _cue_radius or alpha != _cue_alpha or mime_flash != _cue_flash or target_radius != _cue_target_radius:
		_cue_radius = reach_radius
		_cue_alpha = alpha
		_cue_flash = mime_flash
		_cue_target_radius = target_radius
		_listen_cue.queue_redraw()


func _draw_listening_rings() -> void:
	var color := blob.get_true_color().lightened(0.48)
	CueRing.draw(_listen_cue, _cue_radius, Color(color, _cue_alpha * 0.65 + _cue_flash * 0.42), 1.5)
	CueRing.draw(_listen_cue, _cue_target_radius, Color(color, _cue_alpha + _cue_flash * 0.35), 2.0)
