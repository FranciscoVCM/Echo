class_name ExtrudedWorldObstacle
extends Node2D
## Visual-only raised face for a world obstacle; collision stays in WorldGeometry.

@export_range(4.0, 32.0, 1.0) var extrusion_height := 16.0
@export var top_color := Color(0.16, 0.18, 0.20, 1.0)
@export var side_color := Color(0.055, 0.065, 0.075, 1.0)
@export var footprint_shadow_color := Color(0.025, 0.035, 0.045, 0.2)
@export var outline_color := Color(0.55, 0.6, 0.65, 0.35)
@export_range(0.5, 4.0, 0.25) var outline_width := 3.0
@export_range(0.05, 1.0, 0.05) var fov_fade_duration := 0.24

var _footprint := PackedVector2Array()
var _fov_visibility_initialized := false
var _fov_target_visible := true
var _fov_tween: Tween


func configure(world_polygon: PackedVector2Array) -> void:
	if world_polygon.size() < 3:
		return
	var bounds := Rect2(world_polygon[0], Vector2.ZERO)
	for point in world_polygon:
		bounds = bounds.expand(point)

	# Anchor the visual at the collider's southern edge for Y sorting.
	position = Vector2(bounds.get_center().x, bounds.end.y)
	_footprint.clear()
	for point in world_polygon:
		_footprint.append(point - position)
	queue_redraw()


func get_fov_test_position_from(observer_position: Vector2) -> Vector2:
	# Test the rock's nearest raised edge, not its center. The center is inside the
	# obstacle's own occlusion polygon and therefore always appears to be in shadow.
	var nearest_point := to_global(_footprint[0] + Vector2.UP * extrusion_height)
	var nearest_distance := observer_position.distance_squared_to(nearest_point)
	for index in range(_footprint.size()):
		var next_index := (index + 1) % _footprint.size()
		var edge_start := to_global(_footprint[index] + Vector2.UP * extrusion_height)
		var edge_end := to_global(_footprint[next_index] + Vector2.UP * extrusion_height)
		var candidate := Geometry2D.get_closest_point_to_segment(observer_position, edge_start, edge_end)
		var distance := observer_position.distance_squared_to(candidate)
		if distance < nearest_distance:
			nearest_point = candidate
			nearest_distance = distance
	return nearest_point


func set_fov_visible(is_in_view: bool) -> void:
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
	if _footprint.size() < 3:
		return

	var area := _signed_area(_footprint)
	draw_colored_polygon(_footprint, footprint_shadow_color)
	var top_face := PackedVector2Array()
	for point in _footprint:
		top_face.append(point + Vector2.UP * extrusion_height)

	# Connect only the south-facing edges, leaving the other edges as the top plane.
	for index in range(_footprint.size()):
		var next_index := (index + 1) % _footprint.size()
		var base_a := _footprint[index]
		var base_b := _footprint[next_index]
		var edge := base_b - base_a
		var outward := Vector2(edge.y, -edge.x) if area >= 0.0 else Vector2(-edge.y, edge.x)
		if outward.length_squared() <= 0.001 or outward.normalized().y <= 0.05:
			continue
		draw_colored_polygon(
			PackedVector2Array([top_face[index], top_face[next_index], base_b, base_a]),
			side_color
		)
		draw_line(top_face[index], base_a, outline_color, outline_width, true)
		draw_line(top_face[next_index], base_b, outline_color, outline_width, true)
		draw_line(base_a, base_b, outline_color, outline_width, true)

	draw_colored_polygon(top_face, top_color)
	var outline := top_face.duplicate()
	outline.append(top_face[0])
	draw_polyline(outline, outline_color, outline_width, true)


func _signed_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for index in range(polygon.size()):
		var next_index := (index + 1) % polygon.size()
		area += polygon[index].x * polygon[next_index].y
		area -= polygon[next_index].x * polygon[index].y
	return area * 0.5
