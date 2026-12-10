class_name PingEmitter
extends Node2D
## Charges a sonar pulse while E is held and lets other blobs answer it.

signal ping_emitted(origin: Vector2, is_echo: bool, charge: float, tone_index: int, frequency: float)
signal ping_received(source_position: Vector2, is_echo: bool)
signal ping_received_details(source_position: Vector2, is_echo: bool, charge: float, tone_index: int, frequency: float, wave_id: int)
signal ping_tone_changed(tone_index: int, note_name: String, frequency: float)
signal ping_charge_started(tone_index: int)
signal player_ping_released(tone_index: int, tone_indices: PackedInt32Array, charge: float, hold_seconds: float)
signal player_ping_sent(origin: Vector2, radius: float)

const PING_WAVE_SCENE: PackedScene = preload("res://scenes/ping_wave.tscn")
const CueRing := preload("res://scripts/Entities/InteractionsFeedback/cue_ring.gd")
const PING_NOTE_NAMES := ["C4", "D4", "E4", "F4", "G4", "A4", "B4", "C5"]
const PING_NOTE_SEMITONES := [0, 2, 4, 5, 7, 9, 11, 12]
const BASE_NOTE_FREQUENCY := 261.6256
const NOTE_SAMPLE_PATHS := [
	"res://assets/audio/ping/c4.mp3", "res://assets/audio/ping/d4.mp3", "res://assets/audio/ping/e4.mp3",
	"res://assets/audio/ping/f4.mp3", "res://assets/audio/ping/g4.mp3", "res://assets/audio/ping/a4.mp3",
	"res://assets/audio/ping/b4.mp3", "res://assets/audio/ping/c5.mp3",
]
const CHORD_SAMPLE_PATHS := [
	"res://assets/audio/ping/cChord.mp3", "res://assets/audio/ping/dChord.mp3", "res://assets/audio/ping/eChord.mp3",
	"res://assets/audio/ping/fChord.mp3", "res://assets/audio/ping/gChord.mp3", "res://assets/audio/ping/aChord.mp3",
	"res://assets/audio/ping/bChord.mp3", "res://assets/audio/ping/c5Chord.mp3",
]
const RELAY_CHAIN_MEMORY_MSEC := 60000

@export_category("Ping Charge")
@export var listen_for_input := false
@export var respond_to_ping := false
## World-object Pings can start a bounded response cascade; disable for decorative-only sources.
@export var world_ping_triggers_blob_replies := true
@export_range(80.0, 1200.0, 10.0) var minimum_ping_range := 150.0
@export_range(100.0, 1600.0, 10.0) var maximum_ping_range := 670.0
@export_range(0.2, 4.0, 0.05) var maximum_charge_time := 1.1
@export_range(0.5, 3.0, 0.05) var wave_duration := 1.5
@export_range(0.0, 10.0, 0.1) var ping_cooldown := 2.0
@export var ping_color := Color.WHITE
@export_category("Cooldown Feedback")
## Short taps use this fraction of the maximum cooldown; a full charge uses the full cooldown.
@export_range(0.05, 0.5, 0.01) var minimum_charge_cooldown_ratio := 0.12
## Multiplier for fill opacity immediately after firing; returns smoothly to full opacity.
@export_range(0.0, 1.0, 0.01) var cooldown_body_opacity := 0.3

@export_category("Ping Tone")
@export_enum("C4", "D4", "E4", "F4", "G4", "A4", "B4", "C5") var ping_tone_index := 0
## How many of the tones above the player can select (8 = up to C5).
@export_range(1, 8, 1) var tone_count := 8
## NPC emitters can play the same single-note sample as the player's Ping.
@export var play_echo_sample := false
## When false, the player cannot charge or emit (dialogue moments).
var input_enabled := true

## Optional extra scale degrees emitted together with the selected tone (a chord).
## Empty by default, so existing scenes keep emitting a single note.
## Degrees count scale steps from C3 and may exceed 7 (see EchoNotes).
var chord_tone_indices := PackedInt32Array()
## Optional colours drawn by the wave for each extra chord tone.
var chord_colors: Array[Color] = []
## Range multiplier while a chord is set (a chord "splits" the voice). 1.0 = no penalty.
var chord_range_factor := 1.0

