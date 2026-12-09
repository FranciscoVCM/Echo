class_name EncounterSpawner
extends RefCounted
## Turns reusable encounter specs into nodes for both Demo and GameWorld.

const BLOB_SCENE: PackedScene = preload("res://scenes/blob.tscn")
const INVITATION_FLOWER: Texture2D = preload("res://assets/images/demo_flower.png")
const NEEDS := {
	"NOTE": EchoBlob.Need.NOTE, "SHY": EchoBlob.Need.SHY, "STIMULATED": EchoBlob.Need.STIMULATED,
	"GENTLE": EchoBlob.Need.GENTLE, "CAUTIOUS": EchoBlob.Need.CAUTIOUS, "WARMTH": EchoBlob.Need.WARMTH,
	"MELODY": EchoBlob.Need.MELODY, "PUSH": EchoBlob.Need.PUSH, "NERVOUS": EchoBlob.Need.NERVOUS,
}


static func spawn(spec: Dictionary, parent: Node, geometry: WorldGeometry) -> Array[EchoBlob]:
	for obstacle in spec.get("obstacles", []):
		var center := Vector2(obstacle["pos"][0], obstacle["pos"][1])
		geometry.add_dynamic_obstacle(WorldGeometry.noisy_ellipse(center, obstacle["r"], obstacle["r"], 0.18, int(obstacle["seed"]), 16))
	var container: Node = parent
	var group: EchoBlobGroup = null
	var group_interaction := str(spec.get("group_interaction", spec.get("group", "")))
	if not group_interaction.is_empty():
		var group_config: Dictionary = spec.get("group_interaction_config", {}).duplicate()
		if spec.has("window") and not group_config.has("window_seconds"):
			group_config["window_seconds"] = float(spec["window"])
		group = BlobInteractionCatalog.create_group(group_interaction, group_config)
		if group == null:
			return []
		group.name = "Group_" + str(spec.get("id", "x")).replace(":", "_")
		group.interaction_id = group_interaction
		container = group
	var blobs: Array[EchoBlob] = []
	# Shift each encounter as a unit: individual blob identities vary between runs,
	# while authored musical relationships (shared notes and intervals) stay intact.
	var note_shift := int(spec.get("note_shift", 0))
	if spec.get("area") == "demo":
		note_shift = randi_range(0, EchoNotes.NOTE_COUNT - 1)
	for data in spec["blobs"]:
		var blob := make_blob(data, spec.get("area", ""), note_shift)
		container.add_child(blob)
		blobs.append(blob)
	if group != null:
		group.y_sort_enabled = true
		parent.add_child(group)
	for blob in blobs:
		if blob.is_freed():
			var interaction := blob.get_node_or_null("Interaction") as BlobInteraction
			if interaction != null:
				interaction.is_completed = true
				interaction.state = BlobInteraction.State.COMPLETED
	if spec.has("flower"):
		var flower := Sprite2D.new()
		flower.name = "InvitationFlower"
		flower.texture = INVITATION_FLOWER
		flower.position = Vector2(spec["flower"][0], spec["flower"][1])
		flower.offset = Vector2(0, -float(INVITATION_FLOWER.get_height()) * 0.5)
		flower.scale = Vector2.ONE * (48.0 / float(INVITATION_FLOWER.get_height()))
		flower.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		parent.add_child(flower)
	return blobs


static func make_blob(data: Dictionary, area: String, note_shift: int = -1) -> EchoBlob:
	if note_shift < 0:
		note_shift = randi_range(0, EchoNotes.NOTE_COUNT - 1)
	var randomized_data := _transpose_blob_notes(data, note_shift)
	var blob := BLOB_SCENE.instantiate() as EchoBlob
	blob.name = "Blob_" + str(randomized_data.get("id", "x")).replace(":", "_")
	blob.position = Vector2(randomized_data["pos"][0], randomized_data["pos"][1])
	blob.blob_id = str(randomized_data.get("id", ""))
	blob.area = area
	blob.interaction_id = str(randomized_data.get("interaction_id", ""))
	blob.note = int(randomized_data.get("note", 0))
	blob.need = NEEDS.get(str(randomized_data.get("need", "NOTE")), EchoBlob.Need.NOTE)
	blob.required_hits = int(randomized_data.get("hits", 1))
	blob.hidden_until_pinged = bool(randomized_data.get("hidden", false))
	blob.grey = bool(randomized_data.get("grey", false))
	blob.singer = bool(randomized_data.get("singer", false))
	blob.reset_melody_on_wrong_note = bool(randomized_data.get("reset_melody_on_wrong_note", false))
	if randomized_data.has("shy_silence"):
		blob.shy_silence = float(randomized_data["shy_silence"])
	if randomized_data.has("stim_window"):
		blob.stim_window = float(randomized_data["stim_window"])
	if randomized_data.has("warmth_duration"):
		blob.warmth_duration = float(randomized_data["warmth_duration"])
	if randomized_data.has("melody"):
		var melody := PackedInt32Array()
		for degree in randomized_data["melody"]:
			melody.append(int(degree))
		blob.melody = melody
	if randomized_data.has("nest"):
		blob.nest_position = Vector2(randomized_data["nest"][0], randomized_data["nest"][1])
	blob.anchored = bool(randomized_data.get("anchored", false))
	if randomized_data.has("radius"):
		blob.body_radius = float(randomized_data["radius"])
	if randomized_data.has("interaction_id"):
		var configuration: Dictionary = randomized_data.get("interaction_config", {})
		if configuration.get("destination", null) is Array:
			var point: Array = configuration["destination"]
			configuration["destination"] = Vector2(point[0], point[1])
		if configuration.has("waypoints"):
			var waypoints: Array = configuration["waypoints"]
			for index in range(waypoints.size()):
				if waypoints[index] is Array:
					waypoints[index] = Vector2(waypoints[index][0], waypoints[index][1])
		BlobInteractionCatalog.attach_to_blob(blob, str(randomized_data["interaction_id"]), configuration)
	return blob


static func _transpose_blob_notes(data: Dictionary, shift: int) -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	result["note"] = EchoNotes.pitch_class(int(result.get("note", 0)) + shift)
	if result.has("melody"):
		result["melody"] = _transpose_melody(result["melody"], shift)
	if result.get("interaction_config", null) is Dictionary:
		var configuration: Dictionary = result["interaction_config"]
		if configuration.has("melody"):
			configuration["melody"] = _transpose_melody(configuration["melody"], shift)
	return result


static func _transpose_melody(source: Array, shift: int) -> Array:
	var melody: Array = []
	for degree in source:
		melody.append(EchoNotes.pitch_class(int(degree) + shift))
	return melody
