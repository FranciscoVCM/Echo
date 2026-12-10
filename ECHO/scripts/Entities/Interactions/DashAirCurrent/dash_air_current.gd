class_name BlobDashCurrentInteraction
extends BlobInteraction
## A blob demonstrates charged dashes through a current; player crossings advance the interaction.

@export var current_zone: AirCurrentZone
@export var waypoints: Array[Vector2] = []
@export_range(2, 8, 1) var dash_required_crossings := 2
@export_range(60.0, 240.0, 10.0) var lane_margin := 32.0
@export_range(6.0, 40.0, 2.0) var exit_margin := 14.0
@export_range(0.1, 2.0, 0.1) var full_charge_pause := 0.8
@export_range(30.0, 240.0, 10.0) var route_tether_distance := 90.0
@export_range(80.0, 400.0, 10.0) var route_recovery_speed := 230.0

var _behavior_time := 0.0
var _dash_target_index := 1
var _dash_charge_elapsed := 0.0
var _dash_full_charge_remaining := 0.8
var _player_dash_sequence := 0
var _player_dash_start_position := Vector2.ZERO
var _player_dash_start_axis := 0.0
var _player_dash_charge := 0.0
var _player_dash_direction_sign := 0
var _player_dash_deadline := -1.0
var _player_dash_pending := false
var _player_dash_crossed_current := false
var _last_player_cross_direction := 0
var _mime_streak: Node2D
var _mime_streak_remaining := 0.0
var _mime_streak_side := 1.0


func get_required_progress() -> int:
	return dash_required_crossings


func _ready() -> void:
	super._ready()
	if blob == null:
		return
	if current_zone == null:
		push_error("BlobDashCurrentInteraction requires a AirCurrentZone.")
		return
	blob.dash_visual_enabled = true
	_setup_dash_loop()
	if player != null:
		player.current_dash_rejected.connect(_on_player_dash_rejected)
	_mime_streak = Node2D.new()
	_mime_streak.name = "DashMime"
	_mime_streak.top_level = true
	_mime_streak.z_index = 1
	_mime_streak.hide()
	_mime_streak.draw.connect(_draw_mime_streak)
	add_child(_mime_streak)
	_mime_streak.global_transform = current_zone.global_transform


func _physics_process(delta: float) -> void:
	if _mime_streak_remaining > 0.0:
		_mime_streak_remaining = maxf(_mime_streak_remaining - delta, 0.0)
		_mime_streak.visible = not is_completed and _mime_streak_remaining > 0.0
		_mime_streak.queue_redraw()
	if is_completed or blob == null or current_zone == null or player == null:
		return
	_behavior_time += delta
	blob.dash_cooldown_remaining = maxf(blob.dash_cooldown_remaining - delta, 0.0)
	_update_player_dash_crossing()
	if is_completed:
		return
	if blob.dash_active:
		_step_blob_dash(delta)
	elif blob.dash_charging:
		_step_blob_charge(delta)
	else:
		blob.velocity = Vector2.ZERO
		if _recover_blob_to_route(delta):
			return
		blob.collision_mask = WALK_COLLISION_MASK
		current_zone.push_body(blob, false, delta)
		if not current_zone.contains(blob.global_position):
			blob.collision_mask = 0
		if blob.dash_cooldown_remaining <= 0.0:
			_begin_blob_charge()


func _recover_blob_to_route(delta: float) -> bool:
	if waypoints.size() < 2:
		return false
	var nearest_point := Geometry2D.get_closest_point_to_segment(blob.global_position, waypoints[0], waypoints[1])
	var offset := nearest_point - blob.global_position
	if offset.length() <= route_tether_distance:
		return false
	blob.collision_mask = WALK_COLLISION_MASK
	blob.velocity = offset.normalized() * route_recovery_speed
	blob.move_and_slide()
	return true


func _setup_dash_loop() -> void:
	if waypoints.size() < 2:
		var flow := current_zone.direction.normalized()
		waypoints = [current_zone.global_position - flow * 200.0, current_zone.global_position + flow * 200.0]
	_dash_target_index = 1
	blob.global_position = waypoints[0]
	blob.dash_cooldown_remaining = 0.0
	blob.dash_charge = 0.0
	blob.dash_charging = true
	blob.dash_fully_charged = false
	_dash_charge_elapsed = 0.0
	_dash_full_charge_remaining = full_charge_pause
	_set_charge_direction()


func _begin_blob_charge() -> void:
	blob.dash_charging = true
	blob.dash_fully_charged = false
	blob.dash_charge = 0.0
	_dash_charge_elapsed = 0.0
	_dash_full_charge_remaining = full_charge_pause
	_set_charge_direction()


