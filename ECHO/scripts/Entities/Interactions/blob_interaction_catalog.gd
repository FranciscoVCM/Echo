class_name BlobInteractionCatalog
extends RefCounted
## Named reusable interaction entry points shared by every world encounter.

const INTERACTION_SCRIPTS := {
	"show_me": preload("res://scripts/Entities/Interactions/Invitation/blob_invitation.gd"),
	"ping_guidance": preload("res://scripts/Entities/Interactions/GuideWithPings/blob_ping_guidance.gd"),
	"dash_current": preload("res://scripts/Entities/Interactions/DashAirCurrent/dash_air_current.gd"),
	"long_ping": preload("res://scripts/Entities/Interactions/LongPing/blob_long_ping.gd"),
}

const DEFINITIONS := [
	{"id": "sound_connection", "scope": "group", "implementation": "EchoBlobGroup.TIME_WINDOW"},
	{"id": "frightened_blob", "scope": "blob", "implementation": "EchoBlob.Need.GENTLE"},
	{"id": "show_me", "scope": "blob", "implementation": "BlobInvitationInteraction"},
	{"id": "ping_guidance", "scope": "blob", "implementation": "BlobPingGuidanceInteraction"},
	{"id": "three_notes", "scope": "blob", "implementation": "EchoBlob.Need.MELODY"},
	{"id": "dash_current", "scope": "blob", "implementation": "BlobDashCurrentInteraction"},
	{"id": "long_ping", "scope": "blob", "implementation": "BlobLongPingInteraction"},
	{"id": "same_wave_angle", "scope": "group", "implementation": "EchoBlobGroup.SAME_WAVE"},
	{"id": "nervous_blob", "scope": "blob", "implementation": "EchoBlob.Need.NERVOUS"},
]


static func definitions() -> Array:
	return DEFINITIONS.duplicate(true)


static func canonical_id(interaction_id: String) -> String:
	return "nervous_blob" if interaction_id == "calm_approach" else interaction_id


static func attach_to_blob(blob: EchoBlob, interaction_id: String, configuration: Dictionary = {}) -> BlobInteraction:
	if blob == null:
		return null
	interaction_id = canonical_id(interaction_id)
	match interaction_id:
		"frightened_blob":
			blob.need = EchoBlob.Need.GENTLE
			_set_blob_values(blob, configuration)
			return null
		"nervous_blob":
			blob.need = EchoBlob.Need.NERVOUS
			_set_blob_values(blob, configuration)
			blob.interaction_id = interaction_id
			return null
		"three_notes":
			blob.need = EchoBlob.Need.MELODY
			_set_blob_values(blob, configuration)
			if not blob.melody.is_empty():
				blob.note = blob.melody[0]
			return null
	if not INTERACTION_SCRIPTS.has(interaction_id):
		push_error("Unknown blob interaction '%s'." % interaction_id)
		return null
	var interaction := (INTERACTION_SCRIPTS[interaction_id] as Script).new() as BlobInteraction
	interaction.name = "Interaction"
	interaction.interaction_id = interaction_id
	_set_interaction_values(interaction, configuration)
	blob.add_child(interaction)
	return interaction


static func create_group(interaction_id: String, configuration: Dictionary = {}) -> EchoBlobGroup:
	var mode := -1
	match interaction_id:
		"sound_connection", "window":
			mode = EchoBlobGroup.Mode.TIME_WINDOW
		"same_wave_angle", "same_wave":
			mode = EchoBlobGroup.Mode.SAME_WAVE
		"cluster":
			mode = EchoBlobGroup.Mode.CLUSTER
		"together":
			mode = EchoBlobGroup.Mode.TOGETHER
		_:
			push_error("Unknown blob group interaction '%s'." % interaction_id)
			return null
	var group := EchoBlobGroup.new()
	group.mode = mode
	_set_interaction_values(group, configuration)
	return group


static func _set_blob_values(blob: EchoBlob, values: Dictionary) -> void:
	for key in values:
		if _has_property(blob, str(key)):
			if str(key) == "melody":
				var melody := PackedInt32Array()
				for degree in values[key]:
					melody.append(int(degree))
				blob.set("melody", melody)
			else:
				blob.set(str(key), values[key])
		else:
			push_warning("EchoBlob has no interaction property '%s'." % key)


static func _set_interaction_values(target: Object, values: Dictionary) -> void:
	for key in values:
		if _has_property(target, str(key)):
			if str(key) == "waypoints":
				var waypoints: Array[Vector2] = []
				for point in values[key]:
					var waypoint: Vector2 = point
					waypoints.append(waypoint)
				target.set("waypoints", waypoints)
			else:
				target.set(str(key), values[key])
		else:
			push_warning("Interaction has no property '%s'." % key)


static func _has_property(target: Object, property_name: String) -> bool:
	for property in target.get_property_list():
		if str(property.get("name", "")) == property_name:
			return true
	return false
