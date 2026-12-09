extends Node
## Campaign checks for The Lantern using the real player and PingWave.

const WORLD_SCENE := preload("res://scenes/world/game_world.tscn")

var game: Node
var world: GameWorld
var y: VassalY
var checks := 0
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game = get_node("/root/Game")
	game.test_mode = true
	game.new_progress(4242)
	game.progress["clearing_awakened"] = true
	_load_world()
	await _wait(0.1)
	if not is_instance_valid(y):
		_check(false, "the campaign spawns Y")
	else:
		await _test_glimpses()
		if y.phase == VassalY.Phase.SPARKS:
			await _test_sparks()
		if y.phase == VassalY.Phase.HOLD_LIGHT:
			await _test_hold()
		if y.completed:
			await _test_restore()
	print("VASSAL Y TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func _load_world() -> void:
	world = WORLD_SCENE.instantiate()
	add_child(world)
	y = world.vassals.get("Y")


func _test_glimpses() -> void:
	_check(y.radius == 98.0 and not y._revealed and is_zero_approx(y.light_radius()),
		"Y starts hidden in the chamber at the larger guardian size")
	_teleport(_spot_near(y.global_position, 175.0))
	await _wait(0.15)
	_check(y._revealed and CameraReveal.running and not world.player.controls_enabled,
		"entering the chamber starts a single cinematic reveal")
	await _wait(3.55)
	_check(world.player.controls_enabled and not CameraReveal.running and y.light_radius() > 0.0,
		"the reveal hands control back while Y flashes")
	var first_perch := y.global_position
	await _wait(VassalY.PERCH_TIME + VassalY.DART_TIME)
	_check(y.catches == 0 and y.global_position.distance_to(first_perch) > 20.0,
		"Y moves to a new perch if the player misses its glimpse")
	for index in range(VassalY.CATCHES_NEEDED):
		_teleport(_spot_near(y.global_position, 112.0))
		await _wait(0.1)
		_check(y.catches == index + 1 and y._dart_left > 0.0, "approach %d catches Y and starts a dart" % (index + 1))
		await _wait(VassalY.DART_TIME)
	_check(y.phase == VassalY.Phase.SPARKS and y._sparks.size() == 3 and not CameraReveal.running,
		"three catches scatter three sparks without replaying the cinematic")


func _test_sparks() -> void:
	await _wait(VassalY.SPARK_FLIGHT_TIME + 0.1)
	var first := y._sparks[0]
	var before := first.at
	await _wait(0.4)
	_check(not first.at.is_equal_approx(before), "scattered sparks keep drifting after the initial burst")
	_teleport(_spot_near(first.at, 90.0))
	_ping(VassalY.NOTE)
	await _wait(0.6)
	_check(y.sparks_returned == 0, "a Ping of the wrong colour leaves the sparks scattered")
	for index in range(y._sparks.size()):
		var spark := y._sparks[index]
		_teleport(_spot_near(spark.at, 90.0))
		_ping(spark.note)
		await _wait(0.55)
		_check(y.sparks_returned == index + 1, "spark %d answers its own colour and returns" % (index + 1))
	await _wait(VassalY.SPARK_FLIGHT_TIME)
	_check(y.phase == VassalY.Phase.HOLD_LIGHT and y.light_radius() > 600.0,
		"the returned sparks orbit Y and light the chamber as the defence starts")


func _test_hold() -> void:
	await _wait(0.65)
	_check(not y._wisps.is_empty(), "wisps advance from the edge of the chamber")
	if y._wisps.is_empty():
		return
	var wisp := y._wisps[0]
	_teleport(_spot_near(wisp.at, 75.0))
	_ping(0)
	await _wait(0.45)
	_check(y.wisps_dispelled > 0 and not y.completed, "any colour of Ping (red here) dispels a wisp without freeing Y early")

	var before := y.light_left
	await _wait(2.0)
	_check(y.light_left < before, "the lantern light fades as the wisps advance")
	for tick in range(int(VassalY.LIGHT_DURATION * 10)):
		if y._retry_left > 0.0:
			break
		await _wait(0.1)
	_check(y.light_left <= 0.0 and y._retry_left > 0.0 and y._hold_age < VassalY.LIGHT_DURATION and not y.completed,
		"wisps reaching Y drain the remaining light before the natural timeout")
	if y._retry_left > 0.0 and not y._wisps.is_empty():
		var retreating := y._wisps[0]
		var distance := retreating.at.distance_to(retreating.origin)
		await _wait(0.3)
		_check(retreating.at.distance_to(retreating.origin) < distance, "surviving wisps withdraw")
	await _wait(VassalY.RETRY_DELAY)
	_check(y.phase == VassalY.Phase.HOLD_LIGHT and y.wisps_dispelled == 0 and y.light_left > 0.85
		and y.sparks_returned == 3, "the defence restarts at full light with the sparks still returned")

	for step in range(24):
		if y.completed:
			break
		if not y._wisps.is_empty():
			_teleport(_spot_near(y._wisps[0].at, 75.0))
			_ping(VassalY.NOTE)
		await _wait(0.75)
	_check(y.wisps_dispelled == VassalY.WISPS_NEEDED and y.completed and game.is_vassal_freed("Y"),
		"dispelling eight wisps restores yellow through the campaign completion path")


func _test_restore() -> void:
	var saved: Dictionary = game.progress.duplicate(true)
	world.queue_free()
	await _wait(0.1)
	game.progress = saved
	_load_world()
	await _wait(0.1)
	_check(y.completed and y.light_radius() > 0.0 and y._sparks.is_empty() and y._wisps.is_empty(),
		"loading the save restores a freed, luminous Y")


func _spot_near(target: Vector2, distance: float) -> Vector2:
	for index in range(16):
		var spot := target + Vector2.RIGHT.rotated(TAU * index / 16.0) * distance
		var in_chamber := Geometry2D.is_point_in_polygon(spot, y._chamber)
		if in_chamber and world.geometry.is_walkable(spot, 24.0) and world.geometry.has_line_of_sight(spot, target):
			return spot
	return target


func _teleport(at: Vector2) -> void:
	world.player.global_position = at
	world.player.velocity = Vector2.ZERO


func _ping(note: int) -> void:
	world.emitter._select_ping_tone(note)
	world.emitter.emit_ping(false, 220.0, 0.2)


func _wait(seconds: float) -> void:
	for frame in range(ceili(seconds * 60.0)):
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok  " + message)
	else:
		failures += 1
		printerr("  !!  " + message)