func _set_charge_direction() -> void:
	var offset := waypoints[_dash_target_index] - blob.global_position
	if offset.length_squared() <= 1.0:
		_dash_target_index = 1 - _dash_target_index
		offset = waypoints[_dash_target_index] - blob.global_position
	blob.dash_charge_direction = offset.normalized()
	blob.dash_direction = blob.dash_charge_direction


func _step_blob_charge(delta: float) -> void:
	blob.velocity = Vector2.ZERO
	blob.collision_mask = 0
	_dash_charge_elapsed = minf(_dash_charge_elapsed + delta, player.max_dash_charge_time)
	blob.dash_charge = DashMechanics.charge_ratio(_dash_charge_elapsed, player.max_dash_charge_time)
	blob.dash_fully_charged = blob.dash_charge >= 0.999
	if blob.dash_fully_charged:
		_dash_full_charge_remaining = maxf(_dash_full_charge_remaining - delta, 0.0)
		if _dash_full_charge_remaining <= 0.0:
			_release_blob_dash()


func _release_blob_dash() -> void:
	if not _dash_path_is_clear():
		blob.velocity = Vector2.ZERO
		blob.collision_mask = 0
		return
	blob.dash_charging = false
	blob.dash_fully_charged = false
	blob.dash_direction = blob.dash_charge_direction.normalized()
	blob.current_dash_speed = player.get_dash_speed_for_charge(1.0)
	blob.current_dash_duration = player.get_dash_duration_for_charge(1.0)
	blob.dash_cooldown_duration = player.get_dash_cooldown_for_charge(1.0)
	blob.dash_cooldown_remaining = blob.dash_cooldown_duration
	blob.dash_active = true
	blob.dash_time_remaining = blob.current_dash_duration
	blob.dash_sequence += 1
	DashMechanics.set_dash_velocity(blob, blob.dash_direction, blob.current_dash_speed)
	blob.collision_mask = WALK_COLLISION_MASK


func _step_blob_dash(delta: float) -> void:
	var direction := blob.dash_direction.normalized()
	var dash_step := direction * blob.current_dash_speed * delta
	var path_start := blob.global_position + direction * (_collision_radius(blob, 26.0) + 4.0)
	if _player_blocks_dash_path(path_start, blob.global_position + dash_step):
		blob.dash_active = false
		blob.dash_charging = true
		blob.dash_fully_charged = true
		blob.dash_charge = 1.0
		blob.dash_cooldown_remaining = 0.0
		blob.dash_time_remaining = 0.0
		blob.velocity = Vector2.ZERO
		blob.collision_mask = 0
		_dash_target_index = 1 - _dash_target_index
		_set_charge_direction()
		_dash_charge_elapsed = player.max_dash_charge_time
		_dash_full_charge_remaining = 0.0
		return

	DashMechanics.set_dash_velocity(blob, direction, blob.current_dash_speed)
	blob.collision_mask = WALK_COLLISION_MASK
	blob.move_and_slide()
	blob.dash_time_remaining = DashMechanics.time_after_step(blob.dash_time_remaining, delta)
	if DashMechanics.should_end_after_step(blob, blob.dash_time_remaining):
		var hit_wall := blob.get_slide_collision_count() > 0
		blob.dash_active = false
		blob.velocity = DashMechanics.recovery_velocity(blob.velocity, hit_wall, 0.55, 0.55)
		blob.dash_time_remaining = 0.0
		_dash_target_index = 1 - _dash_target_index


func _dash_path_is_clear() -> bool:
	var direction := blob.dash_charge_direction.normalized()
	if direction.length_squared() <= 0.001:
		return false
	var dash_distance := player.get_dash_speed_for_charge(1.0) * player.get_dash_duration_for_charge(1.0)
	var start := blob.global_position
	var path_start := start + direction * (_collision_radius(blob, 26.0) + 4.0)
	var finish := start + direction * dash_distance
	if _player_blocks_dash_path(path_start, finish):
		return false
	var query := PhysicsRayQueryParameters2D.new()
	query.from = path_start
	query.to = finish
	query.collision_mask = WALK_COLLISION_MASK
	query.exclude = [blob.get_rid()]
	return blob.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _player_blocks_dash_path(start: Vector2, finish: Vector2) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var closest := Geometry2D.get_closest_point_to_segment(player.global_position, start, finish)
	var clear_radius := _collision_radius(blob, 26.0) + _collision_radius(player, 19.0) + 8.0
	return closest.distance_to(player.global_position) < clear_radius


