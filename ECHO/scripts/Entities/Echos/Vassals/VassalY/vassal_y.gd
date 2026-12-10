class_name VassalY
extends VassalBody
## The Lantern. Follow Y's flashes, call its scattered sparks back, then defend its light.

enum Phase { GLIMPSES, SPARKS, HOLD_LIGHT }

const NOTE := 2
const SPARK_NOTES := [1, 3, 6]
const CATCHES_NEEDED := 3
const CATCH_DISTANCE := 125.0
const PERCH_TIME := 6.4
const GLIMPSE_INTERVAL := 3.2
const GLIMPSE_TIME := 0.9
const DART_TIME := 0.65
const SPARK_FLIGHT_TIME := 0.85
const SPARK_RADIUS := 22.0
const WISP_RADIUS := 28.0
const WISPS_NEEDED := 8
const LIGHT_DURATION := 36.0
const RETRY_DELAY := 2.2


class Spark:
	var note: int
	var at: Vector2
	var drift_center: Vector2
	var drift_radius: float
	var shy_offset := Vector2.ZERO
	var returning := false
	var return_from: Vector2
	var return_age := 0.0
	var next_note_flash := 0.0


class Wisp:
	var at: Vector2
	var origin: Vector2


var world: GameWorld
var anchors: Array[Vector2] = []
var spark_positions: Array[Vector2] = []
var phase := Phase.GLIMPSES
var catches := 0
var sparks_returned := 0
var wisps_dispelled := 0
var light_left := 0.0

var _home: Vector2
var _chamber := PackedVector2Array()
var _revealed := false
var _opening := false
var _perches: Array[Vector2] = []
var _lit_perches: Array[Vector2] = []
var _perch_index := 0
var _perch_age := 0.0
var _glimpse_left := 0.0
var _dart_from: Vector2
var _dart_to: Vector2
var _dart_left := 0.0
var _sparks: Array[Spark] = []
var _spark_age := 0.0
var _wisps: Array[Wisp] = []
var _wisp_lanes: Array[Vector2] = []
var _wisp_lane := 0
var _wisp_delay := 0.0
var _hold_age := 0.0
var _retry_left := 0.0
var _wave_radii: Dictionary = {}


func _init() -> void:
	letter = "Y"
	base_color = EchoNotes.color_for(NOTE)
	radius = 98.0
	awake = false
	glow = 0.08
	always_visible = true


func _ready() -> void:
	super._ready()
	mode_completed.connect(func(_mode: int) -> void: _free_y()) # Campaign debug completion.
	_home = global_position
	_perches.append(_home)
	for point in anchors + spark_positions:
		if world.geometry.is_walkable(point, 30.0) and not _perches.has(point):
			_perches.append(point)
	# Locate the room containing Y's spawn, independently of the size and position of the caves.
	var vista := world.geometry.region_data("vista")
	var nearest := INF
	for index in range(vista["rooms"].size()):
		var center: Vector2 = vista["rooms"][index][0]
		var distance := center.distance_squared_to(_home)
		if distance < nearest:
			nearest = distance
			_chamber = vista["polygons"][index]


func wake() -> void:
	awake = true


func _physics_process(delta: float) -> void:
	var player := world.player
	if not awake or completed or _opening or not is_instance_valid(player):
		return
	if not Geometry2D.is_point_in_polygon(player.global_position, _chamber):
		return
	if not _revealed:
		if CameraReveal.running or not player.controls_enabled:
			return
		_reveal(player)
		return
	match phase:
		Phase.GLIMPSES:
			_update_glimpses(player, delta)
		Phase.SPARKS:
			_update_sparks(player, delta)
			_check_mote_pings()
		Phase.HOLD_LIGHT:
			_update_hold(delta)
			_check_mote_pings()


func _reveal(player: PlayerController) -> void:
	_revealed = true
	_opening = true
	_glimpse_left = GLIMPSE_TIME
	sing(NOTE)
	await CameraReveal.play(self, player, global_position, 0.6)
	_opening = false
	if not completed:
		_glimpse()


func _glimpse() -> void:
	_glimpse_left = GLIMPSE_TIME
	sing(NOTE, -4.0)
	_flash = 0.8


