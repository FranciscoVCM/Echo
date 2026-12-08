class_name EchoBlob
extends BlobBase
## A creature of the world that has to be understood, not beaten.
##
## Builds on BlobBase (organic body, FOV fade, answering PingEmitter).
## Every blob's colour is a note (EchoNotes): it only listens to a Ping carrying that
## note (a chord counts if one of its tones matches). On top of that it has a
## temperament (`need`). Feedback is never colour-only: a wrong note makes it sing its
## own note back, and timers / counts are drawn on the blob when they matter.

signal freed(blob: EchoBlob)
signal interaction_ping_wave_received(wave: PingWave)

enum Need {
	NOTE,  ## Hear its note `required_hits` times.
	SHY,  ## Its note wakes it; then it needs `shy_silence` s without ANY ping reaching it.
	STIMULATED,  ## `required_hits` correct pings within `stim_window` seconds.
	GENTLE,  ## Only soft (low charge), close pings of its note; a strong one scares it.
	CAUTIOUS,  ## Flees if you rush at it; come close slowly, then ping its note.
	WARMTH,  ## Stay close for a while; once warm it wants its note once.
	MELODY,  ## Answer its little song: the notes of `melody`, in order.
	PUSH,  ## Lost from its nest: nudge it home with your body.
	NERVOUS,  ## Tenses when you move fast near it (red ring); too tense and it rolls away. Come slowly, stay calm beside it, then call its note.
}
enum State { LOST, WAKING, FREED }

const PROXIMITY_CLOSE := 130.0
const DASH_HIT_REACTION_DURATION := 0.42
const PATIENCE_BREAK_LUNGE_DURATION := 0.3
const ANGRY_BROW_FADE_DURATION := 0.22
const RELAY_CHAIN_MEMORY_MSEC := 60000

@export_category("Echo Blob")
@export var blob_id := ""
@export var area := ""
@export var interaction_id := ""
@export_enum("Dó", "Ré", "Mi", "Fá", "Sol", "Lá", "Si") var note := 0
@export var need: Need = Need.NOTE
@export_range(1, 6, 1) var required_hits := 1
## Invisible even inside the field of view until a Ping has touched it once.
@export var hidden_until_pinged := false
## Colourless until freed: the player has to recognise its note by ear.
@export var grey := false
## Sings its note (or melody) regularly and clearly.
@export var singer := false
## Never moves (e.g. sits on a lily pad in a lake).
@export var anchored := false
## Optional Simon-style behavior: a wrong note restarts this blob's melody from its first note.
@export var reset_melody_on_wrong_note := false
## Lets an attached interaction consume Ping waves instead of the standard need logic.
@export var intercept_interaction_pings := false
## Incoming non-player Pings always produce sensory feedback. These options separately
## control whether blob/object Pings may advance this creature's ordinary need.
@export var accept_blob_pings_for_progress := false
@export var accept_world_object_pings_for_progress := false

## NPC dash state shared with reusable dash interactions.
var dash_visual_enabled := false
var dash_active := false
var dash_charging := false
var dash_fully_charged := false
var dash_charge := 0.0
var dash_time_remaining := 0.0
var dash_cooldown_remaining := 0.0
var dash_cooldown_duration := 0.0
var dash_direction := Vector2.DOWN
var dash_charge_direction := Vector2.DOWN
var current_dash_duration := 0.4
var current_dash_speed := 1000.0
var dash_sequence := 0

@export_category("Temperament")
@export_range(1.0, 20.0, 0.5) var shy_silence := 5.0
@export_range(2.0, 20.0, 0.5) var stim_window := 7.0
@export_range(0.1, 1.0, 0.05) var gentle_max_charge := 0.35
@export_range(80.0, 500.0, 10.0) var gentle_distance := 240.0
@export_range(40.0, 300.0, 5.0) var cautious_speed := 120.0
@export_range(100.0, 500.0, 10.0) var cautious_radius := 240.0
@export_range(1.0, 15.0, 0.5) var warmth_duration := 4.0
@export_range(50.0, 250.0, 5.0) var warmth_radius := 100.0
## Frightened blobs answer with a smaller pulse than the player's shortest Ping.
@export_range(30.0, 140.0, 5.0) var gentle_reply_range := 100.0
@export var melody := PackedInt32Array()
@export var nest_position := Vector2.ZERO
@export_range(20.0, 120.0, 5.0) var nest_radius := 46.0

@export_category("Voice")
@export_range(2.0, 30.0, 0.5) var call_interval := 7.0
@export_range(-40.0, 6.0, 1.0) var voice_volume_db := -8.0
@export_range(80.0, 600.0, 10.0) var answer_range := 260.0

@export_category("Patience")
@export_range(2, 3, 1) var patience_min_dash_hits := 2
@export_range(2, 3, 1) var patience_max_dash_hits := 3
@export_range(6.0, 12.0, 0.5) var patience_min_recovery := 6.0
@export_range(6.0, 12.0, 0.5) var patience_max_recovery := 12.0
@export_range(4.0, 28.0, 1.0) var patience_break_lunge_distance := 16.0

## Shared references / options set by the world.
static var always_show_note_names := false
## True during a vassal challenge: other blobs stop calling so you can listen.
static var hush := false
static var player: Node2D

## 0..1: how attuned the player is to this blob's area (set by the world). Higher = easier.
var attunement := 0.0
## Sound area tier 3: wobble when the player's selected note matches.
var resonance_hint := false

var state := State.LOST
## Tutorial: not its turn yet. Invisible, silent and deaf until the guide reaches it.
var dormant := false
var group: EchoBlobGroup
var hits := 0
var has_answered := false
var group_mark := 0.0
var group_window_ratio := -1.0
var interaction_pip_total := -1
var interaction_pip_done := 0
var _interaction_tracking_started := false
var _interaction_tracking_finished := false
var _playtest_interaction_id := ""

var _true_color := Color.WHITE
var _base_radius := 24.0
var _shy_remaining := 0.0
var _stim_remaining := 0.0
var _warmth := 0.0
var _tension := 0.0
var _calm := 0.0
const NERVOUS_RADIUS := 320.0
const NERVOUS_CALM_TIME := 3.0
var _warm := false
var _melody_step := 0
var _revealed := false
var _call_timer := 0.0
var _call_ring := 0.0
var _time := 0.0
var _jolt := 0.0
var _hit_flash := 0.0
var _droop := 0.0
var _scared := 0.0
var _emote := ""
var _emote_time := 0.0
var _flee_target := Vector2.ZERO
## Seconds a pinged blob stays visible even in the dark (its echo).
var _echo_reveal := 0.0
var _fleeing := false
var _dash_hit_reaction_remaining := 0.0
var _dash_hit_strength := 0.0
var _dash_hit_direction := Vector2.RIGHT
var _dash_hit_eye_remaining := 0.0
var _dash_hit_eyes_closed := false
var _patience_hit_count := 0
var _patience_hit_limit := 2
var _patience_recovery_remaining := 0.0
var _patience_recovery_duration := 0.0
var _angry_brow_fade_remaining := 0.0
var _patience_lunge_remaining := 0.0
var _patience_lunge_direction := Vector2.LEFT
var _patience_lunge_strength := 0.0
var _recent_relay_chains: Dictionary = {}
var _relay_memory_cleanup_remaining := 0.0
var _voice: AudioStreamPlayer2D
var _reply_pending := false
## Blobs answer this long after a Ping reaches them: the player's note (a ~1 s sample) has
## mostly faded by then, so the answer is heard on its own, even on laptop speakers.
const ANSWER_DELAY := 0.8
var _sing_queue: Array[int] = []
var _sing_timer := 0.0
var _dash_trail_intensity := 0.0


