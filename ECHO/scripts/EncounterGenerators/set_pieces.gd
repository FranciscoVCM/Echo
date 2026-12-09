class_name SetPieces
extends RefCounted
## Authored encounters. Reserved PCG sites keep authored routes and puzzle geometry
## while sharing generated notes, IDs and save data with the rest of the area.
## The existing advanced templates come back in several areas with a different twist:
##   chorus      - three shy blobs of one colour around a rock. Wake them one by one and
##                 each new ping startles the ones already waking; wake them with ONE wave
##                 (find the spot) and then stay silent.
##   neighbours  - two blobs with opposite needs side by side (e.g. one wants several quick
##                 pings, the other silence). Order and where you stand matter.
##   lake        - creatures on lily pads: you can't get close, only call from the shore
##                 (charged pings; gentle ones still need soft pings from the right spot).
##   behind_current - a creature in an alcove guarded by a current: dash in... and if it
##                 is cautious, arriving at full speed scares it. Then come close slowly.
##   hidden_song - a hidden creature that sings a little melody you must answer.


static func at_site(
	area: String, pattern: String, center: Vector2, markers: Dictionary, note: int, rng: RandomNumberGenerator
) -> Dictionary:
	var spec := {"area": area, "pattern": pattern, "blobs": [], "group": "", "obstacles": []}
	match pattern:
		"same_wave_angle":
			spec["group"] = "same_wave"
			spec["group_interaction"] = pattern
			spec["group_interaction_config"] = {"draw_links": true}
			spec["obstacles"].append({"pos": _coordinates(center), "r": 47.0, "seed": rng.randi()})
			spec["solution"] = _coordinates(center + WorldLayout.transform_point(area, Vector2(50, -235)))
			for offset in [Vector2(-130, -105), Vector2(15, -150), Vector2(145, 8)]:
				var member := center + WorldLayout.transform_point(area, offset)
				spec["blobs"].append(_site_blob(member, note, "NOTE"))
		"ping_contrast":
			spec["blobs"].append(_site_blob(center, note, "GENTLE", "frightened_blob", {
				"required_hits": 3, "gentle_max_charge": 0.22, "gentle_distance": 270.0,
			}))
			var long_ping := _site_blob(markers["long_ping"], note, "NOTE", "long_ping", {"call_interval": 6.5})
			long_ping["anchored"] = true
			spec["blobs"].append(long_ping)
		"show_me":
			var destination := _coordinates(markers["invitation_flower"])
			var waypoints: Array = []
			for index in range(4):
				waypoints.append(_coordinates(markers["invitation_waypoint_%d" % index]))
			var invitation := _site_blob(center, note, "NOTE", pattern, {
				"destination": destination, "waypoints": waypoints, "stretch_per_ping": 2,
			})
			invitation["singer"] = true
			spec["blobs"].append(invitation)
			spec["flower"] = destination
		"push_pad":
			# Nudge the blob (walk into it) along a clear lane onto the dotted pad of its colour.
			var start := center + WorldLayout.transform_point(area, Vector2(-125, 0))
			var nest := center + WorldLayout.transform_point(area, Vector2(125, 0))
			spec["blobs"].append({"pos": _coordinates(start), "note": note, "need": "PUSH", "nest": _coordinates(nest)})
		"ping_guidance":
			spec["blobs"].append(_site_blob(center, note, "NOTE", pattern, {
				"destination": _coordinates(markers["guide_destination"]), "finish_on_dark_exit": false,
				"safe_zone_radius": 45.0,
			}))
	return spec


static func _site_blob(
	at: Vector2, note: int, need: String, interaction := "", config: Dictionary = {}
) -> Dictionary:
	var blob := {"pos": _coordinates(at), "note": note, "need": need}
	if not interaction.is_empty():
		blob["interaction_id"] = interaction
		blob["interaction_config"] = config
	return blob


static func _coordinates(point: Vector2) -> Array:
	return [point.x, point.y]


