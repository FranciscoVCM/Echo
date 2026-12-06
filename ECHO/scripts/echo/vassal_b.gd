class_name VassalB
extends Node2D
## Vassal B (blue): eight note crystals hover in a circle around it.
## Ping B and it sings a melody, lighting each crystal as it sings. Repeat the melody by
## pinging the crystals' notes in order: a Ping reaches every crystal, but only the one of
## that colour registers (and lights up). A wrong note or order dims them all and B sings
## the melody again (no pinging while it sings). Three phases, each melody one note longer.
## After the last one B is freed.

signal freed(vassal: VassalB)
signal phase_completed(phase: int)

enum State { ASLEEP, SINGING, LISTENING, CELEBRATING, FREED }

const INTERACTION_ID := "vassal_b_melody"
const NPC_ID := "vassal_b"
const MELODIES: Array = [[1, 4, 3], [1, 4, 3, 2], [1, 4, 3, 2, 5]]  # D G F / D G F E / D G F E A
const ORBIT_RADIUS := 200.0
const ORBIT_SPEED := 0.09
const NOTE_INTERVAL := 0.8
const FIRST_NOTE_DELAY := 0.7
const LISTEN_REPLAY_DELAY := 15.0  # nothing played for this long: B sings again
const LOCK_RADIUS := 1100.0
const BODY_COLOR := Color(0.24, 0.5, 1.0)

var emitter: PingEmitter
var player: Node2D
var state := State.ASLEEP
var phase := 0
var step := 0
var body: VassalBody
var crystals: Array[NoteCrystal] = []

var _orbit := 0.0
var _sing_index := 0
var _sing_timer := 0.0
var _listen_idle := 0.0
var _handled_waves: Dictionary = {}
var _beam_crystal: NoteCrystal
var _beam := 0.0
var _locked_input := false
var _tracking_started := false
var _time := 0.0


func _ready() -> void:
	add_to_group("vassal_b")
	body = VassalBody.new()
	body.name = "Body"
	body.letter = "B"
	body.base_color = BODY_COLOR
	body.radius = 58.0
	body.awake = false
	body.glow = 0.15
	body.extra_draw = _draw_on_body
	add_child(body)
	body.pinged.connect(_on_body_pinged)
	for index in range(8):
		var crystal := NoteCrystal.new()
		crystal.name = "Crystal%d" % index
		crystal.tone_index = index
		add_child(crystal)
		crystal.pinged.connect(_on_crystal_pinged)
		crystals.append(crystal)
	_place_crystals()


func melody() -> Array:
	return MELODIES[mini(phase, MELODIES.size() - 1)]


func is_freed() -> bool:
	return state == State.FREED


func _process(delta: float) -> void:
	_time += delta
	_orbit += delta * (ORBIT_SPEED * (3.0 if state == State.CELEBRATING or state == State.FREED else 1.0))
	_place_crystals()
	_beam = move_toward(_beam, 0.0, delta * 1.6)
	match state:
		State.SINGING:
			_sing_timer -= delta
			if _sing_timer <= 0.0:
				_sing_next()
		State.LISTENING:
			_listen_idle += delta
			if _listen_idle >= LISTEN_REPLAY_DELAY:
				_log("vassal_melody_replayed", {"phase": phase + 1, "reason": "idle"})
				_start_singing(0.2)
	queue_redraw()


func _place_crystals() -> void:
	for index in range(crystals.size()):
		var angle := _orbit + TAU * index / crystals.size() - PI * 0.5
		var wobble := 1.0 + 0.03 * sin(_time * 0.8 + index)
		crystals[index].position = Vector2.RIGHT.rotated(angle) * ORBIT_RADIUS * wobble


# --- Pings ---------------------------------------------------------------------------------

func _on_body_pinged(wave: PingWave) -> void:
	if wave.get_origin_kind() != PingWave.Origin.PLAYER:
		return
	if state == State.ASLEEP:
		body.awake = true
		body.glow = 0.3
		if not _tracking_started:
			_tracking_started = true
			var logger := _logger()
			if logger != null:
				logger.call("record_interaction_started", INTERACTION_ID, [NPC_ID])
		_start_singing(FIRST_NOTE_DELAY)


