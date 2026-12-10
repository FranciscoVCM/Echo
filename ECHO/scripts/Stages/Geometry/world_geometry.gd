class_name WorldGeometry
extends Node2D

const EXTRUDED_OBSTACLE_SCRIPT: Script = preload("res://scripts/Stages/Geometry/extruded_world_obstacle.gd")
const EXTRUDED_CONTOUR_SCRIPT: Script = preload("res://scripts/Stages/Geometry/extruded_world_contour.gd")
## Builds the organic world from layout data. The physical contours remain at ground level;
## a separate vision-only layer follows the raised rock tops.

const GRID_CELL := 200.0
const ROCK_COLOR := Color(0.075, 0.085, 0.10)
const WATER_COLOR := Color(0.16, 0.30, 0.42)
const OBSTACLE_EXTRUSION_HEIGHT := 16.0
## Physics layer 5: vision-only top contours. Movement and Ping continue to use layer 2.
const VISION_LAYER := 16
## Physics layer 4 (value 8): water blocks walking, but not Ping or vision.
const WATER_LAYER := 8

var regions: Array = []  # Array of Dictionaries (see WorldLayout), plus "polygons"
var outer_loops: Array[PackedVector2Array] = []
var hole_loops: Array[PackedVector2Array] = []
var segments: Array = []  # [Vector2, Vector2]
var _grid: Dictionary = {}
var _rock_polygons: Array[PackedVector2Array] = []
var _body: StaticBody2D
var _outer_orientation := true
var pool_polygons: Array[PackedVector2Array] = []
## Y-sorted parent shared by actors and raised environment visuals.
var depth_sort_parent: Node2D
var _depth_obstacle_visuals: Array[Node2D] = []
var _depth_contour_visuals: Array[Node2D] = []
var _water_body: StaticBody2D
var _vision_body: StaticBody2D
func build(layout: Array) -> void:
	z_index = -10
	regions.clear()
	pool_polygons.clear()
	var floor_shapes: Array[PackedVector2Array] = []
	var obstacle_shapes: Array[PackedVector2Array] = []
	for region_definition in layout:
		var region: Dictionary = region_definition.duplicate()
		var polygons: Array[PackedVector2Array] = []
		for room in region.get("rooms", []):
			polygons.append(noisy_ellipse(room[0], room[1], room[2], room[3], room[4]))
		for corridor in region.get("corridors", []):
			for polygon in Geometry2D.offset_polyline(smooth_polyline(corridor[0]), corridor[1] * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				polygons.append(polygon)
		region["polygons"] = polygons
		floor_shapes.append_array(polygons)
		for rock in region.get("rocks", []):
			var rock_polygon := noisy_ellipse(rock[0], rock[1], rock[1], 0.18, rock[2], 16)
			obstacle_shapes.append(rock_polygon)
		for pool in region.get("pools", []):
			pool_polygons.append(noisy_ellipse(pool[0], pool[1], pool[2], 0.12, pool[3], 32))
		for ridge in region.get("ridges", []):
			for polygon in Geometry2D.offset_polyline(smooth_polyline(ridge[0]), ridge[1] * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				obstacle_shapes.append(polygon)
		regions.append(region)

	var floor_union := union_all(floor_shapes)
	outer_loops = floor_union[0]
	hole_loops = floor_union[1]
	var obstacle_union := union_all(obstacle_shapes)
	for obstacle in obstacle_union[0]:
		_subtract(obstacle)
	# Fewer segments = cheaper fog of war; 2.5 px of simplification is invisible.
	for index in range(outer_loops.size()):
		outer_loops[index] = simplify(outer_loops[index], 2.5)
	for index in range(hole_loops.size()):
		hole_loops[index] = simplify(hole_loops[index], 2.5)
	_rock_polygons.clear()
	_rock_polygons.append_array(hole_loops)
	_rebuild_segments()
	_build_collision()
	_build_vision_collision()
	_build_water()
	_rebuild_drawing()


func _build_water() -> void:
	if _water_body != null:
		_water_body.queue_free()
	_water_body = StaticBody2D.new()
	_water_body.name = "Water"
	_water_body.collision_layer = WATER_LAYER
	_water_body.collision_mask = 0
	add_child(_water_body)
	for pool in pool_polygons:
		var shape := CollisionPolygon2D.new()
		shape.polygon = pool
		_water_body.add_child(shape)


func is_in_water(point: Vector2, margin: float = 0.0) -> bool:
	for pool in pool_polygons:
		if Geometry2D.is_point_in_polygon(point, pool):
			return true
		if margin > 0.0:
			for index in range(pool.size()):
				if point.distance_to(Geometry2D.get_closest_point_to_segment(point, pool[index], pool[(index + 1) % pool.size()])) < margin:
					return true
	return false


# --- Polygon helpers ------------------------------------------------------------------

static func noisy_ellipse(center: Vector2, rx: float, ry: float, noise: float, seed_value: int, points: int = 40) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var p3 := rng.randf() * TAU
	var polygon := PackedVector2Array()
	for index in range(points):
		var angle := TAU * index / points
		var wobble := 1.0 + noise * (sin(angle * 3.0 + p1) * 0.5 + sin(angle * 5.0 + p2) * 0.3 + sin(angle * 7.0 + p3) * 0.2)
		polygon.append(center + Vector2(cos(angle) * rx, sin(angle) * ry) * wobble)
	return polygon


## Catmull-Rom subdivision so corridors and ridges curve instead of bending sharply.
static func smooth_polyline(points: Array, steps: int = 6) -> PackedVector2Array:
	var source := PackedVector2Array(points)
	if source.size() < 3:
		return source
	var result := PackedVector2Array()
	for index in range(source.size() - 1):
		var p0 := source[maxi(index - 1, 0)]
		var p1 := source[index]
		var p2 := source[index + 1]
		var p3 := source[mini(index + 2, source.size() - 1)]
		for step in range(steps):
			var t := float(step) / steps
			var t2 := t * t
			var t3 := t2 * t
			result.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	result.append(source[source.size() - 1])
	return result


## Ramer-Douglas-Peucker on a closed loop.
static func simplify(loop: PackedVector2Array, epsilon: float) -> PackedVector2Array:
	if loop.size() < 8:
		return loop
	# Split the loop at its two farthest-apart points and simplify both halves.
	var far_index := 0
	for index in range(loop.size()):
		if loop[index].distance_squared_to(loop[0]) > loop[far_index].distance_squared_to(loop[0]):
			far_index = index
	var first := loop.slice(0, far_index + 1)
	var second := loop.slice(far_index)
	second.append(loop[0])
	var result := _rdp(first, epsilon)
	var tail := _rdp(second, epsilon)
	result.resize(result.size() - 1)
	tail.resize(tail.size() - 1)
	result.append_array(tail)
	return result if result.size() >= 3 else loop


static func _rdp(points: PackedVector2Array, epsilon: float) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var start := points[0]
	var finish := points[points.size() - 1]
	var max_distance := 0.0
	var max_index := 0
	for index in range(1, points.size() - 1):
		var distance := points[index].distance_to(Geometry2D.get_closest_point_to_segment(points[index], start, finish))
		if distance > max_distance:
			max_distance = distance
			max_index = index
	if max_distance <= epsilon:
		return PackedVector2Array([start, finish])
	var left := _rdp(points.slice(0, max_index + 1), epsilon)
	var right := _rdp(points.slice(max_index), epsilon)
	left.resize(left.size() - 1)
	left.append_array(right)
	return left


static func signed_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for index in range(polygon.size()):
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


## Union of many polygons -> [outers, holes]. Holes later covered by other shapes are dropped.
func union_all(shapes: Array[PackedVector2Array]) -> Array:
	var outers: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for shape in shapes:
		if shape.size() < 3:
			continue
		var current := shape
		var keep: Array[PackedVector2Array] = []
		for outer in outers:
			if Geometry2D.intersect_polygons(outer, current).is_empty():
				keep.append(outer)
				continue
			var merged := Geometry2D.merge_polygons(outer, current)
			var largest_index := 0
			for index in range(merged.size()):
				if absf(signed_area(merged[index])) > absf(signed_area(merged[largest_index])):
					largest_index = index
			var orientation := signed_area(merged[largest_index]) > 0.0
			for index in range(merged.size()):
				if index == largest_index:
					continue
				if (signed_area(merged[index]) > 0.0) != orientation:
					holes.append(merged[index])
				else:
					keep.append(merged[index])
			current = merged[largest_index]
		keep.append(current)
		outers = keep
	# Drop holes that some shape fills (later shapes may cover an earlier ring's hole).
	var real_holes: Array[PackedVector2Array] = []
	for hole in holes:
		var center := _polygon_inner_point(hole)
		var covered := false
		for shape in shapes:
			if Geometry2D.is_point_in_polygon(center, shape):
				covered = true
				break
		if not covered:
			real_holes.append(hole)
	if not outers.is_empty():
		_outer_orientation = signed_area(outers[0]) > 0.0
	return [outers, real_holes]


func _subtract(obstacle: PackedVector2Array) -> void:
	var new_outers: Array[PackedVector2Array] = []
	for outer in outer_loops:
		if Geometry2D.intersect_polygons(outer, obstacle).is_empty():
			new_outers.append(outer)
			continue
		var clipped := Geometry2D.clip_polygons(outer, obstacle)
		var largest_index := 0
		for index in range(clipped.size()):
			if absf(signed_area(clipped[index])) > absf(signed_area(clipped[largest_index])):
				largest_index = index
		if clipped.is_empty():
			continue
		var orientation := signed_area(clipped[largest_index]) > 0.0
		for index in range(clipped.size()):
			if (signed_area(clipped[index]) > 0.0) == orientation:
				new_outers.append(clipped[index])
			else:
				hole_loops.append(clipped[index])
	outer_loops = new_outers


static func _polygon_inner_point(polygon: PackedVector2Array) -> Vector2:
	var center := Vector2.ZERO
	for point in polygon:
		center += point
	center /= maxf(polygon.size(), 1)
	if Geometry2D.is_point_in_polygon(center, polygon):
		return center
	# Concave: use a triangle centroid that lies inside.
	var triangles := Geometry2D.triangulate_polygon(polygon)
	if triangles.size() >= 3:
		return (polygon[triangles[0]] + polygon[triangles[1]] + polygon[triangles[2]]) / 3.0
	return center


# --- Collision / segments ---------------------------------------------------------------

func _all_loops() -> Array[PackedVector2Array]:
	var loops: Array[PackedVector2Array] = []
	loops.append_array(outer_loops)
	loops.append_array(hole_loops)
	return loops


func _rebuild_segments() -> void:
	segments.clear()
	_grid.clear()
	for loop in _all_loops():
		for index in range(loop.size()):
			_add_segment(loop[index], loop[(index + 1) % loop.size()])


func _add_segment(a: Vector2, b: Vector2) -> void:
	var segment_index := segments.size()
	segments.append([a, b])
	var min_cell := Vector2i(floori(minf(a.x, b.x) / GRID_CELL), floori(minf(a.y, b.y) / GRID_CELL))
	var max_cell := Vector2i(floori(maxf(a.x, b.x) / GRID_CELL), floori(maxf(a.y, b.y) / GRID_CELL))
	for x in range(min_cell.x, max_cell.x + 1):
		for y in range(min_cell.y, max_cell.y + 1):
			var key := Vector2i(x, y)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(segment_index)


func _build_collision() -> void:
	if _body != null:
		_body.queue_free()
	_body = StaticBody2D.new()
	_body.name = "WorldCollision"
	_body.collision_layer = 2
	_body.collision_mask = 0
	add_child(_body)
	for loop in _all_loops():
		_add_segment_polygon(_body, loop, Vector2.ZERO)


func _build_vision_collision() -> void:
	if _vision_body != null:
		_vision_body.queue_free()
	_vision_body = StaticBody2D.new()
	_vision_body.name = "WorldVisionGeometry"
	_vision_body.collision_layer = VISION_LAYER
	_vision_body.collision_mask = 0
	add_child(_vision_body)
	for loop in outer_loops:
		var orientation := signed_area(loop)
		var edge_offsets: Array[Vector2] = []
		for index in range(loop.size()):
			var point_a := loop[index]
			var point_b := loop[(index + 1) % loop.size()]
			var edge := point_b - point_a
			var outward := Vector2(edge.y, -edge.x) if orientation >= 0.0 else Vector2(-edge.y, edge.x)
			var offset := Vector2.UP * OBSTACLE_EXTRUSION_HEIGHT if outward.length_squared() > 0.001 and outward.normalized().y < -0.05 else Vector2.ZERO
			edge_offsets.append(offset)
		for index in range(loop.size()):
			var edge_start := loop[index]
			var edge_finish := loop[(index + 1) % loop.size()]
			var offset: Vector2 = edge_offsets[index]
			_add_vision_segment(edge_start + offset, edge_finish + offset)
			var next_offset: Vector2 = edge_offsets[(index + 1) % loop.size()]
			if offset != next_offset:
				_add_vision_segment(edge_finish + offset, edge_finish + next_offset)
	# Raised rock tops are handled as visible surfaces by EchoFov; rays stop at their far edge.


func _add_segment_polygon(body: StaticBody2D, polygon: PackedVector2Array, offset: Vector2) -> void:
	if polygon.size() < 3:
		return
	var shape := CollisionPolygon2D.new()
	shape.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	var projected := PackedVector2Array()
	for point in polygon:
		projected.append(point + offset)
	projected.append(projected[0])
	shape.polygon = projected
	body.add_child(shape)


func _add_vision_segment(point_a: Vector2, point_b: Vector2) -> void:
	var shape := CollisionShape2D.new()
	var segment := SegmentShape2D.new()
	segment.a = point_a
	segment.b = point_b
	shape.shape = segment
	_vision_body.add_child(shape)


## A solid obstacle added at runtime (PCG rocks, vassal pillars). Must lie inside the floor.
func add_dynamic_obstacle(polygon: PackedVector2Array) -> void:
	hole_loops.append(polygon)
	_rock_polygons.append(polygon)
	for index in range(polygon.size()):
		_add_segment(polygon[index], polygon[(index + 1) % polygon.size()])
	var shape := CollisionPolygon2D.new()
	shape.polygon = polygon
	_body.add_child(shape)
	_add_rock_chunks(polygon)


func get_vision_rock_polygons() -> Array[PackedVector2Array]:
	var projected: Array[PackedVector2Array] = []
	for polygon in _rock_polygons:
		var top := PackedVector2Array()
		for point in polygon:
			top.append(point + Vector2.UP * OBSTACLE_EXTRUSION_HEIGHT)
		projected.append(top)
	return projected


# --- Queries ----------------------------------------------------------------------------

func _segments_near(rect: Rect2) -> Dictionary:
	var found := {}
	var min_cell := Vector2i(floori(rect.position.x / GRID_CELL), floori(rect.position.y / GRID_CELL))
	var max_cell := Vector2i(floori(rect.end.x / GRID_CELL), floori(rect.end.y / GRID_CELL))
	for x in range(min_cell.x, max_cell.x + 1):
		for y in range(min_cell.y, max_cell.y + 1):
			for segment_index in _grid.get(Vector2i(x, y), []):
				found[segment_index] = true
	return found


func is_inside_floor(point: Vector2) -> bool:
	var inside := false
	for loop in outer_loops:
		if Geometry2D.is_point_in_polygon(point, loop):
			inside = true
			break
	if not inside:
		return false
	for loop in hole_loops:
		if Geometry2D.is_point_in_polygon(point, loop):
			return false
	return true


func distance_to_wall(point: Vector2, search: float = 300.0) -> float:
	var best := search
	for segment_index in _segments_near(Rect2(point - Vector2(search, search), Vector2(search, search) * 2.0)):
		var segment: Array = segments[segment_index]
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1])))
	return best