var ping_charging := false
var ping_charge := 0.0
var ping_squash := 0.0
var ping_cooldown_remaining := 0.0
var ping_cooldown_duration := 0.0
var cooldown_opacity := 1.0

var _charge_input_active := false
var _held_note := -1
var _charge_preview: Node2D
var _ping_charge_elapsed := 0.0
var _ping_animation_time := -1.0
var _tone_samples: Array[AudioStream] = []
var _chord_samples: Array[AudioStream] = []
var _recent_relay_chains: Dictionary = {}
var _relay_memory_cleanup_remaining := 0.0
@onready var _tone_preview_player: Node = get_node_or_null("TonePreview")


var ping_tone_name: String:
	get:
		return PING_NOTE_NAMES[ping_tone_index]

var ping_tone_frequency: float:
	get:
		return frequency_for_tone(ping_tone_index)


static func tone_name_for_index(index: int) -> String:
	return PING_NOTE_NAMES[posmod(index, PING_NOTE_NAMES.size())]


static func frequency_for_tone(index: int) -> float:
	var semitone: int = PING_NOTE_SEMITONES[posmod(index, PING_NOTE_SEMITONES.size())]
	return BASE_NOTE_FREQUENCY * pow(2.0, float(semitone) / 12.0)


## Frequency for any scale degree counted from C3 (7 = C4, 9 = E4 ...).
static func frequency_for_degree(degree: int) -> float:
	var octave := floori(float(degree) / 7.0)
	var semitone: int = PING_NOTE_SEMITONES[posmod(degree, 7)] + 12 * octave
	return BASE_NOTE_FREQUENCY * pow(2.0, float(semitone) / 12.0)


## All degrees carried by the next ping: the selected tone plus any chord tones.
func current_tone_indices() -> PackedInt32Array:
	var tones := PackedInt32Array([ping_tone_index])
	tones.append_array(chord_tone_indices)
	return tones


func range_for_charge(charge: float) -> float:
	var radius := lerpf(minimum_ping_range, maximum_ping_range, clampf(charge, 0.0, 1.0))
	return radius if chord_tone_indices.is_empty() else radius * chord_range_factor


func has_charge_preview() -> bool:
	return listen_for_input and input_enabled and ping_charging


## The dashed reach circle around the player while charging (off: playtesters disliked it).
## Interactions still read has_charge_preview() for their own cues.
static var show_reach_circle := false


func _draw_charge_preview() -> void:
	if has_charge_preview():
		CueRing.draw(_charge_preview, range_for_charge(ping_charge), Color(ping_color.lightened(0.35), 0.38))


func start_scripted_charge() -> void:
	ping_charging = true
	ping_charge = 0.0


func _ready() -> void:
	for path in NOTE_SAMPLE_PATHS:
		_tone_samples.append(load(path) as AudioStream)
	for path in CHORD_SAMPLE_PATHS:
		_chord_samples.append(load(path) as AudioStream)


func _physics_process(delta: float) -> void:
	_relay_memory_cleanup_remaining -= delta
	if _relay_memory_cleanup_remaining <= 0.0:
		_prune_expired_relay_chains()
		_relay_memory_cleanup_remaining = 5.0
	_update_ping_animation(delta)
	ping_cooldown_remaining = maxf(ping_cooldown_remaining - delta, 0.0)
	if ping_cooldown_duration > 0.0 and ping_cooldown_remaining > 0.0:
		var progress := 1.0 - ping_cooldown_remaining / ping_cooldown_duration
		var eased_progress := progress * progress * (3.0 - 2.0 * progress)
		cooldown_opacity = lerpf(cooldown_body_opacity, 1.0, eased_progress)
	else:
		cooldown_opacity = 1.0
	if not listen_for_input:
		_clear_charge()
		_held_note = -1
	elif input_enabled:
		_update_charge_input(delta)
	elif _charge_input_active:
		_clear_charge()
	if show_reach_circle and has_charge_preview():
		if _charge_preview == null:
			_charge_preview = CueRing.make_overlay(self, "PingChargePreview", _draw_charge_preview)
		_charge_preview.global_position = global_position
		_charge_preview.show()
		_charge_preview.queue_redraw()
	elif _charge_preview != null:
		_charge_preview.hide()


