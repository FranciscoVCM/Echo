class_name PingWave
extends Node2D
## Radial pulse whose wavefront stops at the first collider along each direction.

const RAY_COUNT := 360
const SHORT_ECHO_RAY_COUNT := 180
const SHORT_ECHO_RANGE := 350.0
const FADE_DURATION := 0.24
## Hard stop for one response cascade. Each emitter can relay at most once in a chain.
const MAX_RELAY_HOPS := 32

## The origin drives global reaction and anti-chain rules; it is separate from the visual/audio echo flag.
enum Origin { PLAYER, BLOB, WORLD_OBJECT }
@export_category("Wave Appearance")
@export_range(0.0, 6.0, 0.25) var visual_irregularity := 2.2
@export_range(4.0, 40.0, 1.0) var visual_tail_distance := 16.0
@export_range(0.2, 1.5, 0.1) var wall_contact_duration := 1.0
@export_range(0.0, 1.0, 0.01) var wall_contact_glow := 0.65
@export_range(0.0, 32.0, 1.0) var wall_contact_spread := 20.0

var _source: CollisionObject2D
var _max_range := 600.0
var _travel_duration := 1.5
var _wave_color := Color.WHITE
var _is_echo := false
var _origin_kind := Origin.WORLD_OBJECT
var _can_trigger_blob_replies := false
var _relay_chain_id := 0
var _relay_hop_count := 0
var _relay_source_ids := PackedInt64Array()
var _charge := 1.0
var _tone_index := 0
var _frequency := 130.8128
## All scale degrees carried by this wave (one for a single note, several for a chord).
var _tone_indices := PackedInt32Array()
var _tone_colors: Array[Color] = []
@export_flags_2d_physics var collision_mask := 2
@export var receiver_group := "ping_blobs"
var _radius := 0.0
var _travel_elapsed := 0.0
var _fade := 1.0
var _travel_intensity := 1.0
var _ray_count := RAY_COUNT
var _ray_distances := PackedFloat32Array()
var _ray_angles := PackedFloat32Array()
var _ray_directions := PackedVector2Array()
var _wall_contact_remaining := PackedFloat32Array()
var _wall_contact_seen := PackedByteArray()
var _wall_hit_positions := PackedVector2Array()
var _wall_hit_normals := PackedVector2Array()
var _wall_hit_indices: Array[int] = []
var _wall_contact_active_indices: Array[int] = []
var _wall_glow_points := PackedVector2Array()
var _wall_glow_colors := PackedColorArray()
var _wall_glow_inner_colors := PackedColorArray()
var _wavefront := PackedVector2Array()
var _tail := PackedVector2Array()
var _chord_trail := PackedVector2Array()
var _receiver_targets: Array[Node2D] = []
var _receiver_distances: Array[float] = []
var _notified_targets: Dictionary = {}
var _range_finished := false
var _fade_remaining := FADE_DURATION
var _stop_radius := INF


func _ready() -> void:
	add_to_group("active_ping_waves")
	_select_ray_count()
	_initialize_ray_geometry()


func configure(
	source: CollisionObject2D,
	max_range: float,
	travel_duration: float,
	wave_color: Color,
	echo_ping: bool,
	charge: float = 1.0,
	tone_index: int = 0,
	frequency: float = 130.8128,
	origin_kind: int = Origin.WORLD_OBJECT,
	world_ping_triggers_blob_replies: bool = false,
	relay_chain_id: int = 0,
	relay_hop_count: int = 0,
	relay_source_ids: PackedInt64Array = PackedInt64Array()
) -> void:
	_source = source
	_max_range = max_range
	_travel_duration = travel_duration
	_wave_color = wave_color
	_is_echo = echo_ping
	_origin_kind = origin_kind
	_relay_chain_id = relay_chain_id if relay_chain_id > 0 else get_instance_id()
	_relay_hop_count = maxi(relay_hop_count, 0)
	_relay_source_ids = relay_source_ids.duplicate()
	var relay_has_capacity := _relay_hop_count < MAX_RELAY_HOPS
	var is_inherited_chain := relay_chain_id > 0
	_can_trigger_blob_replies = relay_has_capacity and (
		origin_kind == Origin.PLAYER
		or origin_kind == Origin.BLOB
		or (origin_kind == Origin.WORLD_OBJECT and (world_ping_triggers_blob_replies or is_inherited_chain))
	)
	_charge = charge
	_tone_index = tone_index
	_frequency = frequency
	_tone_indices = PackedInt32Array([tone_index])
	_tone_colors = [wave_color]
	if is_node_ready():
		_select_ray_count()
		_initialize_ray_geometry()