func _ready() -> void:
	super._ready()
	add_to_group("echo_blobs")
	# The mask stays empty at rest: a resting body whose mask includes the walls is paired
	# with the whole world collision every physics step (very expensive). We only enable
	# walls (2) + water (8) for the instant the creature actually moves (see _slide()).
	collision_mask = 0
	if need == Need.MELODY and melody.is_empty():
		melody = PackedInt32Array([note, posmod(note + 2, 7)])
	if need == Need.MELODY:
		note = melody[0]
	_true_color = EchoNotes.color_for(note)
	_base_radius = body_radius
	_ping_emitter.respond_to_ping = false
	_ping_emitter.ping_tone_index = note
	_ping_emitter.ping_color = _display_color()
	_ping_emitter.ping_cooldown = 1.2
	_ping_emitter.play_echo_sample = true
	_patience_hit_limit = _roll_patience_hit_limit()
	_voice = AudioStreamPlayer2D.new()
	_voice.name = "Voice"
	_voice.max_distance = 1300.0
	_voice.attenuation = 1.0
	add_child(_voice)
	_time = randf() * 10.0
	_call_timer = randf_range(1.0, call_interval)
	if need == Need.PUSH and nest_position == Vector2.ZERO:
		nest_position = global_position + Vector2(160, 0)
	var game := get_node_or_null("/root/Game")
	if game != null and not blob_id.is_empty() and game.is_freed(blob_id):
		_set_freed_silently()
	_apply_look()


func _process(delta: float) -> void:
	super._process(delta)
	_relay_memory_cleanup_remaining -= delta
	if _relay_memory_cleanup_remaining <= 0.0:
		_prune_expired_relay_chains()
		_relay_memory_cleanup_remaining = 5.0
	_time += delta
	_jolt = move_toward(_jolt, 0.0, delta * 2.5)
	_hit_flash = move_toward(_hit_flash, 0.0, delta * 1.8)
	_droop = move_toward(_droop, 0.0, delta * 0.8)
	_scared = move_toward(_scared, 0.0, delta * 1.2)
	_dash_hit_reaction_remaining = maxf(_dash_hit_reaction_remaining - delta, 0.0)
	_dash_hit_eye_remaining = maxf(_dash_hit_eye_remaining - delta, 0.0)
	_patience_lunge_remaining = maxf(_patience_lunge_remaining - delta, 0.0)
	_process_patience(delta)
	_call_ring = move_toward(_call_ring, 0.0, delta * 0.7)
	var trail_target := 1.0 if dash_visual_enabled and dash_active else 0.0
	var trail_fade := 0.035 if dash_active else 0.14
	_dash_trail_intensity = move_toward(_dash_trail_intensity, trail_target, delta / trail_fade)
	_emote_time = maxf(_emote_time - delta, 0.0)
	_echo_reveal = maxf(_echo_reveal - delta, 0.0)
	_process_singing(delta)
	match state:
		State.LOST:
			_process_lost(delta)
		State.WAKING:
			_shy_remaining -= delta
			if _shy_remaining <= 0.0:
				free_blob()
		State.FREED:
			_call_timer -= delta
			if _call_timer <= 0.0 and not hush:
				_call_timer = randf_range(9.0, 16.0)
				_play_voice(note, -12.0)
	_apply_look()
	if visible:
		queue_redraw()


func _process_lost(delta: float) -> void:
	if dormant:
		return
	var interval := call_interval * lerpf(1.0, 0.5, attunement) if singer else call_interval
	_call_timer -= delta
	if _call_timer <= 0.0 and not hush:
		_call_timer = interval * randf_range(0.85, 1.2)
		_call_ring = 1.0
		if need == Need.MELODY:
			_sing_melody()
		else:
			_play_voice(note, -3.0 if singer else -7.0)
	match need:
		Need.STIMULATED:
			if _stim_remaining > 0.0:
				_stim_remaining -= delta
				if _stim_remaining <= 0.0:
					hits = 0
					droop()
		Need.WARMTH:
			if not _warm:
				var near := player != null and player.global_position.distance_to(global_position) <= warmth_radius
				var duration := warmth_duration * lerpf(1.0, 0.55, attunement)
				if near:
					begin_interaction_tracking()
					_warmth = minf(_warmth + delta / duration, 1.0)
					if _warmth >= 1.0:
						_warm = true
						_hit_flash = 1.0
						play_interaction_feedback("progress")
						_set_emote("♥", 1.5)
						_play_voice(note, -4.0)
				else:
					_warmth = maxf(_warmth - delta / (duration * 2.0), 0.0)
		Need.NERVOUS:
			_process_nervous(delta)


func _process_nervous(delta: float) -> void:
	if _warm or player == null or _fleeing:
		return
	var distance := player.global_position.distance_to(global_position)
	var speed: float = (player.get("velocity") as Vector2).length() if "velocity" in player else 0.0
	var threshold := lerpf(140.0, 210.0, attunement)
	if distance < NERVOUS_RADIUS and speed > threshold:
		begin_interaction_tracking()
		_tension = minf(_tension + delta * 1.3, 1.0)
	else:
		_tension = maxf(_tension - delta * 0.45, 0.0)
	if _tension >= 1.0:
		# Too much: it rolls away and you start over (calmly, this time).
		_tension = 0.0
		_calm = 0.0
		_fleeing = true
		_flee_target = global_position + (global_position - player.global_position).normalized() * 170.0
		play_interaction_feedback("negative", 0.8)
		_add_stat("scares")
		_log_fled("moved_too_fast")
		_play_voice(note, -6.0)
		return
	if distance < 125.0 and speed <= threshold and _tension < 0.35:
		_calm = minf(_calm + delta / NERVOUS_CALM_TIME, 1.0)
		if _calm >= 1.0:
			_warm = true
			_hit_flash = 1.0
			play_interaction_feedback("progress")
			_set_emote("♥", 1.5)
			_play_voice(note, -4.0)
	elif distance >= 125.0:
		_calm = maxf(_calm - delta / (NERVOUS_CALM_TIME * 2.0), 0.0)


func _physics_process(delta: float) -> void:
	if state != State.LOST or player == null:
		return
	match need:
		Need.NERVOUS:
			if _fleeing:
				_move_toward_target(delta, 220.0)
		Need.CAUTIOUS:
			_physics_cautious(delta)
		Need.PUSH:
			_physics_push(delta)
		Need.GENTLE:
			if _fleeing:
				_move_toward_target(delta, 150.0)