func _on_crystal_pinged(crystal: NoteCrystal, wave: PingWave) -> void:
	var wave_id := wave.get_instance_id()
	if _handled_waves.has(wave_id):
		return
	_handled_waves[wave_id] = true
	if state != State.LISTENING:
		# Before B is awake (or while it sings) a crystal just rings back.
		if state == State.ASLEEP:
			crystal.ring(-10.0)
		return
	_listen_idle = 0.0
	var expected: int = melody()[step]
	var correct := EchoNotes.pitch_class(crystal.tone_index) == EchoNotes.pitch_class(expected)
	_log("vassal_crystal_pinged", {
		"phase": phase + 1,
		"step": step + 1,
		"expected_note": EchoNotes.name_for(expected),
		"used_note": PingEmitter.tone_name_for_index(crystal.tone_index),
		"correct": correct,
	})
	if correct:
		crystal.ring(-5.0)
		crystal.set_lit(true)
		step += 1
		if step >= melody().size():
			_complete_phase()
	else:
		crystal.ring(-9.0)
		crystal.show_error()
		body.awake = true
		_log("vassal_melody_reset", {"phase": phase + 1, "step": step + 1, "reason": "wrong_note"})
		_dim_all()
		body.set("_jolt", 0.8)
		_start_singing(1.1)


# --- Flow ----------------------------------------------------------------------------------

func _start_singing(delay: float) -> void:
	state = State.SINGING
	step = 0
	_sing_index = 0
	_sing_timer = delay
	_listen_idle = 0.0
	_dim_all()
	_lock_ping(true)
	if delay >= FIRST_NOTE_DELAY - 0.01:
		_log("vassal_phase_started", {"phase": phase + 1, "melody": _melody_names()})


func _sing_next() -> void:
	var notes := melody()
	if _sing_index >= notes.size():
		state = State.LISTENING
		_listen_idle = 0.0
		_lock_ping(false)
		return
	var crystal := crystals[EchoNotes.pitch_class(notes[_sing_index])]
	crystal.ring(-4.0)
	_beam_crystal = crystal
	_beam = 1.0
	body.set("_flash", 0.6)
	body.set("_jolt", 0.3)
	_sing_index += 1
	_sing_timer = NOTE_INTERVAL if _sing_index < notes.size() else NOTE_INTERVAL * 0.9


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
	state = State.FREED
	_lock_ping(false)
	body.completed = true
	body.awake = true
	for crystal in crystals:
		crystal.set_lit(true)
	# A last bright chord from every crystal, one after the other.
	for index in range(crystals.size()):
		get_tree().create_timer(0.12 * index).timeout.connect(crystals[index].ring.bind(-8.0))
	EchoMarker.spawn(global_position, BODY_COLOR, 140.0, get_tree(), true)
	var grading := get_tree().get_first_node_in_group("color_grading") as ColorGrading
	if grading != null:
		grading.add_local_color_return("vassal_b", global_position, BODY_COLOR, 900.0, 1.0)
	var logger := _logger()
	if logger != null and _tracking_started:
		logger.call("record_interaction_finished", INTERACTION_ID, [NPC_ID])
	freed.emit(self)


func _dim_all() -> void:
	for crystal in crystals:
		crystal.set_lit(false)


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
	# A faint circle on the ground where the crystals hover.
	draw_arc(Vector2.ZERO, ORBIT_RADIUS, 0.0, TAU, 96, Color(0.6, 0.75, 1.0, 0.10 + (0.12 if state != State.ASLEEP else 0.0)), 2.0, true)
	if _beam > 0.0 and is_instance_valid(_beam_crystal):
		var to := _beam_crystal.position + Vector2(0.0, -40.0)
		draw_line(Vector2.ZERO, to, Color(_beam_crystal.color, 0.55 * _beam), 6.0 * _beam + 1.0, true)


## Drawn by the body itself: phase marks and, while listening, one pip per note.
func _draw_on_body(target: VassalBody) -> void:
	if state == State.ASLEEP:
		return
	var top := -target.radius - 18.0
	var notes := melody()
	if state == State.LISTENING or state == State.SINGING:
		var spacing := 16.0
		var start := -spacing * (notes.size() - 1) * 0.5
		for index in range(notes.size()):
			var at := Vector2(start + spacing * index, top)
			if index < step:
				target.draw_circle(at, 5.0, Color(1, 1, 1, 0.9))
			else:
				target.draw_arc(at, 5.0, 0.0, TAU, 16, Color(1, 1, 1, 0.55), 1.5, true)
	var marks := MELODIES.size()
	var mark_spacing := 22.0
	var mark_start := -mark_spacing * (marks - 1) * 0.5
	for index in range(marks):
		var at := Vector2(mark_start + mark_spacing * index, top - 18.0)
		var done := index < phase
		var points := PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0)])
		if done:
			target.draw_colored_polygon(points, Color(BODY_COLOR.lightened(0.4), 0.95))
		else:
			points.append(points[0])
			target.draw_polyline(points, Color(1, 1, 1, 0.45), 1.5, true)
