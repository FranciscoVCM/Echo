class_name VassalM
extends VassalBody
## M - Forest of Touch. In its big chamber a hidden presence sends slow shockwaves of random colours.
## The rings stop player Pings and throw the player back. A matching Ping shatters the ring.
## Touching the hidden presence reveals M, thorns out, and she rolls away.
## Come close calmly (walking in and stopping works; holding Shift helps), stay beside her until she warms up,
## and then it will accept a soft touch: a gentle, short Ping.

enum Phase { WAVES, APPROACH, WARM, SOFT }

const WAVE_TONES := 7  ## Any of the seven colours (C D E F G A B), picked at random.
const WAVE_SPEED := 110.0
const WAVE_RANGE := 1500.0  ## Covers the whole chamber.
const CHAMBER_REVEAL_RADIUS := 1050.0
const KNOCKBACK_SPEED := 1700.0  ## A hit throws you roughly 1000 px away, to the edge of the chamber.
const KNOCKBACK_TIME := 1.2
const FIRST_WAVE_DELAY := 1.0
const GAP_AFTER_PARRY := 0.9
const GAP_AFTER_HIT := 2.6
const CONTACT_DISTANCE := 112.0
const MAGENTA := Color(0.95, 0.22, 0.66)
const TENSION_RADIUS := 420.0
const CALM_SPEED := 140.0
## Tension per second while moving at full walking speed near M. A straight walk in from
## the edge of her space (~0.8 s) bristles her without making her roll away, so stopping
## next to her is enough; Shift-walking causes no tension at all.
const TENSION_GAIN := 0.95
const TENSION_DECAY := 0.7
const CLOSE := 145.0
const WARM_TIME := 2.5
const WAVE_CONTACT := preload("res://scripts/Entities/Echos/Vassals/VassalM/m_wave_contact.gd")

var world: Node
var anchors: Array[Vector2] = []
var phase := Phase.WAVES
var tension := 0.0
var warmth := 0.0
var _rolling_to := Vector2.INF
var _chamber_revealed := false
var _chamber_revealing := false
var _player_emitter: PingEmitter
var _selected_tone := -1
var _wave_radius := 0.0
var _wave_delay := FIRST_WAVE_DELAY
var wave_tone := 0  ## Scale degree (colour) of the wave in flight.
var _last_wave_tone := -1
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	base_color = MAGENTA
	radius = 95.0
	awake = false
	glow = 0.1
	concealed = true  # no letter or face until you touch it
	letter = ""
	always_visible = true  # its wave must be visible from across the chamber
	extra_draw = _draw_thorns
	# Resolve contact before PingWave advances and notifies receivers this tick.
	process_physics_priority = -1
	_rng.randomize()


func _ready() -> void:
	super._ready()
	mode_completed.connect(_on_mode_completed)
	pinged.connect(_on_pinged)
	if is_instance_valid(EchoBlob.player):
		_player_emitter = EchoBlob.player.get_node_or_null("PingEmitter") as PingEmitter
		if _player_emitter != null:
			_selected_tone = _player_emitter.ping_tone_index
			_player_emitter.ping_tone_changed.connect(_on_player_tone_changed)


func wake() -> void:
	if awake or completed:
		return
	awake = true



func _physics_process(delta: float) -> void:
	if completed and concealed:  # a saved, already freed M shows herself
		concealed = false
		letter = "M"
		always_visible = false
	var player_node := EchoBlob.player as PlayerController
	if not awake or completed or not is_instance_valid(player_node):
		return
	if _rolling_to != Vector2.INF:
		var offset := _rolling_to - global_position
		if offset.length() < 8.0:
			_rolling_to = Vector2.INF
		else:
			velocity = offset.normalized() * 260.0
			slide()
		return
	var distance := player_node.global_position.distance_to(global_position)
	if phase == Phase.WAVES:
		if not _chamber_revealed:
			if distance <= CHAMBER_REVEAL_RADIUS and not CameraReveal.running:
				_reveal_chamber(player_node)
			return
		if not _chamber_revealing:
			_update_shockwave(player_node, distance, delta)
		return
	var speed := player_node.velocity.length()
	if phase != Phase.SOFT:
		if distance < TENSION_RADIUS and speed > CALM_SPEED:
			var hurry := clampf((speed - CALM_SPEED) / 200.0, 0.0, 1.6)
			tension = minf(tension + delta * TENSION_GAIN * hurry, 1.0)
		else:
			tension = maxf(tension - delta * TENSION_DECAY, 0.0)
		if tension >= 1.0:
			_roll_away()
			return
		if distance < CLOSE and tension < 0.5:
			phase = Phase.WARM
			warmth = minf(warmth + delta / WARM_TIME, 1.0)
			glow = 0.1 + warmth * 0.4
			if warmth >= 1.0:
				phase = Phase.SOFT
				start_soft()
		elif distance >= CLOSE:
			warmth = maxf(warmth - delta / (WARM_TIME * 2.5), 0.0)


