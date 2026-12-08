extends Node
## Headless checks of the demo additions: vassal B (crystal melody in three phases), the
## slow-approach blob and its Shift hint, the new playtest log events, progressive particles.
## Run: godot --headless --fixed-fps 60 --path ECHO res://tests/demo_tests.tscn

const LOG_DIR := "user://demo_test_logs"

var _world: Node2D
var _player: PlayerController
var _emitter: PingEmitter
var _content: DemoContent
var _failures := 0
var _checks := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var logger := get_node_or_null("/root/PlaytestLogger")
	logger.set("log_directory", LOG_DIR)
	_world = (load("res://scenes/world/demo_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	await _frames(3)
	for child in _world.get_children():
		if child is DemoIntro:
			child.queue_free()
		if child is DemoContent:
			_content = child
	_player = _world.get("player")
	_emitter = _world.get("emitter")
	_player.controls_enabled = true
	_emitter.input_enabled = true
	await _frames(2)
	await _test_layout()
	await _test_dash_current()
	await _test_note_key_ping()
	await _test_dark_guidance()
	await _test_follow_logging()
	await _test_calm_approach()
	await _test_blob_reply_audio()
	await _test_vassal_b()
	_test_logs()
	_cleanup_logs()
	print("DEMO TESTS: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await _frames(int(seconds * 60.0))


func _teleport(at: Vector2) -> void:
	_player.global_position = at
	_player.velocity = Vector2.ZERO


func _ping_chord(tones: Array, charge: float = 0.5) -> void:
	_emitter.ping_tone_index = tones[0]
	_emitter.ping_color = EchoNotes.color_for(tones[0])
	_emitter.chord_tone_indices = PackedInt32Array(tones.slice(1))
	var colors: Array[Color] = []
	for degree in tones.slice(1):
		colors.append(EchoNotes.color_for(degree))
	_emitter.chord_colors = colors
	_emitter.emit_ping(false, lerpf(_emitter.minimum_ping_range, _emitter.maximum_ping_range, charge), charge)
	_emitter.chord_tone_indices = PackedInt32Array()


func _ping(tone: int, charge: float = 0.5) -> void:
	_emitter.ping_tone_index = tone
	_emitter.chord_tone_indices = PackedInt32Array()
	_emitter.ping_color = EchoNotes.color_for(tone)
	_emitter.emit_ping(false, lerpf(_emitter.minimum_ping_range, _emitter.maximum_ping_range, charge), charge)


# --- Tests ---------------------------------------------------------------------------------

func _test_layout() -> void:
	print("layout")
	var geometry: WorldGeometry = _world.get("geometry")
	var center := DemoLayout.VASSAL_B_CENTER
	_check("vassal B hall is walkable around B", geometry.is_walkable(center + Vector2(0, 330), 30.0))
	for point in [Vector2(-1420.0, 2010.0), Vector2(-1395.0, 2160.0), Vector2(-1400.0, 2300.0)]:
		_check("corridor from the dark caves to the hall walkable at %s" % point, geometry.is_walkable(point, 30.0))
	_check("slow-steps nook walkable", geometry.is_walkable(Vector2(-1400.0, 0.0), 30.0))
	_check("corridor to the nook walkable", geometry.is_walkable(Vector2(-1050.0, -10.0), 30.0))
	var vassal: VassalB = _content.vassal_b
	_check("vassal B exists with its crystals", vassal != null and vassal.crystals.size() == VassalB.CRYSTAL_COUNT)
	_check("dash hint says Hold", _content.get("_dash_hint_label").text.begins_with("Hold Spacebar"))
	var hud: EchoHud = _world.get("hud")
	_check("controls help does not mention chords before they unlock", not hud.chords_available)


func _test_dash_current() -> void:
	print("demo dash current")
	var zone: CurrentZone = _content.currents[0]
	_check("the first dash zone is horizontal (flows east-west, no diagonal)", absf(zone.direction.y) < 0.01 and absf(zone.direction.x) > 0.99)
	var interaction: BlobDashCurrentInteraction = _content.get("_dash_current_interaction")
	var hint: Label = _content.get("_dash_hint_label")
	_teleport(DemoContent.DASH_CURRENT_HINT_POSITION)
	await _wait(DemoContent.DASH_CURRENT_HINT_DELAY + 1.1)
	_check("dash hint appears near the current", hint.visible and hint.modulate.a > 0.9)
	_teleport(Vector2.ZERO)
	await _wait(0.5)
	_check("dash hint fades when leaving without crossing", not hint.visible)

	var center := zone.global_position
	var bank := zone.direction
	var lane_offset := bank.orthogonal() * -48.0
	_teleport(center + lane_offset + bank * 32.0)
	Input.action_press("echo_left")
	Input.action_press("echo_dash")
	await _frames(4)
	Input.action_release("echo_dash")
	await _wait(1.25)
	Input.action_release("echo_left")
	_check("a short dash followed by running stays on the starting bank",
		(_player.global_position - center).dot(bank) > 0.0 and interaction.progress_done == 0.0)

	_teleport(center + lane_offset + bank * 96.0)
	await _wait(0.3)
	Input.action_press("echo_dash")
	await _wait(_player.max_dash_charge_time + 0.1)
	Input.action_press("echo_left")
	Input.action_release("echo_dash")
	await _wait(0.7)
	Input.action_release("echo_left")
	_check("a charged dash crosses the current and earns progress",
		(_player.global_position - center).dot(bank) < -zone.size.y * 0.5 and interaction.progress_done > 0.0)
	_teleport(DemoContent.DASH_CURRENT_HINT_POSITION)
	await _wait(DemoContent.DASH_CURRENT_HINT_DELAY + 0.5)
	_check("dash hint stays hidden after a charged crossing", not hint.visible)


func _note_key(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _test_note_key_ping() -> void:
	print("note keys ping like E")
	_teleport(Vector2.ZERO)
	await _wait(2.0)
	var released: Array = []
	var on_released := func(tone: int, _tones: PackedInt32Array, charge: float, _seconds: float) -> void:
		released.append([tone, charge])
	_emitter.player_ping_released.connect(on_released)
	_note_key("echo_note_3", true)
	await _wait(0.3)
	_check("holding a note key charges the ping", _emitter.ping_charging and _emitter.ping_charge > 0.1 and _emitter.ping_tone_index == 2)
	await _wait(0.5)
	var charge_while_held := _emitter.ping_charge
	_check("the charge keeps growing while the key is held", charge_while_held > 0.5)
	_note_key("echo_note_3", false)
	await _wait(0.2)
	_check("releasing the note key sends the ping with that note and charge", released.size() == 1 and int(released[0][0]) == 2 and float(released[0][1]) >= charge_while_held - 0.01 and not _emitter.ping_charging)
	await _wait(1.5)
	_note_key("echo_note_5", true)
	await _frames(3)
	_note_key("echo_note_5", false)
	await _wait(0.2)
	_check("a quick tap sends a short ping", released.size() == 2 and int(released[1][0]) == 4 and float(released[1][1]) < 0.2)
	_emitter.player_ping_released.disconnect(on_released)
	await _wait(1.5)


func _test_dark_guidance() -> void:
	print("demo dark guidance")
	var guide: BlobPingGuidanceInteraction
	for child in _content.creatures.get_children():
		var interaction := child.get_node_or_null("Interaction") as BlobPingGuidanceInteraction
		if interaction != null:
			guide = interaction
			break
	_check("dark guidance blob found", guide != null)
	if guide == null:
		return

	var home := guide.blob.global_position
	_check("guidance blob starts in darkness", _world.call("is_in_dark_zone", home))
	var boss_exit := Vector2(-1400.0, 2160.0)
	guide.blob.global_position = boss_exit
	_teleport(boss_exit + Vector2(0.0, 110.0))
	_ping(3)
	await _wait(1.0)
	_check("the lit corridor to Vassal B does not free the blob",
		not _world.call("is_in_dark_zone", guide.blob.global_position) and not guide.is_completed)

	guide.blob.global_position = home
	for point in [Vector2(-1220.0, 1120.0), Vector2(-1150.0, 1050.0),
			Vector2(-1090.0, 965.0), Vector2(-1040.0, 875.0)]:
		_teleport(point)
		_ping(3)
		await _wait(1.7)
	_check("pings guide the blob to the lit north exit",
		guide.is_completed and not _world.call("is_in_dark_zone", guide.blob.global_position))


func _test_follow_logging() -> void:
	print("follow blob logs when it heads home")
	var blob: EchoBlob = null
	for child in _content.creatures.get_children():
		if child is EchoBlob and (child as EchoBlob).interaction_id == "show_me":
			blob = child
	_check("follow-me blob found", blob != null)
	if blob == null:
		return
	_teleport(blob.global_position + Vector2(60, 0))
	await _wait(1.5)
	_teleport(blob.global_position + Vector2(900, -300))
	await _wait(2.0)
	_check("follow-me blob started heading home", int((blob.get_node("Interaction") as BlobInvitationInteraction).phase) == BlobInvitationInteraction.Phase.RETURNING or int((blob.get_node("Interaction") as BlobInvitationInteraction).phase) == BlobInvitationInteraction.Phase.WAIT_FOR_REARM)


func _test_calm_approach() -> void:
	print("slow-approach blob (Shift)")
	var blob: EchoBlob = _content.get("_calm_blob")
	_check("calm blob is NERVOUS", blob != null and blob.need == EchoBlob.Need.NERVOUS)
	var label: Label = _content.get("_calm_hint_label")
	_check("no Shift hint at the start", not label.visible)
	# Rush at it twice: it rolls away each time, then the hint appears.
	for attempt in range(2):
		_teleport(blob.global_position + Vector2(320, 0))
		await _frames(2)
		Input.action_press("echo_left")
		var fled := false
		for frame in range(150):
			await get_tree().physics_frame
			if bool(blob.get("_fleeing")):
				fled = true
				break
		Input.action_release("echo_left")
		_check("rushing at it makes it roll away (try %d)" % (attempt + 1), fled)
		await _wait(1.5)
	await _wait(1.2)
	_check("Shift hint shown after it rolled away twice", label.visible and label.modulate.a > 0.5)
	await _wait(DemoContent.CALM_HINT_VISIBLE_SECONDS + 0.8)
	_check("Shift hint disappears again after a few seconds, even if the blob is not helped", not label.visible and blob.state != EchoBlob.State.FREED)
	# Now slowly: hold Shift and walk up to it, stay beside it, then call its note.
	_teleport(blob.global_position + Vector2(300, 0))
	await _frames(2)
	Input.action_press("echo_slow")
	Input.action_press("echo_left")
	for frame in range(60 * 6):
		await get_tree().physics_frame
		if _player.global_position.distance_to(blob.global_position) < 95.0:
			break
	Input.action_release("echo_left")
	_check("walking slowly does not scare it", not bool(blob.get("_fleeing")))
	await _wait(3.6)
	Input.action_release("echo_slow")
	_check("staying calm beside it makes it ready", bool(blob.get("_warm")))
	_ping(blob.note, 0.3)
	await _wait(1.0)
	_check("calm blob freed by its note", blob.state == EchoBlob.State.FREED)
	await _wait(1.0)
	_check("Shift hint hidden once it is helped", not label.visible or label.modulate.a < 0.1)
	var particles := get_tree().get_first_node_in_group("ambient_particles")
	_check("ambient particles grew with progress", particles != null and float(particles.get("progress")) > 0.0)


func _test_vassal_b() -> void:
	print("vassal B")
	_world.call("_on_demo_interactions_completed")
	_check("helping every blob alone does not unlock chords", not bool(_world.get("_debug_chords_enabled")))
	var vassal: VassalB = _content.vassal_b
	_check("seven crystals, one per colour (a single red one)", vassal.crystals.size() == 7)
	_teleport(vassal.global_position + Vector2(0, 250))
	await _frames(3)
	var before := vassal.crystals[0].position
	await _wait(0.5)
	_check("crystals circle around B", vassal.crystals[0].position.distance_to(before) > 20.0)
	_check("asleep at first", vassal.state == VassalB.State.ASLEEP)
	_ping(0, 0.5)
	await _wait(1.2)
	_check("a ping wakes it and it sings", vassal.state == VassalB.State.SINGING)
	_check("no pinging while it sings", not _emitter.input_enabled)
	await _wait_for_state(vassal, VassalB.State.WAITING, 8.0)
	_check("after the melody a short pause", vassal.state == VassalB.State.WAITING and not _emitter.input_enabled)
	await _wait(1.0)
	_check("still no pinging 1 s after the melody", not _emitter.input_enabled)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 3.0)
	_check("then it listens and the ping is back", vassal.state == VassalB.State.LISTENING and _emitter.input_enabled)
	await _wait(20.0)
	_check("no idle replay: it keeps listening", vassal.state == VassalB.State.LISTENING)
	# A wrong note: a clear reset, then it sings again.
	_ping(0, 0.5)
	await _wait(1.2)
	_check("wrong note: red reset shown", float(vassal.get("_wrong")) > 0.0)
	_check("wrong note: progress gone and ping locked", vassal.step == 0 and not _emitter.input_enabled)
	await _wait_for_state(vassal, VassalB.State.WAITING, 10.0)
	_check("after a mistake it sings the melody again", vassal.state == VassalB.State.WAITING)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 3.0)
	# Right notes in the wrong order also reset.
	_ping(4, 0.5)
	await _wait(1.6)
	_check("right note in the wrong order resets", vassal.step == 0 and vassal.state == VassalB.State.SINGING)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 12.0)
	_ping(1, 0.5)
	await _wait(1.6)
	_check("correct first note lights the D crystal", vassal.step == 1 and vassal.crystals[1].lit)
	_check("other crystals stay dim", not vassal.crystals[4].lit and not vassal.crystals[0].lit)
	_ping(6, 0.5)
	await _wait(1.6)
	_check("a wrong second note resets the progress", vassal.step == 0 and not vassal.crystals[1].lit)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 12.0)
	for phase_index in range(VassalB.MELODIES.size()):
		var notes: Array = VassalB.MELODIES[phase_index]
		for note_index in range(notes.size()):
			var degree: int = notes[note_index]
			if phase_index == 0 and note_index == 0:
				# A chord (B D F) that contains the awaited D: it must count, whichever crystal it touches first.
				_ping_chord([6, 8, 10], 0.5)
				await _wait(1.7)
				_check("a chord containing the right note counts", vassal.step == 1 and vassal.crystals[1].lit and not vassal.crystals[6].lit)
				continue
			_ping(degree, 0.5)
			await _wait(1.7)
		_check("phase %d (%d notes) completed" % [phase_index + 1, notes.size()], vassal.phase == phase_index + 1)
		if phase_index + 1 < VassalB.MELODIES.size():
			await _wait_for_state(vassal, VassalB.State.LISTENING, 14.0)
			_check("phase %d melody has %d notes" % [phase_index + 2, vassal.melody().size()], vassal.melody().size() == notes.size() + 1)
	_check("vassal B freed after the three phases", vassal.is_freed())
	_check("ping usable after it is freed", _emitter.input_enabled)
	await _wait(3.8)
	var card: Node = null
	for child in _world.get_children():
		if child.get_script() == preload("res://scripts/ui/demo_end_card.gd"):
			card = child
	_check("demo end card shown", card != null)
	if card != null:
		var message := str(card.get("message"))
		_check("card invites to keep exploring", message.contains("Keep exploring") or message.contains("keep exploring"))
		_check("card hints that some blobs still wait", message.contains("not been answered"))
		_check("card announces chord mode", message.contains("chord mode"))
		var music := get_tree().get_first_node_in_group("game_music_player") as Node
		_check("music keeps playing under the end card", music == null or music.process_mode == Node.PROCESS_MODE_ALWAYS)
		card.call("_continue_to_demo")
	await _frames(3)
	_check("game resumes after Keep playing", not get_tree().paused and _player.controls_enabled)
	_check("beating the boss unlocks chord mode", bool(_world.get("_debug_chords_enabled")))
	var hud: EchoHud = _world.get("hud")
	_check("controls help now mentions chords", hud.chords_available)
	# Back to the menu and resume: nothing is lost.
	_world.call("leave_demo_to_menu")
	await _frames(3)
	var title := get_tree().current_scene
	_check("menu shown, demo kept aside", title != _world and not _world.is_inside_tree() and get_node("/root/Game").suspended_demo == _world)
	title.call("_resume_demo")
	await _frames(3)
	_check("Resume Demo brings the same world back", _world.is_inside_tree() and get_tree().current_scene == _world)
	_check("vassal B still freed after resuming", _content.vassal_b.is_freed() and _player.controls_enabled)


