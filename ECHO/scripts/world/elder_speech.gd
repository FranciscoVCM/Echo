class_name ElderSpeech
extends RefCounted
## K's closing words, built from how this player actually played. It reflects, never judges.

## `freed` / `total`: blobs helped out of every blob in the world; `level` 1..4 is how much
## colour burst out at the end (see GameWorld.bloom_level).
static func lines(progress: Dictionary, freed: int = -1, total: int = 0, level: int = 1) -> Array:
	var stats: Dictionary = progress.get("stats", {})
	var minutes := int(float(stats.get("play_time", 0.0)) / 60.0)
	var wrong := int(stats.get("wrong_notes", 0))
	var startles := int(stats.get("startles", 0))
	var scares := int(stats.get("scares", 0))
	var chord_pings := int(stats.get("chord_pings", 0))
	if freed < 0:
		freed = 0
		for blob_id in progress.get("freed", {}):
			if not str(blob_id).begins_with("vassal"):
				freed += 1
	var areas: Array = progress.get("areas_entered", [])
	var area_names := {"vista": "in the caves, in the dark", "som": "in the valley, listening", "tato": "in the forest, taking your time"}

	var result: Array = [
		["K", "Here you are again. Look how much colour you brought with you."],
		["K", "I am K, the darkest colour, the one that gives shape to the others."],
		["K", "When we stopped listening to each other, I closed myself off. The colours faded with me."],
		["K", "I was a guardian too, like the other three. Now I keep what I learned here at the Spring."],
		["K", "I stayed here while you wandered. Thank you for coming back to tell me what you found."],
	]
	if not areas.is_empty() and area_names.has(areas[0]):
		result.append(["K", "You started %s. We all begin with the sense we trust most." % area_names[areas[0]]])
	if total > 0:
		result.append(["K", "You helped %d of the %d blobs in this world, in about %d minutes." % [freed, total, maxi(minutes, 1)]])
	else:
		result.append(["K", "You helped %d blobs in about %d minutes." % [freed, maxi(minutes, 1)]])
	match level:
		4:
			result.append(["K", "Every one of them. Look around you. I've never seen the world like this."])
		3:
			result.append(["K", "Almost everyone heard you. Look at all these colours. So many of us found our way back."])
		2:
			result.append(["K", "More than half are singing again. The world has woken up, and some corners are still grey."])
		_:
			result.append(["K", "Many are still out there, waiting for someone to hear them. The world is only partly awake."])
	if wrong > 25:
		result.append(["K", "You played %d wrong notes. Each try taught you a little more about what you heard." % wrong])
	elif wrong > 0:
		result.append(["K", "Sometimes you played the wrong note. An answer can be a question too."])
	else:
		result.append(["K", "You hardly ever missed a note. You listen closely."])
	if startles + scares > 12:
		result.append(["K", "Sometimes a blob needed more time or quiet. You kept coming back and tried again with care."])
	else:
		result.append(["K", "You knew when to wait. Sometimes that is all someone needs."])
	if chord_pings > 10:
		result.append(["K", "You learned to speak in several voices at once."])
	result.append(["K", "The blobs brought colour back when they felt understood. You helped them get there."])
	if level < 4:
		result.append(["K", "The world is still here. Every blob you listen to will bring it a little more colour."])
	result.append(["K", "Thank you for listening."])
	return result
