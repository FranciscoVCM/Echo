class_name EchoFov
extends CanvasLayer
## Fog of war for the Echo world. World segments are filtered around the player, the
## visibility polygon is clipped to the screen, and light sources can reveal dark areas.

const MAX_POLYGON_POINTS := 384
const MAX_WORLD_BOUNDARY_POINTS := 256
const MAX_LIGHTS := 48
const FILTER_RADIUS := 760.0
const SHADER: Shader = preload("res://resources/echo_fog.gdshader")

@export var vision_radius := 240.0
@export var fog_opacity := 0.7
@export var fog_color := Color(0.025, 0.03, 0.04, 1.0)
@export var edge_softness := 120.0
@export var wall_edge_softness := 16.0
@export_range(0.0, 1.5, 0.05) var blur_strength := 0.7
## Blend that lets dark regions cover the visible exterior beyond the playable boundary.
var exterior_fog := 0.0

var target: Node2D
## Array of [Vector2 world_position, float radius, float strength].
var lights: Array = []
var _temporary_lights: Array[Dictionary] = []

var _rect: ColorRect
var _material: ShaderMaterial
var _all_segments: Array = []
var _segments: Array = []
var _raised_rock_polygons: Array[PackedVector2Array] = []
var _raised_rock_bounds: Array[Rect2] = []
var _world_boundary := PackedVector2Array()
var _filter_center := Vector2(INF, INF)
var _world_polygon := PackedVector2Array()
var _last_position := Vector2(INF, INF)
var _covered := Rect2()
var _tick := 0
var _last_reach := 0.0
var _last_canvas := Transform2D()
var _last_segment_count := -1


func _ready() -> void:
	layer = 1
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect.material = _material
	add_child(_rect)


func set_world_segments(segments: Array, raised_rock_polygons: Array = [], outer_boundaries: Array = []) -> void:
	_all_segments = segments
	_raised_rock_polygons.clear()
	_raised_rock_bounds.clear()
	for polygon in raised_rock_polygons:
		var rock: PackedVector2Array = polygon
		_raised_rock_polygons.append(rock)
		var bounds := Rect2()
		if not rock.is_empty():
			bounds = Rect2(rock[0], Vector2.ZERO)
			for point in rock:
				bounds = bounds.expand(point)
		_raised_rock_bounds.append(bounds)
	_world_boundary = PackedVector2Array()
	var largest_area := 0.0
	for boundary in outer_boundaries:
		var candidate: PackedVector2Array = boundary
		var area := absf(WorldGeometry.signed_area(candidate))
		if candidate.size() >= 3 and area > largest_area:
			_world_boundary = WorldGeometry.simplify(candidate, 4.0)
			largest_area = area
	var tolerance := 8.0
	while _world_boundary.size() > MAX_WORLD_BOUNDARY_POINTS and tolerance < 8192.0:
		_world_boundary = WorldGeometry.simplify(_world_boundary, tolerance)
		tolerance *= 1.5
	_filter_center = Vector2(INF, INF)
	_last_position = Vector2(INF, INF)


func add_temporary_light(position: Vector2, radius: float, strength: float, duration: float) -> void:
	if radius <= 0.0 or duration <= 0.0:
		return
	_temporary_lights.append({
		"position": position,
		"radius": radius,
		"strength": clampf(strength, 0.0, 1.0),
		"remaining": duration,
		"duration": duration,
	})


func _update_temporary_lights(delta: float) -> void:
	for index in range(_temporary_lights.size() - 1, -1, -1):
		var light: Dictionary = _temporary_lights[index]
		light["remaining"] = float(light["remaining"]) - delta
		if float(light["remaining"]) <= 0.0:
			_temporary_lights.remove_at(index)


func _active_lights() -> Array:
	var result := lights.duplicate()
	for light in _temporary_lights:
		var fade := clampf(float(light["remaining"]) / maxf(float(light["duration"]), 0.001), 0.0, 1.0)
		result.append([light["position"], light["radius"], float(light["strength"]) * fade])
	return result


func _physics_process(delta: float) -> void:
	_update_temporary_lights(delta)
	if target == null or not is_instance_valid(target):
		return
	if target.global_position.distance_to(_filter_center) > 160.0:
		_refilter()
	_update_visibility()
	_tick += 1
	if _tick % 3 == 0:
		_update_blob_visibility()


func _refilter() -> void:
	_filter_center = target.global_position
	var raw: Array = []
	var limit := FILTER_RADIUS + 180.0
	for segment in _all_segments:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var closest := Geometry2D.get_closest_point_to_segment(_filter_center, a, b)
		if closest.distance_to(_filter_center) <= limit:
			raw.append(segment)
	_segments = raw