func is_walkable(point: Vector2, margin: float = 30.0) -> bool:
	return is_inside_floor(point) and distance_to_wall(point, margin + 1.0) > margin and not is_in_water(point, margin)


func has_line_of_sight(a: Vector2, b: Vector2, extra_polygons: Array = []) -> bool:
	var rect := Rect2(a, Vector2.ZERO).expand(b).grow(2.0)
	for segment_index in _segments_near(rect):
		var segment: Array = segments[segment_index]
		if Geometry2D.segment_intersects_segment(a, b, segment[0], segment[1]) != null:
			return false
	for polygon in extra_polygons:
		var poly: PackedVector2Array = polygon
		for index in range(poly.size()):
			if Geometry2D.segment_intersects_segment(a, b, poly[index], poly[(index + 1) % poly.size()]) != null:
				return false
	return true


func region_at(point: Vector2) -> String:
	for region in regions:
		for polygon in region["polygons"]:
			if Geometry2D.is_point_in_polygon(point, polygon):
				return region["name"]
	return ""


func set_floor_color(region_name: String, color: Color) -> void:
	for region in regions:
		if region["name"] == region_name:
			region["floor_color"] = color
	_rebuild_drawing()


func region_data(region_name: String) -> Dictionary:
	for region in regions:
		if region["name"] == region_name:
			return region
	return {}


