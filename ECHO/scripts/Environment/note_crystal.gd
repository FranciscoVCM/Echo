class_name NoteCrystal
extends Node2D
## A hovering crystal of one note (C D E F G A B; both Cs count as C) that circles a vassal.
## A player Ping carrying its note lights it and tells the vassal; any other Ping only makes
## it shimmer. It never blocks movement or Pings.

const TEXTURE: Texture2D = preload("res://assets/images/crystal.png")
const NOTE_COLORS: Array[Color] = [
	Color("#bb4545"), Color("#fa7d26"), Color("#d5ae1d"), Color("#77fa7f"),
	Color("#72bae6"), Color("#3b5efa"), Color("#ca44f3"),
]
const HEIGHT := 84.0
const TIP_OFFSET_X := 22.0

signal pinged(crystal: NoteCrystal, wave: PingWave)

var tone_index := 0
var lit := false
var arena_visible := false
var color := Color.WHITE

var _flash := 0.0
var _error := 0.0
var _time := 0.0
var _sprite: Sprite2D
var _voice: AudioStreamPlayer2D
var _fov_visible := true


func _ready() -> void:
	add_to_group("ping_blobs")
	color = color_for_tone(tone_index)
	_time = tone_index * 0.7
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.hframes = EchoNotes.NOTE_COUNT
	_sprite.frame = EchoNotes.pitch_class(tone_index)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var size_scale := HEIGHT / float(TEXTURE.get_height())
	_sprite.scale = Vector2.ONE * size_scale
	_sprite.offset = Vector2(TIP_OFFSET_X, -TEXTURE.get_height() * 0.5)
	add_child(_sprite)
	_voice = AudioStreamPlayer2D.new()
	_voice.stream = load(PingEmitter.NOTE_SAMPLE_PATHS[tone_index]) as AudioStream
	_voice.max_distance = 1600.0
	_voice.attenuation = 1.0
	add_child(_voice)
	_apply_look()


static func color_for_tone(index: int) -> Color:
	return NOTE_COLORS[EchoNotes.pitch_class(index)]


func get_ping_collision_radius() -> float:
	return 30.0


func get_fov_test_position() -> Vector2:
	return global_position + Vector2(0.0, -HEIGHT * 0.4)


func receive_ping(_source: Vector2, _is_echo: bool) -> void:
	pass


func receive_ping_wave(wave: PingWave) -> void:
	if wave.get_origin_kind() != PingWave.Origin.PLAYER:
		return
	if wave.carries_pitch_class(tone_index):
		pinged.emit(self, wave)
	else:
		_flash = maxf(_flash, 0.25)


## Rings the crystal: its note (the same sample as the player's Ping) and a bright flash.
func ring(volume_db: float = -6.0) -> void:
	_flash = 1.0
	_voice.volume_db = volume_db
	_voice.play()


func set_lit(value: bool) -> void:
	lit = value
	_apply_look()


## A wrong note / order: a red flash and a shake.
func show_error() -> void:
	_error = 1.0


func set_fov_visible(is_in_view: bool) -> void:
	_fov_visible = is_in_view
	visible = arena_visible or is_in_view or lit or _flash > 0.05


func _process(delta: float) -> void:
	_time += delta
	_flash = move_toward(_flash, 0.0, delta * 1.4)
	_error = move_toward(_error, 0.0, delta * 1.8)
	var hover := sin(_time * 1.6) * 6.0
	var shake := sin(_time * 40.0) * 5.0 * _error
	_sprite.position = Vector2(shake, -18.0 + hover)
	_apply_look()
	visible = arena_visible or _fov_visible or lit or _flash > 0.05


func _apply_look() -> void:
	if _sprite == null:
		return
	var brightness := lerpf(1.05 if lit else 0.72, 1.22, _flash)
	_sprite.modulate = Color(brightness, brightness, brightness).lerp(Color(1.25, 0.45, 0.45), _error)
