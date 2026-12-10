class_name DemoContent
extends Node2D
## Builds the standalone interaction showcase without touching story progress.

signal all_interactions_completed
## Vassal B was freed: the demo ends. `all_done` = every other interaction is solved too.
signal vassal_freed(all_done: bool)

const EXTRUDED_OBSTACLE_SCRIPT: Script = preload("res://scripts/Stages/Geometry/extruded_world_obstacle.gd")
const INVITATION_FLOWER_TEXTURE: Texture2D = preload("res://assets/images/demo_flower.png")
const DEMO_INTERACTION_COUNT := 9
## The slow-approach blob: no tutorial, a hint only after it rolled away a few times
## (or after a while near it without success).
const NERVOUS_HINT_AFTER_FLEES := 2
const NERVOUS_HINT_AFTER_SECONDS := 25.0
const NERVOUS_HINT_RADIUS := 420.0
## The hint is only a nudge: it fades after a few seconds (or once you are already walking slowly near the blob).
const NERVOUS_HINT_VISIBLE_SECONDS := 6.0
const NERVOUS_HINT_SLOW_SECONDS := 1.5
const DASH_CURRENT_HINT_POSITION := DemoLayout.DASH_CURRENT_POSITION + Vector2(130.0, 0.0)
const DASH_CURRENT_HINT_RADIUS := 150.0
const DASH_CURRENT_HINT_DELAY := 7.0

var creatures: Node2D
var geometry: WorldGeometry
var player: PlayerController
var currents: Array[AirCurrentZone] = []
var campaign := false
var campaign_seed := 0
var spawned_blobs: Array[EchoBlob] = []
## The blob lost in the dark cave: leading it out is what opens the Spring path in the campaign.
var guidance_blob: EchoBlob

var _labels: Array[Dictionary] = []
var _labels_visible := false
var _built := false
var _completed_interactions: Dictionary = {}
var _interaction_counter: Label
var _completion_sequence_started := false
var _dash_current_interaction: BlobDashCurrentInteraction
var _dash_hint_canvas: CanvasLayer
var _dash_hint_label: Label
var _dash_hint_elapsed := 0.0
var _dash_hint_shown := false
var _dash_current_crossed := false
var _dash_hint_tween: Tween

var freed_blobs: int = 0
var total_blobs: int = 0
var vassal_b: VassalB

var _nervous_blob: EchoBlob
var _nervous_was_fleeing := false
var _nervous_flees := 0
var _nervous_near_time := 0.0
var _nervous_hint_label: Label
var _nervous_hint_shown := false
var _nervous_hint_done := false
var _nervous_hint_visible_time := 0.0
var _nervous_slow_time := 0.0


func _process(delta: float) -> void:
	if _built and is_instance_valid(player):
		_update_nervous_hint(delta)
	if not _built or _dash_current_crossed or not is_instance_valid(player):
		return
	if is_instance_valid(_dash_current_interaction) and _dash_current_interaction.progress_done > 0:
		_dash_current_crossed = true
		_dash_hint_elapsed = 0.0
		_hide_dash_current_hint()
		return
	if player.global_position.distance_to(to_global(DASH_CURRENT_HINT_POSITION)) <= DASH_CURRENT_HINT_RADIUS:
		_dash_hint_elapsed += delta
		if _dash_hint_elapsed >= DASH_CURRENT_HINT_DELAY and not _dash_hint_shown:
			_show_dash_current_hint()
	else:
		_dash_hint_elapsed = 0.0
		_hide_dash_current_hint()


func _show_dash_current_hint() -> void:
	if not is_instance_valid(_dash_hint_label):
		return
	_dash_hint_shown = true
	_dash_hint_label.visible = true
	if _dash_hint_tween != null:
		_dash_hint_tween.kill()
	_dash_hint_tween = create_tween()
	_dash_hint_tween.tween_property(_dash_hint_label, "modulate:a", 1.0, 1.0)


func _hide_dash_current_hint() -> void:
	if not is_instance_valid(_dash_hint_label) or not _dash_hint_shown:
		return
	_dash_hint_shown = false
	_dash_hint_tween.kill()
	_dash_hint_tween = create_tween()
	_dash_hint_tween.tween_property(_dash_hint_label, "modulate:a", 0.0, 0.35)
	_dash_hint_tween.tween_callback(_dash_hint_label.hide)