## True while M's wave game is on and `at` is inside its chamber (the game widens the player's sight there).
func is_wave_arena_active(at: Vector2) -> bool:
	return awake and not completed and phase == Phase.WAVES and at.distance_to(global_position) <= WAVE_RANGE


func _reveal_chamber(player_node: PlayerController) -> void:
	_chamber_revealed = true
	_chamber_revealing = true
	await CameraReveal.play(self, player_node, global_position, 0.6)
	_chamber_revealing = false


func _on_player_tone_changed(tone_index: int, _note_name: String, _frequency: float) -> void:
	var changed := tone_index != _selected_tone
	_selected_tone = tone_index
	if changed and _chamber_revealed and not _chamber_revealing and is_wave_arena_active(_player_emitter.global_position):
		_player_emitter.ping_cooldown_remaining = 0.0


func _roll_away() -> void:
	tension = 0.0
	warmth *= 0.3
	phase = Phase.APPROACH
	_jolt = 1.0
	var player_position := EchoBlob.player.global_position
	var best := global_position
	for anchor in anchors:
		if anchor.distance_to(player_position) > best.distance_to(player_position):
			best = anchor
	_rolling_to = best


func _update_shockwave(player_node: PlayerController, distance: float, delta: float) -> void:
	if distance > WAVE_RANGE:
		_clear_shockwave(FIRST_WAVE_DELAY)
		return
	if distance <= CONTACT_DISTANCE:
		_reveal()
		return
	if _wave_radius == 0.0:
		_wave_delay -= delta
		if _wave_delay <= 0.0:
			_start_wave()
		return

	var previous_radius := _wave_radius
	_wave_radius += WAVE_SPEED * delta
	if _resolve_ping_contacts(previous_radius, delta):
		return
	if distance + 18.0 >= previous_radius and distance - 18.0 <= _wave_radius:
		_hit_player(player_node)
	elif _wave_radius >= WAVE_RANGE:
		_clear_shockwave(0.6)


func _resolve_ping_contacts(previous_radius: float, delta: float) -> bool:
	var contacts: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("active_ping_waves"):
		var wave := node as PingWave
		if wave.get_origin_kind() != PingWave.Origin.PLAYER or not wave.is_propagating():
			continue
		var separation := global_position.distance_to(wave.global_position)
		var ping_radius := wave.travel_radius()
		var next_ping_radius := wave.travel_radius_after(delta)
		var time := _contact_fraction(separation, previous_radius, ping_radius, next_ping_radius)
		if time <= 1.0:
			contacts.append({"time": time, "wave": wave, "radius": lerpf(ping_radius, next_ping_radius, time)})
	# An earlier block still counts if another Ping parries the ring in the same tick.
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	for contact in contacts:
		var wave: PingWave = contact["wave"]
		var ping_radius: float = contact["radius"]
		var ring_radius := lerpf(previous_radius, _wave_radius, contact["time"])
		wave.stop_at_radius(ping_radius)
		var matched := wave.carries_pitch_class(wave_tone)
		_play_wave_contact(wave.global_position, ping_radius, ring_radius, matched)
		if matched:
			_clear_shockwave(GAP_AFTER_PARRY)
			_flash = 0.75
			return true
	return false


## Find the first ring contact within the tick, including when one circle surrounds the other.
func _contact_fraction(separation: float, ring_radius: float, ping_radius: float, next_ping_radius: float) -> float:
	var outside := separation - ring_radius - ping_radius
	var inside_ring := ring_radius - separation - ping_radius
	var inside_ping := ping_radius - separation - ring_radius
	var gap := maxf(outside, maxf(inside_ring, inside_ping))
	if gap <= 0.0:
		return 0.0
	var ping_step := next_ping_radius - ping_radius
	var ring_step := _wave_radius - ring_radius
	var closing := ring_step + ping_step
	if gap == inside_ring:
		closing = ping_step - ring_step
	elif gap == inside_ping:
		closing = ring_step - ping_step
	return gap / closing if closing > 0.0 else INF