func _update_charge_input(delta: float) -> void:
	# Number keys only pick the note (and play it); only E sends a Ping.
	var held_note := _read_held_note()
	if held_note >= 0 and held_note != _held_note:
		_select_ping_tone(held_note)
	_held_note = held_note
	var charge_pressed := Input.is_action_pressed("echo_ping") if InputMap.has_action("echo_ping") else Input.is_physical_key_pressed(KEY_E)
	if charge_pressed and not ping_charging and ping_cooldown_remaining <= 0.0:
		ping_charging = true
		_charge_input_active = true
		ping_charge = 0.0
		_ping_charge_elapsed = 0.0
		ping_charge_started.emit(ping_tone_index)
	elif charge_pressed and _charge_input_active and ping_charging:
		_ping_charge_elapsed += delta
		ping_charge = minf(ping_charge + delta / maximum_charge_time, 1.0)
	elif not charge_pressed and _charge_input_active and ping_charging:
		var released_charge := ping_charge
		var released_hold_seconds := _ping_charge_elapsed + delta
		var released_tone_index := ping_tone_index
		var released_tones := current_tone_indices()
		var released_range := range_for_charge(released_charge)
		_clear_charge()
		player_ping_released.emit(released_tone_index, released_tones, released_charge, released_hold_seconds)
		emit_ping(false, released_range, released_charge)


func _clear_charge() -> void:
	ping_charging = false
	_charge_input_active = false
	ping_charge = 0.0
	_ping_charge_elapsed = 0.0


func _read_held_note() -> int:
	var first_held := -1
	for index in range(tone_count):
		var action := "echo_note_%d" % (index + 1)
		var mapped := InputMap.has_action(action)
		var held := Input.is_action_pressed(action) if mapped else Input.is_physical_key_pressed(KEY_1 + index)
		if not held:
			continue
		if mapped and Input.is_action_just_pressed(action):
			return index
		if first_held < 0 or index == _held_note:
			first_held = index
	return first_held


