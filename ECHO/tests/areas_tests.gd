extends Node
## Campaign area geometry, saved encounter specs and live interaction checks.

const WORLD_SCENE := preload("res://scenes/world/game_world.tscn")
const AREA_NAMES := ["vista", "som", "tato"]
# Region floor union minus rock/ridge holes and pools, in square pixels before the expansion.
const OLD_WALKABLE_AREA := {"vista": 3366663, "som": 3910349, "tato": 5127906}
const REQUIRED_PATTERNS := {
	"vista": ["ping_guidance"], "som": ["same_wave_angle", "ping_contrast"], "tato": ["show_me", "push_pad"],
}
const CLEARING_SPACE := [
	Vector2(-3500, 1250), Vector2(3500, 1250), Vector2(3500, 10000), Vector2(-3500, 10000),
]

var checks := 0
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var geometry := WorldGeometry.new()
	add_child(geometry)
	geometry.build(WorldLayout.regions())
	check(geometry.outer_loops.size() == 1, "the world has a single connected walkable floor")
	_test_hub(geometry)
	for area in AREA_NAMES:
		_test_area(geometry, area)
	_test_specs(geometry)
	geometry.queue_free()
	await _test_live_interactions()
	print("\n%d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok  " + message)
	else:
		failures += 1
		printerr("  !!  " + message)


func _test_hub(geometry: WorldGeometry) -> void:
	var hub := geometry.region_data("hub")
	var mouth: Vector2 = hub["markers"]["south_mouth"]
	check(mouth == Vector2(0, 1150) and geometry.is_walkable(mouth, 100), "Spring has a corridor-width south mouth at (0, 1150)")
	var approaches_clear := true
	for direction in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		approaches_clear = approaches_clear and geometry.has_line_of_sight(
			GameWorld.K_REST, GameWorld.K_REST + direction * 500.0
		)
	check(hub["ridges"].is_empty() and not hub["markers"].has("sanctum_gate") and approaches_clear,
		"Spring has no ring and K is approachable from all four sides")
	for marker in hub["markers"]:
		check(geometry.is_walkable(hub["markers"][marker], 25), "hub/%s is walkable" % marker)


func _test_area(geometry: WorldGeometry, area: String) -> void:
	var region := geometry.region_data(area)
	var local_geometry := WorldGeometry.new()
	add_child(local_geometry)
	local_geometry.build([region])
	var walkable_area := 0.0
	for polygon in local_geometry.outer_loops:
		walkable_area += absf(WorldGeometry.signed_area(polygon))
	for polygon in local_geometry.hole_loops + local_geometry.pool_polygons:
		walkable_area -= absf(WorldGeometry.signed_area(polygon))
	var growth := walkable_area / float(OLD_WALKABLE_AREA[area])
	check(growth >= 1.6, "%s expanded to %.2fx its previous walkable area (%d px²)" % [area, growth, roundi(walkable_area)])
	check(local_geometry.outer_loops.size() == 1, "%s has no disconnected floor" % area)
	var clear_of_tutorial := true
	for polygon in local_geometry.outer_loops:
		clear_of_tutorial = clear_of_tutorial and Geometry2D.intersect_polygons(polygon, PackedVector2Array(CLEARING_SPACE)).is_empty()
	check(clear_of_tutorial, "%s stays out of the Clearing contract" % area)
	local_geometry.queue_free()

	for marker in region["markers"]:
		check(geometry.is_walkable(region["markers"][marker], 25), "%s/%s is walkable" % [area, marker])
	var actor_positions: Array[Vector2] = []
	var left := 0
	var right := 0
	for site in region["sites"]:
		var at: Vector2 = site[0]
		check(geometry.is_walkable(at, 30), "%s site %s is walkable" % [area, at])
		actor_positions.append(at)
		# Compare the two sides as seen when walking from the Spring toward the vassal.
		var side := (region["markers"]["vassal"] as Vector2).cross(at)
		if side < 0:
			left += 1
		elif side > 0:
			right += 1
	check(left > 0 and right > 0 and abs(left - right) <= max(left, right) * 0.2,
		"%s has balanced PCG sites (%d left, %d right)" % [area, left, right])
	for spec in SetPieces.for_area(area):
		for blob in spec["blobs"]:
			var at := _point(blob["pos"])
			actor_positions.append(at)
			var on_a_lake := bool(blob.get("anchored", false)) and geometry.is_in_water(at)
			check(geometry.is_walkable(at, 25) or on_a_lake, "%s is still on its floor or lake" % blob["id"])
	var chamber := PackedVector2Array()
	for room in region["rooms"]:
		var polygon := WorldGeometry.noisy_ellipse(room[0], room[1], room[2], room[3], room[4])
		var populated := false
		for at in actor_positions:
			if Geometry2D.is_point_in_polygon(at, polygon):
				populated = true
				break
		if Geometry2D.is_point_in_polygon(region["markers"]["vassal"], polygon):
			chamber = polygon
			check(not populated, "%s vassal chamber has no small blobs" % area)
		else:
			check(populated, "%s room at %s has a site or set piece" % [area, room[0]])
	if not chamber.is_empty():
		var extent := Rect2(chamber[0], Vector2.ZERO)
		for point in chamber:
			extent = extent.expand(point)
		check(minf(extent.size.x, extent.size.y) >= 1800.0,
			"%s vassal chamber is at least 1800 px across both axes (%s)" % [area, extent.size])
	else:
		check(false, "%s has a vassal chamber" % area)