func _unhandled_key_input(event: InputEvent) -> void:
	if campaign:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		_labels_visible = not _labels_visible
		if is_instance_valid(_interaction_counter):
			_interaction_counter.visible = _labels_visible
		queue_redraw()
		get_viewport().set_input_as_handled()


func build() -> void:
	if _built or creatures == null or geometry == null or player == null:
		return
	_built = true
	if not campaign:
		_build_interaction_counter()
	_spawn_connection()
	_spawn_shy_blob()
	_spawn_invitation_blob()
	_spawn_guidance_blob()
	_spawn_simon_blob()
	_spawn_dash_current()
	_spawn_long_ping_blob()
	_spawn_same_wave_angle()
	_spawn_nervous_blob()
	if not campaign:
		_spawn_vassal_b()
		register_blob_signals()
	queue_redraw()


func _spawn_connection() -> void:
	var spec := {
		"id": "demo:connection",
		"area": "demo",
		"group_interaction": "sound_connection",
		"window": 20.0,
		"blobs": [
			{"id": "", "pos": [-1270.0, -720.0], "note": 0, "need": "NOTE", "singer": true},
			{"id": "", "pos": [-1000.0, -540.0], "note": 2, "need": "NOTE", "singer": true},
			{"id": "", "pos": [-730.0, -720.0], "note": 4, "need": "NOTE", "singer": true},
		],
	}
	var blobs := _spawn_group(spec)
	_track_group_completion(blobs, "connection")
	_add_label(Vector2(-1000.0, -960.0), "01 · CONNECTION")


func _spawn_shy_blob() -> void:
	_make_blob(Vector2(1000.0, -700.0), 5, "NOTE", 30.0, {
		"hits": 3,
		"singer": false,
		"interaction_id": "frightened_blob",
		"interaction_config": {
			"required_hits": 3,
			"gentle_max_charge": 0.22,
			"gentle_distance": 270.0,
		},
	})
	_add_label(Vector2(1000.0, -910.0), "02 · GENTLE PINGS")


func _spawn_invitation_blob() -> void:
	var home := Vector2(-835.0, 625.0)
	var destination := Vector2(-1230.0, 850.0)
	var blob_arrival := destination + Vector2(0.0, -90.0)
	_make_blob(home, 1, "NOTE", 29.0, {
		"singer": true,
		"call_interval": 4.0,
		"interaction_id": "show_me",
		"interaction_config": {
			"movement_speed": 120.0,
			"notice_radius": 120.0,
			"follow_distance": 220.0,
			"abandon_time": 1.0,
			"destination_radius": 65.0,
			"completion_delay_after_arrival": 2.0,
			"destination": to_global(destination),
			"waypoints": [
				to_global(Vector2(-960.0, 680.0)),
				to_global(Vector2(-1040.0, 700.0)),
				to_global(Vector2(-1120.0, 700.0)),
				to_global(Vector2(-1180.0, 740.0)),
				to_global(blob_arrival),
			],
		},
	})
	_add_label(Vector2(-835.0, 500.0), "03 · FOLLOW ME")
	_spawn_invitation_flower(destination)

func _spawn_invitation_flower(at: Vector2) -> void:
	var anchor := Node2D.new()
	anchor.name = "InvitationFlowerAnchor"
	anchor.position = to_global(at)
	creatures.add_child(anchor)

	var flower := Sprite2D.new()
	flower.name = "Flower"
	flower.texture = INVITATION_FLOWER_TEXTURE
	flower.centered = false
	flower.position = Vector2(-24.0, -48.0)
	flower.scale = Vector2.ONE * (48.0 / float(INVITATION_FLOWER_TEXTURE.get_height()))
	flower.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	anchor.add_child(flower)


func _spawn_guidance_blob() -> void:
	var markers: Dictionary = _region_markers()
	var home: Vector2 = markers["guide"]
	var destination: Vector2 = markers["guide_destination"]
	guidance_blob = _make_blob(to_local(home), 3, "NOTE", 29.0, {
		"interaction_id": "ping_guidance",
		"interaction_config": {
			"movement_speed": 150.0,
			"ping_radius": 600.0,
			"reference_duration": 3.8,
			"forget_radius": 600.0,
			"allow_dark_navigation": true,
			"finish_on_dark_exit": false,
			"safe_zone_radius": 125.0,
			"destination": destination,
		},
	})
	_add_label(Vector2(-870.0, 1015.0), "04 · GUIDE ME WITH PINGS")