# --- Drawing ---------------------------------------------------------------------------
# Drawn as many small canvas items (one per room, lake, rock and outline piece) instead of
# one giant one, so Godot can skip everything that is off screen.

class Chunk extends Node2D:
	var painter: Callable

	func _draw() -> void:
		painter.call(self)


var _chunks: Node2D


func _add_chunk(painter: Callable, above_grading: bool = false) -> Chunk:
	var chunk := Chunk.new()
	chunk.painter = painter
	_chunks.add_child(chunk)
	if above_grading:
		# Gameplay information (water) keeps its colour: drawn above the CMYK pass (z -2),
		# below the creatures (z 0).
		chunk.z_as_relative = false
		chunk.z_index = -1
	return chunk


func _rebuild_drawing() -> void:
	_clear_depth_obstacle_visuals()
	if _chunks != null:
		_chunks.queue_free()
	_chunks = Node2D.new()
	_chunks.name = "Drawing"
	add_child(_chunks)
	for region in regions:
		var floor_color: Color = region.get("floor_color", Color(0.3, 0.3, 0.3))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(region["name"])
		for polygon in region["polygons"]:
			var speckles: Array = []
			var bounds := Rect2(polygon[0], Vector2.ZERO)
			for point in polygon:
				bounds = bounds.expand(point)
			for index in range(int(bounds.get_area() / 15000.0)):
				var at := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
				if Geometry2D.is_point_in_polygon(at, polygon):
					var shade := floor_color.darkened(rng.randf_range(0.08, 0.22)) if rng.randf() < 0.7 else floor_color.lightened(rng.randf_range(0.05, 0.12))
					speckles.append([at, rng.randf_range(3.0, 11.0), shade])
			_add_chunk(func(canvas: CanvasItem) -> void:
				canvas.draw_colored_polygon(polygon, floor_color)
				for speckle in speckles:
					canvas.draw_circle(speckle[0], speckle[1], speckle[2]))
	for pool in pool_polygons:
		_add_chunk(_paint_pool.bind(pool), true)
	for polygon in _rock_polygons:
		_add_rock_chunks(polygon)
	for loop in outer_loops:
		_add_rim_chunks(loop)
		_add_world_contour_extrusions(loop)


