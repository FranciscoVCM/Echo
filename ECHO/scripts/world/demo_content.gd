class_name DemoContent
extends Node2D
## Builds the standalone interaction showcase without touching story progress.

const EXTRUDED_OBSTACLE_SCRIPT: Script = preload("res://scripts/world/extruded_world_obstacle.gd")
const INVITATION_FLOWER_TEXTURE: Texture2D = preload("res://assets/images/demo_flower.png")

var creatures: Node2D
var geometry: WorldGeometry
var player: PlayerController
var currents: Array[CurrentZone] = []

var _labels: Array[Dictionary] = []
var _built := false


func build() -> void:
	if _built or creatures == null or geometry == null or player == null:
		return
	_built = true
	_spawn_connection()
	_spawn_shy_blob()
	_spawn_invitation_blob()
	_spawn_guidance_blob()
	_spawn_simon_blob()
	_spawn_dash_current()
	_spawn_long_ping_blob()
	_spawn_same_wave_angle()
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
	EncounterSpawner.spawn(spec, creatures, geometry)
	_add_label(Vector2(-1000.0, -960.0), "01 · LIGAÇÃO")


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
	_add_label(Vector2(1000.0, -910.0), "02 · PINGS SUAVES")


func _spawn_invitation_blob() -> void:
	var home := Vector2(-835.0, 625.0)
	var destination := Vector2(-1230.0, 850.0)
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
			"destination": destination,
			"waypoints": [
				Vector2(-960.0, 680.0),
				Vector2(-1040.0, 700.0),
				Vector2(-1120.0, 700.0),
				Vector2(-1180.0, 740.0),
				destination,
			],
		},
	})
	_add_label(Vector2(-835.0, 500.0), "03 · SEGUE-ME")
	_spawn_invitation_flower(destination)

func _spawn_invitation_flower(at: Vector2) -> void:
	var anchor := Node2D.new()
	anchor.name = "InvitationFlowerAnchor"
	anchor.position = at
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
	var markers: Dictionary = geometry.region_data("demo")["markers"]
	var home: Vector2 = markers["guide"]
	var destination: Vector2 = markers["guide_destination"]
	_make_blob(home, 3, "NOTE", 29.0, {
		"interaction_id": "ping_guidance",
		"interaction_config": {
			"movement_speed": 150.0,
			"ping_radius": 600.0,
			"reference_duration": 3.8,
			"forget_radius": 600.0,
			"allow_dark_navigation": true,
			"finish_on_dark_exit": true,
			"destination": destination,
		},
	})
	_add_label(destination + Vector2(0.0, -55.0), "04 · GUIA-ME COM PINGS")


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
	_add_label(Vector2(0.0, -1110.0), "05 · TRÊS NOTAS")


func _spawn_dash_current() -> void:
	if currents.is_empty():
		push_error("The demo dash interaction needs a CurrentZone in its layout.")
		return
	var zone := currents[0]
	zone.bidirectional = true
	zone.minimum_dash_charge_to_pass = 0.75
	var flow := zone.direction.normalized()
	var start := zone.global_position - flow * 200.0
	var finish := zone.global_position + flow * 200.0
	_make_blob(start, 6, "NOTE", 28.0, {
		"interaction_id": "dash_current",
		"interaction_config": {
			"current_zone": zone,
			"waypoints": [start, finish],
			"dash_required_crossings": 2,
		},
	})
	_add_label(Vector2(1225.0, -125.0), "06 · ACOMPANHA-ME COM DASH")

func _spawn_long_ping_blob() -> void:
	var center := Vector2(1250.0, 1080.0)
	var island := EXTRUDED_OBSTACLE_SCRIPT.new() as Node2D
	island.name = "VisualOnlyLakeIsland"
	island.z_index = 0
	island.set("top_color", Color(0.20, 0.24, 0.27, 1.0))
	island.set("side_color", Color(0.11, 0.14, 0.17, 1.0))
	island.set("outline_color", Color(0.48, 0.54, 0.57, 0.48))
	creatures.add_child(island)
	island.call("configure", WorldGeometry.noisy_ellipse(center, 94.0, 94.0, 0.18, 3115, 16))

	var blob := _make_blob(center, 4, "NOTE", 34.0, {
		"anchored": true,
		"interaction_id": "long_ping",
		"interaction_config": {"call_interval": 6.5},
	})
	blob.z_index = 1
	_add_label(Vector2(1250.0, 825.0), "07 · PING MÁXIMO")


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
	var blobs := EncounterSpawner.spawn(spec, creatures, geometry)
	if not blobs.is_empty() and blobs[0].get_parent() is EchoBlobGroup:
		(blobs[0].get_parent() as EchoBlobGroup).draw_links = true
	_add_label(Vector2(-65.0, -330.0), "08 · UM PING, TRÊS BLOBS")

func _make_blob(at: Vector2, note: int, need: String, radius: float, extras: Dictionary = {}) -> EchoBlob:
	var data := {
		"id": "",
		"pos": [at.x, at.y],
		"note": note,
		"need": need,
		"radius": radius,
	}
	for key in extras:
		data[key] = extras[key]
	var blob := EncounterSpawner.make_blob(data, "demo")
	if extras.has("call_interval"):
		blob.call_interval = float(extras["call_interval"])
	creatures.add_child(blob)
	return blob


func _add_label(at: Vector2, text: String) -> void:
	_labels.append({"position": at, "text": text})


func _draw() -> void:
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