static func for_area(area: String) -> Array:
	var specs := _authored(area)
	for spec in specs:
		for blob in spec["blobs"]:
			var at := WorldLayout.transform_point(area, Vector2(blob["pos"][0], blob["pos"][1]))
			blob["pos"] = [at.x, at.y]
	return specs


static func _authored(area: String) -> Array:
	match area:
		"vista":
			return [
				chorus("vista:sp:chorus", area, Vector2(-2980, -880), 150.0, 6, {"hidden": true}),
				lake("vista:sp:lake", area, [
					{"pos": [-3040, 860], "note": 1, "need": "STIMULATED", "hits": 3, "stim_window": 10.0, "hidden": true},
					{"pos": [-2900, 830], "note": 4, "need": "NOTE", "hits": 2, "hidden": true},
				]),
				_single("vista:sp:song", area, {"pos": [-2380, -990], "need": "MELODY", "note": 5, "melody": [5, 2, 0], "hidden": true}),
			]
		"som":
			return [
				neighbours("som:sp:neighbours", area, [
					{"pos": [-970, -2020], "note": 3, "need": "STIMULATED", "hits": 3, "stim_window": 10.0},
					{"pos": [-690, -2250], "note": 0, "need": "SHY", "shy_silence": 5.0},
				], {"grey": true, "singer": true}),
				chorus("som:sp:chorus", area, Vector2(820, -2120), 150.0, 5, {"grey": true, "singer": true}),
				lake("som:sp:lake", area, [
					{"pos": [500, -3070], "need": "SHY", "note": 4, "shy_silence": 5.0, "grey": true, "singer": true},
					{"pos": [630, -3040], "need": "STIMULATED", "note": 6, "hits": 3, "stim_window": 10.0, "grey": true, "singer": true},
				]),
			]
		"tato":
			return [
				_single("tato:sp:current", area, {"pos": [1990, -1090], "note": 2, "need": "CAUTIOUS"}),
				lake("tato:sp:lake", area, [
					{"pos": [3160, 820], "note": 6, "need": "GENTLE", "hits": 2},
				]),
				neighbours("tato:sp:neighbours", area, [
					{"pos": [3090, -760], "note": 4, "need": "NERVOUS"},
					{"pos": [3260, -880], "note": 1, "need": "SHY", "shy_silence": 5.0},
				]),
			]
	return []


static func chorus(id: String, area: String, rock_center: Vector2, radius: float, note: int, extra: Dictionary) -> Dictionary:
	var blobs: Array = []
	for index in range(3):
		var angle := PI + TAU * index / 3.0
		var at := rock_center + Vector2.RIGHT.rotated(angle) * radius
		var blob := {"id": "%s:%d" % [id, index], "pos": [at.x, at.y], "note": note, "need": "SHY", "shy_silence": 5.0}
		blob.merge(extra)
		blobs.append(blob)
	return {"id": id, "area": area, "pattern": "chorus", "group": "together", "blobs": blobs}


static func lake(id: String, area: String, blobs: Array) -> Dictionary:
	var result: Array = []
	for index in range(blobs.size()):
		var blob: Dictionary = blobs[index].duplicate()
		blob["id"] = "%s:%d" % [id, index]
		blob["anchored"] = true
		result.append(blob)
	return {"id": id, "area": area, "pattern": "lake", "group": "", "blobs": result}


static func neighbours(id: String, area: String, blobs: Array, extra: Dictionary = {}) -> Dictionary:
	var result: Array = []
	for index in range(blobs.size()):
		var blob: Dictionary = blobs[index].duplicate()
		blob["id"] = "%s:%d" % [id, index]
		blob.merge(extra)
		result.append(blob)
	return {"id": id, "area": area, "pattern": "neighbours", "group": "", "blobs": result}


static func _single(id: String, area: String, data: Dictionary) -> Dictionary:
	var blob := data.duplicate()
	blob["id"] = id + ":0"
	return {"id": id, "area": area, "pattern": "single", "group": "", "blobs": [blob]}
