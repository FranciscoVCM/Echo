extends Node2D
## Tiny world-space motes that drift in the wind above the fog and below Ping/UI.
## They grow with progress (set_progress): every blob helped adds motes, and they get a
## little bigger, brighter and more colourful (all the note colours at the end).

const CELL_SIZE := 156.0
const DOTS_PER_CELL := 2
## Motes per cell when every blob has been helped.
const MAX_DOTS_PER_CELL := 6
## The note colours, mixed in as progress grows.
const NOTE_DOT_COLORS: Array[Color] = [
	Color(0.94, 0.27, 0.27, 0.7), Color(1.0, 0.56, 0.16, 0.7), Color(0.98, 0.86, 0.22, 0.7),
	Color(0.32, 0.82, 0.36, 0.7), Color(0.22, 0.70, 0.96, 0.7), Color(0.36, 0.36, 0.92, 0.7),
	Color(0.74, 0.38, 0.93, 0.7),
]
const VIEW_MARGIN := 180.0
const DRIFT_DISTANCE := 18.0
const DOT_COLORS: Array[Color] = [
	Color(0.26, 0.56, 0.98, 0.62),
	Color(0.54, 0.38, 0.96, 0.58),
	Color(0.96, 0.34, 0.42, 0.58),
	Color(1.0, 0.64, 0.18, 0.62),
	Color(0.98, 0.84, 0.24, 0.60),
]

var _visible_dots: Array[Dictionary] = []
var _cached_cell_rect := Rect2i(999999, 999999, 0, 0)
var _time := 0.0
var _darkness := 0.0
## 0 = nothing helped yet, 1 = every blob helped. `_shown_progress` eases towards it.
var progress := 0.0
var _shown_progress := 0.0


func _ready() -> void:
	add_to_group("ambient_particles")


func set_darkness(amount: float) -> void:
	_darkness = clampf(amount, 0.0, 1.0)


func set_progress(amount: float) -> void:
	progress = clampf(amount, 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta
	_shown_progress = move_toward(_shown_progress, progress, delta * 0.25)
	_update_visible_cells()
	queue_redraw()


func _update_visible_cells() -> void:
	var view := _camera_view_rect().grow(VIEW_MARGIN)
	var min_cell := Vector2i(floori(view.position.x / CELL_SIZE), floori(view.position.y / CELL_SIZE))
	var max_cell := Vector2i(floori(view.end.x / CELL_SIZE), floori(view.end.y / CELL_SIZE))
	var next_rect := Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)
	if next_rect == _cached_cell_rect:
		return
	_cached_cell_rect = next_rect
	_visible_dots.clear()
	for cy in range(min_cell.y, max_cell.y + 1):
		for cx in range(min_cell.x, max_cell.x + 1):
			for index in range(MAX_DOTS_PER_CELL):
				_visible_dots.append(_make_dot(cx, cy, index))


func _camera_view_rect() -> Rect2:
	var viewport_size := get_viewport_rect().size
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return Rect2(Vector2.ZERO, viewport_size)
	var zoom := Vector2(maxf(camera.zoom.x, 0.001), maxf(camera.zoom.y, 0.001))
	var half_size := viewport_size * 0.5 / zoom
	var center := camera.get_screen_center_position()
	return Rect2(center - half_size, half_size * 2.0)


func _make_dot(cx: int, cy: int, index: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = _cell_seed(cx, cy, index)
	return {
		"base": Vector2(
			(float(cx) + rng.randf_range(0.12, 0.88)) * CELL_SIZE,
			(float(cy) + rng.randf_range(0.12, 0.88)) * CELL_SIZE
		),
		"phase": rng.randf() * TAU,
		"speed": rng.randf_range(0.55, 1.15),
		"radius": rng.randf_range(1.25, 2.35),
		"color": DOT_COLORS[rng.randi_range(0, DOT_COLORS.size() - 1)],
		"note_color": NOTE_DOT_COLORS[rng.randi_range(0, NOTE_DOT_COLORS.size() - 1)],
		"index": index,
		"colour_threshold": rng.randf(),
	}


func _cell_seed(cx: int, cy: int, index: int) -> int:
	var hash_value := (cx * 374761393) ^ (cy * 668265263) ^ (index * 2147483647)
	hash_value = (hash_value ^ (hash_value >> 13)) * 1274126177
	return hash_value ^ (hash_value >> 16)


func _draw() -> void:
	var wind := Vector2(1.0, 0.24).normalized()
	# How many motes per cell are out: the base ones always, more as blobs are helped.
	var shown_count := lerpf(float(DOTS_PER_CELL), float(MAX_DOTS_PER_CELL), _shown_progress)
	for dot in _visible_dots:
		var appear := clampf(shown_count - float(dot["index"]), 0.0, 1.0)
		if appear <= 0.0:
			continue
		var phase: float = dot["phase"]
		var speed: float = dot["speed"]
		var cycle := _time * speed + phase
		var sway := Vector2(cos(cycle), sin(cycle * 0.78 + phase * 0.35)) * DRIFT_DISTANCE
		var gust := wind * sin(_time * 0.32 + phase) * 7.0
		var radius: float = dot["radius"] * (1.0 + 0.06 * sin(cycle * 0.6)) * (1.0 + 0.35 * _shown_progress)
		var tint: Color = dot["color"]
		if float(dot["colour_threshold"]) < _shown_progress:
			tint = dot["note_color"]
		tint.a = minf(tint.a * (1.0 + 0.3 * _shown_progress), 0.95) * appear
		tint.a *= lerpf(1.0, 0.08, _darkness)
		draw_circle(dot["base"] + sway + gust, radius, tint)