func _physics_cautious(delta: float) -> void:
	var to_player := player.global_position - global_position
	var player_velocity: Vector2 = player.get("velocity") if "velocity" in player else Vector2.ZERO
	var threshold := cautious_speed * lerpf(1.0, 1.7, attunement)
	var approaching := player_velocity.length() > threshold and player_velocity.dot(-to_player) > 0.0
	if not _fleeing and to_player.length() < cautious_radius and approaching:
		begin_interaction_tracking()
		_fleeing = true
		_flee_target = global_position - to_player.normalized() * 130.0
		play_interaction_feedback("negative", 0.7)
		_jolt = 0.6
		_play_voice(note, -8.0)
		_add_stat("scares")
		_log_fled("rushed_at")
	if _fleeing:
		_move_toward_target(delta, 200.0)


func _physics_push(delta: float) -> void:
	var to_blob := global_position - player.global_position
	var player_velocity: Vector2 = player.get("velocity") if "velocity" in player else Vector2.ZERO
	var touching := to_blob.length() < collision_radius + 28.0
	if touching and player_velocity.dot(to_blob.normalized()) > 15.0:
		begin_interaction_tracking()
		velocity = to_blob.normalized() * maxf(player_velocity.length() * 0.95, 60.0)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, 600.0 * delta)
	_slide()
	if global_position.distance_to(nest_position) <= nest_radius:
		free_blob()


func _slide() -> void:
	if anchored:
		return
	collision_mask = 2 | 8
	move_and_slide()
	collision_mask = 0


func _move_toward_target(_delta: float, speed: float) -> void:
	var offset := _flee_target - global_position
	if offset.length() < 6.0:
		_fleeing = false
		velocity = Vector2.ZERO
		return
	velocity = offset.normalized() * speed
	_slide()
	if get_slide_collision_count() > 0:
		if need == Need.GENTLE:
			# When direct retreat is blocked, slip along the contacted surface
			# instead of cancelling the frightened response at the first wall.
			var wall_normal := get_slide_collision(0).get_normal()
			var along_wall := wall_normal.orthogonal().normalized()
			var away_from_player := (global_position - player.global_position).normalized() if player != null else offset.normalized()
			if along_wall.dot(away_from_player) < (-along_wall).dot(away_from_player):
				along_wall = -along_wall
			_flee_target = global_position + along_wall * 120.0
		else:
			_fleeing = false
			velocity = Vector2.ZERO


## Adds an expressive symbol to every shared interaction reaction.
func play_interaction_feedback(kind: String, strength: float = 1.0, with_voice: bool = false) -> void:
	var priority := 0
	var emote := ""
	var duration := 0.0
	match kind:
		"progress":
			priority = 1
			emote = "?"
			duration = 0.9
		"negative":
			priority = 2
			emote = "!"
			duration = 0.9
		"completed":
			priority = 3
			emote = "♥"
			duration = 1.4
	if priority == 0:
		return
	var emote_is_blocked := _interaction_feedback_time > 0.0 and priority < _interaction_feedback_kind
	super.play_interaction_feedback(kind, strength, with_voice)
	if not emote_is_blocked:
		_set_emote(emote, duration)


# --- Ping reception -------------------------------------------------------------------

func set_interaction_progress(total: int, completed: int) -> void:
	interaction_pip_total = maxi(total, 0)
	interaction_pip_done = clampi(completed, 0, interaction_pip_total)
	queue_redraw()


## Public interaction API: show a short creature emote without depending on internal state.
func show_emote(symbol: String, duration: float = 1.0) -> void:
	_set_emote(symbol, duration)


## Public interaction API: play this blob's voice using its established note identity.
func play_creature_voice(note_index: int, volume_db: float = -7.0) -> void:
	_play_voice(note_index, volume_db)


func set_dormant(value: bool) -> void:
	dormant = value
	if dormant:
		visible = false
		collision_layer = 0  # no invisible obstacle left behind
	else:
		collision_layer = 1
		_call_timer = 0.3  # announce itself as soon as it becomes part of the story


func receive_ping_wave(wave: PingWave) -> void:
	if dormant:
		return
	var source := wave.get_source()
	var is_player_ping := source != null and is_instance_valid(source) and source.is_in_group("player")
	if is_player_ping:
		var tone_names: Array[String] = []
		for degree in wave.get_tone_indices():
			tone_names.append(EchoNotes.name_for(degree))
		var logged_interaction_id := group.interaction_id if group != null else _effective_interaction_id()
		var logger := get_node_or_null("/root/PlaytestLogger")
		if logger != null:
			var heard := {
				"npc_id": _playtest_npc_id(),
				"interaction_id": logged_interaction_id,
				"tones": tone_names,
				"charge_percent": wave.get_charge() * 100.0,
			}
			# Note-based needs: which note the blob asks for and whether the Ping carried it.
			if state != State.FREED and _wants_specific_note():
				heard["expected_note"] = EchoNotes.name_for(_expected_note())
				heard["used_note"] = PingEmitter.tone_name_for_index(wave.get_tone_indices()[0]) if not wave.get_tone_indices().is_empty() else ""
				heard["correct_note"] = wave.carries_pitch_class(_expected_note())
			logger.call("record_event", "pingheard", heard)
		if state != State.FREED:
			if group != null:
				group.begin_interaction_tracking()
			elif get_node_or_null("Interaction") == null:
				begin_interaction_tracking()
	_revealed = true
	if state != State.FREED and (not visible or modulate.a < 0.5):
		EchoMarker.spawn(global_position, _display_color(), body_radius, get_tree())
		_echo_reveal = 2.2  # the blob itself shows up with its echo
	if _patience_recovery_remaining > 0.0:
		return
	_hit_flash = maxf(_hit_flash, 0.4)
	_jolt = maxf(_jolt, 0.32)
	if state == State.FREED:
		_set_emote("♥", 0.55)
	_try_blob_ping_response(wave)
	if intercept_interaction_pings:
		interaction_ping_wave_received.emit(wave)
		# Completed blobs keep their ambient response; active interactions still own their Ping logic.
		if state != State.FREED:
			return
	if state == State.LOST and _is_strong_gentle_ping(wave):
		_on_lost_ping(wave, false)
		return
	if state == State.WAKING:
		# The SHY need explicitly requires silence from every sound source.
		startle()
		if group != null and group.mode == EchoBlobGroup.Mode.TOGETHER:
			group.on_chorus_startled(self)
		return
	if not _accepts_ping_progress_from(wave):
		# We still showed the hit reaction above; another creature's sound does not
		# silently complete this need unless the blob has explicitly opted in.
		return
	var matched := wave.carries_pitch_class(_expected_note())
	match state:
		State.LOST:
			_on_lost_ping(wave, matched)
		State.FREED:
			pass


func _is_strong_gentle_ping(wave: PingWave) -> bool:
	if need != Need.GENTLE:
		return false
	var charge_limit := lerpf(gentle_max_charge, minf(gentle_max_charge + 0.3, 0.9), attunement)
	return wave.get_charge() > charge_limit