func _update_visibility() -> void:
	var viewport := get_viewport()
	var viewport_size := viewport.get_visible_rect().size
	var canvas := viewport.get_canvas_transform()
	var inverse := canvas.affine_inverse()
	var view_min := inverse * Vector2.ZERO
	var view_max := inverse * viewport_size
	var target_position := target.global_position
	# The polygon is in world space: only recompute after real movement, or when the view
	# leaves the (padded) area it was computed for. Uploading it every frame is cheap.
	var view := Rect2(view_min, view_max - view_min)
	var movement_threshold := 14.0 if vision_radius > 760.0 else 2.0
	var unchanged := target_position.distance_squared_to(_last_position) < movement_threshold * movement_threshold and absf(_last_reach - vision_radius) < 4.0 and _all_segments.size() == _last_segment_count
	if not unchanged:
		_last_position = target_position
		_last_canvas = canvas
		_last_segment_count = _all_segments.size()
		_last_reach = vision_radius
		_recompute_polygon(target_position, view_min, view_max)
	_upload(canvas, viewport_size, target_position)


## Visibility polygon from physics raycasts (native code, ~1 ms), only as far as the
## player can see. Outside the polygon the fog is full anyway; lights are handled apart.
const RAY_COUNT := 384


func _recompute_polygon(origin: Vector2, view_min: Vector2, view_max: Vector2) -> void:
	_covered = Rect2(view_min - Vector2(120, 120), view_max - view_min + Vector2(240, 240))
	var space := target.get_world_2d().direct_space_state
	var reach := vision_radius + edge_softness * 0.5 + 40.0
	var query := PhysicsRayQueryParameters2D.new()
	# Use projected top contours; gameplay and Ping stay on the ground-plane layer.
	query.collision_mask = WorldGeometry.VISION_LAYER
	if target is CollisionObject2D:
		query.exclude = [(target as CollisionObject2D).get_rid()]
	var ray_count := 256 if vision_radius > 760.0 else RAY_COUNT
	var polygon := PackedVector2Array()
	polygon.resize(ray_count)
	query.from = origin
	var nearby_rock_indices := PackedInt32Array()
	for rock_index in range(_raised_rock_polygons.size()):
		var rock := _raised_rock_polygons[rock_index]
		if rock.size() < 3:
			continue
		var bounds := _raised_rock_bounds[rock_index]
		var closest := Vector2(
			clampf(origin.x, bounds.position.x, bounds.end.x),
			clampf(origin.y, bounds.position.y, bounds.end.y)
		)
		if origin.distance_to(closest) <= reach:
			nearby_rock_indices.append(rock_index)
	for index in range(ray_count):
		var end := origin + Vector2.RIGHT.rotated(TAU * index / ray_count) * reach
		query.to = end
		var hit := space.intersect_ray(query)
		var wall_point: Vector2 = hit["position"] if not hit.is_empty() else end
		var wall_distance := origin.distance_to(wall_point)
		var rock_exit := _first_rock_far_edge(origin, end, wall_distance, nearby_rock_indices)
		polygon[index] = origin + (end - origin).normalized() * rock_exit if rock_exit < wall_distance else wall_point
	_world_polygon = polygon


func _first_rock_far_edge(
	ray_start: Vector2,
	ray_end: Vector2,
	wall_distance: float,
	nearby_rock_indices: PackedInt32Array
) -> float:
	var nearest_exit := wall_distance
	var ray_bounds := Rect2(
		Vector2(minf(ray_start.x, ray_end.x), minf(ray_start.y, ray_end.y)),
		Vector2(absf(ray_end.x - ray_start.x), absf(ray_end.y - ray_start.y))
	).grow(1.0)
	for rock_index in nearby_rock_indices:
		if not ray_bounds.intersects(_raised_rock_bounds[rock_index], true):
			continue
		var rock := _raised_rock_polygons[rock_index]
		var distances: Array[float] = []
		for edge_index in range(rock.size()):
			var intersection: Variant = Geometry2D.segment_intersects_segment(
				ray_start, ray_end, rock[edge_index], rock[(edge_index + 1) % rock.size()]
			)
			if intersection == null:
				continue
			var distance := ray_start.distance_to(intersection as Vector2)
			if distance > 0.5 and distance < wall_distance + 0.001:
				var duplicate := false
				for existing in distances:
					if absf(existing - distance) < 1.5:
						duplicate = true
						break
				if not duplicate:
					distances.append(distance)
		distances.sort()
		if distances.size() >= 2 and distances[0] < nearest_exit and distances[1] < nearest_exit:
			nearest_exit = distances[1]
	return nearest_exit


