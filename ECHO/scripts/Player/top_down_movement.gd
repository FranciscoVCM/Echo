class_name TopDownMovement
extends Resource
## Configuration resource that separates movement response from the player controller.

@export_category("Movement")
## Maximum speed in pixels per second.
@export_range(1.0, 1000.0, 1.0, "or_greater") var max_speed: float = 340.0
## Full acceleration after the launch ramp has built up.
@export_range(1.0, 5000.0, 1.0, "or_greater") var acceleration: float = 1850.0
## Acceleration available at rest, as a fraction of full acceleration.
@export_range(0.05, 1.0, 0.05) var acceleration_start_ratio: float = 0.3
## Shapes the slingshot ramp: higher values keep the initial pull gentle for longer.
@export_range(0.5, 4.0, 0.1) var acceleration_ramp_curve: float = 1.35
## How quickly velocity falls when the player releases the controls.
@export_range(1.0, 5000.0, 1.0, "or_greater") var deceleration: float = 850.0


func calculate_velocity(current_velocity: Vector2, direction: Vector2, delta: float) -> Vector2:
	var clamped_direction := direction.limit_length(1.0)
	var target_velocity := clamped_direction * max_speed
	var rate := deceleration
	if clamped_direction != Vector2.ZERO:
		var speed_progress := clampf(current_velocity.length() / maxf(max_speed, 1.0), 0.0, 1.0)
		var ramp := pow(speed_progress, acceleration_ramp_curve)
		rate = acceleration * lerpf(acceleration_start_ratio, 1.0, ramp)
	return current_velocity.move_toward(target_velocity, rate * delta)