func _unhandled_input(event: InputEvent) -> void:
	if not listen_for_input or not input_enabled:
		return
	if InputMap.has_action("echo_note_1"):
		if event.is_action_pressed("echo_note_next"):
			_change_ping_tone(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("echo_note_prev"):
			_change_ping_tone(-1)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_change_ping_tone(1)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_change_ping_tone(-1)
			get_viewport().set_input_as_handled()


func _change_ping_tone(step: int) -> void:
	_select_ping_tone(ping_tone_index + step)


## Switching note plays it (no Ping, no wave): only E sends a Ping.
func _select_ping_tone(index: int, preview := true) -> void:
	ping_tone_index = posmod(index, tone_count)
	ping_tone_changed.emit(ping_tone_index, ping_tone_name, ping_tone_frequency)
	if preview:
		play_note_preview()

func play_note_preview(tone_index: int = -1) -> void:
	if _tone_samples.is_empty():
		return
	var index := ping_tone_index if tone_index < 0 else posmod(tone_index, PING_NOTE_NAMES.size())
	var sample: AudioStream = _tone_samples[index]
	if tone_index < 0 and not chord_tone_indices.is_empty() and index < _chord_samples.size():
		sample = _chord_samples[index]
	if sample == null:
		return
	if _tone_preview_player == null:
		var spatial_player := AudioStreamPlayer2D.new()
		spatial_player.name = "TonePreview"
		spatial_player.max_distance = 1000.0
		spatial_player.attenuation = 1.5
		add_child(spatial_player)
		_tone_preview_player = spatial_player
	_tone_preview_player.call("stop")
	_tone_preview_player.set("stream", sample)
	_tone_preview_player.call("play")


func stop_note_preview() -> void:
	if _tone_preview_player != null:
		_tone_preview_player.call("stop")


# Player chords play one sample; opted-in blob replies play their own single-note sample.
func _play_ping_tone(is_echo: bool) -> void:
	if is_echo:
		if play_echo_sample:
			play_note_preview(ping_tone_index)
		return
	play_note_preview(-1)


func emit_ping(
	is_echo: bool,
	range_override: float = -1.0,
	charge: float = 1.0,
	relay_chain_id: int = 0,
	relay_hop_count: int = 0,
	relay_source_ids: PackedInt64Array = PackedInt64Array()
) -> void:
	_play_ping_tone(is_echo)
	var source := get_parent() as CollisionObject2D
	var wave := PING_WAVE_SCENE.instantiate() as PingWave
	var range_to_use := maximum_ping_range if range_override < 0.0 else range_override
	var origin_kind := PingWave.Origin.WORLD_OBJECT
	if source != null and source.is_in_group("player"):
		origin_kind = PingWave.Origin.PLAYER
	elif source != null and source.is_in_group("ping_blob_sources"):
		origin_kind = PingWave.Origin.BLOB
	var source_path := relay_source_ids.duplicate()
	if source != null and not source_path.has(source.get_instance_id()):
		source_path.append(source.get_instance_id())
	wave.global_position = global_position
	wave.configure(
		source, range_to_use, wave_duration, ping_color, is_echo, charge,
		ping_tone_index, ping_tone_frequency, origin_kind,
		world_ping_triggers_blob_replies, relay_chain_id, relay_hop_count, source_path
	)
	if not chord_tone_indices.is_empty():
		wave.set_tones(current_tone_indices(), [ping_color] + chord_colors)
	# Scenes may provide a dedicated layer (e.g. drawn above the fog); otherwise use the scene root.
	var wave_parent := get_tree().get_first_node_in_group("ping_wave_layer")
	if wave_parent == null:
		wave_parent = get_tree().current_scene
	wave_parent.add_child(wave)
	ping_cooldown_duration = ping_cooldown
	if not is_echo:
		var charge_ratio := lerpf(minimum_charge_cooldown_ratio, 1.0, clampf(charge, 0.0, 1.0))
		ping_cooldown_duration *= charge_ratio
	ping_cooldown_remaining = ping_cooldown_duration
	cooldown_opacity = cooldown_body_opacity
	_ping_animation_time = 0.0
	ping_squash = 0.0
	ping_emitted.emit(global_position, is_echo, charge, ping_tone_index, ping_tone_frequency)
	if origin_kind == PingWave.Origin.PLAYER and not is_echo:
		player_ping_sent.emit(global_position, range_to_use)


func receive_ping(source_position: Vector2, is_echo: bool) -> void:
	receive_ping_details(
		source_position, is_echo, 1.0, ping_tone_index, ping_tone_frequency, 0,
		PingWave.Origin.PLAYER, true
	)


func receive_ping_details(
	source_position: Vector2,
	is_echo: bool,
	charge: float,
	tone_index: int,
	frequency: float,
	wave_id: int,
	origin_kind: int = PingWave.Origin.PLAYER,
	can_trigger_blob_replies: bool = true,
	relay_chain_id: int = 0,
	relay_hop_count: int = 0,
	relay_source_ids: PackedInt64Array = PackedInt64Array()
) -> void:
	ping_received.emit(source_position, is_echo)
	ping_received_details.emit(source_position, is_echo, charge, tone_index, frequency, wave_id)
	var responder := get_parent()
	var responder_id := responder.get_instance_id() if responder != null else 0
	var has_chain := relay_chain_id > 0
	if (
		respond_to_ping
		and can_trigger_blob_replies
		and relay_hop_count < PingWave.MAX_RELAY_HOPS
		and (responder_id == 0 or not relay_source_ids.has(responder_id))
		and (not has_chain or not _recent_relay_chains.has(relay_chain_id))
		and ping_cooldown_remaining <= 0.0
	):
		emit_ping(
			true, -1.0, 1.0, relay_chain_id, relay_hop_count + 1, relay_source_ids
		)
		if has_chain:
			_recent_relay_chains[relay_chain_id] = Time.get_ticks_msec() + RELAY_CHAIN_MEMORY_MSEC


func _prune_expired_relay_chains() -> void:
	var now := Time.get_ticks_msec()
	for chain_id in _recent_relay_chains.keys():
		if int(_recent_relay_chains[chain_id]) <= now:
			_recent_relay_chains.erase(chain_id)


func _update_ping_animation(delta: float) -> void:
	if _ping_animation_time < 0.0:
		return
	_ping_animation_time += delta
	if _ping_animation_time < 0.12:
		var compression := _ping_animation_time / 0.12
		ping_squash = compression * compression * (3.0 - 2.0 * compression)
	elif _ping_animation_time < 0.34:
		var expansion := (_ping_animation_time - 0.12) / 0.22
		ping_squash = -0.46 * sin(PI * expansion)
	else:
		ping_squash = 0.0
		_ping_animation_time = -1.0
