class_name NoteCrystal
extends Node2D
## A hovering crystal of one note (tone 0..7 = C4..C5) that circles a vassal.
## A player Ping carrying its exact tone lights it and tells the vassal; any other Ping
## only makes it shimmer. It never blocks movement or Pings.

const TEXTURE: Texture2D = preload("res://assets/images/crystal.png")
const TINT_SHADER: Shader = preload("res://resources/crystal_tint.gdshader")
const HEIGHT := 84.0

signal pinged(crystal: NoteCrystal, wave: PingWave)

var tone_index := 0
var lit := false
var color := Color.WHITE

var _flash := 0.0
var _error := 0.0
var _time := 0.0
var _sprite: Sprite2D
var _material: ShaderMaterial
var _voice: AudioStreamPlayer2D
var _fov_visible := true


func _ready() -> void:
	add_to_group("ping_blobs")
	color = color_for_tone(tone_index)
	_time = tone_index * 0.7
	_material = ShaderMaterial.new()
	_material.shader = TINT_SHADER
	_material.set_shader_parameter("tint", color)
	_sprite = Sprite2D.new()
	_sprite.texture = TEXTURE
	_sprite.material = _material
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var size_scale := HEIGHT / float(TEXTURE.get_height()) * (0.85 if tone_index == 7 else 1.0)
	_sprite.scale = Vector2.ONE * size_scale
	_sprite.offset = Vector2(0.0, -TEXTURE.get_height() * 0.5)
	add_child(_sprite)
	_voice = AudioStreamPlayer2D.new()
	_voice.stream = load(PingEmitter.NOTE_SAMPLE_PATHS[tone_index]) as AudioStream
	_voice.max_distance = 1600.0
	_voice.attenuation = 1.0
	add_child(_voice)
	_apply_look()


## Note colours, with the high C a touch lighter than the low one so the two reds differ.
static func color_for_tone(index: int) -> Color:
	var base := EchoNotes.color_for(index)
	return base.lightened(0.28) if index == 7 else base


func get_ping_collision_radius() -> float:
	return 30.0


func get_fov_test_position() -> Vector2:
	return global_position + Vector2(0.0, -HEIGHT * 0.4)


func receive_ping(_source: Vector2, _is_echo: bool) -> void:
	pass


func receive_ping_wave(wave: PingWave) -> void:
	if wave.get_origin_kind() != PingWave.Origin.PLAYER:
		return
	if tone_index in wave.get_tone_indices():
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


## A wrong crystal: a short dim shake.
func show_error() -> void:
	_error = 1.0


func set_fov_visible(is_in_view: bool) -> void:
	_fov_visible = is_in_view
	visible = is_in_view or lit or _flash > 0.05


func _process(delta: float) -> void:
	_time += delta
	_flash = move_toward(_flash, 0.0, delta * 1.4)
	_error = move_toward(_error, 0.0, delta * 1.8)
	var hover := sin(_time * 1.6) * 6.0
	var shake := sin(_time * 40.0) * 5.0 * _error
	_sprite.position = Vector2(shake, -18.0 + hover)
	_apply_look()
	visible = _fov_visible or lit or _flash > 0.05
	queue_redraw()


func _apply_look() -> void:
	if _material == null:
		return
	var brightness := 1.1 if lit else 0.78
	var sat := 1.0 if lit else 0.7
	_material.set_shader_parameter("saturation", lerpf(sat, 1.0, _flash) * (1.0 - 0.6 * _error))
	_material.set_shader_parameter("value", lerpf(brightness, 1.25, _flash))
	_material.set_shader_parameter("glow", maxf(_flash * 0.8, 0.25 if lit else 0.0))


func _draw() -> void:
	# A soft halo under the crystal, stronger when lit or ringing.
	var strength := maxf(0.35 if lit else 0.08, _flash)
	var center := Vector2(0.0, -HEIGHT * 0.45 - 18.0)
	draw_circle(center, 40.0 + 14.0 * _flash, Color(color, 0.10 * strength))
	draw_circle(center, 24.0 + 8.0 * _flash, Color(color, 0.16 * strength))
	if lit:
		# A small lit ring on the ground under the tip (flattened, seen from above).
		draw_set_transform(Vector2(0.0, -12.0), 0.0, Vector2(1.0, 0.4))
		draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 32, Color(color.lightened(0.3), 0.6), 2.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
