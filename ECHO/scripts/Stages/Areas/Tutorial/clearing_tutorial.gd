class_name ClearingTutorial
extends Node2D
## Builds the campaign encounters and owns Clearing-specific presentation and progress.

const ISLAND_SCRIPT := preload("res://scripts/Stages/Geometry/extruded_world_obstacle.gd")
## The dash tip shows almost as soon as you reach the current (playtesters missed the dash).
const DASH_HINT_DELAY := 0.6
const DASH_HINT_DISTANCE := 330.0
const AWAKENING_TIP_SECONDS := 10.0

var spawned_blobs: Array[EchoBlob] = []
var _game: Node
var _player: PlayerController
var _creatures: Node2D
var _intro: DemoIntro
var _dash_interaction: BlobDashCurrentInteraction
var _dash_hint: Label
var _dash_hint_time := 0.0
var _dash_hint_tween: Tween
var _shore := PackedVector2Array()


func build(creatures: Node2D, geometry: WorldGeometry, player: PlayerController, currents: Array[AirCurrentZone]) -> void:
	_game = get_node("/root/Game")
	_player = player
	_creatures = creatures
	_spawn_connection(geometry)
	_spawn_blob("three_notes", ClearingLayout.MELODY, 0, 31.0, {
		"interaction_config": {
			"melody": [0, 2, 4], "reset_melody_on_wrong_note": true,
			"singer": true, "call_interval": 7.5,
		},
	})
	_spawn_blob("calm_approach", ClearingLayout.NERVOUS, 2, 28.0, {
		"singer": true, "call_interval": 6.0,
	})
	_spawn_long_ping(geometry)
	for current in currents:
		if current.global_position.is_equal_approx(ClearingLayout.CURRENT):
			_spawn_dash(current)
			return
	push_error("The Clearing dash encounter needs a AirCurrentZone at its layout marker.")


func start_intro(emitter: PingEmitter, on_finished: Callable) -> bool:
	if _game.progress["clearing_done"] or _game.progress.get("clearing_awakened", false):
		return false
	_intro = DemoIntro.new()
	_intro.setup(_player, emitter)
	_intro.awakening_finished.connect(on_finished)
	_player.controls_enabled = false
	emitter.input_enabled = false
	add_child(_intro)
	return true


## The one tip after awakening: how to help a blob and how to reach farther.
func awakening_tip() -> String:
	return "Switch to the blob's colour with %s–8 or the mouse wheel, then press %s to help it.
Hold %s longer and your Ping reaches farther." % [
		_game.key_label("echo_note_1"), _game.key_label("echo_ping"), _game.key_label("echo_ping")]


func finish_awakening() -> void:
	_game.progress["clearing_awakened"] = true
	_game.save_game()


func reach_spring() -> void:
	if not _game.progress["clearing_done"]:
		_game.progress["clearing_done"] = true
		_game.save_game()


func is_south_of_spring_mouth(point: Vector2) -> bool:
	return point.y > ClearingLayout.SPRING_MOUTH.y


func debug_complete() -> void:
	for blob in spawned_blobs:
		if not blob.is_freed():
			blob.set_dormant(false)
			blob.free_blob()
	if is_instance_valid(_intro):
		_intro.queue_free()
	_player.controls_enabled = true
	_game.progress["clearing_awakened"] = true
	for key in ["intro", "first_ping", "clearing_done"]:
		_game.mark_dialogue(key)
	reach_spring()


func _spawn_connection(geometry: WorldGeometry) -> void:
	const ID := "clearing:connection"
	var positions := [Vector2(-240, -40), Vector2(0, 105), Vector2(240, -40)]
	var notes := [0, 2, 4]
	var members: Array[Dictionary] = []
	for index in range(positions.size()):
		var at: Vector2 = ClearingLayout.CONNECTION + positions[index]
		members.append({
			"id": "%s:%d" % [ID, index], "pos": [at.x, at.y],
			"note": notes[index], "need": "NOTE", "singer": true,
		})
	spawned_blobs.append_array(EncounterSpawner.spawn({
		"id": ID, "area": "clearing", "group_interaction": "sound_connection",
		"window": 20.0, "blobs": members, "note_shift": _note_shift(ID),
	}, _creatures, geometry))