## Optional: make this wave carry a chord. The first degree should be the selected tone.
func set_tones(tone_indices: PackedInt32Array, tone_colors: Array) -> void:
	_tone_indices = tone_indices.duplicate()
	_tone_colors.clear()
	for color in tone_colors:
		_tone_colors.append(color)
	_ensure_draw_buffers()


func get_tone_indices() -> PackedInt32Array:
	return _tone_indices


## True when any tone of the wave has this pitch class (C4 and C5 both count as C).
func carries_pitch_class(pitch_class: int) -> bool:
	for degree in _tone_indices:
		if posmod(degree, 7) == posmod(pitch_class, 7):
			return true
	return false


func get_origin_kind() -> Origin:
	return _origin_kind


func can_trigger_blob_replies() -> bool:
	return _can_trigger_blob_replies


func is_propagating() -> bool:
	return not _range_finished


func travel_radius() -> float:
	return _radius


## Model the next advance so a moving barrier can cap the radius before receivers are notified.
func travel_radius_after(delta: float) -> float:
	if _range_finished:
		return _radius
	return minf(_max_range * _eased_progress(_travel_elapsed + delta), _stop_radius)


## End propagation at this radius and fade normally. A stop cannot undo travel or extend range.
func stop_at_radius(at_radius: float) -> void:
	if not _range_finished:
		_stop_radius = minf(_stop_radius, clampf(at_radius, _radius, _max_range))


func _eased_progress(elapsed: float) -> float:
	var progress := clampf(elapsed / _travel_duration, 0.0, 1.0)
	return 1.0 - pow(1.0 - progress, 2.2)


func get_charge() -> float:
	return _charge


func get_source() -> CollisionObject2D:
	return _source


func get_relay_chain_id() -> int:
	return _relay_chain_id


func get_relay_hop_count() -> int:
	return _relay_hop_count


func get_relay_source_ids() -> PackedInt64Array:
	return _relay_source_ids.duplicate()


func has_relay_source(source_id: int) -> bool:
	return _relay_source_ids.has(source_id)


func _select_ray_count() -> void:
	_ray_count = SHORT_ECHO_RAY_COUNT if _is_echo and _max_range <= SHORT_ECHO_RANGE else RAY_COUNT


func _initialize_ray_geometry() -> void:
	_ray_angles.resize(_ray_count)
	_ray_directions.resize(_ray_count)
	for index in range(_ray_count):
		var angle := TAU * float(index) / float(_ray_count)
		_ray_angles[index] = angle
		_ray_directions[index] = Vector2(cos(angle), sin(angle))
	_ensure_draw_buffers()


func _ensure_draw_buffers() -> void:
	_wavefront.resize(_ray_count + 1)
	_tail.resize(_ray_count + 1)
	if _tone_colors.size() > 1:
		_chord_trail.resize(_ray_count + 1)
	else:
		_chord_trail.clear()


func _physics_process(delta: float) -> void:
	if _ray_distances.is_empty():
		_cache_ray_paths()
		_cache_receivers()

	if not _range_finished:
		_travel_elapsed += delta
		var eased_progress := _eased_progress(_travel_elapsed)
		_radius = minf(_max_range * eased_progress, _stop_radius)
		_travel_intensity = lerpf(1.0, 0.22, eased_progress)
		_notify_reached_targets()
		if _travel_elapsed >= _travel_duration or _radius >= _stop_radius:
			_range_finished = true
	else:
		_fade_remaining -= delta
		_fade = clampf(_fade_remaining / FADE_DURATION, 0.0, 1.0)
		if _fade_remaining <= 0.0 and _wall_contact_active_indices.is_empty():
			queue_free()
	_update_wall_reactions(delta)
	queue_redraw()


