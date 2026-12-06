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
	await _test_follow_logging()
	await _test_calm_approach()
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
	_check("vassal B exists with 8 crystals", vassal != null and vassal.crystals.size() == 8)
	_check("dash hint says Hold", _content.get("_dash_hint_label").text.begins_with("Hold Spacebar"))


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
	var vassal: VassalB = _content.vassal_b
	_teleport(vassal.global_position + Vector2(0, 120))  # inside the crystal circle
	await _frames(3)
	_check("asleep at first", vassal.state == VassalB.State.ASLEEP)
	_ping(0, 0.5)
	await _wait(1.2)
	_check("a ping wakes it and it sings", vassal.state == VassalB.State.SINGING)
	_check("no pinging while it sings", not _emitter.input_enabled)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 8.0)
	_check("after the melody it listens", vassal.state == VassalB.State.LISTENING)
	_check("ping allowed again while it listens", _emitter.input_enabled)
	# A wrong note: everything dims and it sings again.
	_ping(0, 0.5)
	await _wait(1.6)
	_check("wrong note: it sings the melody again", vassal.state == VassalB.State.SINGING and vassal.step == 0)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 8.0)
	# A correct note, then a wrong one mid-way: resets.
	_ping(1, 0.5)
	await _wait(1.6)
	_check("correct first note lights the D crystal", vassal.step == 1 and vassal.crystals[1].lit)
	_check("other crystals stay dim", not vassal.crystals[4].lit and not vassal.crystals[0].lit)
	_ping(6, 0.5)
	await _wait(1.6)
	_check("wrong order resets the progress", vassal.step == 0 and not vassal.crystals[1].lit)
	await _wait_for_state(vassal, VassalB.State.LISTENING, 8.0)
	for phase_index in range(VassalB.MELODIES.size()):
		var notes: Array = VassalB.MELODIES[phase_index]
		for degree in notes:
			_ping(int(degree), 0.5)
			await _wait(1.7)
		_check("phase %d (%d notes) completed" % [phase_index + 1, notes.size()], vassal.phase == phase_index + 1)
		if phase_index + 1 < VassalB.MELODIES.size():
			await _wait_for_state(vassal, VassalB.State.LISTENING, 12.0)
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
		_check("card hints that other blobs still wait", str(card.get("message")).contains("still waiting"))
		card.call("_continue_to_demo")
	await _frames(3)
	_check("game resumes after Continue", not get_tree().paused and _player.controls_enabled)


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