func _accepts_ping_progress_from(wave: PingWave) -> bool:
	match wave.get_origin_kind():
		PingWave.Origin.PLAYER:
			return true
		PingWave.Origin.BLOB:
			return accept_blob_pings_for_progress
		PingWave.Origin.WORLD_OBJECT:
			return accept_world_object_pings_for_progress
	return false


func _on_lost_ping(wave: PingWave, matched: bool) -> void:
	if _is_strong_gentle_ping(wave):
		hits = 0
		_scared = 1.0
		_fleeing = not anchored
		_flee_target = global_position + (global_position - wave.global_position).normalized() * 90.0
		play_interaction_feedback("negative", 0.9)
		_add_stat("scares")
		_log_fled("ping_too_strong")
		_play_voice(note, -6.0)
		return
	if not _accepts_ping_progress_from(wave):
		return
	if group != null and group.mode == EchoBlobGroup.Mode.TOGETHER and need == Need.SHY:
		if matched:
			group.on_chorus_pinged(self, wave.get_instance_id())
		else:
			_answer(wave)
		return
	if group != null and group.mode != EchoBlobGroup.Mode.TOGETHER:
		if matched:
			_hit_flash = 1.0
		else:
			_answer(wave)
		group.on_member_pinged(self, matched, wave.get_instance_id())
		return
	if need == Need.PUSH:
		_answer(wave)
		return
	if not matched:
		if need == Need.MELODY:
			has_answered = true
			_jolt = 0.6
			play_interaction_feedback("negative")
			_add_stat("wrong_notes")
			if reset_melody_on_wrong_note:
				_melody_step = 0
				_play_voice_later(_expected_note_for(0), 0.0)
				return
			_play_voice_later(_expected_note(), 0.0)
		else:
			_answer(wave)
		return
	var distance := wave.global_position.distance_to(global_position)
	match need:
		Need.NOTE:
			_count_hit()
		Need.SHY:
			_wake()
		Need.STIMULATED:
			if hits == 0:
				_stim_remaining = stim_window
			_count_hit()
		Need.GENTLE:
			if distance > gentle_distance:
				play_interaction_feedback("negative", 0.45)
				_set_emote("?", 1.2)
			else:
				_count_hit()
		Need.CAUTIOUS:
			if _fleeing:
				return
			if distance <= PROXIMITY_CLOSE:
				_add_stat("gentle_approaches")
				free_blob()
			else:
				play_interaction_feedback("negative", 0.45)
				_set_emote("?", 1.2)
				_play_voice(note, -10.0)
		Need.NERVOUS:
			if _warm:
				free_blob()
			elif wave.get_charge() > 0.45 and distance < 450.0:
				_tension = minf(_tension + 0.5, 1.0)
				_jolt = 0.8
				play_interaction_feedback("negative", 0.8)
			else:
				_set_emote("...", 1.2)
		Need.WARMTH:
			if _warm:
				free_blob()
			else:
				play_interaction_feedback("negative", 0.4)
				_set_emote("?", 1.0)
		Need.MELODY:
			_melody_step += 1
			_hit_flash = 1.0
			play_interaction_feedback("progress")
			_play_voice(_expected_note_for(_melody_step - 1), -4.0)
			if _melody_step >= melody.size():
				free_blob()


func _count_hit() -> void:
	hits += 1
	_hit_flash = 1.0
	if hits >= required_hits:
		free_blob()
	else:
		play_interaction_feedback("progress")
		_play_voice(note, -4.0)


func _expected_note() -> int:
	if need == Need.MELODY:
		return _expected_note_for(_melody_step)
	return note


func _expected_note_for(step: int) -> int:
	return melody[clampi(step, 0, melody.size() - 1)]


func startle() -> void:
	_shy_remaining = shy_silence
	_jolt = 1.0
	play_interaction_feedback("negative")
	_play_voice(note, -8.0)
	_add_stat("startles")


## Chorus: a wave that reached only some of them. They stir, but wait for the others.
func stir() -> void:
	_jolt = 0.5
	play_interaction_feedback("progress", 0.45)
	group_mark = 1.0


func wake_up() -> void:
	if state == State.LOST:
		_wake()


func _wake() -> void:
	state = State.WAKING
	_shy_remaining = shy_silence
	_hit_flash = 1.0
	play_interaction_feedback("progress")
	_play_voice(note, -8.0)


## The blob replies with its own note: the player learns what it is listening for.
func _answer(wave: PingWave) -> void:
	has_answered = true
	_jolt = 0.6
	play_interaction_feedback("negative")
	_add_stat("wrong_notes")
	if need == Need.MELODY:
		_sing_melody()
		return
	_try_blob_ping_response(wave)


func _try_blob_ping_response(wave: PingWave) -> bool:
	if not wave.can_trigger_blob_replies() or _is_strong_gentle_ping(wave):
		return false
	var chain_id := wave.get_relay_chain_id()
	if chain_id <= 0 or wave.get_relay_hop_count() >= PingWave.MAX_RELAY_HOPS:
		return false
	var blob_id := get_instance_id()
	if wave.has_relay_source(blob_id) or _recent_relay_chains.has(chain_id):
		return false
	if _emit_note_ping_response(wave):
		_recent_relay_chains[chain_id] = Time.get_ticks_msec() + RELAY_CHAIN_MEMORY_MSEC
		return true
	return false


func _prune_expired_relay_chains() -> void:
	var now := Time.get_ticks_msec()
	for chain_id in _recent_relay_chains.keys():
		if int(_recent_relay_chains[chain_id]) <= now:
			_recent_relay_chains.erase(chain_id)


func _emit_note_ping_response(wave: PingWave) -> bool:
	if _ping_emitter.ping_cooldown_remaining > 0.0 or _reply_pending:
		return false
	# Answer once the player's own note has faded, so the two can be told apart by ear.
	_reply_pending = true
	var chain_id := wave.get_relay_chain_id()
	var hop_count := wave.get_relay_hop_count()
	var relay_source_ids := wave.get_relay_source_ids()
	get_tree().create_timer(ANSWER_DELAY).timeout.connect(_emit_delayed_reply.bind(chain_id, hop_count, relay_source_ids))
	return true


func _emit_delayed_reply(chain_id: int, hop_count: int, relay_source_ids: PackedInt64Array) -> void:
	_reply_pending = false
	if not is_inside_tree() or dormant:
		return
	_ping_emitter.ping_tone_index = note
	_ping_emitter.ping_color = _display_color()
	_ping_emitter.chord_tone_indices = PackedInt32Array()
	_ping_emitter.chord_colors.clear()
	var response_range := gentle_reply_range if need == Need.GENTLE else answer_range
	var blob_id := get_instance_id()
	if not relay_source_ids.has(blob_id):
		relay_source_ids.append(blob_id)
	_ping_emitter.emit_ping(
		true,
		response_range,
		0.15,
		chain_id,
		hop_count + 1,
		relay_source_ids
	)