func _update_player_dash_crossing() -> void:
	if player.dash_sequence != _player_dash_sequence:
		_player_dash_sequence = player.dash_sequence
		_player_dash_start_position = player.dash_origin_position
		_player_dash_start_axis = _axis_coordinate(_player_dash_start_position)
		_player_dash_charge = player.dash_charge
		_player_dash_direction_sign = int(signf(player.dash_direction.dot(current_zone.direction.normalized())))
		_player_dash_deadline = _behavior_time + player.current_dash_duration + 0.2
		_player_dash_crossed_current = false
		var aimed_at_current := player.dash_target_current == current_zone or current_zone.minimum_dash_charge_to_pass <= 0.0
		if aimed_at_current:
			_start_interaction_tracking()
		_player_dash_pending = (
			_player_dash_charge >= current_zone.minimum_dash_charge_to_pass
			and _player_dash_direction_sign != 0
			and aimed_at_current
			and _is_in_lane(_player_dash_start_position)
		)
	if not _player_dash_pending:
		return
	if _crossed_zone(
		_player_dash_start_axis,
		_axis_coordinate(player.global_position),
		_player_dash_direction_sign,
		_player_dash_start_position,
		player.global_position
	):
		_player_dash_crossed_current = true
	if _player_dash_crossed_current and not player.dash_active:
		_player_dash_pending = false
		_register_player_crossing(_player_dash_direction_sign)
		return
	if _behavior_time > _player_dash_deadline:
		_player_dash_pending = false
		_react_negative(0.55)


func _axis_coordinate(point: Vector2) -> float:
	return (point - current_zone.global_position).dot(current_zone.direction.normalized())


func _is_in_lane(point: Vector2) -> bool:
	var across := current_zone.direction.normalized().orthogonal()
	return absf((point - current_zone.global_position).dot(across)) <= current_zone.size.x * 0.5 + lane_margin


func _crossed_zone(start_axis: float, finish_axis: float, direction_sign: int, start_position: Vector2, finish_position: Vector2) -> bool:
	if direction_sign == 0 or not _is_in_lane(start_position) or not _is_in_lane(finish_position):
		return false
	# Accept a dash that starts against or within the current and exits its far edge.
	# Requiring the actual exit prevents a charged dash that only touches the band from counting.
	var exit_boundary := current_zone.size.y * 0.5 + exit_margin
	var started_before_exit := start_axis * direction_sign < exit_boundary
	var finished_past_exit := finish_axis * direction_sign >= exit_boundary
	return started_before_exit and finished_past_exit


func _register_player_crossing(direction_sign: int) -> void:
	if direction_sign == 0:
		return
	if direction_sign == _last_player_cross_direction:
		_react_negative(0.45)
		return
	_last_player_cross_direction = direction_sign
	_advance_progress(0.5)


func _on_player_dash_rejected(zone: AirCurrentZone) -> void:
	if zone == current_zone and not is_completed:
		_start_interaction_tracking()
		_react_negative(0.75, "!")


func _on_ping_wave(_wave: PingWave) -> void:
	if not is_completed and not blob.is_freed():
		_start_interaction_tracking()
		_react_negative(0.45)


func _show_interaction_mime() -> void:
	if player != null and _mime_streak != null:
		_mime_streak_remaining = 1.15
		_mime_streak_side = 1.0 if current_zone.to_local(player.global_position).y >= 0.0 else -1.0


func _draw_mime_streak() -> void:
	var progress := 1.0 - _mime_streak_remaining / 1.15
	var half_span := current_zone.size.y * 0.5 + 57.0
	var from := Vector2(0.0, _mime_streak_side * half_span)
	var to := -from
	var direction := (to - from).normalized()
	var head := from.lerp(to, smoothstep(0.0, 0.88, progress))
	var tail := head - direction * lerpf(8.0, 45.0, progress)
	var alpha := sin(PI * progress)
	_mime_streak.draw_line(tail, head, Color(0.73, 0.94, 1.0, alpha * 0.38), 9.0, true)
	_mime_streak.draw_line(tail, head, Color(1.0, 1.0, 1.0, alpha * 0.95), 3.0, true)
	_mime_streak.draw_line(head, head - direction * 13.0 + Vector2(8.0, 0.0), Color(1.0, 1.0, 1.0, alpha), 3.0, true)
	_mime_streak.draw_line(head, head - direction * 13.0 - Vector2(8.0, 0.0), Color(1.0, 1.0, 1.0, alpha), 3.0, true)
