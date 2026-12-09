extends Node2D
## Run with --headless --fixed-fps 60 --path ECHO res://tests/feedback_tests.tscn.

const BLOB := preload("res://scenes/blob.tscn")
const PLAYER := preload("res://scenes/player.tscn")
const CURRENT := preload("res://scripts/Environment/AirCurrentZone/AirCurrentZone.tscn")

var _player: PlayerController
var _emitter: PingEmitter
var _checks := 0
var _failures := 0
var _sent_radii: Array[float] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_player = PLAYER.instantiate()
	add_child(_player)
	EchoBlob.player = _player
	_emitter = _player.get_node("PingEmitter") as PingEmitter
	_emitter.player_ping_sent.connect(func(_origin: Vector2, radius: float) -> void: _sent_radii.append(radius))
	await _test_ping_preview()
	await _test_outcomes()
	await _test_long_ping()
	await _test_window()
	await _test_nervous()
	await _test_dash()
	await _test_playtest2_blobs()
	EchoBlob.player = null
	print("FEEDBACK TESTS: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok  ", label)
	else:
		_failures += 1
		printerr("  !!  ", label)


func _test_ping_preview() -> void:
	_check(is_equal_approx(_emitter.range_for_charge(0.0), _emitter.minimum_ping_range), "empty charge uses minimum range")
	_check(is_equal_approx(_emitter.range_for_charge(1.0), _emitter.maximum_ping_range), "full charge uses maximum range")
	_emitter.chord_tone_indices = PackedInt32Array([2, 4])
	_emitter.chord_range_factor = 0.8
	var midpoint := lerpf(_emitter.minimum_ping_range, _emitter.maximum_ping_range, 0.5)
	_check(is_equal_approx(_emitter.range_for_charge(0.5), midpoint * 0.8), "preview includes the chord range factor")

	Input.action_press("echo_ping")
	await _frames(18)
	_check(_emitter.has_charge_preview() and _emitter.ping_charge > 0.0, "holding E shows a charge preview")
	var radius := _emitter.range_for_charge(_emitter.ping_charge)
	Input.action_release("echo_ping")
	await _frames(2)
	_check(_sent_radii.size() == 1 and is_equal_approx(_sent_radii.back(), radius), "released wave travels to the preview radius")
	_check(not _emitter.has_charge_preview(), "release clears the preview")

	_emitter.ping_cooldown_remaining = 0.0
	_emitter.chord_tone_indices.clear()
	Input.action_press("echo_note_3")
	await _frames(15)
	_check(not _emitter.has_charge_preview() and _emitter.ping_tone_index == 2, "holding a number key only selects its note")
	Input.action_release("echo_note_3")
	await _frames(2)
	_check(_sent_radii.size() == 1, "number keys never send a Ping")
	_check(not PingEmitter.show_reach_circle, "the dashed reach circle is off")


func _test_outcomes() -> void:
	var blob := _make_blob(Vector2(1600, 0))
	blob.required_hits = 2
	for attempt in range(3):
		var wrong := _make_wave(blob.global_position + Vector2(70, 0), 0.1, 1)
		blob.receive_ping_wave(wrong)
		wrong.free()
	var voice := blob.get_node("OutcomeVoice") as AudioStreamPlayer2D
	var failure_stream := voice.stream
	_check(blob.failed_attempts == 3 and voice.playing and failure_stream != null, "wrong notes trigger a failure sound and count as attempts")
	await _frames(40)
	_check(blob._mime_remaining > 0.0 and blob._voice.stream == EchoNotes.voice_stream(blob.note), "the third failure makes the blob mime its note")
	await _frames(85)
	var wrong_again := _make_wave(blob.global_position + Vector2(70, 0), 0.1, 1)
	blob.receive_ping_wave(wrong_again)
	wrong_again.free()
	await _frames(40)
	_check(blob.failed_attempts == 4 and blob._mime_remaining == 0.0, "the mime plays once per interaction")
	var right := _make_wave(blob.global_position + Vector2(70, 0), 0.1, 0)
	blob.receive_ping_wave(right)
	var progress_stream := voice.stream
	_check(voice.playing and progress_stream != failure_stream and blob._emote == "!", "a partial hit immediately plays a distinct progress cue")
	blob.receive_ping_wave(right)
	_check(voice.playing and voice.stream != progress_stream and voice.stream != failure_stream, "completion triggers a separate sound")
	_check(blob.is_freed() and blob.failed_attempts == 0 and blob._mime_remaining == 0.0, "success resets the failure and mime state")
	right.free()
	blob.free()

	var gentle := _make_blob(Vector2(1600, 150), EchoBlob.Need.GENTLE)
	var loud := _make_wave(gentle.global_position + Vector2(70, 0), 0.9, 0)
	gentle.receive_ping_wave(loud)
	_check(gentle._scared == 1.0 and gentle._emote == "!" and gentle.failed_attempts == 1, "a loud ping frightens the gentle blob")
	var soft := _make_wave(gentle.global_position + Vector2(70, 0), 0.15, 0)
	gentle.receive_ping_wave(soft)
	_check(gentle.is_freed(), "a nearby soft ping opens the gentle blob up")
	loud.free()
	soft.free()
	gentle.free()


