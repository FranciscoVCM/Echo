extends Node
## Autoload "Game": settings, rebindable input actions, progress and save/load.
## Everything that must survive scene changes lives here.

signal progress_changed
signal progress_reset
signal chord_unlocked(pitch_class: int)
signal vassal_freed(letter: String)

const SETTINGS_PATH := "user://settings.cfg"
const SAVE_PATH := "user://save.json"
const CHORD_UNLOCK_COUNT := 5
const NOTE_COUNT := 7
const AREAS: PackedStringArray = ["vista", "som", "tato"]
const AREA_VASSAL := {"vista": "Y", "som": "C", "tato": "M"}
## Fraction of ALL blobs helped (Clareira + the three areas) for each "bloom" level after K:
## below the first value = level 1, then 2, 3, and 4 when every single blob was helped.
## Kept for old references; the ending tiers live in WorldBloom.THRESHOLDS (25 / 50 / 80 %).
const BLOOM_THRESHOLDS: Array[float] = [0.25, 0.5, 0.8]

## Rebindable actions: name -> [label, default physical keycode]. Movement also keeps arrows.
const ACTIONS := [
	["echo_up", "Move up", KEY_W],
	["echo_down", "Move down", KEY_S],
	["echo_left", "Move left", KEY_A],
	["echo_right", "Move right", KEY_D],
	["echo_ping", "Ping (hold and release)", KEY_E],
	["echo_slow", "Walk slowly (hold)", KEY_SHIFT],
	["echo_dash", "Dash", KEY_SPACE],
	["echo_chord", "Toggle chord mode", KEY_Q],
	["echo_note_1", "Note C4", KEY_1],
	["echo_note_2", "Note D4", KEY_2],
	["echo_note_3", "Note E4", KEY_3],
	["echo_note_4", "Note F4", KEY_4],
	["echo_note_5", "Note G4", KEY_5],
	["echo_note_6", "Note A4", KEY_6],
	["echo_note_7", "Note B4", KEY_7],
	["echo_note_8", "Note C5", KEY_8],
	["echo_note_names", "Show note names", KEY_N],
	["echo_dialogue", "Advance dialogue", KEY_ENTER],
	["echo_pause", "Pause", KEY_ESCAPE],
]
const SECONDARY_KEYS := {
	"echo_up": KEY_UP, "echo_down": KEY_DOWN, "echo_left": KEY_LEFT, "echo_right": KEY_RIGHT,
	"echo_dialogue": KEY_KP_ENTER,
}

var settings := {
	"master_volume": 0.8,
	"music_volume": 1.0,
	"note_names_always": false,
	"fullscreen": false,
	"bindings": {},
}
var progress: Dictionary = {}
## Set by the title screen's TEST button: skips the clearing and enables debug keys.
var test_mode := false
## A demo left through "Back to Main Menu" is kept here (out of the tree) so the title screen
## can offer "Resume Demo" instead of starting over.
var suspended_demo: Node = null


## Takes the suspended demo (if any) out of storage.
func take_suspended_demo() -> Node:
	var world := suspended_demo
	suspended_demo = null
	return world if is_instance_valid(world) else null


## Throws the suspended demo away (a new demo is starting).
func discard_suspended_demo() -> void:
	var world := take_suspended_demo()
	if world != null:
		world.call("discard_suspended")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	new_progress()
	_load_settings()
	apply_input_bindings()
	_ensure_music_bus()
	apply_audio_and_video()


func _process(delta: float) -> void:
	if not get_tree().paused and progress.has("stats"):
		progress["stats"]["play_time"] += delta


# --- Settings / input -------------------------------------------------------------------

func default_key(action: String) -> int:
	for entry in ACTIONS:
		if entry[0] == action:
			return entry[2]
	return KEY_NONE


func key_for(action: String) -> int:
	return int(settings["bindings"].get(action, default_key(action)))


func key_label(action: String) -> String:
	return OS.get_keycode_string(key_for(action))


func rebind(action: String, physical_keycode: int) -> void:
	settings["bindings"][action] = physical_keycode
	apply_input_bindings()
	save_settings()


func reset_bindings() -> void:
	settings["bindings"] = {}
	apply_input_bindings()
	save_settings()


func apply_input_bindings() -> void:
	for entry in ACTIONS:
		var action: String = entry[0]
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event := InputEventKey.new()
		event.physical_keycode = key_for(action) as Key
		InputMap.action_add_event(action, event)
		if SECONDARY_KEYS.has(action):
			var secondary := InputEventKey.new()
			secondary.physical_keycode = SECONDARY_KEYS[action]
			InputMap.action_add_event(action, secondary)
	for wheel in [["echo_note_next", MOUSE_BUTTON_WHEEL_UP], ["echo_note_prev", MOUSE_BUTTON_WHEEL_DOWN]]:
		if not InputMap.has_action(wheel[0]):
			InputMap.add_action(wheel[0])
		InputMap.action_erase_events(wheel[0])
		var mouse := InputEventMouseButton.new()
		mouse.button_index = wheel[1]
		InputMap.action_add_event(wheel[0], mouse)


func _ensure_music_bus() -> void:
	if AudioServer.get_bus_index("Music") >= 0:
		return
	var music_bus := AudioServer.get_bus_count()
	AudioServer.add_bus(music_bus)
	AudioServer.set_bus_name(music_bus, "Music")
	AudioServer.set_bus_send(music_bus, "Master")