## A player dash collision creates a physical reaction and consumes one patience hit.
func react_to_player_dash(direction: Vector2, strength: float = 1.0) -> bool:
	if dormant:
		return false
	_dash_hit_direction = direction.normalized()
	if _dash_hit_direction == Vector2.ZERO:
		_dash_hit_direction = Vector2.RIGHT
	_dash_hit_strength = clampf(strength, 0.0, 1.0)
	_dash_hit_reaction_remaining = DASH_HIT_REACTION_DURATION
	_dash_hit_eye_remaining = 0.26
	_dash_hit_eyes_closed = randf() < 0.5
	_jolt = maxf(_jolt, 1.0)
	_hit_flash = 1.0
	play_interaction_feedback("negative", 0.8)
	show_emote("?" if randi() % 2 == 0 else "!", 0.9)
	if need == Need.GENTLE:
		_start_frightened_flee(_dash_hit_direction)
	if _patience_recovery_remaining > 0.0:
		return false
	_patience_hit_count += 1
	if _patience_hit_count < _patience_hit_limit:
		return false
	_patience_recovery_duration = randf_range(
		minf(patience_min_recovery, patience_max_recovery),
		maxf(patience_min_recovery, patience_max_recovery)
	)
	_patience_recovery_remaining = _patience_recovery_duration
	_angry_brow_fade_remaining = 0.0
	_patience_lunge_remaining = PATIENCE_BREAK_LUNGE_DURATION
	_patience_lunge_direction = -_dash_hit_direction
	_patience_lunge_strength = clampf(strength, 0.45, 1.0)
	_hit_flash = 1.0
	_jolt = maxf(_jolt, 1.0)
	return true


## Ordinary body contact only startles the easily frightened temperament.
func react_to_player_contact(direction: Vector2, speed: float) -> void:
	if dormant or state != State.LOST or need != Need.GENTLE or speed < 1.0:
		return
	_start_frightened_flee(direction)


func _start_frightened_flee(approach_direction: Vector2) -> void:
	if anchored or _fleeing or player == null:
		return
	# Use positions first: a dash's incoming direction points toward the blob, and
	# negating it would send the blob back toward the player who just hit it.
	var away := global_position - player.global_position
	if away.length_squared() <= 0.001:
		away = approach_direction.normalized()
	if away == Vector2.ZERO:
		away = Vector2.UP
	else:
		away = away.normalized()
	_fleeing = true
	_flee_target = global_position + away * 120.0
	_log_fled("touched")
	_scared = 1.0
	_hit_flash = 1.0
	_jolt = maxf(_jolt, 0.8)
	play_interaction_feedback("negative", 0.7)
	_play_voice(note, -8.0)


func _roll_patience_hit_limit() -> int:
	var low := clampi(patience_min_dash_hits, 2, 3)
	var high := clampi(patience_max_dash_hits, low, 3)
	return randi_range(low, high)


func _process_patience(delta: float) -> void:
	_angry_brow_fade_remaining = maxf(_angry_brow_fade_remaining - delta, 0.0)
	if _patience_recovery_remaining <= 0.0:
		return
	_patience_recovery_remaining = maxf(_patience_recovery_remaining - delta, 0.0)
	if _patience_recovery_remaining <= 0.0:
		_angry_brow_fade_remaining = ANGRY_BROW_FADE_DURATION
		_patience_hit_count = 0
		_patience_hit_limit = _roll_patience_hit_limit()
		_patience_recovery_duration = 0.0


func free_blob() -> void:
	if state == State.FREED:
		return
	if group == null:
		finish_interaction_tracking()
	play_interaction_feedback("completed")
	state = State.FREED
	hits = required_hits
	has_answered = true
	group_mark = 0.0
	group_window_ratio = -1.0
	_fleeing = false
	velocity = Vector2.ZERO
	_hit_flash = 1.0
	_call_timer = randf_range(3.0, 6.0)
	_play_voice(note, 2.0)
	_restore_local_color()
	EchoMarker.spawn(global_position, _true_color, body_radius, get_tree(), true)
	var game := get_node_or_null("/root/Game")
	if game != null and area != "demo" and not blob_id.is_empty():
		game.mark_freed(blob_id, note, area)
	freed.emit(self)


func begin_interaction_tracking(requested_id: String = "") -> void:
	if not requested_id.is_empty():
		interaction_id = requested_id
	var tracking_id := _effective_interaction_id()
	if _interaction_tracking_started or tracking_id.is_empty() or state == State.FREED or group != null:
		return
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	_interaction_tracking_started = true
	_playtest_interaction_id = tracking_id
	logger.call("record_interaction_started", _playtest_interaction_id, [_playtest_npc_id()])


func finish_interaction_tracking() -> void:
	if not _interaction_tracking_started or _interaction_tracking_finished or _playtest_interaction_id.is_empty():
		return
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	_interaction_tracking_finished = true
	logger.call("record_interaction_finished", _playtest_interaction_id, [_playtest_npc_id()])


func _playtest_npc_id() -> String:
	if not blob_id.is_empty():
		return blob_id
	if group != null:
		var member_index := group.members.find(self)
		return "%s:%d" % [group.interaction_id, member_index + 1]
	if not interaction_id.is_empty():
		return interaction_id
	return str(get_path())


func _effective_interaction_id() -> String:
	if not interaction_id.is_empty():
		return interaction_id
	match need:
		Need.NOTE:
			return "note_match"
		Need.SHY:
			return "quiet_after_ping"
		Need.STIMULATED:
			return "repeated_ping"
		Need.GENTLE:
			return "frightened_blob"
		Need.CAUTIOUS:
			return "careful_approach"
		Need.WARMTH:
			return "stay_nearby"
		Need.MELODY:
			return "note_sequence"
		Need.PUSH:
			return "push_home"
		Need.NERVOUS:
			return "calm_approach"
	return ""


func _set_freed_silently() -> void:
	state = State.FREED
	hits = required_hits
	has_answered = true
	_revealed = true
	if need == Need.PUSH:
		global_position = nest_position
	_restore_local_color()


func _restore_local_color() -> void:
	var color_bloom := get_tree().get_first_node_in_group("color_bloom") as ColorBloom
	if color_bloom != null:
		var color_return_id := blob_id
		if color_return_id.is_empty():
			color_return_id = "runtime_blob_%d" % get_instance_id()
		color_bloom.restore_blob_area(global_position, note, body_radius, color_return_id)


## Visual/audio "that didn't work out", used for expiring windows and broken melodies.
func droop() -> void:
	_droop = 1.0
	play_interaction_feedback("negative", 0.8)
	_play_voice(note, -12.0)


func is_freed() -> bool:
	return state == State.FREED


func is_shy_waking() -> bool:
	return state == State.WAKING


func get_shy_remaining() -> float:
	return _shy_remaining


func get_true_color() -> Color:
	return _true_color


func is_light_source() -> bool:
	return state == State.FREED and visible


# --- Singing ---------------------------------------------------------------------------

func _sing_melody() -> void:
	_sing_queue.clear()
	for degree in melody:
		_sing_queue.append(degree)
	_sing_timer = 0.0
	_call_ring = 1.0


func _process_singing(delta: float) -> void:
	if _sing_queue.is_empty():
		return
	_sing_timer -= delta
	if _sing_timer <= 0.0:
		var degree: int = _sing_queue.pop_front()
		_play_voice(degree, 0.0)
		_jolt = 0.25
		_sing_timer = 0.55