func _add_rock_chunks(polygon: PackedVector2Array) -> void:
	if polygon.size() < 3:
		return
	if polygon.size() >= 3 and depth_sort_parent != null:
		var visual := EXTRUDED_OBSTACLE_SCRIPT.new() as Node2D
		visual.set("extrusion_height", OBSTACLE_EXTRUSION_HEIGHT)
		visual.call("configure", polygon)
		visual.add_to_group("fov_culled_visuals")
		depth_sort_parent.add_child(visual)
		_depth_obstacle_visuals.append(visual)
	elif polygon.size() >= 3:
		_add_chunk(func(canvas: CanvasItem) -> void: canvas.draw_colored_polygon(polygon, ROCK_COLOR))
		_add_rim_chunks(polygon)


func _add_world_contour_extrusions(loop: PackedVector2Array) -> void:
	if depth_sort_parent == null or loop.size() < 3:
		return
	var orientation := signed_area(loop)
	var path := PackedVector2Array()
	for index in range(loop.size()):
		var point_a := loop[index]
		var point_b := loop[(index + 1) % loop.size()]
		var edge := point_b - point_a
		var outward := Vector2(edge.y, -edge.x) if orientation >= 0.0 else Vector2(-edge.y, edge.x)
		if outward.length_squared() > 0.001 and outward.normalized().y < -0.05:
			if path.is_empty():
				path.append(point_a)
			elif path[path.size() - 1].distance_to(point_a) > 0.1:
				_add_contour_visual(path)
				path = PackedVector2Array([point_a])
			path.append(point_b)
		elif not path.is_empty():
			_add_contour_visual(path)
			path = PackedVector2Array()
	if not path.is_empty():
		_add_contour_visual(path)


