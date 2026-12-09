class_name VassalB
extends Node2D
## Vassal C (cyan): seven note crystals (C D E F G A B) circle it like a ring of gems.
## Ping C and it sings a melody, lighting each crystal as it sings. Repeat the melody by
## pinging the crystals' notes in order: a Ping reaches every crystal, but only the one of
## that colour registers (and lights up). Any wrong note (or right notes in the wrong order)
## clearly resets it: red flash, a sour sound, C shakes; then C sings the melody again and,
## after a short pause, you may ping again. Three phases, each melody one note longer.
## After the last phase, C is freed.

signal freed(vassal: VassalB)
signal phase_completed(phase: int)

enum State { ASLEEP, SINGING, WAITING, LISTENING, CELEBRATING, FREED }

const INTERACTION_ID := "vassal_b_melody"
const NPC_ID := "vassal_b"
const MELODIES: Array = [[1, 4], [1, 4, 3], [1, 4, 3, 2]]  # D G / D G F / D G F E
const CRYSTAL_COUNT := 7
const CAMERA_ZONE_RADIUS := 1050.0
const CAMERA_FOCUS_VISIBILITY_RADIUS := 397.0
const ARENA_VISION_RADIUS := 730.0
const ARENA_LIGHT_RADIUS := 480.0
const COMPLETED_ZONE_VISION_RADIUS := 1300.0
## The crystals circle on an ellipse seen from above.
const BODY_RADIUS := 100.0
const ORBIT_RADIUS := Vector2(224.0, 122.0)
const ORBIT_SPEED := 0.4  # rad/s
const NOTE_INTERVAL := 0.85
const FIRST_NOTE_DELAY := 0.35
const RESET_PAUSE := 0.45
const PING_BUFFER := 0.05
const LOCK_RADIUS := 1100.0
const BODY_COLOR := Color("#00ffff")
const WRONG_COLOR := Color(1.0, 0.25, 0.25)

var emitter: PingEmitter
var player: Node2D
var state := State.ASLEEP
var phase := 0
var step := 0
var body: VassalBody
var crystals: Array[NoteCrystal] = []

var _orbit := 0.0
var _sing_index := 0
var _timer := 0.0
var _handled_waves: Dictionary = {}
var _beam_crystal: NoteCrystal
var _beam := 0.0
var _wrong := 0.0
var _locked_input := false
var _chamber_revealed := false
var _tracking_started := false
var _time := 0.0
var _wrong_voice: AudioStreamPlayer2D
var _wrong_voice_2: AudioStreamPlayer2D


func _ready() -> void:
	add_to_group("vassal_b")
	var world := get_tree().get_first_node_in_group("game_world")
	_chamber_revealed = world == null or bool(world.get("demo_mode"))
	y_sort_enabled = true  # crystals behind B (top of the ring) are drawn behind it
	body = VassalBody.new()
	body.name = "Body"
	body.letter = "C"
	body.base_color = BODY_COLOR
	body.radius = BODY_RADIUS
	body.awake = false
	body.glow = 0.15
	body.extra_draw = _draw_on_body
	add_child(body)
	body.pinged.connect(_on_body_pinged)
	for index in range(CRYSTAL_COUNT):
		var crystal := NoteCrystal.new()
		crystal.name = "Crystal%d" % index
		crystal.tone_index = index
		add_child(crystal)
		crystal.pinged.connect(_on_crystal_pinged)
		crystals.append(crystal)
	_wrong_voice = _make_voice()
	_wrong_voice_2 = _make_voice()
	_place_crystals()


func _make_voice() -> AudioStreamPlayer2D:
	var voice := AudioStreamPlayer2D.new()
	voice.max_distance = 1600.0
	voice.attenuation = 1.0
	add_child(voice)
	return voice


func melody() -> Array:
	return MELODIES[mini(phase, MELODIES.size() - 1)]


func is_freed() -> bool:
	return state == State.FREED


func is_inside_camera_zone(at: Vector2) -> bool:
	return at.distance_to(global_position) <= CAMERA_ZONE_RADIUS


func restore_freed() -> void:
	phase = MELODIES.size()
	step = 0
	state = State.FREED
	body.completed = true
	body.awake = true
	for crystal in crystals:
		crystal.set_lit(true)


func finish_challenge() -> void:
	if not is_freed():
		_free()


func crystal_for(degree: int) -> NoteCrystal:
	return crystals[EchoNotes.pitch_class(degree)]


func _process(delta: float) -> void:
	_try_chamber_reveal()
	_time += delta
	var spin := 2.5 if state == State.CELEBRATING or state == State.FREED else 1.0
	_orbit += delta * ORBIT_SPEED * spin
	_place_crystals()
	_beam = move_toward(_beam, 0.0, delta * 1.6)
	_wrong = move_toward(_wrong, 0.0, delta * 0.8)
	match state:
		State.SINGING:
			_timer -= delta
			if _timer <= 0.0:
				_sing_next()
		State.WAITING:
			_timer -= delta
			if _timer <= 0.0:
				state = State.LISTENING
				_lock_ping(false)
				if is_instance_valid(emitter):
					emitter.ping_cooldown_remaining = 0.0
	queue_redraw()


