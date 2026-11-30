class_name BlobPingGuidanceInteraction
extends BlobInteraction
## The blob follows Ping origins and can lead the player out of darkness.

@export var destination := Vector2.ZERO
@export_range(40.0, 300.0, 5.0) var movement_speed := 150.0
@export_range(100.0, 700.0, 10.0) var ping_radius := 600.0
@export_range(0.5, 8.0, 0.5) var reference_duration := 3.8
@export_range(180.0, 800.0, 10.0) var forget_radius := 600.0
@export var allow_dark_navigation := true
@export var finish_on_dark_exit := true
@export_range(30.0, 200.0, 5.0) var safe_zone_radius := 70.0
@export_range(65.0, 150.0, 5.0) var player_standoff_distance := 90.0
@export_range(60.0, 260.0, 10.0) var ping_reveal_radius := 150.0
@export_range(0.2, 2.0, 0.1) var ping_reveal_duration := 1.5

var _home := Vector2.ZERO
var _target := Vector2.ZERO
var _reference_remaining := 0.0
var _returning_home := false
var _fov_lost_time := 0.0
var _started_in_dark := false


func _ready() -> void:
	super._ready()
	if blob == null:
		return
	_home = blob.global_position
	_target = _home
	_started_in_dark = _is_in_dark_zone(_home)


func _process(delta: float) -> void:
	if not is_completed:
		_reference_remaining = maxf(_reference_remaining - delta, 0.0)


func _physics_process(delta: float) -> void:
	if is_completed or blob == null:
		return
	if finish_on_dark_exit:
		if _started_in_dark and not _is_in_dark_zone(blob.global_position):
			_complete_interaction()
			return
	elif blob.global_position.distance_to(destination) <= safe_zone_radius:
		_complete_interaction()
		return

	if player == null or _returning_home:
		if _returning_home:
			if blob.global_position.distance_to(_home) <= 14.0:
				_stop_blob()
			else:
				_move_blob_toward(_home, movement_speed, delta)
		return
	if _reference_remaining > 0.0:
		if player != null:
			var away_from_player := blob.global_position - player.global_position
			if away_from_player.length_squared() < 0.001:
				away_from_player = Vector2.UP
			_target = player.global_position + away_from_player.normalized() * player_standoff_distance
		_move_blob_toward(_target, movement_speed, delta)
	else:
		_stop_blob()

	var player_can_see_blob := player.global_position.distance_to(blob.global_position) <= forget_radius
	if fov != null and not allow_dark_navigation:
		player_can_see_blob = fov.is_point_visible(blob.global_position)
	if player_can_see_blob:
		_fov_lost_time = 0.0
	elif blob.global_position.distance_to(_home) > 12.0:
		_fov_lost_time += delta
		if _fov_lost_time >= 0.3:
			_returning_home = true
			_reference_remaining = 0.0
			_target = _home
			_react_negative(0.35)


func _on_ping_wave(wave: PingWave) -> void:
	if is_completed or wave == null or wave.is_echo():
		return
	var source := wave.global_position
	if source.distance_to(blob.global_position) > ping_radius:
		return
	_start_interaction_tracking()
	if fov != null:
		fov.add_temporary_light(blob.global_position, ping_reveal_radius, 0.95, ping_reveal_duration)
	_returning_home = false
	_fov_lost_time = 0.0
	_target = source
	_reference_remaining = reference_duration
	state = State.PROGRESSING
	blob.play_interaction_feedback("progress", 0.45)
	blob.show_emote("?", 0.8)