## A reply to the player's Ping (e.g. the note a melody blob is waiting for), after the
## player's own note has faded.
func _play_voice_later(degree: int, volume_offset_db: float) -> void:
	get_tree().create_timer(ANSWER_DELAY).timeout.connect(func() -> void:
		if is_inside_tree():
			_play_voice(degree, volume_offset_db)
	)


func _play_voice(degree: int, volume_offset_db: float) -> void:
	if _voice == null:
		return
	_voice.stream = EchoNotes.voice_stream(degree)
	_voice.volume_db = voice_volume_db + volume_offset_db
	_voice.play()


func _set_emote(text: String, duration: float) -> void:
	_emote = text
	_emote_time = duration


## True when helping this blob depends on hearing one particular note (not on following,
## guiding or dashing, which custom interactions handle).
func _wants_specific_note() -> bool:
	if need == Need.PUSH:
		return false
	var custom := get_node_or_null("Interaction")
	return custom == null


## Playtest log: the blob ran away (too fast, too loud, touched...).
func _log_fled(reason: String) -> void:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	logger.call("record_event", "blob_fled", {
		"npc_id": _playtest_npc_id(),
		"interaction_id": group.interaction_id if group != null else _effective_interaction_id(),
		"reason": reason,
	})


func _add_stat(key: String) -> void:
	if area == "demo":
		return
	var game := get_node_or_null("/root/Game")
	if game != null:
		game.add_stat(key)


# --- Field of view ---------------------------------------------------------------------

func set_fov_visible(is_in_view: bool) -> void:
	if dormant:
		visible = false
		return
	if hidden_until_pinged and not _revealed and state != State.FREED:
		is_in_view = false
	if _echo_reveal > 0.0:
		is_in_view = true
	super.set_fov_visible(is_in_view)


# --- Look ------------------------------------------------------------------------------

func _display_color() -> Color:
	if grey and state != State.FREED:
		return Color(0.62, 0.64, 0.68)
	return _true_color


func _apply_look() -> void:
	var shown := _display_color()
	var gray := Color(shown.get_luminance(), shown.get_luminance(), shown.get_luminance())
	var base := shown
	var radius_scale := 1.0
	match state:
		State.LOST:
			base = shown.lerp(gray, 0.45).darkened(0.15)
			radius_scale = 0.84 if need == Need.SHY else 0.96 + sin(_time * 1.6) * 0.02
			if need == Need.WARMTH and not _warm:
				radius_scale = lerpf(0.82, 0.96, _warmth)
		State.WAKING:
			var calm := 1.0 - clampf(_shy_remaining / shy_silence, 0.0, 1.0)
			base = shown.lerp(gray, 0.45 * (1.0 - calm)).darkened(0.15 * (1.0 - calm))
			radius_scale = lerpf(0.88, 1.0, calm) + sin(_time * lerpf(22.0, 4.0, calm)) * 0.02 * (1.0 - calm)
		State.FREED:
			radius_scale = 1.0 + sin(_time * 3.0) * 0.04
	radius_scale *= 1.0 - _droop * 0.12 - _scared * 0.25
	body_radius = _base_radius * radius_scale
	body_color = base.lerp(Color.WHITE, _hit_flash * 0.45)
	outline_color = base.darkened(0.5) if state == State.LOST else shown.lightened(0.35)


func _resonating() -> bool:
	if not resonance_hint or state != State.LOST or player == null:
		return false
	if player.global_position.distance_to(global_position) > 320.0:
		return false
	var emitter := player.get_node_or_null("PingEmitter") as PingEmitter
	return emitter != null and EchoNotes.pitch_class(emitter.ping_tone_index) == EchoNotes.pitch_class(_expected_note())


