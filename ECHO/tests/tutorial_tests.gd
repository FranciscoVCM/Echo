extends Node
## Run with --headless --fixed-fps 60 --path ECHO res://tests/tutorial_tests.tscn

const WORLD_SCENE := preload("res://scenes/world/game_world.tscn")

var _game: Node
var _world: GameWorld
var _content: ClearingTutorial
var _logger: Node
var _checks := 0
var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = get_node("/root/Game")
	_game.test_mode = true
	_game.new_progress(4242)
	_logger = get_node("/root/PlaytestLogger")
	_logger.log_directory = "user://tutorial_test_logs"
	_spawn_world()
	await _frames(4)
	_test_layout()
	_test_encounters()
	await _test_awakening()
	await _test_controls()
	await _test_walk_to_spring()
	await _test_dash()
	await _test_long_ping()
	await _test_melody()
	await _test_connection()
	await _test_nervous()
	_test_playtest_log()
	await _test_reload_and_debug()
	print("TUTORIAL TESTS: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _spawn_world() -> void:
	_world = WORLD_SCENE.instantiate() as GameWorld
	add_child(_world)
	_content = _world.get_node("ClearingContent") as ClearingTutorial


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok  ", label)
	else:
		_failures += 1
		printerr("  !!  ", label)


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await _frames(roundi(seconds * 60))


func _teleport(at: Vector2) -> void:
	_world.player.global_position = at
	_world.player.velocity = Vector2.ZERO


func _ping(note: int, charge: float = 0.55) -> void:
	var emitter := _world.emitter
	emitter.ping_tone_index = note
	emitter.ping_color = EchoNotes.color_for(note)
	emitter.emit_ping(false, emitter.range_for_charge(charge), charge)


func _blob(id: String) -> EchoBlob:
	for blob in _content.spawned_blobs:
		if blob.blob_id == "clearing:" + id:
			return blob
	return null


func _test_layout() -> void:
	var geometry := _world.geometry
	var clearing := geometry.region_data("clearing")
	var mouth := Vector2(0, 1150)
	var passage := WorldGeometry.smooth_polyline(ClearingLayout.DARK_PATH)
	var south := true
	for room in clearing["rooms"]:
		south = south and room[0].y - room[2] * (1.0 + room[3]) > mouth.y
	for corridor in clearing["corridors"]:
		for point in corridor[0]:
			south = south and point.y >= mouth.y
	_check(south and ClearingLayout.START == _world.player.global_position,
		"the Clearing rooms and routes lie south of the Spring")
	_check(passage[-1] == mouth and geometry.is_walkable(mouth, 40.0)
		and geometry.region_at(mouth + Vector2.UP * 30.0) == "hub",
		"the dark passage reaches the Spring at its south mouth (0, 1150)")

	var dark_throughout := true
	var walkable := true
	for index in range(passage.size() - 1):
		var at := passage[index]
		for offset in [-80.0, 0.0, 80.0]:
			dark_throughout = dark_throughout and _world.is_in_dark_zone(at + Vector2(offset, 0))
		walkable = walkable and geometry.is_walkable(at, 24.0)
	_check(dark_throughout and _world.is_in_dark_zone(mouth + Vector2.DOWN)
		and not _world.is_in_dark_zone(mouth + Vector2.UP),
		"darkness covers the passage to the mouth, including both sides")
	_check(walkable, "the curved passage leaves room to walk past its rocks")

	var hub := geometry.region_data("hub")
	var only_joins_at_mouth := true
	for polygon in clearing["polygons"]:
		for hub_polygon in hub["polygons"]:
			for overlap in Geometry2D.intersect_polygons(polygon, hub_polygon):
				for point in overlap:
					only_joins_at_mouth = only_joins_at_mouth and absf(point.x) <= 135.0 and absf(point.y - mouth.y) <= 160.0
	_check(only_joins_at_mouth, "the Clearing joins the Spring only at its south mouth")
	var touches_an_area := false
	for area in _game.AREAS:
		for area_polygon in geometry.region_data(area)["polygons"]:
			for polygon in clearing["polygons"]:
				touches_an_area = touches_an_area or not Geometry2D.intersect_polygons(polygon, area_polygon).is_empty()
	_check(not touches_an_area, "no Clearing room or passage joins a sense area")

	var lit_floor := geometry.outer_loops.duplicate()
	for zone in clearing["dark_zones"]:
		var remaining: Array[PackedVector2Array] = []
		for floor_polygon in lit_floor:
			remaining.append_array(Geometry2D.clip_polygons(floor_polygon, zone))
		lit_floor = remaining
	var spring: Vector2 = hub["markers"]["test_start"]
	_check(not lit_floor.any(func(poly: PackedVector2Array) -> bool:
		return Geometry2D.is_point_in_polygon(ClearingLayout.START, poly) and Geometry2D.is_point_in_polygon(spring, poly)
	), "the dark passage cannot be bypassed along lit floor")


func _test_encounters() -> void:
	var positions := {}
	var ids := {}
	var interactions := {}
	for blob in _content.spawned_blobs:
		ids[blob.blob_id] = true
		if blob.group != null:
			positions[blob.group.interaction_id] = positions.get(blob.group.interaction_id, Vector2.ZERO) \
				+ blob.global_position / blob.group.members.size()
			interactions[blob.group.interaction_id] = true
		else:
			positions[blob.interaction_id] = blob.global_position
			interactions[blob.interaction_id] = true
	positions["dash_current"] = _world.player.dash_barrier_zone.global_position
	for id in ["dash_current", "long_ping", "three_notes", "sound_connection", "nervous_blob"]:
		_check(interactions.has(id), "%s is available" % id)
	for id in ["show_me", "same_wave_angle", "frightened_blob", "ping_guidance"]:
		_check(not interactions.has(id), "%s is absent from the Clearing" % id)
	_check(ids.size() == 7 and ids.keys().all(func(id: String) -> bool: return id.begins_with("clearing:")),
		"all seven blobs have unique Clearing save IDs")
	var west := 0
	var east := 0
	for at in positions.values():
		west += int(at.x < 0)
		east += int(at.x > 0)
	_check(west == 2 and east == 2 and positions["dash_current"].x == 0,
		"two interactions on each side balance the central dash")
	var rooms: Array = _world.geometry.region_data("clearing")["rooms"]
	for room in rooms:
		var center: Vector2 = room[0]
		var outline := WorldGeometry.noisy_ellipse(center, room[1], room[2], room[3], room[4])
		_check(positions.values().any(func(at: Vector2) -> bool: return Geometry2D.is_point_in_polygon(at, outline)),
			"tutorial room at %s contains an interaction" % center)


func _test_awakening() -> void:
	_check(_world.intro_running() and not _world.emitter.input_enabled,
		"campaign starts with the awakening intro")
	var awaken := InputEventAction.new()
	awaken.action = "echo_ping"
	awaken.pressed = true
	Input.parse_input_event(awaken)
	await _frames(2)
	awaken.pressed = false
	Input.parse_input_event(awaken)
	await _wait(1.0)
	_check(_game.progress["clearing_awakened"] and _world.player.controls_enabled and _world.emitter.input_enabled,
		"awakening records progress and enables movement and pings")


func _test_controls() -> void:
	var panel := _world.get_node("CampaignDebugMenu").get_child(0) as Control
	var debug_key := InputEventKey.new()
	debug_key.physical_keycode = KEY_B
	debug_key.pressed = true
	Input.parse_input_event(debug_key)
	await _frames(2)
	_check(panel.visible and _game.unlocked_chords().is_empty(), "B opens debug without granting chords")
	Input.parse_input_event(debug_key)
	await _frames(2)
	_check(not panel.visible, "B closes debug")

	var note := InputEventAction.new()
	note.action = "echo_note_2"
	note.pressed = true
	var quick_pings := [0]
	var count_quick := func(_at: Vector2, is_echo: bool, charge: float, tone: int, _frequency: float) -> void:
		if not is_echo and tone == 1 and charge < 0.2:
			quick_pings[0] += 1
	_world.emitter.ping_emitted.connect(count_quick)
	_world.emitter.ping_cooldown_remaining = 0.0
	Input.parse_input_event(note)
	await _frames(2)
	note.pressed = false
	Input.parse_input_event(note)
	await _frames(2)
	_world.emitter.ping_emitted.disconnect(count_quick)
	_check(quick_pings[0] == 0 and _world.emitter.ping_tone_index == 1,
		"number keys select a note without sending a Ping")


func _test_walk_to_spring() -> void:
	var route := [
		Vector2(110, 3090), Vector2(245, 2915), Vector2(200, 2710),
		Vector2(-180, 2710), Vector2(-310, 2620), Vector2(-310, 2500),
		Vector2(-220, 2440), Vector2(-140, 2345),
	]
	var passage := WorldGeometry.smooth_polyline(ClearingLayout.DARK_PATH)
	route.append_array(Array(passage.slice(0, -1)))
	route.append(ClearingLayout.SPRING_MOUTH + Vector2.DOWN * 30)
	var obstruction := ""
	for at in route:
		var collision := _world.player.move_and_collide(at - _world.player.global_position)
		if collision != null:
			obstruction = " (hit %s at %s on the way to %s)" % [collision.get_collider(), collision.get_position(), at]
			break
	await _frames(4)
	_check(obstruction.is_empty() and _world.current_region == "clearing" and not _game.progress["clearing_done"],
		"the overlapping floor stays in the Clearing south of the mouth")
	var spring: Vector2 = _world.geometry.region_data("hub")["markers"]["test_start"]
	if obstruction.is_empty() and _world.player.move_and_collide(spring - _world.player.global_position) != null:
		obstruction = " (blocked at the Spring mouth)"
	await _frames(4)
	_check(obstruction.is_empty() and _world.current_region == "hub" and _game.progress["clearing_done"]
		and _world.area_freed("clearing") == 0, "walk from awakening to the Spring without helping any blobs" + obstruction)
	if CameraReveal.running:
		await _wait(6.0)


func _test_dash() -> void:
	var zone := _world.player.dash_barrier_zone
	var interaction := _blob("dash_current").get_node("Interaction") as BlobDashCurrentInteraction
	_check(zone.direction.is_equal_approx(Vector2.RIGHT), "the air current crosses east to west")
	var lane := zone.global_position + Vector2(0, 52)
	_teleport(lane + Vector2(32, 0))
	await _frames(2)
	Input.action_press("echo_left")
	Input.action_press("echo_dash")
	await _frames(4)
	Input.action_release("echo_dash")
	await _wait(0.9)
	Input.action_release("echo_left")
	_check(_world.player.global_position.x > lane.x and interaction.progress_done == 0,
		"a short dash cannot cross the air current")

	for side in [1.0, -1.0]:
		_teleport(lane + Vector2(96 * side, 0))
		await _wait(_world.player.dash_cooldown_remaining + 0.1)
		Input.action_press("echo_dash")
		await _wait(_world.player.max_dash_charge_time + 0.1)
		var travel := "echo_left" if side > 0 else "echo_right"
		Input.action_press(travel)
		Input.action_release("echo_dash")
		await _wait(0.7)
		Input.action_release(travel)
		_check((_world.player.global_position.x - lane.x) * side < -zone.size.y * 0.5,
			"charged dash crosses the current from bank %d" % int(side))
	_check(interaction.progress_done == 2 and interaction.blob.is_freed(),
		"two opposite crossings help the dash blob")


func _test_long_ping() -> void:
	var blob := _blob("long_ping")
	var shore := blob.global_position + Vector2(-355, 0)
	_teleport(shore)
	await _frames(3)
	var collision := _world.player.move_and_collide(blob.global_position - shore, true)
	_check(_world.geometry.is_walkable(shore) and collision != null
		and (collision.get_collider() as CollisionObject2D).collision_layer == WorldGeometry.WATER_LAYER,
		"the raised shore marks a collision edge between the player and the island")
	_ping(blob.note, 0.0)
	await _wait(1.0)
	_check(not blob.is_freed(), "short ping from the shore does not help the island blob")
	_ping(blob.note, 0.8)
	await _wait(1.0)
	_check(not blob.is_freed(), "a ping that reaches the island still needs a full charge")
	_ping(blob.note, 1.0)
	await _wait(1.0)
	_check(blob.is_freed(), "a fully charged ping reaches and helps the island blob from dry land")


func _test_melody() -> void:
	var blob := _blob("three_notes")
	_teleport(blob.global_position + Vector2(110, 0))
	await _frames(3)
	for index in range(blob.melody.size()):
		_ping(blob.melody[index], 0.2)
		await _wait(0.9)
		_check(blob.is_freed() == (index == 2), "melody status after note %d of 3" % (index + 1))


func _test_connection() -> void:
	var group := _blob("connection:0").group
	_teleport(ClearingLayout.CONNECTION)
	await _frames(3)
	_check(group.mode == EchoBlobGroup.Mode.TIME_WINDOW and group.window_seconds == 20.0
		and group.members[0].note != group.members[1].note and group.members[1].note != group.members[2].note
		and group.members[0].note != group.members[2].note, "linked blobs use three notes and a 20-second timer")
	_ping(group.members[0].note)
	await _wait(0.9)
	_ping(group.members[1].note)
	await _wait(0.9)
	var time_left := group.members[1].group_window_ratio
	_ping(group.members[0].note)
	await _wait(0.9)
	_check(group.members[1].group_window_ratio > 0.0 and group.members[1].group_window_ratio < time_left,
		"repeating one note leaves the other blob's original timer running")
	_check(not group.is_resolved(), "two linked notes leave the group waiting")
	_ping(group.members[2].note)
	await _wait(0.9)
	_check(group.is_resolved() and group.members.all(func(blob: EchoBlob) -> bool: return blob.is_freed()),
		"playing each note within the timer frees the linked trio together")


func _test_nervous() -> void:
	var blob := _blob("calm_approach")
	_check(blob.need == EchoBlob.Need.NERVOUS, "the east nook holds the nervous blob")
	_teleport(blob.global_position + Vector2(-245, 0))
	await _frames(2)
	Input.action_press("echo_right")
	var fled := false
	for frame in range(90):
		await get_tree().physics_frame
		if bool(blob.get("_fleeing")):
			fled = true
			break
	Input.action_release("echo_right")
	_check(fled, "a rushed approach makes the nervous blob flee")
	await _wait(1.6)
	var approach := Vector2.LEFT if _world.geometry.is_walkable(blob.global_position + Vector2.LEFT * 160) else Vector2.RIGHT
	_teleport(blob.global_position + approach * 160.0)
	await _frames(2)
	var travel := "echo_right" if approach.x < 0 else "echo_left"
	Input.action_press("echo_slow")
	Input.action_press(travel)
	for frame in range(180):
		await get_tree().physics_frame
		if _world.player.global_position.distance_to(blob.global_position) < 100.0:
			break
	Input.action_release(travel)
	await _wait(3.6)
	Input.action_release("echo_slow")
	_ping(blob.note, 0.25)
	await _wait(1.0)
	_check(blob.is_freed(), "a slow approach and a soft matching ping help the nervous blob")


func _test_playtest_log() -> void:
	var path: String = _logger.get("_file_path")
	_logger.end_session(false)
	var contents := FileAccess.get_file_as_string(path)
	for event in ["dashpressed", "dashreleased", "blob_fled", "interaction_started", "interaction_finished"]:
		_check(contents.contains(event), "playtest log records %s" % event)


func _test_reload_and_debug() -> void:
	var finished_count := _world.area_freed("clearing")
	_world.queue_free()
	await _frames(3)
	_spawn_world()
	await _frames(4)
	var hub_start: Vector2 = _world.geometry.region_data("hub")["markers"]["test_start"]
	_check(_world.player.global_position.is_equal_approx(hub_start) and not _world.intro_running()
		and _world.area_freed("clearing") == finished_count and finished_count == 7,
		"reopening a finished Clearing restores blob IDs and starts at the Spring")
	_world.queue_free()
	await _frames(3)
	_game.new_progress(4242)
	_spawn_world()
	await _frames(4)
	_world.debug_finish_clearing()
	await _frames(4)
	_check(_game.progress["clearing_done"] and _game.progress["clearing_awakened"]
		and _world.player.global_position.is_equal_approx(hub_start) and not _world.intro_running(),
		"debug finish skips awakening and moves the player to the Spring")
	if CameraReveal.running:
		await _wait(KElder.REVEAL_OUT + KElder.REVEAL_HOLD + KElder.REVEAL_BACK + 0.2)
	_world.queue_free()
	await _frames(3)