func _cache_ray_paths() -> void:
	var space_state := get_world_2d().direct_space_state
	_ray_distances.resize(_ray_count)
	_wall_contact_remaining.resize(_ray_count)
	_wall_contact_seen.resize(_ray_count)
	_wall_hit_positions.resize(_ray_count)
	_wall_hit_normals.resize(_ray_count)
	var query := PhysicsRayQueryParameters2D.new()
	query.from = global_position
	query.collision_mask = collision_mask
	query.collide_with_areas = true
	if _source != null and is_instance_valid(_source):
		query.exclude = [_source.get_rid()]

	for index in range(_ray_count):
		query.to = global_position + _ray_directions[index] * _max_range
		var result := space_state.intersect_ray(query)
		var travel_distance := _max_range
		if not result.is_empty():
			var hit_position: Vector2 = result["position"]
			var hit_normal: Vector2 = result["normal"]
			travel_distance = global_position.distance_to(hit_position)
			_wall_hit_positions[index] = to_local(hit_position)
			_wall_hit_normals[index] = hit_normal.normalized() if hit_normal.length_squared() > 0.001 else _ray_directions[index]
		else:
			_wall_hit_positions[index] = _ray_directions[index] * _max_range
			_wall_hit_normals[index] = _ray_directions[index]
		_ray_distances[index] = travel_distance
		_wall_contact_remaining[index] = 0.0
		_wall_contact_seen[index] = 0
		if travel_distance < _max_range - 1.0:
			_wall_hit_indices.append(index)


func _update_wall_reactions(delta: float) -> void:
	for active_cursor in range(_wall_contact_active_indices.size() - 1, -1, -1):
		var index := _wall_contact_active_indices[active_cursor]
		_wall_contact_remaining[index] = maxf(_wall_contact_remaining[index] - delta, 0.0)
		if _wall_contact_remaining[index] > 0.0:
			continue
		_wall_contact_active_indices[active_cursor] = _wall_contact_active_indices.back()
		_wall_contact_active_indices.pop_back()

	for index in _wall_hit_indices:
		if _wall_contact_seen[index] != 0 or _radius < _ray_distances[index]:
			continue
		_wall_contact_seen[index] = 1
		_wall_contact_remaining[index] = wall_contact_duration
		_wall_contact_active_indices.append(index)


func _cache_receivers() -> void:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.new()
	query.from = global_position
	query.collision_mask = collision_mask
	if _source != null and is_instance_valid(_source):
		query.exclude = [_source.get_rid()]

	var target_group := receiver_group if _origin_kind == Origin.PLAYER else "ping_blob_receivers"
	for candidate in get_tree().get_nodes_in_group(target_group):
		if not candidate is Node2D or not candidate.has_method("receive_ping"):
			continue
		var receiver := candidate as Node2D
		if receiver == _source:
			continue
		var offset := receiver.global_position - global_position
		var center_distance := offset.length()
		if center_distance <= 0.001:
			continue

		var receiver_radius := _receiver_radius(receiver)
		var direction := offset / center_distance
		var hit_distance := maxf(center_distance - receiver_radius, 0.0)
		if hit_distance > _max_range:
			continue
		query.to = global_position + direction * hit_distance
		var wall_hit := space_state.intersect_ray(query)
		if not wall_hit.is_empty() and global_position.distance_to(wall_hit["position"]) < hit_distance - 1.0:
			continue

		_receiver_targets.append(receiver)
		_receiver_distances.append(hit_distance)


func _receiver_radius(receiver: Node2D) -> float:
	if receiver.has_method("get_ping_collision_radius"):
		return float(receiver.call("get_ping_collision_radius"))
	for node in receiver.find_children("*", "CollisionShape2D", true, false):
		var collision_shape := node as CollisionShape2D
		if collision_shape.disabled or collision_shape.shape == null:
			continue
		var shape_scale := maxf(absf(collision_shape.global_scale.x), absf(collision_shape.global_scale.y))
		if collision_shape.shape is CircleShape2D:
			return (collision_shape.shape as CircleShape2D).radius * shape_scale
		return collision_shape.shape.get_rect().size.length() * 0.5 * shape_scale
	return 0.0


