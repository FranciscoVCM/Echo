class_name WorldBloom
extends Node
## How much colour the world gets back at the end, and how it shows.
##
## The tier comes from the share of ALL small blobs helped in the whole game (the Clearing
## included): 1 = under 25%, 2 = 25-50%, 3 = 50-80%, 4 = 80% or more.
## A tier sets: flower patches (ColorBloom), the colour grading, the floor tint of every region
## (the Spring and the Clearing change the most: they had almost no colour before), drifting
## colour motes over each region, and how far the player sees.
## K's burst plays the tier once (a moderate zoom-out from tier 2 up, via CameraReveal).
## After the ending, helping more blobs can reach the next tier: a small burst and a message.
## Moved out of game_world.gd (bloom_level, _bloom_strength, _play_color_animation, _raise_bloom).

const THRESHOLDS: Array[float] = [0.25, 0.5, 0.8]
## Rainbow wash of the grading pass per tier (index = tier 0..4).
const STRENGTH := [0.0, 0.1, 0.38, 0.6, 0.85]
const SATURATION_BOOST := [0.0, 0.02, 0.05, 0.09, 0.13]
const VISION := [605.0, 560.0, 620.0, 690.0, 760.0]
## How far each region's floor moves towards its colourful version.
const FLOOR_TINT := [0.0, 0.3, 0.6, 0.85, 1.0]
const COLORFUL_FLOORS := {
	"hub": Color(0.20, 0.36, 0.48),
	"clearing": Color(0.24, 0.48, 0.36),
}
## Colour motes drifting over each region (CPUParticles2D amounts).
const MOTES := {
	"hub": [0, 24, 60, 100, 150],
	"clearing": [0, 18, 46, 80, 120],
	"area": [0, 0, 36, 70, 110],
}
## CameraReveal zoom for the burst per tier (1.0 = none).
const BURST_ZOOM := [1.0, 1.0, 0.72, 0.62, 0.54]
const BURST_HOLD := [0.0, 0.0, 1.6, 2.1, 2.6]
const RAISE_MESSAGES := {
	2: "Colour is seeping back into the world.",
	3: "The world blooms brighter.",
	4: "Every corner of the world is in full colour now.",
}

## DEBUG: forces a tier regardless of the blobs helped (-1 = real).
var override := -1
var _world: Node
var _game: Node
var _base_floors: Dictionary = {}
var _motes: Dictionary = {}
var _k_mark: Node2D


func setup(world: Node) -> void:
	_world = world
	_game = world.get_node("/root/Game")
	name = "WorldBloom"


## The colourless floors, remembered before any tint (call before geometry.build).
func remember_floors(layout: Array) -> void:
	for region in layout:
		_base_floors[region["name"]] = region["floor_color"]


func tier() -> int:
	if override > 0:
		return override
	var totals: Vector2i = _world.blob_totals()
	if totals.y == 0:
		return 1
	var ratio := float(totals.x) / totals.y
	var level := 1
	for threshold in THRESHOLDS:
		if ratio >= threshold - 0.0001:
			level += 1
	return level


func is_after_ending() -> bool:
	return _game.is_vassal_freed("K")


func strength(level: int) -> float:
	return STRENGTH[clampi(level, 0, 4)]


func saturation_boost(level: int) -> float:
	return SATURATION_BOOST[clampi(level, 0, 4)]


func vision() -> float:
	return VISION[clampi(_world.bloom.level, 0, 4)]


## On load after the ending: show the saved tier at once.
func restore() -> void:
	if not is_after_ending():
		return
	var level := tier()
	_world.bloom.set_level(level)
	_apply_world(level, false)
	place_k_mark()


## K's sacrifice (or a later tier): a burst at `origin`, flowers open in a wave from there,
## the world's tint follows, and from tier 2 the view pulls back for a moment.
func play_burst(level: int, origin: Vector2) -> void:
	ColorBloom.Burst.spawn(origin, level, get_tree())
	_world.bloom.set_level(level, origin)
	_apply_world(level, true)
	_world._update_grading(true)
	var zoom: float = BURST_ZOOM[clampi(level, 0, 4)]
	if zoom < 1.0:
		_world.set("_vision_boost", 0.0)
		var lift := create_tween()
		lift.tween_property(_world, "_vision_boost", 180.0 * (level - 1), 1.6)
		lift.tween_interval(BURST_HOLD[level] + 0.6)
		lift.tween_property(_world, "_vision_boost", 0.0, 2.2)
		CameraReveal.play(_world, _world.player, origin, zoom, 1.6, BURST_HOLD[level], 1.4, 0.5)