func apply_audio_and_video() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(float(settings["master_volume"]), 0.0001)))
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxf(float(settings["music_volume"]), 0.0001)))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if settings["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED
		)


func save_settings() -> void:
	var config := ConfigFile.new()
	for key in settings:
		config.set_value("settings", key, settings[key])
	config.save(SETTINGS_PATH)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	for key in settings:
		settings[key] = config.get_value("settings", key, settings[key])


# --- Progress ---------------------------------------------------------------------------

func new_progress(seed_value: int = -1) -> void:
	if seed_value < 0:
		seed_value = randi() % 1000000
	progress = {
		"seed": seed_value,
		"clearing_done": false,
		"clearing_awakened": false,
		"spring_seen": false,
		"freed": {},  # blob id -> pitch class
		"freed_area": {},  # blob id -> area name
		"vassals": {"C": false, "M": false, "Y": false, "K": false},
		"area_specs": {},  # area -> generated encounter specs (PCG, JSON-friendly)
		"dialogue_seen": {},
		"k_last_lines": [],
		"areas_entered": [],
		"stats": {
			"play_time": 0.0, "pings": 0, "chord_pings": 0, "wrong_notes": 0,
			"startles": 0, "scares": 0, "gentle_approaches": 0,
			"matched_blob_notes": 0, "missed_blob_notes": 0, "last_progress_time": 0.0,
		},
		"ended": false,
		## Optional debug unlock. Retained for saves from before the campaign port.
		"granted_chords": false,
		"layout_version": WorldLayout.LAYOUT_VERSION,
	}
	progress_reset.emit()


func is_freed(blob_id: String) -> bool:
	return progress["freed"].has(blob_id)


func mark_freed(blob_id: String, pitch_class: int, area: String) -> void:
	if blob_id.is_empty() or is_freed(blob_id):
		return
	var chords_before := unlocked_chords()
	progress["freed"][blob_id] = pitch_class
	progress["freed_area"][blob_id] = area
	if area in AREAS or area == "clearing":
		_note_journey_progress()
	for pc in unlocked_chords():
		if not pc in chords_before:
			chord_unlocked.emit(pc)
	progress_changed.emit()
	save_game()


func freed_count_for_note(pitch_class: int) -> int:
	var count := 0
	for blob_id in progress["freed"]:
		# Vassal pieces and K fragments do not count towards chords.
		if blob_id.begins_with("vassal") or blob_id.begins_with("k:"):
			continue
		if int(progress["freed"][blob_id]) == pitch_class:
			count += 1
	return count


func freed_count_in_area(area: String) -> int:
	var count := 0
	for blob_id in progress["freed_area"]:
		if progress["freed_area"][blob_id] == area and not blob_id.begins_with("vassal"):
			count += 1
	return count


func unlocked_chords() -> Array[int]:
	var chords: Array[int] = []
	for pc in range(NOTE_COUNT):
		if is_chord_unlocked(pc):
			chords.append(pc)
	return chords


func is_chord_unlocked(pitch_class: int) -> bool:
	return progress.get("granted_chords", false) or freed_count_for_note(pitch_class) >= CHORD_UNLOCK_COUNT


func grant_all_chords() -> Array[int]:
	var missing: Array[int] = []
	for pc in range(NOTE_COUNT):
		if not is_chord_unlocked(pc):
			missing.append(pc)
	progress["granted_chords"] = true
	progress_changed.emit()
	return missing


func free_vassal(letter: String) -> void:
	if progress["vassals"].get(letter, false):
		return
	progress["vassals"][letter] = true
	if letter in AREA_VASSAL.values():
		_note_journey_progress()
	vassal_freed.emit(letter)
	progress_changed.emit()
	save_game()


func is_vassal_freed(letter: String) -> bool:
	return progress["vassals"].get(letter, false)


func cmy_freed_count() -> int:
	var count := 0
	for letter in ["C", "M", "Y"]:
		if is_vassal_freed(letter):
			count += 1
	return count


func dialogue_seen(key: String) -> bool:
	return progress["dialogue_seen"].has(key)


func mark_dialogue(key: String) -> void:
	progress["dialogue_seen"][key] = true


func add_stat(key: String, amount: float = 1.0) -> void:
	progress["stats"][key] = progress["stats"].get(key, 0) + amount


func _note_journey_progress() -> void:
	var stats: Dictionary = progress["stats"]
	stats["last_progress_time"] = stats.get("play_time", 0.0)


func note_area_entered(area: String) -> void:
	if not area in progress["areas_entered"]:
		progress["areas_entered"].append(area)
		save_game()


# --- Save / load ------------------------------------------------------------------------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	if test_mode:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(progress))


func load_game() -> bool:
	if not has_save():
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return false
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	new_progress(int(data.get("seed", 0)))
	for key in data:
		progress[key] = data[key]
	if int(progress.get("layout_version", 1)) != WorldLayout.LAYOUT_VERSION:
		# The areas moved: their blobs are regenerated; vassals, chords from freed
		# clearing blobs and the Clareira itself are kept.
		progress["area_specs"] = {}
		for blob_id in progress["freed"].keys():
			if not str(blob_id).begins_with("clearing"):
				if not (str(blob_id).begins_with("vassal") and progress["vassals"].get(str(blob_id).split(":")[1], false)):
					progress["freed"].erase(blob_id)
					progress["freed_area"].erase(blob_id)
		progress["layout_version"] = WorldLayout.LAYOUT_VERSION
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
