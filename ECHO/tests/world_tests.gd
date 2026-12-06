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
		for site in region["sites"]:
			check(geometry.is_walkable(site[0], 30.0), "site %s %s is walkable" % [region["name"], site[0]])

	print("PCG (several seeds)")
	var patterns_seen := {}
	for seed_value in [1, 77, 2024, 31337, 9]:
		var generator := EncounterGenerator.new(geometry, seed_value)
		# The clearing already has F, E, C, G twice, D, and A (as the game passes it in).
		# Clearing + the hand-made advanced challenges already exist (as the game passes them in).
		var clearing_usage: Array[int] = [1, 1, 1, 1, 2, 1, 0]
		var fixed_counts := {}
		for area in ["vista", "som", "tato"]:
			fixed_counts[area] = 0
			for spec in SetPieces.for_area(area):
				for blob in spec["blobs"]:
					clearing_usage[int(blob["note"])] += 1
					fixed_counts[area] += 1
		for pc in range(7):
			generator.note_usage[pc] = clearing_usage[pc]
		var all_specs := []
		var t1 := Time.get_ticks_msec()
		for area in ["vista", "som", "tato"]:
			var specs := generator.generate_area(area, geometry.region_data(area)["sites"])
			all_specs.append_array(specs)
			var blob_count := 0
			for spec in specs:
				blob_count += spec["blobs"].size()
			check(blob_count + fixed_counts[area] >= 13, "seed %d %s: %d generated + %d hand-made" % [seed_value, area, blob_count, fixed_counts[area]])
		var usage: Array[int] = clearing_usage.duplicate()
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

	var content := world.get_node("ClearingContent") as DemoContent
	check(content.spawned_blobs.size() == 13, "the nine demonstration encounters populate the Clearing")
	check(not world._clearing_gate.is_open(), "the Spring path starts closed")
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

	for blob in content.spawned_blobs:
		blob.free_blob()
	check(game.progress["clearing_done"] and world._clearing_gate.is_open(), "helping the Clearing opens the Spring path")
	check(game.progress["freed"].size() == content.spawned_blobs.size(), "Clearing blobs have unique persistent IDs")
	world.player.global_position = Vector2(0.0, 540.0)
	await frames(4)
	check(game.progress.get("spring_seen", false) and not world.player.controls_enabled, "first arrival starts the map overview")
	await wait(5.0)
	check(world.player.controls_enabled and world.emitter.input_enabled, "the overview returns control of the player")
	check(world.area_needed("vista") == 0 and world.vassals["Y"].awake and world.vassals["M"].awake,
		"the sense-area guardians are available without saving local blobs")

	var boss := world.campaign_vassal_b
	world.player.global_position = boss.global_position + Vector2(245.0, 0.0)
	await frames(5)
	_ping(0)
	await wait(1.0)
	check(boss.state == VassalB.State.SINGING and boss.crystals.size() == 7, "the Valley plays Vassal B's crystal melody")
	await wait(5.1)
	check(boss.state == VassalB.State.LISTENING, "the Valley encounter waits for a response")
	_ping(6, PackedInt32Array([1, 3]))
	await wait(1.4)
	check(boss.step == 1, "the campaign boss accepts a chord containing the requested note")
	boss.finish_challenge()
	check(game.is_vassal_freed("C") and not game.is_vassal_freed("K"), "B restores cyan using the existing campaign save key")
	await _test_touch_guardian()
	await _test_sight_guardian()

	world.player.global_position = world.k_body.global_position + Vector2(0.0, 110.0)
	await frames(6)
	check(not game.is_vassal_freed("K") and world.player.controls_enabled, "approaching K does not start a fight")
	var interact := InputEventAction.new()
	interact.action = "echo_dialogue"
	interact.pressed = true
	Input.parse_input_event(interact)
	await frames(4)
	check(game.progress["ended"] and game.is_vassal_freed("K"), "talking to K starts the colour ending after all three guardians")
	var saved: Dictionary = game.progress.duplicate(true)
	world.queue_free()
	await frames(4)
	game.progress = saved
	world = (load(WORLD_SCENE) as PackedScene).instantiate() as GameWorld
	add_child(world)
	await frames(6)
	check(world.campaign_vassal_b.is_freed() and world.k_body.completed and world.area_freed("clearing") == 13,
		"reopening the campaign restores the Clearing, B and K")
	world.queue_free()
	await frames(4)


func _test_touch_guardian() -> void:
	var m: VassalM = world.vassals["M"]
	world.player.global_position = m.global_position + Vector2(0.0, 280.0)
	await wait(1.1)
	check(m._wave_radius > 0.0, "M sends a coloured wave when approached")
	_ping(0)
	await wait(0.25)
	check(not m._wave_deflected, "a different note does not deflect M's wave")
	_ping(VassalM.WAVE_NOTES[m._wave_index])
	await wait(0.8)
	check(m._wave_deflected, "a matching Ping deflects M's wave")
	world.player.global_position = m.global_position + Vector2(0.0, 86.0)
	await frames(6)
	check(m.phase == VassalM.Phase.APPROACH, "touching M reveals the slow-approach phase")
	await wait(2.0)
	world.player.global_position = m.global_position + Vector2(0.0, 98.0)
	await wait(VassalM.WARM_TIME + 0.5)
	check(m.phase == VassalM.Phase.SOFT, "staying close and calm lowers M's thorns")
	_ping(0, PackedInt32Array(), 0.05)
	await wait(1.0)
	check(game.is_vassal_freed("M"), "a gentle Ping frees M after the thorns lower")


func _test_sight_guardian() -> void:
	var y: VassalY = world.vassals["Y"]
	for node in get_tree().get_nodes_in_group("echo_blobs"):
		var spark := node as EchoBlob
		if not spark.blob_id.begins_with("vassal:Y:"):
			continue
		world.player.global_position = _spot_near(spark.global_position, 100.0)
		await frames(3)
		_ping(spark.note)
		await wait(1.35)
	check(y.sparks_returned == y.spark_positions.size(), "the three sparks return Y's light")
	world.player.global_position = _spot_near(y.global_position, 145.0)
	await frames(3)
	_ping(2)
	await wait(1.3)
	check(game.is_vassal_freed("Y"), "the yellow Ping frees Y after the sparks return")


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