func _draw() -> void:
	var shown := _display_color()
	if need == Need.PUSH and state == State.LOST:
		var nest_local := to_local(nest_position)
		var pulse := 0.5 + sin(_time * 2.0) * 0.5
		draw_circle(nest_local, nest_radius, Color(shown, 0.08 + 0.05 * pulse))
		draw_arc(nest_local, nest_radius, 0.0, TAU, 40, Color(shown, 0.4 + 0.2 * pulse), 2.0, true)
		for index in range(5):
			var angle := TAU * index / 5.0 + _time * 0.3
			draw_circle(nest_local + Vector2.RIGHT.rotated(angle) * nest_radius * 0.55, 5.0, Color(shown.darkened(0.3), 0.5))

	if _call_ring > 0.0:
		var ring_radius := body_radius * (1.3 + (1.0 - _call_ring) * 1.8)
		draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 48, Color(shown, 0.4 * _call_ring), 2.0, true)

	var shake := Vector2(sin(_time * 38.0) * 4.0 * _jolt, 0.0)
	if _dash_hit_reaction_remaining > 0.0:
		var hit_recovery := _dash_hit_reaction_remaining / DASH_HIT_REACTION_DURATION
		var wobble := sin(_time * 48.0) * hit_recovery * _dash_hit_strength * 8.0
		shake += _dash_hit_direction * wobble
		shake += _dash_hit_direction.orthogonal() * sin(_time * 37.0 + 0.8) * hit_recovery * _dash_hit_strength * 4.0
	if state == State.WAKING:
		shake.x += sin(_time * 30.0) * 1.2 * clampf(_shy_remaining / shy_silence, 0.0, 1.0)
	if anchored:
		# Lily pad under creatures that live on the water.
		draw_circle(Vector2(0, 6), _base_radius * 1.25, Color(0.25, 0.5, 0.3, 0.85))
		draw_arc(Vector2(0, 6), _base_radius * 1.25, 0.2, TAU - 0.3, 24, Color(0.4, 0.7, 0.45, 0.9), 2.0, true)
	if _resonating():
		shake += Vector2(sin(_time * 55.0), cos(_time * 47.0)) * 1.6
		draw_circle(Vector2.ZERO, body_radius + 10.0, Color(1, 1, 1, 0.08 + 0.05 * sin(_time * 12.0)))
	var bob := Vector2(0.0, sin(_time * 3.0) * 2.0) if state == State.FREED else Vector2.ZERO
	var visual_offset := shake + bob + Vector2(0.0, _droop * 4.0)
	if _patience_lunge_remaining > 0.0:
		var lunge_progress := 1.0 - _patience_lunge_remaining / PATIENCE_BREAK_LUNGE_DURATION
		visual_offset += _patience_lunge_direction * patience_break_lunge_distance * _patience_lunge_strength * sin(PI * lunge_progress)
	var forward_scale := 1.0
	var lateral_scale := 1.0
	var dash_visual_direction := dash_charge_direction if dash_charging else dash_direction
	var impact_recovery := _dash_hit_reaction_remaining / DASH_HIT_REACTION_DURATION
	var impact_squash := 0.14 * impact_recovery * _dash_hit_strength

	if dash_visual_enabled and dash_charging:
		var charge_compression := 0.25 + 0.75 * dash_charge
		forward_scale = 1.0 - 0.28 * charge_compression
		lateral_scale = forward_scale
	elif dash_visual_enabled and dash_active:
		var dash_phase := clampf(1.0 - dash_time_remaining / maxf(current_dash_duration, 0.001), 0.0, 1.0)
		var charge_intensity := 0.25 + 0.75 * dash_charge
		var compression := charge_intensity * (1.0 - _smooth_dash_fade(clampf(dash_phase / 0.48, 0.0, 1.0)))
		var stretch := charge_intensity * _smooth_dash_fade(clampf((dash_phase - 0.24) / 0.5, 0.0, 1.0))
		forward_scale = 1.0 - 0.48 * compression + 0.52 * stretch
		lateral_scale = 1.0 + 0.32 * compression - 0.30 * stretch

	if dash_visual_enabled:
		_draw_dash_trail(visual_offset, dash_visual_direction, forward_scale, lateral_scale)
		if dash_fully_charged:
			_draw_dash_ripples(visual_offset)
			_draw_dash_arrow(visual_offset)
		var body_transform := _dash_visual_transform(
			visual_offset,
			dash_visual_direction,
			forward_scale,
			lateral_scale
		)
		if impact_squash > 0.0:
			body_transform = body_transform * _dash_visual_transform(
				Vector2.ZERO,
				_dash_hit_direction,
				1.0 - impact_squash,
				1.0 + impact_squash * 0.7
			)
		draw_set_transform_matrix(body_transform)
	else:
		if impact_squash > 0.0:
			draw_set_transform_matrix(_dash_visual_transform(
				visual_offset,
				_dash_hit_direction,
				1.0 - impact_squash,
				1.0 + impact_squash * 0.7
			))
		else:
			draw_set_transform(visual_offset)

	super._draw()
	draw_set_transform(visual_offset)
	_draw_face()
	draw_set_transform(Vector2.ZERO)

	if group_mark > 0.01:
		var mark_color := Color(shown.lightened(0.3), group_mark)
		draw_arc(Vector2.ZERO, body_radius + 8.0, 0.0, TAU, 48, Color(mark_color, 0.3 * group_mark), 5.0, true)
		if group_window_ratio >= 0.0:
			# Time-window groups: the ring empties as the shared time runs out.
			draw_arc(Vector2.ZERO, body_radius + 8.0, -PI * 0.5, -PI * 0.5 + TAU * group_window_ratio, 48, Color(shown.lightened(0.35), 0.95), 3.0, true)
		else:
			draw_arc(Vector2.ZERO, body_radius + 8.0, 0.0, TAU, 48, mark_color, 2.0, true)

	if state == State.LOST:
		_draw_progress(shown)
	elif state == State.WAKING:
		_draw_interaction_pips(shown)
		var calm := 1.0 - clampf(_shy_remaining / shy_silence, 0.0, 1.0)
		_draw_meter(calm, shown.lightened(0.4))
		_draw_small_text("%.0f s" % ceilf(_shy_remaining), Vector2(0, -body_radius - 22.0), Color(1, 1, 1, 0.85))
	elif state == State.FREED and interaction_pip_total > 0:
		_draw_interaction_pips(shown)

	if _emote_time > 0.0:
		var alpha := minf(_emote_time / 0.3, 1.0)
		_draw_small_text(_emote, Vector2(body_radius + 3.0, -body_radius - 6.0), Color(1, 1, 1, alpha), 20)

	var show_name := (has_answered and not grey) or state == State.FREED or always_show_note_names
	if show_name:
		var text := EchoNotes.name_for(note)
		if need == Need.MELODY and state != State.FREED and not grey:
			var names: Array[String] = []
			for degree in melody:
				names.append(EchoNotes.name_for(degree))
			text = " · ".join(names)
		_draw_small_text(text, Vector2(0, body_radius + 20.0), _true_color.lightened(0.45) if state == State.FREED or not grey else Color(0.85, 0.86, 0.9))
	_draw_patience_bar()


func _draw_patience_bar() -> void:
	var ratio := 1.0
	if _patience_recovery_remaining > 0.0 and _patience_recovery_duration > 0.0:
		ratio = 1.0 - _patience_recovery_remaining / _patience_recovery_duration
	else:
		ratio = 1.0 - float(_patience_hit_count) / float(maxi(_patience_hit_limit, 1))
	ratio = clampf(ratio, 0.0, 1.0)
	var bar := Rect2(-15.0, body_radius + 31.0, 30.0, 4.0)
	draw_rect(bar, Color(0.04, 0.06, 0.08, 0.82))
	if ratio > 0.0:
		var patience_color := Color(1.0, 0.34, 0.32).lerp(Color(0.55, 0.92, 0.68), ratio)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), patience_color)
	draw_rect(bar, Color(0.78, 0.84, 0.88, 0.6), false, 1.0)


## Pips (counts) and rings (timers) so the player can always read what is happening.
func _draw_interaction_pips(shown: Color) -> void:
	var pip_total := interaction_pip_total
	var pip_done := interaction_pip_done
	if pip_total < 0:
		if group != null:
			pip_total = 1
			pip_done = 1 if group_mark > 0.01 or state == State.WAKING else 0
		else:
			match need:
				Need.NOTE, Need.GENTLE, Need.STIMULATED:
					pip_total = maxi(required_hits, 1)
					pip_done = hits
				Need.MELODY:
					pip_total = melody.size()
					pip_done = _melody_step
				Need.SHY:
					pip_total = 1
					pip_done = 1 if state == State.WAKING else 0
				_:
					pip_total = 1
					pip_done = 0
	if pip_total <= 0:
		return
	var spacing := 11.0
	var start := -spacing * (pip_total - 1) * 0.5
	for index in range(pip_total):
		var at := Vector2(start + spacing * index, -body_radius - 12.0)
		var pip_color := shown.lightened(0.4)
		if need == Need.MELODY and index < melody.size() and (not grey or index < pip_done):
			pip_color = EchoNotes.color_for(melody[index])
		if index < pip_done:
			draw_circle(at, 4.0, pip_color)
		else:
			draw_arc(at, 4.0, 0.0, TAU, 16, Color(pip_color, 0.6), 1.5, true)


func _draw_progress(shown: Color) -> void:
	_draw_interaction_pips(shown)
	if need == Need.STIMULATED and _stim_remaining > 0.0:
		_draw_meter(_stim_remaining / stim_window, shown.lightened(0.35))
		_draw_small_text("%.0f s" % ceilf(_stim_remaining), Vector2(0, -body_radius - 26.0), Color(1, 0.9, 0.6, 0.9))
	if need == Need.NERVOUS:
		if _warm:
			var pulse_n := 0.5 + 0.5 * sin(_time * 4.0)
			draw_arc(Vector2.ZERO, body_radius + 10.0 + pulse_n * 4.0, 0.0, TAU, 48, Color(_true_color.lightened(0.3), 0.6 + 0.3 * pulse_n), 3.0, true)
		else:
			if _calm > 0.0:
				_draw_meter(_calm, Color(0.6, 0.95, 0.7))
			if _tension > 0.02:
				draw_arc(Vector2.ZERO, body_radius + 16.0, -PI * 0.5, -PI * 0.5 + TAU * _tension, 48, Color(1.0, 0.3, 0.3, 0.85), 3.0, true)
	if need == Need.WARMTH:
		if _warm:
			# Warm now: a pulsing ring in its own colour = "call me".
			var pulse := 0.5 + 0.5 * sin(_time * 4.0)
			draw_arc(Vector2.ZERO, body_radius + 10.0 + pulse * 4.0, 0.0, TAU, 48, Color(_true_color.lightened(0.3), 0.6 + 0.3 * pulse), 3.0, true)
		elif _warmth > 0.0:
			_draw_meter(_warmth, Color(1.0, 0.8, 0.45))
			draw_arc(Vector2.ZERO, warmth_radius, 0.0, TAU, 48, Color(1.0, 0.6, 0.55, 0.12), 2.0, true)


