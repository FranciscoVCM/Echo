class_name DashMechanics
extends RefCounted
## Shared charge curves and step resolution for player and creature dashes.


static func charge_ratio(elapsed: float, maximum_time: float) -> float:
	return clampf(elapsed / maxf(maximum_time, 0.001), 0.0, 1.0)


static func speed_for_charge(minimum_speed: float, maximum_speed: float, charge: float) -> float:
	return lerpf(minimum_speed, maximum_speed, clampf(charge, 0.0, 1.0))


static func duration_for_charge(minimum_duration: float, maximum_duration: float, charge: float) -> float:
	return lerpf(minimum_duration, maximum_duration, clampf(charge, 0.0, 1.0))


static func cooldown_for_charge(cooldown: float, minimum_ratio: float, charge: float) -> float:
	return cooldown * lerpf(minimum_ratio, 1.0, clampf(charge, 0.0, 1.0))


static func set_dash_velocity(body: CharacterBody2D, direction: Vector2, speed: float) -> void:
	body.velocity = direction.normalized() * speed


static func time_after_step(time_remaining: float, delta: float) -> float:
	return maxf(time_remaining - delta, 0.0)


static func should_end_after_step(body: CharacterBody2D, time_remaining: float) -> bool:
	return body.get_slide_collision_count() > 0 or time_remaining <= 0.0


static func recovery_velocity(velocity: Vector2, hit_wall: bool, impact_recovery: float, natural_recovery: float) -> Vector2:
	return velocity * (impact_recovery if hit_wall else natural_recovery)
