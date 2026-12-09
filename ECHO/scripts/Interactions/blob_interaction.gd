class_name BlobInteraction
extends Node
## Shared runtime contract for reusable interactions attached to an EchoBlob in any world.

enum State { IDLE, REACTING, PROGRESSING, COMPLETED }

const WALK_COLLISION_MASK := 2 | WorldGeometry.WATER_LAYER

@export var consumes_ping := true
@export var interaction_id := ""
@export_group("Accepted Ping Sources")
## Current interactions accept player Pings by default. Other origins are explicit opt-ins.
@export var accept_player_pings := true
@export var accept_blob_pings := false
@export var accept_world_object_pings := false

var blob: EchoBlob
var player: PlayerController
var emitter: PingEmitter
var fov: EchoFov
var world: Node
var state: State = State.IDLE
var is_completed := false
var progress_total := 1
var progress_done := 0


func _ready() -> void:
	blob = get_parent() as EchoBlob
	if blob == null:
		push_error("BlobInteraction must be a child of EchoBlob.")
		return
	emitter = blob.get_node_or_null("PingEmitter") as PingEmitter
	_resolve_context()
	progress_total = maxi(get_required_progress(), 1)
	blob.intercept_interaction_pings = consumes_ping
	blob.set_interaction_progress(progress_total, progress_done)
	blob.interaction_mime_requested.connect(_show_interaction_mime)
	if consumes_ping and not blob.interaction_ping_wave_received.is_connected(_dispatch_ping_wave):
		blob.interaction_ping_wave_received.connect(_dispatch_ping_wave)


func get_required_progress() -> int:
	return 1


func _resolve_context() -> void:
	if EchoBlob.player != null and is_instance_valid(EchoBlob.player):
		player = EchoBlob.player as PlayerController
	else:
		player = get_tree().get_first_node_in_group("player") as PlayerController
	fov = get_tree().get_first_node_in_group("player_fov") as EchoFov
	world = get_tree().get_first_node_in_group("game_world")


func _on_ping_wave(_wave: PingWave) -> void:
	pass


func _dispatch_ping_wave(wave: PingWave) -> void:
	if wave == null:
		return
	var accepted := false
	match wave.get_origin_kind():
		PingWave.Origin.PLAYER:
			accepted = accept_player_pings
		PingWave.Origin.BLOB:
			accepted = accept_blob_pings
		PingWave.Origin.WORLD_OBJECT:
			accepted = accept_world_object_pings
	if accepted:
		_on_ping_wave(wave)


func _advance_progress(feedback_strength: float = 0.55) -> void:
	if is_completed or blob == null:
		return
	progress_done = mini(progress_done + 1, progress_total)
	state = State.PROGRESSING
	blob.set_interaction_progress(progress_total, progress_done)
	if progress_done >= progress_total:
		_complete_interaction()
	else:
		blob.play_interaction_feedback("progress", feedback_strength)


func _start_interaction_tracking() -> void:
	if blob != null:
		blob.begin_interaction_tracking(interaction_id)


func _react_negative(feedback_strength: float = 0.45, emote: String = "?") -> void:
	if is_completed or blob == null:
		return
	state = State.REACTING
	blob.play_interaction_feedback("negative", feedback_strength)
	blob.show_emote(emote, 0.8)


func _show_interaction_mime() -> void:
	blob.mime_ping()


func _complete_interaction() -> void:
	if is_completed or blob == null:
		return
	is_completed = true
	state = State.COMPLETED
	blob.finish_interaction_tracking()
	blob.set_interaction_progress(progress_total, progress_total)
	blob.velocity = Vector2.ZERO
	blob.collision_mask = 0
	blob.intercept_interaction_pings = true
	blob.dash_visual_enabled = false
	blob.dash_active = false
	blob.dash_charging = false
	blob.free_blob()


func _move_blob_toward(target: Vector2, speed: float, delta: float, arrival_distance: float = 6.0) -> bool:
	if blob == null:
		return false
	var offset := target - blob.global_position
	if offset.length() <= arrival_distance:
		blob.velocity = Vector2.ZERO
		blob.collision_mask = 0
		return true
	blob.collision_mask = WALK_COLLISION_MASK
	blob.velocity = offset.normalized() * speed
	blob.move_and_slide()
	return false


func _stop_blob() -> void:
	if blob == null:
		return
	blob.velocity = Vector2.ZERO
	blob.collision_mask = 0


func _is_in_dark_zone(point: Vector2) -> bool:
	if world == null or not is_instance_valid(world):
		_resolve_context()
	if world == null:
		return false
	if world.has_method("is_in_dark_zone"):
		return bool(world.call("is_in_dark_zone", point))
	return false


func _collision_radius(body: CollisionObject2D, fallback: float) -> float:
	for node in body.find_children("*", "CollisionShape2D", true, false):
		var shape_node := node as CollisionShape2D
		if shape_node.disabled or shape_node.shape == null:
			continue
		var shape_scale := maxf(absf(shape_node.global_scale.x), absf(shape_node.global_scale.y))
		if shape_node.shape is CircleShape2D:
			return (shape_node.shape as CircleShape2D).radius * shape_scale
		return shape_node.shape.get_rect().size.length() * 0.5 * shape_scale
	return fallback