func _test_specs(geometry: WorldGeometry) -> void:
	for seed_value in [1, 77, 2024, 31337, 9]:
		for area in AREA_NAMES:
			var generator := EncounterGenerator.new(geometry, seed_value)
			var sites: Array = geometry.region_data(area)["sites"]
			var started := Time.get_ticks_msec()
			var specs := generator.generate_area(area, sites)
			var by_pattern := {}
			var valid_ids := true
			var blob_count := 0
			for site_index in range(specs.size()):
				var spec: Dictionary = specs[site_index]
				by_pattern[spec["pattern"]] = spec
				for member_index in range(spec["blobs"].size()):
					var member: Dictionary = spec["blobs"][member_index]
					valid_ids = valid_ids and member["id"] == "%s:%d:%d" % [area, site_index, member_index]
				blob_count += spec["blobs"].size()
			check(valid_ids and specs.size() == sites.size() and blob_count >= sites.size(),
				"%s seed %d generated %d blobs with stable site IDs (%d ms)" % [
					area, seed_value, blob_count, Time.get_ticks_msec() - started,
				])
			for pattern in REQUIRED_PATTERNS[area]:
				check(by_pattern.has(pattern), "%s seed %d generates %s" % [area, seed_value, pattern])
			if area == "vista" and by_pattern.has("ping_guidance"):
				var guide: Dictionary = by_pattern["ping_guidance"]["blobs"][0]
				var start := _point(guide["pos"])
				var finish := _point(guide["interaction_config"]["destination"])
				check(geometry.region_at(start) == "vista" and geometry.region_at(finish) == "hub"
					and _clear_path(geometry, start, finish, 34), "guidance has a clear path to the Spring")
			if area == "tato" and by_pattern.has("show_me"):
				var invitation: Dictionary = by_pattern["show_me"]
				var follower: Dictionary = invitation["blobs"][0]
				var last := _point(follower["pos"])
				var clear := true
				for pair in follower["interaction_config"]["waypoints"] + [invitation["flower"]]:
					var next := _point(pair)
					clear = clear and _clear_path(geometry, last, next, 34)
					last = next
				check(clear, "invitation waypoints lead to a reachable flower")
			if area == "tato" and by_pattern.has("push_pad"):
				var pusher: Dictionary = by_pattern["push_pad"]["blobs"][0]
				check(pusher["need"] == "PUSH" and _clear_path(geometry, _point(pusher["pos"]), _point(pusher["nest"]), 40),
					"the forest push blob has a clear lane to its pad")
			if area == "som":
				var single_note := true
				for spec in specs:
					for member in spec["blobs"]:
						single_note = single_note and str(member["need"]) != "MELODY"
				check(single_note, "Echo Valley seed %d has no blob asking for two different notes" % seed_value)


