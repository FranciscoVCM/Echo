class_name BlobInvitationInteraction
extends BlobInteraction
## A blob invites the player to follow it to a point of interest.

enum Phase { IDLE, LEADING, WAITING, RETURNING, WAIT_FOR_REARM }

@export var waypoints: Array[Vector2] = []
@export var destination := Vector2.ZERO
@export_range(40.0, 300.0, 5.0) var movement_speed := 120.0
@export_range(40.0, 300.0, 5.0) var notice_radius := 120.0
@export_range(100.0, 320.0, 10.0) var follow_distance := 220.0
@export_range(60.0, 180.0, 5.0) var destination_radius := 65.0
@export_range(0.3, 2.0, 0.1) var abandon_time := 1.0
@export_range(0.0, 5.0, 0.1) var completion_delay_after_arrival := 0.0
## 0 = the blob walks the whole way on its own (demo). Otherwise it walks this many waypoints
## after each of the player's Pings, then stops, looks back and mimes a Ping until it hears one
## (playtest: it went to the flower almost by itself, so it now needs a little encouragement).
@export_range(0, 4, 1) var stretch_per_ping := 0
@export_range(40.0, 600.0, 10.0) var encourage_radius := 420.0
const ENCOURAGE_MIME_INTERVAL := 3.2

var phase: Phase = Phase.IDLE
var _home := Vector2.ZERO
var _target := Vector2.ZERO
var _abandon_timer := 0.0
var _waypoint_index := 0
var _return_target_index := -1
var _arrival_completion_timer := 0.0
var _stretch_left := 0
var _mime_timer := 0.0


func _ready() -> void:
	super._ready()
	if blob == null:
		return
	_home = blob.global_position
	_target = _home


func _physics_process(delta: float) -> void:
	if is_completed or blob == null:
		return
	match phase:
		Phase.IDLE:
			if _player_distance() <= notice_radius:
				_begin_leading()
		Phase.LEADING, Phase.WAITING:
			_update_following(delta)
			if is_completed:
				return
			if phase == Phase.LEADING and not _waiting_for_ping():
				_move_blob_toward(_target, movement_speed, delta)
			elif phase == Phase.LEADING:
				_stop_blob()
				_mime_timer -= delta
				if _mime_timer <= 0.0:
					_mime_timer = ENCOURAGE_MIME_INTERVAL
					blob.show_emote("?", 0.9)
					blob.mime_ping()
			elif phase == Phase.WAITING:
				_stop_blob()
		Phase.RETURNING:
			if _player_distance() <= notice_radius:
				_resume_leading()
				_update_following(delta)
				if phase == Phase.LEADING:
					_move_blob_toward(_target, movement_speed, delta)
				else:
					_stop_blob()
			else:
				_update_returning(delta)
		Phase.WAIT_FOR_REARM:
			phase = Phase.IDLE
			if _player_distance() <= notice_radius:
				_begin_leading()


func _waiting_for_ping() -> bool:
	return stretch_per_ping > 0 and _stretch_left <= 0


func _on_ping_wave(wave: PingWave) -> void:
	if is_completed or wave == null:
		return
	if phase == Phase.LEADING and _waiting_for_ping() and wave.global_position.distance_to(blob.global_position) <= encourage_radius:
		_stretch_left = stretch_per_ping
		_mime_timer = 0.0
		blob.play_interaction_feedback("progress", 0.5)
		return
	if phase == Phase.IDLE and wave.global_position.distance_to(blob.global_position) <= notice_radius:
		_begin_leading()
	elif phase == Phase.IDLE:
		_start_interaction_tracking()
		_react_negative(0.35)


func _begin_leading() -> void:
	if phase != Phase.IDLE or waypoints.is_empty() or player == null:
		return
	phase = Phase.LEADING
	_start_interaction_tracking()
	_stretch_left = 1
	_mime_timer = 1.0
	_waypoint_index = 0
	_abandon_timer = 0.0
	_target = waypoints[0]
	_announce_invitation()


func _resume_leading() -> void:
	if waypoints.is_empty() or player == null:
		return
	phase = Phase.LEADING
	_abandon_timer = 0.0
	_stretch_left = 1
	_mime_timer = 1.0
	_waypoint_index = clampi(_return_target_index + 1, 0, waypoints.size() - 1)
	_return_target_index = -1
	_target = waypoints[_waypoint_index]
	_announce_invitation()


func _announce_invitation() -> void:
	state = State.PROGRESSING
	blob.play_interaction_feedback("progress", 0.45)


func _update_following(delta: float) -> void:
	if phase == Phase.WAITING and completion_delay_after_arrival > 0.0:
		_arrival_completion_timer -= delta
		if _arrival_completion_timer <= 0.0:
			_complete_interaction()
		return

	if _player_distance() > follow_distance:
		_abandon_timer += delta
		if _abandon_timer >= abandon_time:
			phase = Phase.RETURNING
			_return_target_index = mini(_waypoint_index - 1, waypoints.size() - 1)
			_target = waypoints[_return_target_index] if _return_target_index >= 0 else _home
			_react_negative(0.35)
			_log_returning_home()
		return

	_abandon_timer = 0.0
	if phase == Phase.LEADING and blob.global_position.distance_to(_target) <= 16.0 and not _waiting_for_ping():
		_stretch_left -= 1
		_waypoint_index += 1
		if _waypoint_index >= waypoints.size():
			phase = Phase.WAITING
			_arrival_completion_timer = completion_delay_after_arrival
			blob.show_emote("?", 0.8)
		else:
			_target = waypoints[_waypoint_index]
	elif phase == Phase.WAITING and player != null:
		if player.global_position.distance_to(destination) <= destination_radius:
			_complete_interaction()


func _update_returning(delta: float) -> void:
	if blob.global_position.distance_to(_target) <= 16.0 and _return_target_index >= 0:
		_return_target_index -= 1
		_target = waypoints[_return_target_index] if _return_target_index >= 0 else _home
	if _return_target_index < 0 and blob.global_position.distance_to(_home) <= 12.0:
		_stop_blob()
		phase = Phase.WAIT_FOR_REARM
		_waypoint_index = 0
		_return_target_index = -1
	else:
		_move_blob_toward(_target, movement_speed, delta)


## Playtest log: the player stopped following, so the blob heads back towards its origin.
func _log_returning_home() -> void:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	logger.call("record_event", "blob_returning_home", {
		"npc_id": blob._playtest_npc_id(),
		"interaction_id": interaction_id,
		"waypoint_reached": _waypoint_index,
		"player_distance": snappedf(_player_distance(), 0.1),
	})


func _player_distance() -> float:
	return blob.global_position.distance_to(player.global_position) if player != null else INF