func _play_wave_contact(ping_center: Vector2, ping_radius: float, ring_radius: float, matched: bool) -> void:
	var layer := get_tree().get_first_node_in_group("ping_wave_layer")
	var effect := WAVE_CONTACT.new()
	(layer if layer != null else get_tree().current_scene).add_child(effect)
	effect.global_position = global_position
	effect.play(ping_center, ping_radius, ring_radius, wave_tone, matched)


func _start_wave() -> void:
	_start_wave_tone()
	_wave_radius = radius
	base_color = EchoNotes.color_for(wave_tone)
	grey_until_freed = false
	sing(wave_tone, 0.0)


func _start_wave_tone() -> void:
	wave_tone = _rng.randi_range(0, WAVE_TONES - 1)
	if wave_tone == _last_wave_tone:
		wave_tone = (wave_tone + 1 + _rng.randi_range(0, WAVE_TONES - 2)) % WAVE_TONES
	_last_wave_tone = wave_tone


## The wave throws the player far back, to the edge of the chamber.
func _hit_player(player_node: PlayerController) -> void:
	var away := player_node.global_position - global_position
	if away == Vector2.ZERO:
		away = Vector2.LEFT
	player_node.apply_pushback(away, KNOCKBACK_SPEED, KNOCKBACK_TIME)
	_flash = 1.0
	_jolt = 1.0
	_clear_shockwave(GAP_AFTER_HIT)


## Touching the presence reveals M and starts the calm approach.
func _reveal() -> void:
	_clear_shockwave(0.0)
	concealed = false
	letter = "M"
	always_visible = false
	base_color = MAGENTA
	grey_until_freed = true
	_flash = 1.0
	EchoMarker.spawn(global_position, MAGENTA, 140.0, get_tree(), true)
	_roll_away()


func _clear_shockwave(delay: float) -> void:
	_wave_radius = 0.0
	_wave_delay = delay


func _on_pinged(wave: PingWave) -> void:
	if not awake or completed:
		return
	var strong := wave.get_charge() > soft_max_charge
	if phase == Phase.SOFT and strong:
		mode = Mode.IDLE
		phase = Phase.WARM
		warmth = 0.5
		tension = 0.6
	elif phase != Phase.SOFT and strong and wave.global_position.distance_to(global_position) < 500.0:
		tension = minf(tension + 0.45, 1.0)


func _on_mode_completed(_mode: int) -> void:
	completed = true
	glow = 1.0
	world.on_vassal_completed("M")


func _draw_thorns(_body: VassalBody) -> void:
	if completed:
		return
	if phase == Phase.WAVES:
		if _wave_radius > 0.0:
			draw_arc(Vector2.ZERO, _wave_radius, 0.0, TAU, 128, Color(base_color, 0.18), 34.0, true)
			draw_arc(Vector2.ZERO, _wave_radius, 0.0, TAU, 128, Color(base_color, 0.9), 11.0, true)
		return
	var curl := 1.0 if phase != Phase.SOFT else 0.25
	var length := (10.0 + 26.0 * tension) * curl
	var thorn_color := Color(0.25, 0.1, 0.2, 0.95)
	for index in range(18):
		var angle := TAU * index / 18.0 + sin(_time * 0.7) * 0.05
		var base := Vector2.RIGHT.rotated(angle) * radius * 0.92
		var tip := Vector2.RIGHT.rotated(angle) * (radius + length)
		var side := Vector2.RIGHT.rotated(angle + PI * 0.5) * 6.0
		draw_colored_polygon(PackedVector2Array([base + side, tip, base - side]), thorn_color)
	if warmth > 0.0:
		draw_arc(Vector2.ZERO, radius + 18.0, -PI * 0.5, -PI * 0.5 + TAU * warmth, 64, Color(1.0, 0.6, 0.75, 0.9), 4.0, true)
	if phase == Phase.APPROACH and tension > 0.05:
		draw_arc(Vector2.ZERO, radius + 26.0, -PI * 0.5, -PI * 0.5 + TAU * tension, 64, Color(1.0, 0.3, 0.3, 0.7), 3.0, true)