func _try_chamber_reveal() -> void:
	if _chamber_revealed or state != State.ASLEEP or CameraReveal.running or not is_instance_valid(player):
		return
	if is_instance_valid(emitter) and not emitter.input_enabled:
		return
	if not is_inside_camera_zone(player.global_position):
		return
	_chamber_revealed = true
	CameraReveal.play(self, player, global_position, 0.6)


func _place_crystals() -> void:
	for index in range(crystals.size()):
		var angle := _orbit + TAU * index / crystals.size()
		crystals[index].position = Vector2(cos(angle) * ORBIT_RADIUS.x, sin(angle) * ORBIT_RADIUS.y + 20.0)


# --- Pings ---------------------------------------------------------------------------------

func _on_body_pinged(wave: PingWave) -> void:
	if wave.get_origin_kind() != PingWave.Origin.PLAYER:
		return
	if state == State.ASLEEP:
		_handled_waves[wave.get_instance_id()] = true
		body.awake = true
		body.glow = 0.3
		if not _tracking_started:
			_tracking_started = true
			var logger := _logger()
			if logger != null:
				logger.call("record_interaction_started", INTERACTION_ID, [NPC_ID])
		_start_singing(FIRST_NOTE_DELAY)
		return
	# A Ping that reaches B also counts for the crystal of its note.
	var tones := wave.get_tone_indices()
	if not tones.is_empty():
		_on_crystal_pinged(crystal_for(tones[0]), wave)


func _on_crystal_pinged(crystal: NoteCrystal, wave: PingWave) -> void:
	var wave_id := wave.get_instance_id()
	if _handled_waves.has(wave_id):
		return
	_handled_waves[wave_id] = true
	if state != State.LISTENING:
		if state == State.ASLEEP:
			crystal.ring(-10.0)
		return
	# The whole Ping is judged once: it is right if it carries the awaited note, whichever
	# crystal it happened to touch first. So a chord containing that note always counts.
	var expected: int = melody()[step]
	var correct := wave.carries_pitch_class(expected)
	var used: Array[String] = []
	for degree in wave.get_tone_indices():
		used.append(EchoNotes.name_for(degree))
	_log("vassal_crystal_pinged", {
		"phase": phase + 1,
		"step": step + 1,
		"expected_note": EchoNotes.name_for(expected),
		"used_note": " ".join(used),
		"chord": used.size() > 1,
		"correct": correct,
	})
	if correct:
		crystal = crystal_for(expected)
		crystal.ring(-5.0)
		crystal.set_lit(true)
		step += 1
		if step >= melody().size():
			_complete_phase()
	else:
		_reset_after_mistake(crystal)


# --- Flow ----------------------------------------------------------------------------------

## Wrong note or wrong order: a clear "no", everything dims, then B sings again.
func _reset_after_mistake(crystal: NoteCrystal) -> void:
	_log("vassal_melody_reset", {"phase": phase + 1, "step": step + 1, "reason": "wrong_note"})
	state = State.SINGING  # nothing registers until the melody has been sung again
	_sing_index = 0
	_timer = RESET_PAUSE + FIRST_NOTE_DELAY
	step = 0
	_lock_ping(true)
	_wrong = 1.0
	for each in crystals:
		each.set_lit(false)
		each.show_error()
	body.set("_jolt", 1.0)
	body.set("_droop", 1.0)
	# A sour sound: the wrong note bent down, against itself.
	_wrong_voice.stream = EchoNotes.voice_stream(crystal.tone_index)
	_wrong_voice.pitch_scale = 0.84
	_wrong_voice.volume_db = -6.0
	_wrong_voice.play()
	_wrong_voice_2.stream = _wrong_voice.stream
	_wrong_voice_2.pitch_scale = 0.89
	_wrong_voice_2.volume_db = -7.0
	_wrong_voice_2.play()


func _start_singing(delay: float) -> void:
	state = State.SINGING
	step = 0
	_sing_index = 0
	_timer = delay
	for crystal in crystals:
		crystal.set_lit(false)
	_lock_ping(true)
	_log("vassal_phase_started", {"phase": phase + 1, "melody": _melody_names()})


func _sing_next() -> void:
	var notes := melody()
	if _sing_index >= notes.size():
		# Done singing: a short pause, then it's the player's turn.
		state = State.WAITING
		_timer = PING_BUFFER
		return
	var crystal := crystal_for(notes[_sing_index])
	crystal.ring(-4.0)
	_beam_crystal = crystal
	_beam = 1.0
	body.set("_flash", 0.6)
	body.set("_jolt", 0.3)
	_sing_index += 1
	_timer = NOTE_INTERVAL


func _complete_phase() -> void:
	state = State.CELEBRATING
	_log("vassal_phase_completed", {"phase": phase + 1})
	phase_completed.emit(phase + 1)
	body.set("_flash", 1.0)
	body.glow = 0.3 + 0.25 * (phase + 1)
	phase += 1
	if phase >= MELODIES.size():
		_free()
		return
	var tween := create_tween()
	tween.tween_interval(1.8)
	tween.tween_callback(func() -> void:
		if state == State.CELEBRATING:
			_start_singing(FIRST_NOTE_DELAY)
	)