func _add_contour_visual(path: PackedVector2Array) -> void:
	if path.size() < 2:
		return
	var visual := EXTRUDED_CONTOUR_SCRIPT.new() as Node2D
	visual.call("configure", path, OBSTACLE_EXTRUSION_HEIGHT)
	depth_sort_parent.add_child(visual)
	_depth_contour_visuals.append(visual)


func _clear_depth_obstacle_visuals() -> void:
	for visual in _depth_obstacle_visuals + _depth_contour_visuals:
		if is_instance_valid(visual):
			visual.queue_free()
	_depth_obstacle_visuals.clear()
	_depth_contour_visuals.clear()


func _add_rim_chunks(loop: PackedVector2Array) -> void:
	var piece := PackedVector2Array()
	for index in range(loop.size() + 1):
		piece.append(loop[index % loop.size()])
		if piece.size() >= 40 or index == loop.size():
			var segment := piece.duplicate()
			_add_chunk(func(canvas: CanvasItem) -> void: canvas.draw_polyline(segment, Color(0.55, 0.6, 0.65, 0.35), 3.0, true))
			piece = PackedVector2Array([loop[index % loop.size()]])


func _paint_pool(canvas: CanvasItem, pool: PackedVector2Array) -> void:
	canvas.draw_colored_polygon(pool, WATER_COLOR)
	var shore := pool.duplicate()
	shore.append(pool[0])
	canvas.draw_polyline(shore, WATER_COLOR.lightened(0.35), 3.0, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pool[0].x * 7.0 + pool[0].y)
	var center := Vector2.ZERO
	for point in pool:
		center += point
	center /= pool.size()
	for index in range(10):
		var at := center + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)) * (pool[0] - center).length()
		if Geometry2D.is_point_in_polygon(at, pool):
			canvas.draw_arc(at, rng.randf_range(10.0, 26.0), PI * 1.15, PI * 1.85, 10, Color(1, 1, 1, 0.25), 2.0, true)