func _notify_reached_targets() -> void:
	for index in range(_receiver_targets.size()):
		var target := _receiver_targets[index]
		if not is_instance_valid(target):
			continue
		var target_id := target.get_instance_id()
		if _notified_targets.has(target_id) or _radius < _receiver_distances[index]:
			continue
		_notified_targets[target_id] = true
		if target.has_method("receive_ping_wave"):
			# Newer receivers read everything (including chord tones) from the wave itself.
			target.call("receive_ping_wave", self)
		elif target.has_method("receive_ping_details"):
			target.call(
				"receive_ping_details", global_position, _is_echo, _charge, _tone_index,
				_frequency, get_instance_id(), _origin_kind, _can_trigger_blob_replies,
				_relay_chain_id, _relay_hop_count, _relay_source_ids
			)
		else:
			target.call("receive_ping", global_position, _is_echo)


func _draw_wall_reactions(intensity: float) -> void:
	if _wall_contact_active_indices.is_empty():
		return
	var segment_count := _wall_contact_active_indices.size()
	var point_count := segment_count * 2
	_wall_glow_points.resize(point_count)
	_wall_glow_colors.resize(segment_count)
	_wall_glow_inner_colors.resize(segment_count)
	for active_cursor in range(_wall_contact_active_indices.size()):
		var ray_index := _wall_contact_active_indices[active_cursor]
		var point := _wall_hit_positions[ray_index]
		var fade := _wall_contact_remaining[ray_index] / maxf(wall_contact_duration, 0.001)
		var spread := wall_contact_spread * (1.0 - fade)
		var tangent := _wall_hit_normals[ray_index].orthogonal() * (4.0 + spread)
		var alpha := wall_contact_glow * fade * intensity
		_wall_glow_points[active_cursor * 2] = point - tangent
		_wall_glow_points[active_cursor * 2 + 1] = point + tangent
		_wall_glow_colors[active_cursor] = Color(_wave_color, alpha * 0.7)
		_wall_glow_inner_colors[active_cursor] = Color(_wave_color, alpha * 0.385)
	draw_multiline_colors(_wall_glow_points, _wall_glow_colors, 5.0, true)
	draw_multiline_colors(_wall_glow_points, _wall_glow_inner_colors, 1.3, true)


func _draw() -> void:
	if _radius <= 0.0 or _ray_distances.is_empty():
		return
	var intensity := _travel_intensity * _fade
	var wall_intensity := lerpf(0.65, 1.0, clampf(_charge, 0.0, 1.0))
	_draw_wall_reactions(wall_intensity)
	var note_ratio := clampf(float(_tone_index) / 7.0, 0.0, 1.0)
	var amplitude := visual_irregularity * lerpf(1.0, 0.52, note_ratio)
	var tail_radius := maxf(_radius - visual_tail_distance, 0.0)
	var frequency := lerpf(2.4, 5.0, note_ratio)
	var phase_three := _travel_elapsed * frequency
	var phase_five := -_travel_elapsed * 2.1

	for index in range(_ray_count + 1):
		var ray_index := index % _ray_count
		var angle := _ray_angles[ray_index]
		var ripple := sin(angle * 3.0 + phase_three) * amplitude
		ripple += sin(angle * 5.0 + phase_five) * amplitude * 0.28
		var direction := _ray_directions[ray_index]
		var ray_distance := _ray_distances[ray_index]
		var visible_tail := minf(maxf(tail_radius + ripple * 0.65, 0.0), ray_distance)
		var visible_front := minf(minf(maxf(_radius + ripple, 0.0), ray_distance), _stop_radius)
		_tail[index] = direction * visible_tail
		_wavefront[index] = direction * visible_front

	if _radius > visual_tail_distance:
		draw_polyline(_tail, Color(_wave_color, 0.045 * intensity), 8.0, true)
		draw_polyline(_tail, Color(_wave_color, 0.12 * intensity), 1.6, true)
	draw_polyline(_wavefront, Color(_wave_color, 0.2 * intensity), 9.0, true)
	draw_polyline(_wavefront, Color(_wave_color, 0.96 * intensity), 2.6, true)

	if _tone_colors.size() > 1:
		for index in range(_ray_count + 1):
			var ray_index := index % _ray_count
			var visible_radius := minf(maxf(_radius - 7.0, 0.0), _ray_distances[ray_index])
			_chord_trail[index] = _ray_directions[ray_index] * visible_radius
		draw_polyline(_chord_trail, Color(_tone_colors[1], 0.75 * intensity), 2.0, true)






