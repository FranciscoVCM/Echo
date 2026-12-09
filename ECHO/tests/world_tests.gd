extends Node
## Campaign geometry, encounter generation, and progression checks.
## Run (fast, no window):
##   Godot_v4.6.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tests/world_tests.tscn
## Pings are real PingWaves (real wall blocking); the player is teleported and input is
## simulated through the same input actions the game uses.

const WORLD_SCENE := "res://scenes/world/game_world.tscn"

var game: Node
var world: GameWorld
var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	game = get_node("/root/Game")
	_run.call_deferred()


func _run() -> void:
	var started := Time.get_ticks_msec()
	await _test_geometry_and_pcg()
	await _test_campaign()
	print("\n%d checks, %d failures, %.1f s" % [checks, failures.size(), (Time.get_ticks_msec() - started) / 1000.0])
	if failures.is_empty():
		print("ALL WORLD TESTS PASSED")
	else:
		for failure in failures:
			printerr("FAIL: " + failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok  " + message)
	else:
		failures.append(message)
		printerr("  !!  " + message)


func frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame


func wait(seconds: float) -> void:
	await frames(int(seconds * 60.0))


# --- Static checks ----------------------------------------------------------------------

func _test_geometry_and_pcg() -> void:
	print("Geometry")
	var geometry := WorldGeometry.new()
	add_child(geometry)
	var t0 := Time.get_ticks_msec()
	geometry.build(WorldLayout.regions())
	print("  build: %d ms, %d outer loops, %d holes, %d segments" % [Time.get_ticks_msec() - t0, geometry.outer_loops.size(), geometry.hole_loops.size(), geometry.segments.size()])
	check(geometry.outer_loops.size() == 1, "the whole world is one connected walkable space")
	for region in geometry.regions:
		for marker in region["markers"]:
			if marker.ends_with("gate") or geometry.is_in_water(region["markers"][marker]):
				continue  # gates sit in passages; some creatures live on the water
			check(geometry.is_walkable(region["markers"][marker], 25.0), "marker %s/%s is walkable" % [region["name"], marker])
		for site in region.get("sites", []):
			check(geometry.is_walkable(site[0], 30.0), "site %s %s is walkable" % [region["name"], site[0]])

	print("PCG (several seeds)")
	var patterns_seen := {}
	for seed_value in [1, 77, 2024, 31337, 9]:
		var generator := EncounterGenerator.new(geometry, seed_value)
		# The sense areas should provide enough creatures of each note on their own.
		var fixed_usage: Array[int] = [0, 0, 0, 0, 0, 0, 0]
		var fixed_counts := {}
		for area in ["vista", "som", "tato"]:
			fixed_counts[area] = 0
			for spec in SetPieces.for_area(area):
				for blob in spec["blobs"]:
					fixed_usage[int(blob["note"])] += 1
					fixed_counts[area] += 1
		for pc in range(7):
			generator.note_usage[pc] = fixed_usage[pc]
		var all_specs := []
		var t1 := Time.get_ticks_msec()
		for area in ["vista", "som", "tato"]:
			var sites: Array = geometry.region_data(area)["sites"]
			var specs := generator.generate_area(area, sites)
			all_specs.append_array(specs)
			var blob_count := 0
			for spec in specs:
				blob_count += spec["blobs"].size()
			check(specs.size() == sites.size() and blob_count >= sites.size(),
				"seed %d %s: all %d sites filled (%d generated + %d hand-made blobs)" %
				[seed_value, area, sites.size(), blob_count, fixed_counts[area]])
		var usage: Array[int] = fixed_usage.duplicate()
		for spec in all_specs:
			patterns_seen[spec["pattern"]] = true
			if spec.get("group", "") == "window":
				if float(spec["window"]) < 3 * 2.0 + 4.0:
					check(false, "seed %d window group leaves enough time without chords" % seed_value)
			for blob in spec["blobs"]:
				usage[int(blob["note"])] += 1
				if spec.get("group", "") == "same_wave":
					var spot := Vector2(spec["solution"][0], spec["solution"][1])
					var rock: Dictionary = spec["obstacles"][0]
					var polygon := WorldGeometry.noisy_ellipse(Vector2(rock["pos"][0], rock["pos"][1]), rock["r"], rock["r"], 0.18, int(rock["seed"]), 16)
					var pos := Vector2(blob["pos"][0], blob["pos"][1])
					if not geometry.has_line_of_sight(spot, pos, [polygon]):
						check(false, "seed %d %s same-wave solution sees every member" % [seed_value, spec["id"]])
				if blob["need"] == "STIMULATED":
					if float(blob["stim_window"]) < int(blob["hits"]) * 2.0 + 1.5:
						check(false, "seed %d %s stimulated window is feasible" % [seed_value, spec["id"]])
		var min_usage := 99
		for count in usage:
			min_usage = mini(min_usage, count)
		check(min_usage >= 5, "seed %d: every note has >= 5 creatures in the world, so every chord is reachable (%s), %d rejected, %d ms" % [seed_value, usage, generator.rejected, Time.get_ticks_msec() - t1])
	check(patterns_seen.has("window_trio") and patterns_seen.has("nervous"), "PCG produces the new time-window trios and nervous blobs")
	geometry.queue_free()


# --- Campaign ---------------------------------------------------------------------------

func _test_campaign() -> void:
	print("Campaign")
	game.test_mode = true
	game.new_progress(4242)
	get_node("/root/PlaytestLogger").log_directory = "user://campaign_test_logs"
	world = (load(WORLD_SCENE) as PackedScene).instantiate()
	add_child(world)
	await frames(5)
	if not is_instance_valid(world.player):
		check(false, "campaign scene loaded")
		return

	var content := world.get_node("ClearingContent") as ClearingTutorial
	check(content.spawned_blobs.size() == 7, "five tutorial encounters populate the Clearing")
	check(not game.progress["clearing_done"], "the Clearing is unfinished before reaching the Spring")
	check(world.k_body.visible and world.k_body.position == GameWorld.K_REST, "K is present at the Spring from the start")
	check(world.intro_running() and not world.emitter.input_enabled, "the Clearing opens with the awakening prompt")
	var awaken := InputEventAction.new()
	awaken.action = "echo_ping"
	awaken.pressed = true
	Input.parse_input_event(awaken)
	await frames(2)
	awaken.pressed = false
	Input.parse_input_event(awaken)
	await wait(2.0)
	check(game.progress.get("clearing_awakened", false) and world.emitter.input_enabled,
		"the awakening Ping enables controls and records progress")
	await _test_dark_passage()

	for blob in content.spawned_blobs:
		blob.free_blob()
	check(game.progress["clearing_done"], "Spring arrival stays recorded after helping the Clearing blobs")
	check(game.progress["freed"].size() == content.spawned_blobs.size(), "Clearing blobs have unique persistent IDs")
	check(world.area_needed("vista") == 0 and world.vassals["Y"].awake and world.vassals["M"].awake,
		"the sense-area guardians are available without saving local blobs")

	var boss := world.campaign_vassal_b
	world.player.global_position = boss.global_position + Vector2(245.0, 0.0)
	for frame in range(600):
		if boss._chamber_revealed and not CameraReveal.running:
			break
		await frames(1)
	check(boss._chamber_revealed and world.emitter.input_enabled, "the Valley reveals the chamber and restores ping input")
	_ping(0)
	await wait(1.0)
	check(boss.state == VassalB.State.SINGING and boss.crystals.size() == 7, "the Valley plays Vassal C's crystal melody")
	check(world.player.camera_focus_target == boss and world.fov.vision_radius > 600.0
		and boss.crystals.all(func(crystal: NoteCrystal) -> bool: return crystal.arena_visible and crystal.visible),
		"the campaign camera and fog reveal all seven crystals during the melody")
	await wait(1.7)
	check(boss.state == VassalB.State.LISTENING, "the Valley encounter waits for a response")
	_ping(6, PackedInt32Array([1, 3]))
	await wait(1.4)
	check(boss.step == 1, "the campaign boss accepts a chord containing the requested note")
	boss.finish_challenge()
	check(game.is_vassal_freed("C") and not game.is_vassal_freed("K"), "C restores cyan using the existing campaign save key")
	await _test_touch_guardian()
	await _test_sight_guardian()

	world.player.global_position = world.k_body.global_position + Vector2.DOWN * (world.k_body.radius + 40.0)
	await frames(6)
	check(not game.is_vassal_freed("K") and world.player.controls_enabled, "approaching K does not start a fight")
	var interact := InputEventAction.new()
	interact.action = "echo_dialogue"
	interact.pressed = true
	Input.parse_input_event(interact)
	await frames(4)
	check(world.dialogue.is_busy() and not game.progress["ended"], "talking to K starts the closing speech after all three guardians")
	while world.dialogue.is_busy():
		world.dialogue._finish_line()
	check(game.progress["ended"] and game.is_vassal_freed("K"), "K's closing speech leads into the colour ending")
	var saved: Dictionary = game.progress.duplicate(true)
	world.queue_free()
	await frames(4)
	game.progress = saved
	world = (load(WORLD_SCENE) as PackedScene).instantiate() as GameWorld
	add_child(world)
	await frames(6)
	check(world.campaign_vassal_b.is_freed() and world.k_body.completed and world.area_freed("clearing") == 7,
		"reopening the campaign restores the Clearing, B and K")
	world.queue_free()
	await frames(4)


func _test_dark_passage() -> void:
	print("Dark passage to the Spring")
	var passage := WorldGeometry.smooth_polyline(ClearingLayout.DARK_PATH)
	var spring: Vector2 = world.geometry.region_data("hub")["markers"]["test_start"]
	check(Array(passage.slice(0, -1)).all(world.is_in_dark_zone) and not world.is_in_dark_zone(spring),
		"the passage stays dark until it opens into the Spring")
	world.player.global_position = passage[0]
	world.player.velocity = Vector2.ZERO
	await frames(2)
	check(not game.progress["clearing_done"] and world.area_freed("clearing") == 0,
		"the player can enter the dark passage before helping any blobs")
	passage.append(spring)
	var reached_spring := true
	for point in passage:
		if world.player.move_and_collide(point - world.player.global_position) != null:
			reached_spring = false
			break
	await frames(4)
	check(reached_spring and game.progress["clearing_done"] and world.area_freed("clearing") == 0,
		"first Spring arrival completes the Clearing with zero blobs helped")
	await wait(KElder.REVEAL_OUT + KElder.REVEAL_HOLD + KElder.REVEAL_BACK + 0.2)
	check(game.progress["spring_seen"] and world.player.controls_enabled and world.emitter.input_enabled,
		"the Spring reveal hands movement and pings back to the player")


func _test_touch_guardian() -> void:
	var m: VassalM = world.vassals["M"]
	check(m.concealed and m.letter == "", "M starts hidden: no letter or face yet")
	# The chamber is a big arena: its far end is more than 1200 px from the entrance side of M.
	check(world.geometry.is_walkable(m.global_position + Vector2(0.0, 1300.0), 30.0)
		and world.geometry.is_walkable(m.global_position + Vector2(500.0, 600.0), 30.0)
		and world.geometry.is_walkable(m.global_position + Vector2(-500.0, 600.0), 30.0), "M's chamber is a big arena (1300 px deep, 1000+ wide)")
	# The chamber is big: you can stand far from M and still be inside the arena.
	world.player.global_position = m.global_position + Vector2(0.0, 900.0)
	world.player.velocity = Vector2.ZERO
	await frames(3)
	check(m._wave_radius == 0.0, "M holds its first wave during the chamber reveal")
	for frame in range(600):
		if m._chamber_revealed and not m._chamber_revealing:
			break
		await frames(1)
	check(m._chamber_revealed and world.emitter.input_enabled, "M reveals the chamber and restores ping input")
	await wait(VassalM.FIRST_WAVE_DELAY + 0.3)
	check(m._wave_radius > 0.0, "M sends a wave when you are in its chamber")
	check(m.wave_tone >= 0 and m.wave_tone < VassalM.WAVE_TONES, "the wave has one of the seven colours")
	check(world.fov.vision_radius > 600.0, "in M's chamber sight widens so the wave can be seen")
	# Colours are random: over many waves more than three different ones appear.
	var seen := {}
	var rng_probe := VassalM.new()
	for index in range(60):
		rng_probe._start_wave_tone()
		seen[rng_probe.wave_tone] = true
	check(seen.size() >= 6, "wave colours are random across all seven notes (saw %d)" % seen.size())
	rng_probe.free()
	# A wave that reaches you throws you back across the arena.
	world.player.global_position = m.global_position + Vector2(0.0, 300.0)
	world.player.velocity = Vector2.ZERO
	await wait(0.1)
	var wrong := (m.wave_tone + 1) % 7
	_ping(wrong)
	await wait(0.65)
	check(m._wave_radius > 0.0 and m.wave_tone != wrong, "M's wave keeps coming after blocking a different note")
	await wait(3.0)
	var thrown: float = world.player.global_position.distance_to(m.global_position)
	check(thrown > 900.0, "an undeflected wave throws you far back (%d px away)" % int(thrown))
	world.player.global_position = m.global_position + Vector2(0.0, 105.0)
	world.player.velocity = Vector2.ZERO
	await frames(6)
	check(m.phase == VassalM.Phase.APPROACH and not m.concealed and m.letter == "M", "the first touch reveals M and starts the calm approach")
	for frame in range(360):
		if m._rolling_to == Vector2.INF:
			break
		await frames(1)
	world.player.global_position = _spot_near(m.global_position, 120.0)
	await wait(VassalM.WARM_TIME + 0.5)
	check(m.phase == VassalM.Phase.SOFT, "staying close and calm lowers M's thorns")
	_ping(0, PackedInt32Array(), 0.05)
	await wait(1.0)
	check(game.is_vassal_freed("M"), "a gentle Ping frees M after the thorns lower")


func _test_sight_guardian() -> void:
	var y: VassalY = world.vassals["Y"]
	world.player.global_position = _spot_near(y.global_position, 175.0)
	world.player.velocity = Vector2.ZERO
	await wait(3.75)
	for index in range(VassalY.CATCHES_NEEDED):
		world.player.global_position = _spot_near(y.global_position, 112.0)
		await wait(VassalY.DART_TIME + 0.1)
	check(y.phase == VassalY.Phase.SPARKS, "three close approaches scatter Y's sparks")
	await wait(VassalY.SPARK_FLIGHT_TIME + 0.1)
	for spark in y._sparks:
		world.player.global_position = _spot_near(spark.at, 85.0)
		_ping(spark.note)
		await wait(0.65)
	await wait(VassalY.SPARK_FLIGHT_TIME)
	check(y.phase == VassalY.Phase.HOLD_LIGHT, "the three returned sparks relight Y")
	for step in range(24):
		if y.completed:
			break
		if not y._wisps.is_empty():
			var wisp := y._wisps[0]
			var spot := wisp.at.move_toward(y.global_position, 75.0)
			world.player.global_position = spot if world.geometry.is_walkable(spot, 24.0) else _spot_near(wisp.at, 65.0)
			_ping(VassalY.NOTE)
		await wait(0.75)
	check(game.is_vassal_freed("Y"), "yellow Pings dispel the wisps and free Y")


func _spot_near(target: Vector2, distance: float) -> Vector2:
	for index in range(16):
		var point := target + Vector2.RIGHT.rotated(TAU * index / 16.0) * distance
		if world.geometry.is_walkable(point, 25.0) and world.geometry.has_line_of_sight(point, target):
			return point
	return target


func _ping(note: int, extras: PackedInt32Array = PackedInt32Array(), charge := 0.5) -> void:
	world.emitter._select_ping_tone(note)
	world.emitter.chord_tone_indices = extras
	var colors: Array[Color] = []
	for degree in extras:
		colors.append(EchoNotes.color_for(degree))
	world.emitter.chord_colors = colors
	world.emitter.ping_cooldown_remaining = 0.0
	world.emitter.emit_ping(false, lerpf(world.emitter.minimum_ping_range, world.emitter.maximum_ping_range, charge), charge)