func _spawn_simon_blob() -> void:
	_make_blob(Vector2(0.0, -900.0), 0, "NOTE", 31.0, {
		"interaction_id": "three_notes",
		"interaction_config": {
			"melody": [0, 2, 4],
			"reset_melody_on_wrong_note": true,
			"singer": true,
			"call_interval": 7.5,
		},
	})
	_add_label(Vector2(0.0, -1110.0), "05 · THREE NOTES")


func _spawn_dash_current() -> void:
	if currents.is_empty():
		push_error("The demo dash interaction needs a AirCurrentZone in its layout.")
		return
	var zone := currents[0]
	zone.bidirectional = true
	zone.minimum_dash_charge_to_pass = 0.75
	zone.add_dash_barrier()
	player.dash_barrier_zone = zone
	var flow := zone.direction
	var start := zone.global_position - flow * 200.0
	var finish := zone.global_position + flow * 200.0
	var blob := _make_blob(to_local(start), 6, "NOTE", 28.0, {
		"interaction_id": "dash_current",
		"interaction_config": {
			"current_zone": zone,
			"waypoints": [start, finish],
			"dash_required_crossings": 2,
		},
	})
	_dash_current_interaction = blob.get_node_or_null("Interaction") as BlobDashCurrentInteraction
	_dash_current_crossed = blob.is_freed()
	_create_dash_current_hint()
	_add_label(Vector2(1225.0, -125.0), "06 · DASH WITH ME")


func _create_dash_current_hint() -> void:
	_dash_hint_canvas = CanvasLayer.new()
	_dash_hint_canvas.name = "DashCurrentTutorialHint"
	_dash_hint_canvas.layer = 100
	add_child(_dash_hint_canvas)
	_dash_hint_label = Label.new()
	_dash_hint_label.text = "Hold Spacebar to pierce the air"
	_dash_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dash_hint_label.set_anchors_preset(Control.PRESET_CENTER)
	_dash_hint_label.position = Vector2(-270.0, 45.0)
	_dash_hint_label.size = Vector2(540.0, 40.0)
	_dash_hint_label.modulate.a = 0.0
	_dash_hint_label.visible = false
	_dash_hint_label.add_theme_font_size_override("font_size", 18)
	_dash_hint_canvas.add_child(_dash_hint_label)

func _spawn_long_ping_blob() -> void:
	var center := Vector2(1250.0, 1080.0)
	var island := EXTRUDED_OBSTACLE_SCRIPT.new() as Node2D
	island.name = "VisualOnlyLakeIsland"
	island.z_index = 0
	island.set("top_color", Color(0.20, 0.24, 0.27, 1.0))
	island.set("side_color", Color(0.11, 0.14, 0.17, 1.0))
	island.set("outline_color", Color(0.48, 0.54, 0.57, 0.48))
	creatures.add_child(island)
	island.call("configure", WorldGeometry.noisy_ellipse(to_global(center), 94.0, 94.0, 0.18, 3115, 16))

	var blob := _make_blob(center, 4, "NOTE", 34.0, {
		"anchored": true,
		"interaction_id": "long_ping",
		"interaction_config": {"call_interval": 6.5},
	})
	blob.z_index = 1
	_add_label(Vector2(1250.0, 825.0), "07 · MAX-RANGE PING")


func _spawn_same_wave_angle() -> void:
	var spec := {
		"id": "demo:same_wave_angle",
		"area": "demo",
		"group_interaction": "same_wave_angle",
		"blobs": [
			{"id": "", "pos": [-405.0, -55.0], "note": 1, "need": "NOTE", "singer": false},
			{"id": "", "pos": [-260.0, -310.0], "note": 1, "need": "NOTE", "singer": false},
			{"id": "", "pos": [-65.0, -205.0], "note": 1, "need": "NOTE", "singer": false},
		],
	}
	var blobs := _spawn_group(spec)
	if not blobs.is_empty() and blobs[0].get_parent() is EchoBlobGroup:
		var group := blobs[0].get_parent() as EchoBlobGroup
		group.draw_links = true
		_track_group_completion(blobs, "same_wave_angle")
	_add_label(Vector2(-65.0, -330.0), "08 · ONE PING, THREE BLOBS")

