class_name EncounterSpawner
extends RefCounted
## Turns reusable encounter specs into nodes for both Demo and GameWorld.

const BLOB_SCENE: PackedScene = preload("res://scenes/blob.tscn")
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
		var group_config: Dictionary = spec.get("group_interaction_config", {})
		if spec.has("window") and not group_config.has("window_seconds"):
			group_config["window_seconds"] = float(spec["window"])
		group = BlobInteractionCatalog.create_group(group_interaction, group_config)
		if group == null:
			return []
		group.name = "Group_" + str(spec.get("id", "x")).replace(":", "_")
		group.interaction_id = group_interaction
		container = group
	var blobs: Array[EchoBlob] = []
	for data in spec["blobs"]:
		var blob := make_blob(data, spec.get("area", ""))
		container.add_child(blob)
		blobs.append(blob)
	if group != null:
		group.y_sort_enabled = true
		parent.add_child(group)
	return blobs


static func make_blob(data: Dictionary, area: String) -> EchoBlob:
	var blob := BLOB_SCENE.instantiate() as EchoBlob
	blob.name = "Blob_" + str(data.get("id", "x")).replace(":", "_")
	blob.position = Vector2(data["pos"][0], data["pos"][1])
	blob.blob_id = str(data.get("id", ""))
	blob.area = area
	blob.interaction_id = str(data.get("interaction_id", ""))
	blob.note = int(data.get("note", 0))
	blob.need = NEEDS.get(str(data.get("need", "NOTE")), EchoBlob.Need.NOTE)
	blob.required_hits = int(data.get("hits", 1))
	blob.hidden_until_pinged = bool(data.get("hidden", false))
	blob.grey = bool(data.get("grey", false))
	blob.singer = bool(data.get("singer", false))
	blob.reset_melody_on_wrong_note = bool(data.get("reset_melody_on_wrong_note", false))
	if data.has("shy_silence"):
		blob.shy_silence = float(data["shy_silence"])
	if data.has("stim_window"):
		blob.stim_window = float(data["stim_window"])
	if data.has("warmth_duration"):
		blob.warmth_duration = float(data["warmth_duration"])
	if data.has("melody"):
		var melody := PackedInt32Array()
		for degree in data["melody"]:
			melody.append(int(degree))
		blob.melody = melody
	if data.has("nest"):
		blob.nest_position = Vector2(data["nest"][0], data["nest"][1])
	blob.anchored = bool(data.get("anchored", false))
	if data.has("radius"):
		blob.body_radius = float(data["radius"])
	if data.has("interaction_id"):
		var configuration: Dictionary = data.get("interaction_config", {})
		BlobInteractionCatalog.attach_to_blob(blob, str(data["interaction_id"]), configuration)
	return blob