func _free() -> void:
	restore_freed()
	_lock_ping(false)
	# A last bright run up the scale, one crystal after the other.
	for index in range(crystals.size()):
		get_tree().create_timer(0.14 * index).timeout.connect(crystals[index].ring.bind(-8.0))
	EchoMarker.spawn(global_position, BODY_COLOR, 140.0, get_tree(), true)
	var color_bloom := get_tree().get_first_node_in_group("color_bloom") as ColorBloom
	if color_bloom != null:
		color_bloom.restore_vassal_area(global_position, BODY_COLOR, "vassal_b", 900.0)
	var logger := _logger()
	if logger != null and _tracking_started:
		logger.call("record_interaction_finished", INTERACTION_ID, [NPC_ID])
	freed.emit(self)


func _lock_ping(locked: bool) -> void:
	if emitter == null or not is_instance_valid(emitter):
		return
	if locked:
		if player != null and player.global_position.distance_to(global_position) > LOCK_RADIUS:
			return
		# Cancel a charge in progress so it doesn't fire when input comes back.
		emitter.ping_charging = false
		emitter.ping_charge = 0.0
		emitter.input_enabled = false
		_locked_input = true
	elif _locked_input:
		emitter.input_enabled = true
		_locked_input = false


func _exit_tree() -> void:
	_lock_ping(false)


# --- Logging -------------------------------------------------------------------------------

func _logger() -> Node:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return null
	return logger


func _log(event_name: String, payload: Dictionary) -> void:
	var logger := _logger()
	if logger == null:
		return
	payload["npc_id"] = NPC_ID
	payload["interaction_id"] = INTERACTION_ID
	logger.call("record_event", event_name, payload)


func _melody_names() -> String:
	var names: Array[String] = []
	for degree in melody():
		names.append(EchoNotes.name_for(degree))
	return " ".join(names)


# --- Drawing -------------------------------------------------------------------------------

func _draw() -> void:
	if _wrong > 0.0:
		draw_arc(Vector2.ZERO, body.radius + 30.0 * (1.0 - _wrong), 0.0, TAU, 96, Color(WRONG_COLOR, 0.7 * _wrong), 5.0, true)
	if _beam > 0.0 and is_instance_valid(_beam_crystal):
		var to := _beam_crystal.position + Vector2(0.0, -40.0)
		draw_line(Vector2.ZERO, to, Color(_beam_crystal.color, 0.55 * _beam), 6.0 * _beam + 1.0, true)


## Drawn by the body itself: phase marks, one pip per note, the "wait" ring and the red "no".
func _draw_on_body(target: VassalBody) -> void:
	if state == State.ASLEEP:
		return
	var top := -target.radius - 18.0
	var notes := melody()
	if state in [State.LISTENING, State.SINGING, State.WAITING]:
		var spacing := 16.0
		var start := -spacing * (notes.size() - 1) * 0.5
		for index in range(notes.size()):
			var at := Vector2(start + spacing * index, top)
			if index < step:
				target.draw_circle(at, 5.0, Color(1, 1, 1, 0.9))
			else:
				target.draw_arc(at, 5.0, 0.0, TAU, 16, Color(1, 1, 1, 0.55), 1.5, true)
	if state == State.WAITING:
		# The pause before your turn: a ring that closes as the wait runs out.
		var ratio := 1.0 - clampf(_timer / PING_BUFFER, 0.0, 1.0)
		target.draw_arc(Vector2.ZERO, target.radius + 14.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 64, Color(1, 1, 1, 0.55), 3.0, true)
	elif state == State.LISTENING:
		# Your turn: a soft pulse.
		var pulse := 0.5 + 0.5 * sin(_time * 4.0)
		target.draw_arc(Vector2.ZERO, target.radius + 12.0 + pulse * 4.0, 0.0, TAU, 64, Color(BODY_COLOR.lightened(0.5), 0.35 + 0.35 * pulse), 3.0, true)
	if _wrong > 0.0:
		# A clear red cross over B: that was not it.
		var size := 40.0
		var center := Vector2(0.0, -4.0)
		var red := Color(WRONG_COLOR, _wrong)
		target.draw_line(center + Vector2(-size, -size) * 0.5, center + Vector2(size, size) * 0.5, red, 7.0, true)
		target.draw_line(center + Vector2(size, -size) * 0.5, center + Vector2(-size, size) * 0.5, red, 7.0, true)
	var marks := MELODIES.size()
	var mark_spacing := 22.0
	var mark_start := -mark_spacing * (marks - 1) * 0.5
	for index in range(marks):
		var at := Vector2(mark_start + mark_spacing * index, top - 22.0)
		var done := index < phase
		var points := PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0)])
		if done:
			target.draw_colored_polygon(points, Color(BODY_COLOR.lightened(0.4), 0.95))
		else:
			points.append(points[0])
			target.draw_polyline(points, Color(1, 1, 1, 0.45), 1.5, true)