func _upload(canvas: Transform2D, viewport_size: Vector2, origin: Vector2) -> void:
	var count := mini(_world_polygon.size(), MAX_POLYGON_POINTS)
	if count == 0:
		return
	var canvas_scale := canvas.basis_xform(Vector2(1.0, 0.0)).length()
	var visibility_radii := PackedFloat32Array()
	visibility_radii.resize(MAX_POLYGON_POINTS)
	for index in range(count):
		visibility_radii[index] = origin.distance_to(_world_polygon[index]) * canvas_scale
	for index in range(count, MAX_POLYGON_POINTS):
		visibility_radii[index] = visibility_radii[count - 1]
	_material.set_shader_parameter("visibility_radii", visibility_radii)
	_material.set_shader_parameter("point_count", count)
	var boundary_count := _world_boundary.size()
	var boundary_screen_points := PackedVector2Array()
	for index in range(boundary_count):
		boundary_screen_points.append((canvas * _world_boundary[index]) / viewport_size)
	while boundary_screen_points.size() < MAX_WORLD_BOUNDARY_POINTS:
		boundary_screen_points.append(boundary_screen_points[boundary_screen_points.size() - 1] if not boundary_screen_points.is_empty() else Vector2.ZERO)
	_material.set_shader_parameter("world_boundary_points", boundary_screen_points)
	_material.set_shader_parameter("world_boundary_count", boundary_count)
	_material.set_shader_parameter("player_uv", (canvas * origin) / viewport_size)
	_material.set_shader_parameter("viewport_size", viewport_size)
	_material.set_shader_parameter("vision_radius_pixels", vision_radius * canvas_scale)
	_material.set_shader_parameter("edge_softness", edge_softness * canvas_scale)
	_material.set_shader_parameter("wall_edge_softness", wall_edge_softness * canvas_scale)
	_material.set_shader_parameter("fog_color", fog_color)
	_material.set_shader_parameter("fog_opacity", fog_opacity)
	_material.set_shader_parameter("exterior_fog", exterior_fog)
	_material.set_shader_parameter("blur_strength", blur_strength)
	var light_data := PackedVector4Array()
	for light in _active_lights():
		if light_data.size() >= MAX_LIGHTS:
			break
		var screen: Vector2 = canvas * (light[0] as Vector2)
		var radius: float = float(light[1]) * canvas_scale
		if screen.x < -radius or screen.y < -radius or screen.x > viewport_size.x + radius or screen.y > viewport_size.y + radius:
			continue
		light_data.append(Vector4(screen.x, screen.y, radius, float(light[2])))
	var used := light_data.size()
	while light_data.size() < MAX_LIGHTS:
		light_data.append(Vector4.ZERO)
	_material.set_shader_parameter("lights", light_data)
	_material.set_shader_parameter("light_count", used)


func is_point_visible(point: Vector2) -> bool:
	if target == null:
		return false
	for light in _temporary_lights:
		if point.distance_to(light["position"]) <= float(light["radius"]) * 0.8:
			return true
	if target.global_position.distance_to(point) > vision_radius:
		for light in _active_lights():
			if point.distance_to(light[0]) <= float(light[1]) * 0.8:
				return true
		return false
	return _world_polygon.size() >= 3 and Geometry2D.is_point_in_polygon(point, _world_polygon)


func _update_blob_visibility() -> void:
	var candidates := get_tree().get_nodes_in_group("ping_blobs")
	candidates.append_array(get_tree().get_nodes_in_group("fov_culled_visuals"))
	for candidate in candidates:
		if candidate == target or not candidate is Node2D:
			continue
		var node := candidate as Node2D
		var test_position := node.global_position
		if node.has_method("get_fov_test_position_from"):
			test_position = node.call("get_fov_test_position_from", target.global_position)
		elif node.has_method("get_fov_test_position"):
			test_position = node.call("get_fov_test_position")
		var in_view := is_point_visible(test_position)
		if node.is_in_group("fov_culled_visuals"):
			in_view = in_view or _point_near_visibility_edge(test_position, 5.0)
		if node.has_method("set_fov_visible"):
			node.call("set_fov_visible", in_view)
		else:
			node.visible = in_view


func _point_near_visibility_edge(point: Vector2, tolerance: float) -> bool:
	if target == null or target.global_position.distance_to(point) > vision_radius:
		return false
	for index in range(_world_polygon.size()):
		var next_index := (index + 1) % _world_polygon.size()
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, _world_polygon[index], _world_polygon[next_index])) <= tolerance:
			return true
	return false