func _spawn_nervous_blob() -> void:
	var markers: Dictionary = _region_markers()
	var home := to_local(markers["calm_approach"])
	_nervous_blob = _make_blob(home, 2, "NOTE", 28.0, {
		"singer": true,
		"call_interval": 6.0,
		"interaction_id": "nervous_blob",
	})
	_nervous_hint_label = _make_hint_label("NervousBlobHint", "Hold Shift to move gently")
	_add_label(home + Vector2(0.0, -150.0), "09 · SLOW STEPS")


func _update_nervous_hint(delta: float) -> void:
	if not is_instance_valid(_nervous_blob) or _nervous_blob.state == EchoBlob.State.FREED:
		if _nervous_hint_shown:
			_fade_hint(_nervous_hint_label, false)
			_nervous_hint_shown = false
		_nervous_hint_done = true
		return
	if _nervous_hint_shown:
		_nervous_hint_visible_time += delta
		var slow_held := Input.is_action_pressed("echo_slow") if InputMap.has_action("echo_slow") else Input.is_physical_key_pressed(KEY_SHIFT)
		_nervous_slow_time = _nervous_slow_time + delta if slow_held else 0.0
		if _nervous_hint_visible_time >= NERVOUS_HINT_VISIBLE_SECONDS or _nervous_slow_time >= NERVOUS_HINT_SLOW_SECONDS:
			_fade_hint(_nervous_hint_label, false)
			_nervous_hint_shown = false
			_nervous_hint_done = true
		return
	if _nervous_hint_done:
		return
	var fleeing := bool(_nervous_blob.get("_fleeing"))
	if fleeing and not _nervous_was_fleeing:
		_nervous_flees += 1
	_nervous_was_fleeing = fleeing
	if player.global_position.distance_to(_nervous_blob.global_position) <= NERVOUS_HINT_RADIUS:
		_nervous_near_time += delta
	if not _nervous_hint_shown and (_nervous_flees >= NERVOUS_HINT_AFTER_FLEES or _nervous_near_time >= NERVOUS_HINT_AFTER_SECONDS):
		_nervous_hint_shown = true
		_fade_hint(_nervous_hint_label, true)
		var logger := get_node_or_null("/root/PlaytestLogger")
		if logger != null:
			logger.call("record_event", "hint_shown", {"hint": "slow_walk", "flees": _nervous_flees, "seconds_near": snappedf(_nervous_near_time, 0.1)})


func _make_hint_label(label_name: String, text: String) -> Label:
	var canvas := CanvasLayer.new()
	canvas.name = label_name + "Layer"
	canvas.layer = 100
	add_child(canvas)
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.position = Vector2(-270.0, 45.0)
	label.size = Vector2(540.0, 40.0)
	label.modulate.a = 0.0
	label.visible = false
	label.add_theme_font_size_override("font_size", 18)
	canvas.add_child(label)
	return label


func _fade_hint(label: Label, show: bool) -> void:
	if not is_instance_valid(label):
		return
	if show:
		label.visible = true
	var tween := create_tween()
	tween.tween_property(label, "modulate:a", 1.0 if show else 0.0, 1.0 if show else 0.35)
	if not show:
		tween.tween_callback(func() -> void:
			if is_instance_valid(label):
				label.visible = false
		)


func _spawn_vassal_b() -> void:
	var markers: Dictionary = geometry.region_data("demo")["markers"]
	vassal_b = VassalB.new()
	vassal_b.name = "VassalB"
	vassal_b.position = markers["vassal_b"]
	vassal_b.player = player
	vassal_b.emitter = player.get_node_or_null("PingEmitter") as PingEmitter
	creatures.add_child(vassal_b)
	vassal_b.freed.connect(_on_vassal_b_freed)
	total_blobs += 1
	_add_label(markers["vassal_b"] + Vector2(0.0, -330.0), "VASSAL C · REPEAT THE SONG")


func _on_vassal_b_freed(_vassal: VassalB) -> void:
	_record_freed_blob()
	await get_tree().create_timer(3.2).timeout
	if is_inside_tree():
		vassal_freed.emit(are_all_interactions_completed())


