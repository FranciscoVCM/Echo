@tool
class_name AirCurrentZone
extends Area2D
## A band of strong current (wind / water flow). It pushes the player along `direction`
## faster than they can walk, so going against it needs a sufficiently charged DASH. Going with it is easy, so
## it can never trap anyone. Pings and vision pass through.

const DASH_BARRIER_LAYER := 6
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var dash_barrier: StaticBody2D = $DashBarrier
@onready var barrier_collision: CollisionShape2D = $DashBarrier/CollisionShape2D

@export var size := Vector2(220, 140):  ## x: across the passage, y: thickness to cross
	set(value):
		size = value
		update_shapes()
		queue_redraw()
#@export var direction := Vector2.UP   ## where it pushes
@export var strength := 360.0
@export var bidirectional := false:   ## Pushes away from the middle on either side.
	set(value):
		bidirectional = value
		queue_redraw()
@export_range(0.0, 1.0, 0.05) var minimum_dash_charge_to_pass := 0.0  ## Dash charge required to ignore this current.
@export_range(1.0, 2.0, 0.05) var undercharged_dash_resistance := 1.25

var _time := 0.0
var direction: Vector2:
	get: return Vector2.UP.rotated(global_rotation)

func _ready() -> void:
	z_index = -1  # above the CMYK pass (added after it), below the creatures
	#rotation = direction.angle() + PI * 0.5  # local -y points along the push
	update_shapes()
	add_dash_barrier()
	if not Engine.is_editor_hint():
		add_to_group("currents")

func update_shapes() -> void:
	var zone_shape := collision_shape.shape if collision_shape else null
	if zone_shape:
		zone_shape.size = size

	var barrier_shape := barrier_collision.shape if barrier_collision else null
	if barrier_shape:
		barrier_shape.a = Vector2(-size.x * 0.5, 0.0)
		barrier_shape.b = Vector2(size.x * 0.5, 0.0)

func contains(point: Vector2) -> bool:
	var local := to_local(point)
	return absf(local.x) <= size.x * 0.5 and absf(local.y) <= size.y * 0.5


## Blocks movement through the middle of a charge-gated passage, including post-dash glide.
func add_dash_barrier_lt() -> void:
	var barrier := StaticBody2D.new()
	barrier.collision_layer = 0
	barrier.set_collision_layer_value(DASH_BARRIER_LAYER, true)
	barrier.collision_mask = 0
	var segment := SegmentShape2D.new()
	segment.a = Vector2(-size.x * 0.5, 0.0)
	segment.b = Vector2(size.x * 0.5, 0.0)
	var collision := CollisionShape2D.new()
	collision.shape = segment
	barrier.add_child(collision)
	add_child(barrier)


func add_dash_barrier() -> void:
	dash_barrier.collision_layer = 0
	dash_barrier.set_collision_layer_value(DASH_BARRIER_LAYER, true)
	dash_barrier.collision_mask = 0

	var segment := SegmentShape2D.new()
	segment.a = Vector2(-size.x * 0.5, 0.0)
	segment.b = Vector2(size.x * 0.5, 0.0)

	barrier_collision.shape = segment

## Applies the current to the player. Only a sufficiently charged dash passes through.
func push(player: PlayerController, delta: float) -> void:
	push_body(player, player.dash_active, delta, player.dash_charge)


## Reuses the same current behavior for other CharacterBody2D creatures.
func push_body(body: CharacterBody2D, is_dashing: bool, delta: float, dash_charge: float = 0.0) -> void:
	if not contains(body.global_position):
		return
	if is_dashing:
		if dash_charge >= minimum_dash_charge_to_pass:
			return
		if not bidirectional and body is PlayerController:
			var player := body as PlayerController
			var block_direction := -player.dash_direction.normalized()
			var block_speed := maxf(strength, player.current_dash_speed * undercharged_dash_resistance)
			body.move_and_collide(block_direction * block_speed * delta)
			return
	var push_direction = direction
	if bidirectional:
		var signed_side := (body.global_position - global_position).dot(push_direction)
		if is_zero_approx(signed_side):
			var travel_direction := body.velocity.dot(push_direction)
			signed_side = -signf(travel_direction) if not is_zero_approx(travel_direction) else 1.0
		push_direction *= signf(signed_side)
	body.move_and_collide(push_direction * strength * delta)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var half := size * 0.5
	draw_rect(Rect2(-half, size), Color(0.55, 0.75, 1.0, 0.12))
	# Streaks flowing along -y (the push direction in local space).
	for index in range(12):
		var lane := -half.x + size.x * (index + 0.5) / 12.0
		var offset := fposmod(_time * 260.0 + index * 37.0, size.y + 40.0)
		var y := half.y - offset
		var flow_sign := -1.0 if not bidirectional or index % 2 == 0 else 1.0
		var start := Vector2(lane + sin(_time * 3.0 + index) * 4.0, clampf(y - flow_sign * 22.0, -half.y, half.y))
		var finish := Vector2(lane, clampf(y, -half.y, half.y))
		draw_line(start, finish, Color(0.85, 0.92, 1.0, 0.45), 2.0, true)
	for side in [-1.0, 1.0]:
		draw_line(Vector2(-half.x, side * half.y), Vector2(half.x, side * half.y), Color(0.8, 0.9, 1.0, 0.2), 1.5, true)
	# Chevrons show the active flow direction(s).
	for index in range(3):
		var at := Vector2((index - 1) * size.x * 0.3, fposmod(_time * 60.0, 30.0) - 15.0)
		if bidirectional:
			_draw_chevron(at + Vector2(-8.0, 0.0), true)
			_draw_chevron(at + Vector2(8.0, 0.0), false)
		else:
			_draw_chevron(at, true)


func _draw_chevron(at: Vector2, toward_negative_y: bool) -> void:
	var points: PackedVector2Array
	if toward_negative_y:
		points = PackedVector2Array([at + Vector2(-10.0, 6.0), at + Vector2(0.0, -4.0), at + Vector2(10.0, 6.0)])
	else:
		points = PackedVector2Array([at + Vector2(-10.0, -6.0), at + Vector2(0.0, 4.0), at + Vector2(10.0, -6.0)])
	draw_polyline(points, Color(1, 1, 1, 0.35), 2.0, true)
