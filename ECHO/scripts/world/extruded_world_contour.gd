class_name ExtrudedWorldContour
extends Node2D
## Draws a raised, outlined face along a world boundary without changing its collider.

@export_range(4.0, 32.0, 1.0) var extrusion_depth := 16.0
@export var face_color := Color(0.14, 0.16, 0.18, 1.0)
@export var outline_color := Color(0.55, 0.6, 0.65, 0.35)
@export_range(0.5, 4.0, 0.25) var outline_width := 3.0

var _top_path := PackedVector2Array()


func configure(world_path: PackedVector2Array, depth: float = 16.0) -> void:
	if world_path.size() < 2:
		return
	extrusion_depth = depth
	var min_x := world_path[0].x
	var max_x := world_path[0].x
	var base_y := world_path[0].y
	for point in world_path:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		base_y = maxf(base_y, point.y)

	# Anchor at the lower edge so the face sorts with the player's ground position.
	position = Vector2((min_x + max_x) * 0.5, base_y)
	_top_path.clear()
	for point in world_path:
		_top_path.append(point - position + Vector2.UP * extrusion_depth)
	queue_redraw()


func _draw() -> void:
	if _top_path.size() < 2:
		return
	var down := Vector2.DOWN * extrusion_depth
	for index in range(_top_path.size() - 1):
		var top_start := _top_path[index]
		var top_finish := _top_path[index + 1]
		var base_start := top_start + down
		var base_finish := top_finish + down
		draw_colored_polygon(
			PackedVector2Array([top_start, top_finish, base_finish, base_start]),
			face_color
		)
		draw_line(base_finish, base_start, outline_color, outline_width, true)
	draw_line(_top_path[0], _top_path[0] + down, outline_color, outline_width, true)
	draw_polyline(_top_path, outline_color, outline_width, true)
	draw_line(_top_path[_top_path.size() - 1], _top_path[_top_path.size() - 1] + down, outline_color, outline_width, true)
