extends Node2D
## Brief contact feedback in the ping layer, above the chamber fog.

const PARRY_DURATION := 0.7
## The parry slash spans the chamber (playtest: the old chord line was too small to read).
const PARRY_LENGTH := 2100.0
const PARRY_GROW_TIME := 0.12
const BLOCK_DURATION := 0.18
const RING_GLOW_DEPTH := 14.0
const FRAGMENTS := 20
const BLOCK_SOUND := preload("res://assets/audio/sfx/dash_swipe.wav")

var _ring_radius := 0.0
var _ring_color := Color.WHITE
var _chord_midpoint := Vector2.ZERO
var _chord_end := Vector2.ZERO
var _matched := false
var _elapsed := 0.0
var _duration := PARRY_DURATION


func play(ping_center: Vector2, ping_radius: float, ring_radius: float, tone: int, matched: bool) -> void:
	_ring_radius = ring_radius
	_ring_color = EchoNotes.color_for(tone)
	_matched = matched
	_duration = PARRY_DURATION if matched else BLOCK_DURATION

	var offset := to_local(ping_center)
	var separation := maxf(offset.length(), 0.001)
	var axis := offset.normalized() if offset != Vector2.ZERO else Vector2.RIGHT
	# At first contact the mathematical chord is a point. Use the overlapping glow
	# to give the flash length while keeping its ends on M's ring.
	var glow_inset := minf(RING_GLOW_DEPTH, minf(separation, ring_radius) * 0.5)
	var visual_radius := clampf(ping_radius, absf(separation - ring_radius) + glow_inset,
		separation + ring_radius - glow_inset)
	var projection := (ring_radius * ring_radius - visual_radius * visual_radius + separation * separation) / (2.0 * separation)
	_chord_midpoint = axis * projection
	_chord_end = axis.orthogonal() * sqrt(maxf(ring_radius * ring_radius - projection * projection, 0.0))

	var voice := AudioStreamPlayer2D.new()
	voice.position = _chord_midpoint
	voice.max_distance = 1100.0
	voice.volume_db = -5.0 if matched else -12.0
	voice.pitch_scale = 2.3 if matched else 0.65
	voice.stream = EchoNotes.voice_stream(tone) if matched else BLOCK_SOUND
	add_child(voice)
	voice.play()
	create_tween().tween_property(voice, "volume_db", -45.0, _duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var progress := clampf(_elapsed / _duration, 0.0, 1.0)
	var fade := 1.0 - progress
	if not _matched:
		draw_circle(_chord_midpoint, 4.0 + 8.0 * progress, Color(0.8, 0.78, 0.75, fade * 0.4), true, -1.0, true)
		return

	var segment_angle := TAU / FRAGMENTS
	for index in range(FRAGMENTS):
		var start := index * segment_angle + (0.03 + 0.1 * progress)
		var end := (index + 1) * segment_angle - (0.03 + 0.1 * progress)
		var drift := 15.0 + float(index % 4) * 9.0
		draw_arc(Vector2.ZERO, _ring_radius + drift * progress, start, end, 8,
			Color(_ring_color, fade * 0.8), 6.0 * fade + 1.0, true)

	# A long white slash through the contact point, tangent to M's ring: it shoots out
	# to both sides of the chamber, then thins and fades.
	var tangent := _chord_end.normalized() if _chord_end.length() > 0.01 else _chord_midpoint.normalized().orthogonal()
	var grow := clampf(_elapsed / PARRY_GROW_TIME, 0.0, 1.0)
	var half := PARRY_LENGTH * 0.5 * (1.0 - pow(1.0 - grow, 3.0))
	var from := _chord_midpoint - tangent * half
	var to := _chord_midpoint + tangent * half
	var thin := fade * fade
	draw_line(from, to, Color(_ring_color.lightened(0.5), thin * 0.28), 46.0 * fade + 6.0, true)
	draw_line(from, to, Color(Color.WHITE, thin * 0.55), 18.0 * fade + 3.0, true)
	draw_line(from, to, Color(Color.WHITE, fade), 6.0 * fade + 1.5, true)
	draw_circle(_chord_midpoint, 26.0 * fade + 4.0, Color(Color.WHITE, thin * 0.8), true, -1.0, true)