func _update_glimpses(player: PlayerController, delta: float) -> void:
	if _dart_left > 0.0:
		_dart_left = maxf(0.0, _dart_left - delta)
		global_position = _dart_from.lerp(_dart_to, ease(1.0 - _dart_left / DART_TIME, -2.0))
		if _dart_left <= 0.0:
			collision_layer = 1
			if catches >= CATCHES_NEEDED:
				_start_sparks()
			else:
				_glimpse()
		return

	_glimpse_left = maxf(0.0, _glimpse_left - delta)
	var previous_age := _perch_age
	_perch_age += delta
	if previous_age < GLIMPSE_INTERVAL and _perch_age >= GLIMPSE_INTERVAL:
		_glimpse()
	var close := player.global_position.distance_to(global_position) <= CATCH_DISTANCE
	if close and world.geometry.has_line_of_sight(player.global_position, global_position):
		catches += 1
		_lit_perches.append(global_position)
		glow = 0.12 + 0.13 * catches
		EchoMarker.spawn(global_position, base_color, radius, get_tree())
		sing(NOTE + 7, -2.0)
		_dart(_home if catches >= CATCHES_NEEDED else _next_perch(player.global_position))
	elif _perch_age >= PERCH_TIME:
		_dart(_next_perch(player.global_position))


func _next_perch(player_position: Vector2) -> Vector2:
	# Leave enough distance for each catch to be a new approach.
	for step in range(1, _perches.size()):
		var index := (_perch_index + step) % _perches.size()
		if _perches[index].distance_to(player_position) > CATCH_DISTANCE * 1.65:
			_perch_index = index
			return _perches[index]
	_perch_index = (_perch_index + 1) % _perches.size()
	return _perches[_perch_index]


func _dart(target: Vector2) -> void:
	_perch_age = 0.0
	_glimpse_left = 0.0
	_dart_from = global_position
	_dart_to = target
	_dart_left = DART_TIME
	collision_layer = 0


func receive_ping_wave(wave: PingWave) -> void:
	# Let ordinary pings leave Y's silhouette on its perch.
	if (completed or _revealed) and _dart_left <= 0.0:
		super.receive_ping_wave(wave)


func _start_sparks() -> void:
	phase = Phase.SPARKS
	_lit_perches.clear()
	EchoMarker.spawn(_home, base_color, radius, get_tree(), true)
	_sing_queue.assign(SPARK_NOTES)
	_sing_timer = 0.0
	for index in range(SPARK_NOTES.size()):
		var spark := Spark.new()
		spark.note = SPARK_NOTES[index]
		spark.at = _home
		spark.drift_center = spark_positions[index]
		spark.drift_radius = clampf(world.geometry.distance_to_wall(spark.drift_center, 120.0) - 30.0, 0.0, 78.0)
		_sparks.append(spark)


func _update_sparks(player: PlayerController, delta: float) -> void:
	_spark_age += delta
	var flight := clampf(_spark_age / SPARK_FLIGHT_TIME, 0.0, 1.0)
	var docked := 0
	for index in range(_sparks.size()):
		var spark := _sparks[index]
		if spark.returning:
			spark.return_age = minf(spark.return_age + delta, SPARK_FLIGHT_TIME)
			var dock := spark.return_age / SPARK_FLIGHT_TIME
			spark.at = spark.return_from.lerp(_orbit(index), smoothstep(0.0, 1.0, dock))
			if dock >= 1.0:
				docked += 1
			continue
		var drift := Vector2.RIGHT.rotated(_spark_age * 0.67 + index * 2.1) * spark.drift_radius * 0.52
		var away := spark.at - player.global_position
		var shy := Vector2.ZERO
		if away.length_squared() < 170.0 * 170.0 and player.velocity.dot(away.normalized()) > 210.0:
			shy = away.normalized() * spark.drift_radius * 0.48
		spark.shy_offset = spark.shy_offset.move_toward(shy, delta * 80.0)
		var target := spark.drift_center + drift + spark.shy_offset
		spark.at = _home.lerp(target, ease(flight, 0.5))
	if docked == _sparks.size():
		phase = Phase.HOLD_LIGHT
		_build_wisp_lanes()
		_restart_hold()


func _orbit(index: int) -> Vector2:
	var angle := _time * 1.1 + TAU * index / SPARK_NOTES.size()
	return _home + Vector2.RIGHT.rotated(angle) * (radius + 43.0)