func _test_long_ping() -> void:
	_player.global_position = Vector2(2500, 0)
	var blob: EchoBlob = BLOB.instantiate()
	blob.position = _player.global_position + Vector2(500, 0)
	blob.area = "demo"
	blob.anchored = true
	var long_ping := BlobInteractionCatalog.attach_to_blob(blob, "long_ping") as BlobLongPingInteraction
	add_child(blob)
	blob.hide()
	await _frames(2)
	_check(long_ping._listen_cue.is_visible_in_tree(), "the shoreline cue is visible even when fog hides the blob")
	_emitter.emit_ping(false, _emitter.range_for_charge(0.1), 0.1)
	_check(blob.failed_attempts == 1 and blob._emote == "?", "the long-ping blob reacts to a nearby wave that never reaches it")
	_check(blob._echo_reveal > 0.0, "a short ping from the shore briefly reveals the reaction")
	await _frames(100)
	_emitter.emit_ping(false, _emitter.range_for_charge(0.9), 0.9)
	await _frames(100)
	_check(blob.failed_attempts == 2 and not long_ping.is_completed, "an undercharged wave that touches the blob fails once")
	_emitter.emit_ping(false, _emitter.range_for_charge(0.1), 0.1)
	await _frames(40)
	_check(long_ping._mime_remaining > 0.0, "three short waves flash the listening rings")
	_emitter.emit_ping(false, _emitter.range_for_charge(1.0), 1.0)
	await _frames(100)
	_check(long_ping.is_completed and blob.is_freed(), "a full wave completes the long-ping encounter")
	blob.free()


func _test_window() -> void:
	var group := EchoBlobGroup.new()
	group.mode = EchoBlobGroup.Mode.TIME_WINDOW
	group.window_seconds = 4.0
	group.position = Vector2(4000, 0)
	var first := _make_blob(Vector2.ZERO, EchoBlob.Need.NOTE, group)
	var second := _make_blob(Vector2(80, 0), EchoBlob.Need.NOTE, group)
	var third := _make_blob(Vector2(160, 0), EchoBlob.Need.NOTE, group)
	add_child(group)
	group.set_process(false)
	var wrong := _make_wave(group.global_position + Vector2.UP * 65.0, 0.1, 1)
	first.receive_ping_wave(wrong)
	second.receive_ping_wave(wrong)
	third.receive_ping_wave(wrong)
	wrong.free()
	_check(group.failed_attempts == 1, "one wrong wave counts as one group attempt even if it hits every member")
	group.on_member_pinged(first, true, 1)
	group.on_member_pinged(second, true, 2)
	group._process(2.5)
	group.on_member_pinged(first, true, 3)
	_check(first.group_window_ratio == 1.0 and is_equal_approx(second.group_window_ratio, 0.375), "a matching repeat refreshes only the pinged member")
	group._process(1.6)
	_check(first.group_window_ratio > 0.5 and second.group_window_ratio == -1.0, "one member can expire while a refreshed member stays lit")
	_check(group.failed_attempts == 2, "a timed-out link counts as a failure")
	group.on_member_pinged(second, true, 4)
	group.on_member_pinged(third, true, 5)
	_check(group.is_resolved() and group.failed_attempts == 0, "overlapping timers resolve the group and clear its failures")
	group.free()
	await _frames(2)


func _test_nervous() -> void:
	var blob: EchoBlob = BLOB.instantiate()
	blob.position = Vector2(5000, 0)
	blob.area = "demo"
	BlobInteractionCatalog.attach_to_blob(blob, "calm_approach")
	add_child(blob)
	_check(blob.need == EchoBlob.Need.NERVOUS and blob.interaction_id == "nervous_blob", "the old ID still attaches the nervous interaction")
	_player.set_physics_process(false)
	_player.global_position = blob.global_position - Vector2(220, 0)
	_player.velocity = Vector2(340, 0)
	var origin := blob.global_position
	await _frames(28)
	_check(blob._fleeing and blob._flee_target.distance_to(origin) >= 300.0, "running triggers a farther nervous retreat")
	_check(blob._nervous_flee_speed > _player.movement.max_speed, "the nervous blob outruns the player")
	_player.velocity = Vector2.ZERO
	await _frames(65)
	_check(blob.global_position.distance_to(origin) >= 285.0, "the retreat moves the blob across open ground")
	_player.global_position = blob.global_position - Vector2(110, 0)
	var loud := _make_wave(_player.global_position, 0.85, 3)
	blob.receive_ping_wave(loud)
	await _frames(144)
	blob.receive_ping_wave(loud)
	_check(blob._fleeing and blob.failed_attempts == 3, "repeated strong pings of any note scare it away")
	loud.free()
	await _frames(66)
	_player.global_position = blob.global_position - Vector2(100, 0)
	_player.velocity = Vector2(95, 0)
	await _frames(190)
	_check(blob._nervous_ready and not blob._fleeing, "slow approach builds trust")
	var soft := _make_wave(_player.global_position, 0.2, blob.note)
	blob.receive_ping_wave(soft)
	_check(blob.is_freed(), "its note works after the gentle approach")
	soft.free()
	blob.free()
	_player.velocity = Vector2.ZERO
	_player.set_physics_process(true)