## After the ending, a helped blob can push the world to the next tier.
func on_blob_freed(at: Vector2) -> void:
	if not is_after_ending():
		return
	var level := tier()
	if level <= _world.bloom.level:
		return
	play_burst(level, at)
	_world.hud.show_message(RAISE_MESSAGES.get(level, "The world has more colour."), 5.0)
	_game.progress["bloom_tier"] = level
	_game.save_game()


func _apply_world(level: int, animate: bool) -> void:
	_game.progress["bloom_tier"] = level
	_tint_floors(level)
	_set_motes(level, animate)


func _tint_floors(level: int) -> void:
	var amount: float = FLOOR_TINT[clampi(level, 0, 4)]
	for region_name in _base_floors:
		var base: Color = _base_floors[region_name]
		var tinted := base
		if COLORFUL_FLOORS.has(region_name):
			tinted = base.lerp(COLORFUL_FLOORS[region_name], amount)
		else:
			tinted = Color.from_hsv(base.h, minf(base.s * (1.0 + 0.3 * amount), 1.0), minf(base.v * (1.0 + 0.18 * amount), 1.0))
		_world.geometry.region_data(region_name)["floor_color"] = tinted
	_world.geometry.call("_rebuild_drawing")


func _set_motes(level: int, animate: bool) -> void:
	for region in _world.geometry.regions:
		var region_name: String = region["name"]
		var key: String = region_name if MOTES.has(region_name) else "area"
		var amount: int = MOTES[key][clampi(level, 0, 4)]
		var motes: CPUParticles2D = _motes.get(region_name)
		if amount <= 0:
			if motes != null:
				motes.emitting = false
			continue
		if motes == null:
			motes = _make_motes(region)
			_motes[region_name] = motes
		motes.amount = amount
		motes.emitting = true
		if not animate:
			motes.preprocess = motes.lifetime


func _make_motes(region: Dictionary) -> CPUParticles2D:
	var bounds := Rect2()
	var first := true
	for polygon in region["polygons"]:
		for point in polygon:
			if first:
				bounds = Rect2(point, Vector2.ZERO)
				first = false
			else:
				bounds = bounds.expand(point)
	var motes := CPUParticles2D.new()
	motes.name = "BloomMotes_%s" % region["name"]
	motes.position = bounds.get_center()
	motes.z_index = 2
	motes.lifetime = 7.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = bounds.size * 0.5
	motes.direction = Vector2.UP
	motes.spread = 180.0
	motes.gravity = Vector2(0, -6)
	motes.initial_velocity_min = 4.0
	motes.initial_velocity_max = 18.0
	motes.scale_amount_min = 2.5
	motes.scale_amount_max = 5.5
	var rainbow := Gradient.new()
	rainbow.offsets = PackedFloat32Array()
	rainbow.colors = PackedColorArray()
	for index in range(7):
		rainbow.add_point(float(index) / 6.0, EchoNotes.color_for(index).lightened(0.25))
	motes.color_initial_ramp = rainbow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	motes.color_ramp = fade
	_world.add_child(motes)
	return motes


## Where K was: a small ring of every colour that keeps turning slowly.
func place_k_mark() -> void:
	if is_instance_valid(_k_mark):
		return
	_k_mark = KMark.new()
	_k_mark.name = "KMark"
	_k_mark.position = KElder.REST
	_world.add_child(_k_mark)


func mote_count() -> int:
	var count := 0
	for motes in _motes.values():
		if (motes as CPUParticles2D).emitting:
			count += (motes as CPUParticles2D).amount
	return count


class KMark:
	extends Node2D
	var _time := 0.0

	func _ready() -> void:
		z_index = -1

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2.ZERO, 120.0, Color(1, 1, 1, 0.05))
		for index in range(7):
			var angle := _time * 0.25 + TAU * index / 7.0
			var at := Vector2.RIGHT.rotated(angle) * 78.0
			var pulse := 0.75 + 0.25 * sin(_time * 1.4 + index)
			draw_circle(at, 16.0 * pulse, Color(EchoNotes.color_for(index), 0.28))
			draw_circle(at, 7.0, Color(EchoNotes.color_for(index).lightened(0.3), 0.85))
