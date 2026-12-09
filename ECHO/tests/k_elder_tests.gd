extends Node
## K's campaign interactions through the normal player input and dialogue box.

const WORLD_SCENE := preload("res://scenes/world/game_world.tscn")

var game: Node
var world: GameWorld
var checks := 0
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	game = get_node("/root/Game")
	game.test_mode = true
	game.new_progress(4242)
	game.progress["clearing_awakened"] = true
	get_node("/root/PlaytestLogger").log_directory = "user://k_elder_test_logs"
	world = WORLD_SCENE.instantiate() as GameWorld
	add_child(world)
	await frames(4)
	if not is_instance_valid(world.k_body):
		check(false, "campaign spawned K")
		_finish()
		return

	check(world.k_body.position == GameWorld.K_REST and world.k_body.collision_layer == 0,
		"K rests at the Spring without obstructing travel")
	for guardian in world.vassals.values():
		check(world.k_body.radius > guardian.radius, "K is larger than guardian " + str(guardian.name))
	await _test_reveal()
	await _test_conversations()
	await _test_ending()
	await _test_interrupted_reveal()
	_finish()


func _test_reveal() -> void:
	var clearing_start := world.player.global_position
	var spring: Vector2 = world.geometry.region_data("hub")["markers"]["from_clearing"]
	var player_camera := world.player.get_node("Camera2D") as Camera2D
	check(not game.progress["spring_seen"] and not CameraReveal.running and not game.progress["clearing_done"],
		"the reveal has not started in the unfinished Clearing")
	world.player.global_position = spring
	player_camera.reset_smoothing()
	player_camera.force_update_scroll()
	world.k_body.update_interaction(world.geometry.region_at(spring) == "hub")
	check(CameraReveal.running and not game.progress["clearing_done"],
		"K can start the shot before the tutorial records Spring arrival")
	await frames(4)
	check(world.current_region == "hub" and game.progress["spring_seen"] and world.area_freed("clearing") == 0,
		"first Spring entry records the reveal with no Clearing blobs helped")
	check(CameraReveal.running and not world.player.controls_enabled and not world.emitter.input_enabled,
		"the reveal uses the cinematic camera and pauses both controls and pings")
	await frames(120)
	var camera := world.get_viewport().get_camera_2d()
	var zoom_ratio := camera.zoom.x / player_camera.zoom.x
	var centre_distance := camera.global_position.distance_to(world.k_body.global_position)
	check(camera != player_camera and absf(zoom_ratio - 0.45) < 0.02 and centre_distance < 200.0,
		"the Spring shot pulls back and centres near K (zoom %.2f, distance %.0f)" % [zoom_ratio, centre_distance])
	await frames(130)
	check(not CameraReveal.running and world.get_viewport().get_camera_2d() == player_camera
		and world.player.controls_enabled and world.emitter.input_enabled,
		"the reveal restores the player's camera, movement and pings")
	world.player.global_position = clearing_start
	await frames(4)
	world.player.global_position = spring
	await frames(4)
	check(not CameraReveal.running and world.player.controls_enabled, "returning to the Spring skips the reveal")


func _test_conversations() -> void:
	var elder := world.k_body
	world.player.global_position = elder.global_position + Vector2.DOWN * (elder.radius + KElder.TALK_MARGIN + 20.0)
	await frames(4)
	check((await _talk()).is_empty(), "Enter outside K's range does not start a conversation")

	world.player.global_position = elder.global_position + Vector2.DOWN * (elder.radius + 40.0)
	await frames(4)
	game.progress.erase("k_last_lines")
	game.progress["stats"].erase("matched_blob_notes")
	game.progress["stats"].erase("missed_blob_notes")
	game.progress["stats"].erase("last_progress_time")
	var first := await _talk()
	check(first.size() in [1, 2, 3] and first[0] in KElder.GREETINGS[0],
		"K converses from just outside its edge with zero guardians and an older save")
	await _finish_dialogue()

	var next := await _talk()
	check(not next.is_empty() and not next.any(func(line: String) -> bool: return line in first),
		"consecutive talks never reuse a line")
	await _finish_dialogue()

	game.add_stat("wrong_notes", 8)
	var legacy := await _talk()
	check(legacy.size() >= 2 and legacy[1] in KElder.FEEDBACK["repeated_tries"],
		"older wrong-note counts still influence K's feedback")
	await _finish_dialogue()

	game.free_vassal("C")
	game.add_stat("matched_blob_notes", 8)
	game.add_stat("missed_blob_notes", 1)
	var one := await _talk()
	check(one.size() >= 2 and "cyan" in one[0] and not "yellow" in one[0],
		"K names the freed guardian's colour after one vassal")
	check(one.size() >= 2 and one[1] in KElder.FEEDBACK["clear_notes"],
		"accurate pings lead K to remark on attentive listening")
	await _finish_dialogue()

	game.add_stat("missed_blob_notes", 10)
	var retried := await _talk()
	check(retried.size() >= 2 and retried[1] in KElder.FEEDBACK["repeated_tries"],
		"repeated misses change K's feedback at the same guardian count")
	await _finish_dialogue()

	game.free_vassal("Y")
	var two := await _talk()
	var opener := two[0].to_lower() if two.size() >= 1 else ""
	check(two.size() >= 2 and "cyan" in opener and "yellow" in opener and not "magenta" in opener
		and two[0].left(1) == two[0].left(1).to_upper(),
		"K names both freed colours after two vassals, starting with a capital letter")
	await _finish_dialogue()