func _test_blob_reply_audio() -> void:
	print("blob replies (audio)")
	_check("blob voice is the same sample as the ping", EchoNotes.voice_stream(2) == load(PingEmitter.NOTE_SAMPLE_PATHS[2]))
	var blob: EchoBlob = null
	for child in _content.creatures.get_children():
		if child is EchoBlob and (child as EchoBlob).state != EchoBlob.State.FREED and (child as EchoBlob).interaction_id == "frightened_blob":
			blob = child
	_check("found a blob to answer", blob != null)
	if blob == null:
		return
	_teleport(blob.global_position + Vector2(160, 0))
	await _wait(0.5)
	var wrong := posmod(blob.note + 1, 7)
	_ping(wrong, 0.15)
	var first_reply := -1.0
	var elapsed := 0.0
	var ping_reached := -1.0
	for frame in range(150):
		await get_tree().physics_frame
		elapsed += 1.0 / 60.0
		for wave in get_tree().get_nodes_in_group("active_ping_waves"):
			if wave is PingWave and (wave as PingWave).get_source() == blob and first_reply < 0.0:
				first_reply = elapsed
		if ping_reached < 0.0 and float(blob.get("_jolt")) > 0.3:
			ping_reached = elapsed
	_check("the blob answers a wrong note", first_reply > 0.0)
	_check("its answer waits until your note has faded (~0.8 s)", first_reply > 0.0 and ping_reached >= 0.0 and first_reply - ping_reached >= 0.7)


func _wait_for_state(vassal: VassalB, wanted: int, timeout: float) -> void:
	var frames := int(timeout * 60.0)
	for frame in range(frames):
		if vassal.state == wanted:
			return
		await get_tree().physics_frame


func _test_logs() -> void:
	print("playtest log")
	var logger := get_node_or_null("/root/PlaytestLogger")
	var path: String = logger.get("_file_path")
	logger.call("end_session", false)
	var text := FileAccess.get_file_as_string(path)
	_check("log file written", text.length() > 0)
	for needle in ["vassal_phase_started", "vassal_crystal_pinged", "vassal_melody_reset", "vassal_phase_completed",
			"vassal_b_melody", "blob_fled", "moved_too_fast", "hint_shown", "slow_walk", "blob_returning_home",
			"expected_note", "used_note", "interaction_finished"]:
		_check("log has %s" % needle, text.contains(needle))


func _cleanup_logs() -> void:
	var directory := DirAccess.open(LOG_DIR)
	if directory == null:
		return
	for file_name in directory.get_files():
		directory.remove(file_name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))