func _make_blob(at: Vector2, note: int, need: String, radius: float, extras: Dictionary = {}) -> EchoBlob:
	var world_position := to_global(at)
	var interaction_key := str(extras.get("interaction_id", ""))
	# Keep the original clearing save key and layout marker for existing campaigns.
	var save_key := "calm_approach" if interaction_key == "nervous_blob" else interaction_key
	var data := {
		"id": "clearing:" + save_key if campaign else "",
		"pos": [world_position.x, world_position.y],
		"note": note,
		"need": need,
		"radius": radius,
	}
	for key in extras:
		data[key] = extras[key]
	var note_shift := posmod(hash(interaction_key) + campaign_seed, EchoNotes.NOTE_COUNT) if campaign else -1
	var blob := EncounterSpawner.make_blob(data, "clearing" if campaign else "demo", note_shift)
	if not interaction_key.is_empty():
		blob.freed.connect(_on_single_interaction_completed.bind(interaction_key))
	if extras.has("call_interval"):
		blob.call_interval = float(extras["call_interval"])
	creatures.add_child(blob)
	if blob.is_freed():
		var interaction := blob.get_node_or_null("Interaction") as BlobInteraction
		if interaction != null:
			interaction.is_completed = true
	spawned_blobs.append(blob)
	total_blobs += 1
	return blob


func _region_markers() -> Dictionary:
	return geometry.region_data("clearing" if campaign else "demo")["markers"]


func _spawn_group(spec: Dictionary) -> Array[EchoBlob]:
	var encounter_id := str(spec["id"])
	if campaign:
		encounter_id = encounter_id.replace("demo:", "clearing:")
		spec["id"] = encounter_id
		spec["area"] = "clearing"
		spec["note_shift"] = posmod(hash(encounter_id) + campaign_seed, EchoNotes.NOTE_COUNT)
		for index in range(spec["blobs"].size()):
			var data: Dictionary = spec["blobs"][index]
			var at := to_global(Vector2(data["pos"][0], data["pos"][1]))
			data["pos"] = [at.x, at.y]
			data["id"] = "%s:%d" % [encounter_id, index]
	var blobs := EncounterSpawner.spawn(spec, creatures, geometry)
	spawned_blobs.append_array(blobs)
	return blobs


func _build_interaction_counter() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "DemoInteractionCounterLayer"
	canvas.layer = 4
	add_child(canvas)
	_interaction_counter = Label.new()
	_interaction_counter.name = "DemoInteractionCounter"
	_interaction_counter.anchor_left = 1.0
	_interaction_counter.anchor_right = 1.0
	_interaction_counter.offset_left = -220.0
	_interaction_counter.offset_right = -18.0
	_interaction_counter.offset_top = 14.0
	_interaction_counter.offset_bottom = 38.0
	_interaction_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_interaction_counter.add_theme_font_size_override("font_size", 13)
	_interaction_counter.add_theme_color_override("font_color", Color(0.86, 0.91, 0.93, 0.88))
	_interaction_counter.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_interaction_counter.add_theme_constant_override("shadow_offset_x", 1)
	_interaction_counter.add_theme_constant_override("shadow_offset_y", 2)
	_interaction_counter.visible = _labels_visible
	canvas.add_child(_interaction_counter)
	_refresh_interaction_counter()


func _track_group_completion(blobs: Array[EchoBlob], interaction_key: String) -> void:
	if blobs.is_empty():
		return
	var group := blobs[0].get_parent() as EchoBlobGroup
	if group != null and not group.resolved.is_connected(_on_group_interaction_completed):
		group.resolved.connect(_on_group_interaction_completed.bind(interaction_key))
	total_blobs+=1

func _on_single_interaction_completed(_blob: EchoBlob, interaction_key: String) -> void:
	_mark_interaction_completed(interaction_key)


func _on_group_interaction_completed(_group: EchoBlobGroup, interaction_key: String) -> void:
	_mark_interaction_completed(interaction_key)


func _mark_interaction_completed(interaction_key: String) -> void:
	if _completed_interactions.has(interaction_key):
		return
	_completed_interactions[interaction_key] = true
	_refresh_interaction_counter()
	if not campaign and are_all_interactions_completed():
		_start_completion_sequence()


func _refresh_interaction_counter() -> void:
	if not is_instance_valid(_interaction_counter):
		return
	_interaction_counter.text = "%d/%d interactions" % [_completed_interactions.size(), DEMO_INTERACTION_COUNT]


func _add_label(at: Vector2, text: String) -> void:
	_labels.append({"position": at, "text": text})