func _spawn_blob(id: String, at: Vector2, note: int, radius: float, extras: Dictionary) -> EchoBlob:
	var spec := {
		"id": "clearing:" + id, "pos": [at.x, at.y], "note": note, "need": "NOTE",
		"radius": radius, "interaction_id": id,
	}
	spec.merge(extras, true)
	var blob := EncounterSpawner.make_blob(spec, "clearing", _note_shift(id))
	if extras.has("call_interval"):
		blob.call_interval = extras["call_interval"]
	_creatures.add_child(blob)
	var interaction := blob.get_node_or_null("Interaction") as BlobInteraction
	if interaction != null:
		blob.freed.connect(_stop_scripted_interaction.bind(interaction))
		if blob.is_freed():
			_stop_scripted_interaction(blob, interaction)
	spawned_blobs.append(blob)
	return blob


func _note_shift(id: String) -> int:
	# Keep the existing campaign transposition for returning save files.
	return posmod(hash(id) + int(_game.progress["seed"]), EchoNotes.NOTE_COUNT)


func _stop_scripted_interaction(blob: EchoBlob, interaction: BlobInteraction) -> void:
	interaction.is_completed = true
	blob.dash_visual_enabled = false
	blob.dash_charging = false
	blob.dash_active = false


func _spawn_long_ping(geometry: WorldGeometry) -> void:
	var at := ClearingLayout.LONG_PING
	for pool in geometry.pool_polygons:
		if Geometry2D.is_point_in_polygon(at, pool):
			_shore = pool.duplicate()
			_shore.append(_shore[0])
			queue_redraw()
			break
	z_index = -1
	var island := ISLAND_SCRIPT.new() as Node2D
	island.name = "LongPingIsland"
	island.set("top_color", Color(0.20, 0.24, 0.27))
	island.set("side_color", Color(0.11, 0.14, 0.17))
	_creatures.add_child(island)
	island.call("configure", WorldGeometry.noisy_ellipse(at, 83.0, 76.0, 0.16, 4119, 16))
	var blob := _spawn_blob("long_ping", at, 4, 34.0, {
		"anchored": true, "interaction_config": {"call_interval": 6.5},
	})
	blob.z_index = 1


func _draw() -> void:
	if _shore.is_empty():
		return
	# Trace the collision rim as a raised bank without occluding outgoing pings.
	draw_polyline(_shore, Color(0.12, 0.20, 0.23), 22.0, true)
	var top := _shore.duplicate()
	for index in range(top.size()):
		top[index] += Vector2.UP * 7.0
	draw_polyline(top, Color(0.47, 0.56, 0.55), 8.0, true)


func _spawn_dash(zone: AirCurrentZone) -> void:
	zone.bidirectional = true
	zone.minimum_dash_charge_to_pass = 0.75
	zone.add_dash_barrier()
	_player.dash_barrier_zone = zone
	var start := zone.global_position - zone.direction * 200.0
	var finish := zone.global_position + zone.direction * 200.0
	var blob := _spawn_blob("dash_current", start, 6, 28.0, {
		"interaction_config": {"current_zone": zone, "waypoints": [start, finish], "dash_required_crossings": 2},
	})
	_dash_interaction = blob.get_node("Interaction") as BlobDashCurrentInteraction
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_dash_hint = Label.new()
	_dash_hint.text = "Hold %s to charge a dash, release to burst through the current." % _game.key_label("echo_dash")
	_dash_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dash_hint.set_anchors_preset(Control.PRESET_CENTER)
	_dash_hint.position = Vector2(-360, 45)
	_dash_hint.size = Vector2(720, 40)
	_dash_hint.modulate.a = 0.0
	_dash_hint.add_theme_font_size_override("font_size", 18)
	layer.add_child(_dash_hint)


func _process(delta: float) -> void:
	if _dash_interaction == null:
		return
	var center := _dash_interaction.current_zone.global_position
	var near := _player.global_position.distance_to(center) <= DASH_HINT_DISTANCE
	var crossing_needed := _dash_interaction.progress_done == 0 and not _dash_interaction.is_completed
	var waiting := _player.controls_enabled and near and crossing_needed
	var elapsed_before := _dash_hint_time
	_dash_hint_time = _dash_hint_time + delta if waiting else 0.0
	if (_dash_hint_time >= DASH_HINT_DELAY) == (elapsed_before >= DASH_HINT_DELAY):
		return
	if _dash_hint_tween != null:
		_dash_hint_tween.kill()
	var show_hint := _dash_hint_time >= DASH_HINT_DELAY
	_dash_hint_tween = create_tween()
	_dash_hint_tween.tween_property(_dash_hint, "modulate:a", 1.0 if show_hint else 0.0, 1.0 if show_hint else 0.35)