func _test_dash() -> void:
	var zone: CurrentZone = CURRENT.instantiate()
	zone.position = Vector2(6200, 0)
	zone.bidirectional = true
	zone.minimum_dash_charge_to_pass = 0.75
	add_child(zone)
	zone.add_dash_barrier()
	_player.dash_barrier_zone = zone
	_player.global_position = zone.global_position + Vector2(45, 37)
	var blob: EchoBlob = BLOB.instantiate()
	blob.area = "demo"
	var interaction := BlobInteractionCatalog.attach_to_blob(blob, "dash_current", {
		"current_zone": zone,
		"waypoints": [zone.global_position + Vector2(0, 200), zone.global_position - Vector2(0, 200)],
	}) as BlobDashCurrentInteraction
	add_child(blob)
	Input.action_press("echo_up")
	Input.action_press("echo_dash")
	await _frames(4)
	_check(_player.dash_charging and not _player.dash_charge_ready, "a short charge aimed at the current stays dim")
	Input.action_release("echo_dash")
	await _frames(3)
	Input.action_release("echo_up")
	_check(not _player.dash_active and _player.impact_feedback_strength > 0.0, "the gate cuts the dash short with a bump")
	_check(blob.failed_attempts == 1 and interaction.progress_done == 0, "a blocked crossing plays the interaction failure")
	await _frames(20)
	_player.global_position = zone.global_position + Vector2(45, 98)
	_player.velocity = Vector2.ZERO
	Input.action_press("echo_dash")
	await _frames(35)
	_check(_player.dash_charging and _player.dash_charge_ready and not _player.dash_fully_charged, "the charge arrow lights at the current threshold")
	Input.action_release("echo_dash")
	await _frames(45)
	_check(interaction.progress_done == 1 and blob.failed_attempts == 1, "enough charge crosses and earns progress without a false failure")
	blob.free()
	zone.free()


func _make_blob(at: Vector2, need: EchoBlob.Need = EchoBlob.Need.NOTE, parent: Node = null) -> EchoBlob:
	var blob: EchoBlob = BLOB.instantiate()
	blob.position = at
	blob.area = "demo"
	blob.need = need
	var container := self if parent == null else parent
	container.add_child(blob)
	return blob


func _make_wave(at: Vector2, charge: float, tone: int) -> PingWave:
	var wave := PingWave.new()
	wave.global_position = at
	wave.configure(_player, 600.0, 1.5, Color.WHITE, false, charge, tone, 261.63, PingWave.Origin.PLAYER)
	return wave


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame


## Playtest round 2: other blobs never disturb a shy blob, Echo Valley's helped blobs stay
## quiet, and a correct note in a melody readies the next Ping.
func _test_playtest2_blobs() -> void:
	var shy := _make_blob(Vector2(4000, 0), EchoBlob.Need.SHY)
	await _frames(2)
	shy.wake_up()
	shy._shy_remaining = 2.0
	var other := PingWave.new()
	other.global_position = shy.global_position + Vector2(60, 0)
	other.configure(shy, 300.0, 1.5, Color.WHITE, true, 0.2, 3, 349.2, PingWave.Origin.BLOB)
	shy.receive_ping_wave(other)
	other.free()
	_check(shy.state == EchoBlob.State.WAKING and shy._shy_remaining < 2.01 and shy._shy_remaining > 1.9,
		"a blob's reply does not restart a shy blob's silence")
	var own := _make_wave(shy.global_position + Vector2(60, 0), 0.2, 3)
	shy.receive_ping_wave(own)
	own.free()
	_check(is_equal_approx(shy._shy_remaining, shy.shy_silence), "the player's Ping still restarts it")
	shy.queue_free()

	var helped := _make_blob(Vector2(4400, 0))
	helped.area = "som"
	await _frames(2)
	helped.free_blob()
	_check(helped._quiet_when_freed(), "helped blobs in Echo Valley stay quiet")
	var reply_wave := _make_wave(helped.global_position + Vector2(50, 0), 0.4, 0)
	_check(not helped._try_blob_ping_response(reply_wave), "and do not answer Pings with their own")
	reply_wave.free()
	helped.queue_free()

	var melody := _make_blob(Vector2(4800, 0), EchoBlob.Need.MELODY)
	melody.melody = PackedInt32Array([4, 6, 1])
	await _frames(2)
	_emitter.ping_cooldown_remaining = 1.5
	var right := _make_wave(melody.global_position + Vector2(60, 0), 0.5, 4)
	melody.receive_ping_wave(right)
	right.free()
	_check(melody._melody_step == 1 and _emitter.ping_cooldown_remaining == 0.0,
		"a correct melody note lets the player answer the next one at once")
	melody.queue_free()