func _test_ending() -> void:
	game.free_vassal("M")
	var closing := await _talk()
	check(closing.size() >= 9 and world.k_body.ending_locked,
		"three freed guardians start the long closing speech (%d lines)" % closing.size())
	var speech := "
".join(closing)
	check("small voices in this world" in speech and "let it go" in speech,
		"the closing speech gives journey numbers and K's sacrifice")
	var tier: int = world.bloom_level()
	check((tier < 4) == (ElderSpeech.UNHEARD_LINES.get(tier, "<none>") in closing),
		"K mentions unheard voices only below the top tier")
	check(not game.progress["ended"] and world.bloom.level == 0,
		"the world awaits the last line before the colour ending")
	await _finish_dialogue()
	check(game.progress["ended"] and game.is_vassal_freed("K"), "finishing the speech unlocks the ending")
	await frames(130)
	check(not world.k_body.visible and world.bloom.level == world.bloom_level() and world.world_bloom.mote_count() > 0,
		"K bursts and is gone, and the world takes its colour tier")
	check(world.get_node_or_null("KMark") != null, "a ring of colour marks where K rested")
	var card: EndingScreen
	for frame in range(900):
		await frames(1)
		for child in world.get_children():
			if child is EndingScreen:
				card = child
		if card != null:
			break
	check(is_instance_valid(card), "the original ending card follows the celebration")
	if is_instance_valid(card):
		var explore := card.get_child(0).get_child(1).get_child(2) as Button
		explore.pressed.emit()
	await frames(4)
	check(world.player.controls_enabled and world.emitter.input_enabled,
		"Continue Exploring restores movement and pings")
	var after := await _talk()
	check(after.is_empty() and not world.k_body.ending_locked and world.k_body.is_gone(),
		"K is gone after the ending: there is no one left to talk to")

	# Helping more blobs after the ending reaches the next colour tier.
	var before_tier: int = world.bloom.level
	if before_tier < 4:
		for area in game.AREAS:
			world.generate_area(area)
		var raised := false
		for area in ["clearing"] + Array(game.AREAS):
			for blob in world._all_blobs():
				if blob.area == area and not blob.is_freed():
					world._debug_free_blob(blob)
					if world.bloom.level > before_tier:
						raised = true
						break
			if raised:
				break
		check(raised and int(game.progress.get("bloom_tier", 0)) == world.bloom.level
			and world.hud._message_label.text in WorldBloom.RAISE_MESSAGES.values(),
			"helping more blobs after the ending raises the colour tier with a message (%d -> %d)" % [before_tier, world.bloom.level])
		await frames(420)
	var thresholds := WorldBloom.THRESHOLDS
	check(thresholds == [0.25, 0.5, 0.8], "colour tiers start at 25%, 50% and 80% of the blobs helped")


func _talk() -> Array[String]:
	var start := world.dialogue.history.size()
	await _press_enter()
	var lines: Array[String] = []
	for line in world.dialogue.history.slice(start):
		lines.append(line[1])
	return lines


func _test_interrupted_reveal() -> void:
	world.queue_free()
	await frames(2)
	game.new_progress(4242)
	game.progress["clearing_done"] = true
	world = WORLD_SCENE.instantiate() as GameWorld
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	await frames(4)
	var started := CameraReveal.running
	world.queue_free()
	await frames(4)
	check(started and not CameraReveal.running, "leaving during the Spring shot releases the shared reveal guard")


func _finish_dialogue() -> void:
	for index in range(40):
		if not world.dialogue.is_busy():
			break
		await _press_enter()


func _press_enter() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = game.key_for("echo_dialogue") as Key
	event.pressed = true
	Input.parse_input_event(event)
	await frames(1)
	event.pressed = false
	Input.parse_input_event(event)
	await frames(1)


func frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok  " + message)
	else:
		failures += 1
		printerr("  !!  " + message)


func _finish() -> void:
	print("K ELDER TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