func _build_wisp_lanes() -> void:
	# Choose clear lanes from near the room's edge. Sample from the outside in so
	# rocks or a narrow stretch of the cave can shorten a lane without blocking it.
	var reach := 0.0
	for point in _chamber:
		reach = maxf(reach, point.distance_to(_home))
	for index in range(12):
		var direction := Vector2.RIGHT.rotated(TAU * ((index * 5) % 12) / 12.0)
		var end := _home + direction * (reach + 1.0)
		for edge in range(_chamber.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(_home, end, _chamber[edge], _chamber[(edge + 1) % _chamber.size()])
			if hit != null:
				end = hit
		var distance := end.distance_to(_home) - 60.0
		while distance > radius + WISP_RADIUS + 35.0:
			var at := _home + direction * distance
			if world.geometry.is_walkable(at, 24.0) and world.geometry.has_line_of_sight(at, _home):
				_wisp_lanes.append(at)
				break
			distance -= 36.0


func _restart_hold() -> void:
	_wisps.clear()
	wisps_dispelled = 0
	light_left = 1.0
	_hold_age = 0.0
	_wisp_delay = 0.9
	glow = 0.9
	sing(NOTE)
	EchoMarker.spawn(_home, base_color, radius, get_tree())


func _update_hold(delta: float) -> void:
	for index in range(_sparks.size()):
		_sparks[index].at = _orbit(index)
	if _retry_left > 0.0:
		_retry_left = maxf(0.0, _retry_left - delta)
		for wisp in _wisps:
			wisp.at = wisp.at.move_toward(wisp.origin, 420.0 * delta)
		if _retry_left <= 0.0:
			_restart_hold()
		return

	_hold_age += delta
	var pressure := clampf(_hold_age / LIGHT_DURATION, 0.0, 1.0)
	_wisp_delay -= delta
	if _wisp_delay <= 0.0:
		_wisp_delay = lerpf(3.9, 1.9, pressure)
		for index in range(mini(2, 6 - _wisps.size())):
			var wisp := Wisp.new()
			wisp.origin = _wisp_lanes[_wisp_lane]
			wisp.at = wisp.origin
			_wisp_lane = (_wisp_lane + 1) % _wisp_lanes.size()
			_wisps.append(wisp)
	light_left -= delta / LIGHT_DURATION
	for index in range(_wisps.size() - 1, -1, -1):
		var wisp := _wisps[index]
		wisp.at = wisp.at.move_toward(_home, delta * lerpf(100.0, 174.0, pressure))
		if wisp.at.distance_to(_home) <= radius + WISP_RADIUS:
			_wisps.remove_at(index)
			light_left -= 0.22
			_droop = 1.0
			sing(NOTE, -12.0)
	light_left = maxf(light_left, 0.0)
	glow = 0.1 + light_left * 0.8
	if light_left <= 0.0:
		_retry_left = RETRY_DELAY


func _check_mote_pings() -> void:
	var radii := {}
	for candidate in get_tree().get_nodes_in_group("active_ping_waves"):
		var wave := candidate as PingWave
		if wave.get_origin_kind() != PingWave.Origin.PLAYER:
			continue
		var current := wave.travel_radius()
		var previous: float = _wave_radii.get(wave.get_instance_id(), current)
		radii[wave.get_instance_id()] = current
		if current <= previous or completed:
			continue
		if phase == Phase.SPARKS and _spark_age >= SPARK_FLIGHT_TIME:
			for spark in _sparks:
				var matched := wave.carries_pitch_class(spark.note)
				if spark.returning or (not matched and _time < spark.next_note_flash):
					continue
				if not _wave_touches(wave, spark.at, SPARK_RADIUS, previous, current):
					continue
				var marker := EchoMarker.spawn(spark.at, EchoNotes.color_for(spark.note), SPARK_RADIUS, get_tree())
				if not matched:
					marker.duration = 0.45
					spark.next_note_flash = _time + 0.65
					continue
				spark.returning = true
				spark.return_from = spark.at
				sparks_returned += 1
				glow = 0.5 + sparks_returned * 0.12
				sing(spark.note)
		elif phase == Phase.HOLD_LIGHT and _retry_left <= 0.0:
			# Any colour of Ping dispels a shadow (playtest: yellow-only was not readable).
			for index in range(_wisps.size() - 1, -1, -1):
				var wisp := _wisps[index]
				if _wave_touches(wave, wisp.at, WISP_RADIUS, previous, current):
					_wisps.remove_at(index)
					EchoMarker.spawn(wisp.at, base_color, WISP_RADIUS, get_tree())
					wisps_dispelled += 1
					light_left = minf(light_left + 0.045, 1.0)
					_flash = 0.55
					if wisps_dispelled >= WISPS_NEEDED:
						_free_y()
						break
	_wave_radii = radii


func _wave_touches(wave: PingWave, at: Vector2, hit_radius: float, previous: float, current: float) -> bool:
	# PingWave caches stationary receivers at launch. These targets move, so compare
	# their live positions against the area swept by the wavefront this frame.
	var offset := at - wave.global_position
	var distance := offset.length()
	var near_edge := maxf(distance - hit_radius, 0.0)
	if near_edge > current or distance + hit_radius < previous:
		return false
	if near_edge <= 0.0:
		return true
	var query := PhysicsRayQueryParameters2D.create(wave.global_position,
		wave.global_position + offset.normalized() * near_edge, wave.collision_mask)
	query.collide_with_areas = true
	if is_instance_valid(wave.get_source()):
		query.exclude = [wave.get_source().get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _free_y() -> void:
	if completed:
		return
	completed = true
	glow = 1.0
	_flash = 1.0
	collision_layer = 1
	global_position = _home
	_sparks.clear()
	_wisps.clear()
	_sing_queue.clear()
	sing(NOTE + 7)
	world.on_vassal_completed("Y")


func light_radius() -> float:
	if completed:
		return 620.0
	if not _revealed:
		return 0.0
	match phase:
		Phase.GLIMPSES:
			return (240.0 + 80.0 * catches) * sqrt(_glimpse_left / GLIMPSE_TIME)
		Phase.SPARKS:
			return 270.0 + 115.0 * sparks_returned
	return lerpf(125.0, 745.0, light_left)


func append_mote_lights(lights: Array) -> void:
	if completed or not _revealed:
		return
	for point in _lit_perches:
		lights.append([point, 180.0, 0.42])
	for spark in _sparks:
		var strength := 0.62 if phase == Phase.SPARKS else 0.24 + 0.38 * light_left
		lights.append([spark.at, 115.0, strength])
	for wisp in _wisps:
		lights.append([wisp.at, 85.0, 0.48 * _wisp_alpha()])


func _wisp_alpha() -> float:
	return _retry_left / RETRY_DELAY if _retry_left > 0.0 else 1.0


func _draw() -> void:
	if completed or (phase != Phase.GLIMPSES or _glimpse_left > 0.0):
		super._draw()
	if completed or not _revealed:
		return
	if _dart_left > 0.0:
		var progress := 1.0 - _dart_left / DART_TIME
		for index in range(9, -1, -1):
			var t := ease(maxf(0.0, progress - index * 0.05), -2.0)
			var trail_point := to_local(_dart_from.lerp(_dart_to, t))
			var strength := 1.0 - index / 10.0
			draw_circle(trail_point, 16.0 + strength * 24.0, Color(base_color, strength * 0.42), true, -1.0, true)
	if phase == Phase.HOLD_LIGHT:
		draw_arc(Vector2.ZERO, radius + 24.0, 0.0, TAU, 56, Color(base_color, 0.22), 3.0, true)
		if light_left > 0.0:
			draw_arc(Vector2.ZERO, radius + 24.0, -PI * 0.5, TAU * light_left - PI * 0.5, 56,
				Color(base_color, 0.9), 4.0, true)
	for index in range(_sparks.size()):
		var spark := _sparks[index]
		var at := to_local(spark.at)
		var tint := EchoNotes.color_for(spark.note)
		var brightness := 1.0 if phase == Phase.SPARKS else 0.36 + light_left * 0.64
		var pulse := 0.5 + 0.5 * sin(_time * 4.0 + index * 2.1)
		draw_circle(at, 31.0 + pulse * 8.0, Color(tint, 0.28 * brightness), true, -1.0, true)
		draw_circle(at, 12.0 + pulse * 4.0, Color(tint.lightened(0.18), brightness), true, -1.0, true)
	for wisp in _wisps:
		var at := to_local(wisp.at)
		var tail := wisp.at.direction_to(wisp.origin)
		var alpha := _wisp_alpha()
		for index in range(3, -1, -1):
			var tuft := at + tail * (index * 15.0) + tail.orthogonal() * sin(_time * 5.0 + index) * index * 3.0
			draw_circle(tuft, WISP_RADIUS - index * 5.0, Color(0.11, 0.07, 0.17, alpha * (1.0 - index * 0.22)), true, -1.0, true)
		draw_arc(at, WISP_RADIUS - 3.0, -PI * 0.6, PI * 0.6, 24, Color(0.7, 0.64, 0.85, 0.72 * alpha), 2.5, true)
		draw_circle(at, 5.0 + 2.0 * sin(_time * 6.0), Color(base_color, alpha), true, -1.0, true)
