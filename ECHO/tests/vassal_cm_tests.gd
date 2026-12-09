extends Node2D
## Run with --headless --fixed-fps 60 --path ECHO res://tests/vassal_cm_tests.tscn

const PLAYER_SCENE := preload("res://scenes/player.tscn")

class PingProbe extends Node2D:
	var hit := false

	func _ready() -> void:
		add_to_group("ping_blobs")

	func receive_ping(_origin: Vector2, _is_echo: bool) -> void:
		hit = true


var _player: PlayerController
var _emitter: PingEmitter
var _checks := 0
var _failures := 0
var _completed_vassal := ""
var demo_mode := false


func _ready() -> void:
	add_to_group("game_world")
	_run.call_deferred()


func _run() -> void:
	_player = PLAYER_SCENE.instantiate()
	add_child(_player)
	EchoBlob.player = _player
	_emitter = _player.get_node("PingEmitter") as PingEmitter
	var camera := Camera2D.new()
	camera.name = "Camera2D"
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_player.add_child(camera)
	await _test_melody()
	await _test_blocks_and_touch()
	await _test_parry()
	_player.queue_free()
	_clear_pings()
	await _frames(3)
	print("\n%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_melody() -> void:
	_player.position = Vector2(0, VassalB.CAMERA_ZONE_RADIUS + 80.0)
	var boss := VassalB.new()
	boss.player = _player
	boss.emitter = _emitter
	add_child(boss)
	await _frames(2)
	_check(not CameraReveal.running, "C's chamber reveal waits for the player")
	_player.position = Vector2(0, 250)
	await _frames(2)
	_check(CameraReveal.running and not _emitter.input_enabled, "C reveals the chamber on entry")
	await _wait_for_reveal()
	_check(boss._chamber_revealed and not CameraReveal.running and _emitter.input_enabled,
		"C's reveal restores ping input")

	var expected := [[1, 4], [1, 4, 3], [1, 4, 3, 2]]
	for index in range(expected.size()):
		boss.phase = index
		_check(boss.melody() == expected[index], "C phase %d has the expected %d-note melody" % [index + 1, index + 2])
	boss.phase = 0

	_emit_tone(0, 400.0)
	await _check_answer_window(boss, "initial melody")
	_emit_tone(0, 400.0)
	await _frames(35)
	_check(boss.state == VassalB.State.SINGING and not _emitter.input_enabled,
		"a wrong note triggers a locked repeat")
	await _check_answer_window(boss, "repeat melody")
	_emit_tone(1, 400.0)
	await _frames(35)
	_check(boss.step == 1, "C accepts the first answer as soon as the window opens")
	boss.queue_free()
	await _frames(2)


func _check_answer_window(boss: VassalB, label: String) -> void:
	for frame in range(240):
		if boss.state == VassalB.State.WAITING:
			break
		await _frames(1)
	var finished := boss.state == VassalB.State.WAITING
	_emitter.ping_cooldown_remaining = 1.0
	await _frames(6)
	_check(finished and boss.state == VassalB.State.LISTENING and _emitter.input_enabled
		and _emitter.ping_cooldown_remaining <= 0.0, "C accepts pings within 0.1 s after the %s" % label)


func _test_blocks_and_touch() -> void:
	var m := _spawn_m()
	await _frames(2)
	_check(CameraReveal.running and m._wave_radius == 0.0 and not _emitter.input_enabled,
		"M's chamber reveal plays before the first wave")
	await _wait_for_reveal()
	_check(m._chamber_revealed and not CameraReveal.running and _emitter.input_enabled,
		"M's reveal restores ping input")

	m._wave_radius = 200.0
	m.wave_tone = 0
	var before := _probe_at(95.0)
	var beyond := _probe_at(105.0)
	var wrong := _fast_wave(1)
	await _frames(2)
	var blocked_radius := wrong.travel_radius()
	_check(not wrong.is_propagating() and blocked_radius > 95.0 and blocked_radius < 105.0,
		"a different colour stops the player ping at the collision")
	_check(before.hit and not beyond.hit, "the capped ping never notifies a receiver beyond contact")
	_check(m._wave_radius > 200.0, "a different colour leaves M's ring advancing")
	await _frames(3)
	_check(is_equal_approx(wrong.travel_radius(), blocked_radius) and not beyond.hit,
		"the blocked ping stays stopped while fading")
	await _frames(15)
	_check(not is_instance_valid(wrong), "the blocked ping fades out")
	before.queue_free()
	beyond.queue_free()

	_emitter.ping_cooldown_remaining = 2.0
	var selected := _emitter.ping_tone_index
	var waves_before := get_tree().get_nodes_in_group("active_ping_waves").size()
	_emitter._select_ping_tone((selected + 1) % 7)
	_check(_emitter.ping_cooldown_remaining == 0.0, "changing note during M's wave phase clears cooldown")
	_emitter.ping_cooldown_remaining = 2.0
	_emitter._select_ping_tone((selected + 2) % 7)
	_check(get_tree().get_nodes_in_group("active_ping_waves").size() == waves_before and _emitter.ping_cooldown_remaining == 0.0,
		"switching notes sends no Ping but leaves E ready at once")

	_player.position = m.position + Vector2(0, 105)
	await _frames(2)
	_check(m.phase == VassalM.Phase.APPROACH and not m.concealed and m._wave_radius == 0.0,
		"the first touch starts phase two with no parries")
	_emitter.ping_cooldown_remaining = 2.0
	_emitter._select_ping_tone((selected + 3) % 7)
	_check(_emitter.ping_cooldown_remaining == 2.0, "note switching keeps the normal cooldown after phase one")
	await _frames(ceili(VassalM.WARM_TIME * 60.0) + 4)
	_check(m.phase == VassalM.Phase.SOFT, "M lowers her thorns after the shorter warm-up")
	_emit_tone(0, 150.0)
	await _frames(25)
	_check(m.completed and _completed_vassal == "M", "a gentle ping completes M's second phase")
	m.queue_free()
	_clear_pings()
	await _frames(2)


func _test_parry() -> void:
	var m := _spawn_m()
	# The previous fixture exercises the cinematic. Here the collision starts on the next tick.
	m._chamber_revealed = true
	m._wave_radius = 200.0
	m.wave_tone = 0
	var matching := _fast_wave(7)
	await _frames(2)
	_check(m._wave_radius == 0.0 and m._wave_delay > 0.0, "a matching octave parries and breaks M's ring")
	_check(not matching.is_propagating() and matching.travel_radius() < 105.0,
		"a matching ping also stops at the contact")
	_check(get_children().any(func(node: Node) -> bool:
		return node.get_script() == VassalM.WAVE_CONTACT and node.get("_matched")),
		"the parry spawns the chord flash and ring fragments")
	m.queue_free()
	await _frames(24)


func _spawn_m() -> VassalM:
	var m := VassalM.new()
	m.world = self
	m.position = Vector2(2000, 0)
	_player.position = m.position + Vector2(0, 300)
	_player.velocity = Vector2.ZERO
	add_child(m)
	m.wake()
	return m


func on_vassal_completed(letter: String) -> void:
	_completed_vassal = letter


func _fast_wave(tone: int) -> PingWave:
	var wave := PingWave.new()
	wave.position = _player.position
	wave.configure(_player, 400.0, 0.1, EchoNotes.color_for(tone), false, 0.5,
		tone, EchoNotes.frequency_for_degree(tone), PingWave.Origin.PLAYER)
	add_child(wave)
	return wave


func _probe_at(distance: float) -> PingProbe:
	var probe := PingProbe.new()
	probe.position = _player.position - Vector2(0, distance)
	add_child(probe)
	return probe


func _emit_tone(tone: int, reach: float) -> void:
	_emitter._select_ping_tone(tone)
	_emitter.emit_ping(false, reach, 0.1)


func _clear_pings() -> void:
	for wave in get_tree().get_nodes_in_group("active_ping_waves"):
		wave.queue_free()


func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame


func _wait_for_reveal() -> void:
	for frame in range(300):
		if not CameraReveal.running:
			return
		await _frames(1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok  " + label)
	else:
		_failures += 1
		printerr("  !!  " + label)