func _draw_meter(ratio: float, color: Color) -> void:
	draw_arc(Vector2.ZERO, body_radius + 10.0, 0.0, TAU, 48, Color(1, 1, 1, 0.12), 3.0, true)
	if ratio > 0.0:
		draw_arc(Vector2.ZERO, body_radius + 10.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(ratio, 0.0, 1.0), 48, Color(color, 0.9), 3.0, true)


func _draw_small_text(text: String, center: Vector2, color: Color, font_size: int = 14) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := center + Vector2(-width * 0.5, font_size * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.04, 0.05, 0.07, 0.9 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_face() -> void:
	var eye_color := Color(0.06, 0.07, 0.09, 0.85)
	var spacing := body_radius * 0.32
	var eye_y := -body_radius * 0.12
	if _dash_hit_eye_remaining > 0.0:
		for side in [-1.0, 1.0]:
			var center := Vector2(side * spacing, eye_y)
			if _dash_hit_eyes_closed:
				draw_line(center - Vector2(3.8, 0.5), center + Vector2(3.8, 0.5), eye_color, 2.4, true)
			else:
				draw_circle(center, 3.6, eye_color)
				draw_circle(center + Vector2(0.9, -1.0), 1.1, Color(1.0, 1.0, 1.0, 0.85))
		return
	if _patience_recovery_remaining > 0.0:
		var anger := clampf(_patience_recovery_remaining / maxf(_patience_recovery_duration, 0.001), 0.0, 1.0)
		for side in [-1.0, 1.0]:
			var center := Vector2(side * spacing, eye_y)
			draw_circle(center + Vector2(0.0, 2.5), 2.8, eye_color)
			var brow_outer := center + Vector2(side * 4.2, -3.2 - anger * 2.8)
			var brow_inner := center + Vector2(-side * 3.8, -3.2 + anger * 1.2)
			draw_line(brow_outer, brow_inner, eye_color, 2.5, true)
		return
	if _angry_brow_fade_remaining > 0.0:
		var fade := _angry_brow_fade_remaining / ANGRY_BROW_FADE_DURATION
		for side in [-1.0, 1.0]:
			var center := Vector2(side * spacing, eye_y)
			var brow_outer := center + Vector2(side * 4.2, -3.2)
			var brow_inner := center + Vector2(-side * 3.8, -3.2)
			draw_line(brow_outer, brow_inner, Color(eye_color, fade), 2.5, true)
	if state == State.FREED:
		for side in [-1.0, 1.0]:
			draw_arc(Vector2(side * spacing, eye_y + 2.0), 3.6, PI * 1.1, PI * 1.9, 8, eye_color, 2.0, true)
		return
	if state == State.WAKING or _scared > 0.0 or _fleeing:
		for side in [-1.0, 1.0]:
			draw_circle(Vector2(side * spacing, eye_y), 3.4, eye_color)
			draw_circle(Vector2(side * spacing + 0.8, eye_y - 0.8), 1.0, Color(1, 1, 1, 0.8))
		return
	var closed := need == Need.SHY or (need == Need.WARMTH and not _warm) or (need == Need.NERVOUS and _tension > 0.3)
	for side in [-1.0, 1.0]:
		var center := Vector2(side * spacing, eye_y)
		if closed:
			draw_line(center - Vector2(3.5, 0), center + Vector2(3.5, 0), eye_color, 2.0, true)
		else:
			draw_circle(center + Vector2(0, 3.0), 2.6, eye_color)
func _dash_visual_transform(origin: Vector2, direction: Vector2, forward: float, lateral: float) -> Transform2D:
	var axis := direction.normalized()
	if axis == Vector2.ZERO:
		axis = Vector2.DOWN
	var side := axis.orthogonal()
	var basis_x := axis * axis.x * forward + side * side.x * lateral
	var basis_y := axis * axis.y * forward + side * side.y * lateral
	return Transform2D(basis_x, basis_y, origin)


func _draw_dash_trail(origin: Vector2, direction: Vector2, forward: float, lateral: float) -> void:
	if _dash_trail_intensity <= 0.001 or direction == Vector2.ZERO:
		return
	var axis := direction.normalized()
	var side := axis.orthogonal()
	for layer in range(4, 0, -1):
		var trail := PackedVector2Array()
		for index in range(POINT_COUNT):
			var angle := TAU * float(index) / float(POINT_COUNT)
			var irregularity := 1.0 + sin(angle * 3.0 + 0.4) * 0.035 + sin(angle * 5.0 - 1.0) * 0.018
			var relative := Vector2.RIGHT.rotated(angle) * body_radius * irregularity
			var point := origin
			point += axis * relative.dot(axis) * (forward + 0.23)
			point += side * relative.dot(side) * lateral
			point -= axis * float(layer) * 6.5
			trail.append(point)
		var alpha := (0.07 + float(4 - layer) * 0.035) * _dash_trail_intensity
		draw_colored_polygon(trail, Color(0.94, 0.98, 1.0, alpha))


func _draw_dash_ripples(origin: Vector2) -> void:
	for index in 2:
		var phase := fposmod(_time * 1.25 + float(index) * 0.5, 1.0)
		var radius := body_radius + 4.0 + phase * 15.0
		draw_arc(origin, radius, 0.0, TAU, 48, Color(0.9, 0.95, 1.0, (1.0 - phase) * 0.22), 1.4, true)


func _draw_dash_arrow(origin: Vector2) -> void:
	var direction := dash_charge_direction.normalized()
	if direction == Vector2.ZERO:
		return
	var side := direction.orthogonal()
	var anchor := origin + direction * (body_radius + 9.0)
	var tip := anchor + direction * 7.0
	var head := tip - direction * 5.5
	draw_line(anchor - direction * 5.0, tip, Color(0.12, 0.15, 0.18, 0.95), 4.0, true)
	draw_line(head + side * 4.0, tip, Color(0.12, 0.15, 0.18, 0.95), 4.0, true)
	draw_line(tip, head - side * 4.0, Color(0.12, 0.15, 0.18, 0.95), 4.0, true)
	draw_line(anchor - direction * 5.0, tip, Color(0.94, 0.98, 1.0, 0.98), 2.0, true)
	draw_line(head + side * 4.0, tip, Color(0.94, 0.98, 1.0, 0.98), 2.0, true)
	draw_line(tip, head - side * 4.0, Color(0.94, 0.98, 1.0, 0.98), 2.0, true)


func _smooth_dash_fade(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)