func _draw() -> void:
	if not _labels_visible:
		return
	var font := ThemeDB.fallback_font
	for item in _labels:
		var text: String = item["text"]
		var center: Vector2 = item["position"]
		var font_size := 19
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var rect := Rect2(center.x - text_width * 0.5 - 12.0, center.y - 29.0, text_width + 24.0, 38.0)
		draw_rect(rect, Color(0.035, 0.05, 0.065, 0.76), true)
		draw_rect(rect, Color(0.65, 0.76, 0.8, 0.35), false, 1.0)
		var baseline := Vector2(center.x - text_width * 0.5, center.y - 4.0)
		draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.015, 0.025, 0.035, 0.95))
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.87, 0.91, 0.92))


#Ending schenenigans
func are_all_interactions_completed() -> bool:
	return _completed_interactions.size() >= DEMO_INTERACTION_COUNT


func _start_completion_sequence() -> void:
	if _completion_sequence_started:
		return
	_completion_sequence_started = true
	restore_entire_world()
	await get_tree().create_timer(ColorGrading.LOCAL_COLOR_RETURN_DURATION + 0.35).timeout
	if is_inside_tree():
		all_interactions_completed.emit()

func register_blob_signals() -> void:
	for blob in creatures.get_children():
		if blob is EchoBlob:
			if not blob.freed.is_connected(_on_blob_freed):
				blob.freed.connect(_on_blob_freed)
		elif blob is EchoBlobGroup:
			if not blob.resolved.is_connected(_on_blob_group_resolved):
				blob.resolved.connect(_on_blob_group_resolved)

func _on_blob_freed(_blob: EchoBlob) -> void:
	_record_freed_blob()


func _on_blob_group_resolved(_group: EchoBlobGroup) -> void:
	_record_freed_blob()


func _record_freed_blob() -> void:
	freed_blobs += 1
	var particles := get_tree().get_first_node_in_group("ambient_particles")
	if particles != null and total_blobs > 0:
		particles.call("set_progress", float(freed_blobs) / float(total_blobs))




var world_restored: bool = false


func restore_entire_world() -> void:
	if world_restored:
		return

	var grading := get_tree().get_first_node_in_group("color_grading") as ColorGrading
	if grading == null:
		push_error("Cannot restore the demo world without its ColorGrading node.")
		return

	var bloom := get_tree().get_first_node_in_group("color_bloom") as ColorBloom
	if bloom == null:
		push_error("Cannot restore the demo world without its ColorBloom settings.")
		return

	if geometry == null:
		push_error("Cannot restore the demo world without its WorldGeometry.")
		return

	var region := geometry.region_data("demo")
	var polygons: Array = region.get("polygons", [])
	if polygons.is_empty():
		push_error("Cannot restore the demo world because its floor layout is empty.")
		return

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var bounds := Rect2()
	var has_bounds := false
	for polygon: PackedVector2Array in polygons:
		for point in polygon:
			if has_bounds:
				bounds = bounds.expand(point)
			else:
				bounds = Rect2(point, Vector2.ZERO)
				has_bounds = true
	if not has_bounds:
		push_error("Cannot restore the demo world because its floor polygons are empty.")
		return

	const PATCH_SPACING := 160.0
	const WALKABLE_MARGIN := 30.0
	var spot_count := 0
	var y := bounds.position.y + PATCH_SPACING * 0.5
	while y < bounds.end.y:
		var x := bounds.position.x + PATCH_SPACING * 0.5
		while x < bounds.end.x:
			var jitter := Vector2(
				rng.randf_range(-PATCH_SPACING * 0.25, PATCH_SPACING * 0.25),
				rng.randf_range(-PATCH_SPACING * 0.25, PATCH_SPACING * 0.25)
			)
			var at := Vector2(x, y) + jitter
			if geometry.is_walkable(at, WALKABLE_MARGIN):
				var color := EchoNotes.color_for(rng.randi_range(0, 6))
				grading.add_local_color_return(
					"world_return_%d" % spot_count,
					at,
					color,
					bloom.blob_color_return_radius,
					bloom.blob_color_return_strength
				)
				spot_count += 1
			x += PATCH_SPACING
		y += PATCH_SPACING

	if spot_count == 0:
		push_error("Cannot restore the demo world because no walkable floor was found.")
		return

	world_restored = true
	print("World restoration completed: ", spot_count, " color spots")