func _clear_path(geometry: WorldGeometry, start: Vector2, finish: Vector2, margin: float) -> bool:
	var steps := maxi(1, ceili(start.distance_to(finish) / 25.0))
	for step in range(steps + 1):
		if not geometry.is_walkable(start.lerp(finish, float(step) / steps), margin):
			return false
	return true


func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame


func _test_live_interactions() -> void:
	var game := get_node("/root/Game")
	game.test_mode = true
	game.new_progress(4242)
	game.progress["clearing_done"] = true
	var world := WORLD_SCENE.instantiate() as GameWorld
	add_child(world)
	world.player.controls_enabled = false
	world.emitter.input_enabled = false
	await _frames(3)
	for area in AREA_NAMES:
		check(not game.progress["area_specs"].has(area), "%s remains ungenerated at the Spring" % area)
		world.player.global_position = world.geometry.region_data(area)["markers"]["entry"]
		await _frames(4)
		check(game.progress["area_specs"].has(area), "%s generates on entry" % area)
	var trio := _encounter(game, "som", "same_wave_angle")
	var contrast := _encounter(game, "som", "ping_contrast")
	var guide := _encounter(game, "vista", "ping_guidance")
	var invitation := _encounter(game, "tato", "show_me")
	var trio_blobs := _find_blobs(trio)
	var contrast_blobs := _find_blobs(contrast)
	var guide_blobs := _find_blobs(guide)
	var invitation_blobs := _find_blobs(invitation)
	check(trio_blobs.size() == 3 and contrast_blobs.size() == 2 and guide_blobs.size() == 1 and invitation_blobs.size() == 1,
		"all reserved interactions spawn through the campaign")
	if trio_blobs.size() == 3:
		world.player.global_position = _point(trio["solution"])
		var group := trio_blobs[0].group
		check(group != null and group.mode == EchoBlobGroup.Mode.SAME_WAVE and trio_blobs.all(
			func(member: EchoBlob) -> bool: return member.note == trio_blobs[0].note
		), "the three members are one same-colour SAME_WAVE group")
		_ping(world, trio_blobs[0].note, 0.65)
		await _frames(70)
		check(trio_blobs.all(func(member: EchoBlob) -> bool: return member.is_freed()),
			"one matching Ping from the solution frees the same-wave trio")
	if contrast_blobs.size() == 2:
		var gentle := contrast_blobs[0]
		var long_ping := contrast_blobs[1]
		check(not world.geometry.has_line_of_sight(gentle.global_position, long_ping.global_position),
			"the long-Ping blob's calls are blocked from startling its gentle neighbour")
		world.player.global_position = gentle.global_position + Vector2.UP * 95.0
		_ping(world, gentle.note, 0.12)
		await _frames(35)
		check(gentle.need == EchoBlob.Need.GENTLE and gentle.hits == 1 and not long_ping.is_freed(),
			"the short Ping is accepted by the gentle blob while the long-Ping blob waits")
		for index in range(2):
			_ping(world, gentle.note, 0.12)
			await _frames(120)
		check(gentle.is_freed() and not long_ping.is_freed(), "three small matching Pings free the gentle blob (%d hits)" % gentle.hits)
		world.player.global_position = long_ping.global_position + Vector2.UP * 95.0
		_ping(world, long_ping.note, 0.12)
		await _frames(120)
		check(not long_ping.is_freed(), "a small Ping from within range cannot free the long-Ping blob")
		_ping(world, long_ping.note, 1.0)
		await _frames(65)
		check(long_ping.is_freed(), "a full-charge Ping frees the long-Ping blob")
	if guide_blobs.size() == 1:
		var guide_blob := guide_blobs[0]
		var goal := _point(guide["blobs"][0]["interaction_config"]["destination"])
		check(world.is_in_dark_zone(guide_blob.global_position) and not world.is_in_dark_zone(goal),
			"the guide starts in darkness and aims for the lit Spring")
		for position in [Vector2(1140, 0), Vector2(970, 0), goal + Vector2(-95, 0)]:
			world.player.global_position = position
			_ping(world, guide_blob.note, 0.9)
			await _frames(155)
		check(guide_blob.is_freed(), "Pings from the exit guide the cave blob into the lit Spring (%s)" % guide_blob.global_position)
	if invitation_blobs.size() == 1:
		var follower := invitation_blobs[0]
		var interaction := follower.get_node("Interaction") as BlobInvitationInteraction
		var flower := world.get_node_or_null("Creatures/InvitationFlower")
		check(flower is Sprite2D and (flower as Sprite2D).global_position == _point(invitation["flower"]),
			"the forest invitation spawns a flower at the destination")
		world.player.global_position = follower.global_position + Vector2(0, 65)
		var paused := false
		for frame in range(900):
			await get_tree().physics_frame
			world.player.global_position = follower.global_position.move_toward(interaction.destination, 65)
			if interaction.phase == BlobInvitationInteraction.Phase.LEADING and interaction._waiting_for_ping():
				paused = true
				if frame % 40 == 0:
					world.emitter.ping_cooldown_remaining = 0.0
					_ping(world, follower.note, 0.3)
			if follower.is_freed():
				break
		check(paused, "the forest blob stops on the way until a Ping encourages it")
		check(follower.is_freed(), "following and encouraging the forest blob to the flower completes its invitation (%s)" % follower.global_position)

	var saved_areas: Dictionary = JSON.parse_string(JSON.stringify(game.progress["area_specs"]))
	var freed_before_reload: Array[String] = []
	for blob in trio_blobs + contrast_blobs + guide_blobs + invitation_blobs:
		if blob.is_freed():
			freed_before_reload.append(blob.blob_id)
	world.queue_free()
	await _frames(3)
	game.progress["area_specs"] = saved_areas
	var reloaded := WORLD_SCENE.instantiate() as GameWorld
	add_child(reloaded)
	await _frames(3)
	var restored := _find_blobs(trio) + _find_blobs(contrast) + _find_blobs(guide) + _find_blobs(invitation)
	check(restored.size() == 7 and restored.all(
		func(blob: EchoBlob) -> bool: return blob.is_freed() == (blob.blob_id in freed_before_reload)
	), "the saved JSON specs restore the encounters and their freed states")
	for blob in restored:
		var interaction := blob.get_node_or_null("Interaction") as BlobInteraction
		if interaction != null and blob.is_freed():
			check(interaction.is_completed, "%s stays completed after reloading" % interaction.interaction_id)
	reloaded.queue_free()
	await _frames(3)


func _encounter(game: Node, area: String, pattern: String) -> Dictionary:
	for spec in game.progress["area_specs"].get(area, []):
		if spec["pattern"] == pattern:
			return spec
	return {}


func _find_blobs(spec: Dictionary) -> Array[EchoBlob]:
	var result: Array[EchoBlob] = []
	for data in spec.get("blobs", []):
		for node in get_tree().get_nodes_in_group("echo_blobs"):
			if (node as EchoBlob).blob_id == data["id"]:
				result.append(node as EchoBlob)
				break
	return result


func _ping(world: GameWorld, note: int, charge: float) -> void:
	world.emitter._select_ping_tone(note)
	world.emitter.ping_cooldown_remaining = 0.0
	var distance := lerpf(world.emitter.minimum_ping_range, world.emitter.maximum_ping_range, charge)
	world.emitter.emit_ping(false, distance, charge)
