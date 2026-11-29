class_name TopDownMovement
extends Resource
## Configuration resource that separates movement response from the player controller.

@export_category("Movement")
## Maximum speed in pixels per second.
@export_range(1.0, 1000.0, 1.0, "or_greater") var max_speed: float = 340.0
## Base acceleration; its response grows with speed for a quick, slingshot-like run-up.
@export_range(1.0, 5000.0, 1.0, "or_greater") var acceleration: float = 1650.0
## Extra acceleration near top speed.
@export_range(1.0, 3.0, 0.05) var top_speed_acceleration_multiplier: float = 1.8
## Shapes the acceleration ramp; lower values build acceleration earlier.
@export_range(0.2, 2.0, 0.05) var acceleration_curve_exponent: float = 0.7
## How quickly velocity falls when the player releases the controls.
@export_range(1.0, 5000.0, 1.0, "or_greater") var deceleration: float = 900.0


func calculate_velocity(current_velocity: Vector2, direction: Vector2, delta: float) -> Vector2:
	# Move current velocity toward its target without changing it instantly.
	var clamped_direction := direction.limit_length(1.0)
	var target_velocity := clamped_direction * max_speed
	var rate := deceleration
	if clamped_direction != Vector2.ZERO:
		var speed_ratio := clampf(current_velocity.length() / maxf(max_speed, 1.0), 0.0, 1.0)
		var ramp := pow(speed_ratio, acceleration_curve_exponent)
		rate = acceleration * lerpf(1.0, top_speed_acceleration_multiplier, ramp)
		# Reverse input gets extra authority so the momentum remains responsive.
		if current_velocity.dot(clamped_direction) < 0.0:
			rate *= 1.25
	return current_velocity.move_toward(target_velocity, rate * delta)
