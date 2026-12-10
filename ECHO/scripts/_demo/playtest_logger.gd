extends Node
## Session-based playtest logger. Gameplay remains independent when no session is active.

signal session_status(message: String, active: bool, run_number: int)

const LOG_DIRECTORY := "user://playtest_logs"
const COUNTER_FILE := "session_counter.txt"
## Where logs go. Tests point this somewhere else so they never touch real playtest logs.
var log_directory := LOG_DIRECTORY
const CSV_HEADER := [
	"run", "x", "y", "currentnote", "friendscount", "datetime", "category", "type", "payload"
]

var _file: FileAccess
var _session_active := false
var _run_number := 0
var _file_path := ""
var _friends_count := 0


func _exit_tree() -> void:
	end_session(false)


func is_session_active() -> bool:
	return _session_active


func current_run_number() -> int:
	return _run_number


func start_session() -> bool:
	if _session_active:
		end_session()
	var absolute_directory := ProjectSettings.globalize_path(log_directory)
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK:
		_report_failure("Could not create the playtest folder (%s)." % error_string(directory_error))
		return false

	_run_number = _next_run_number()
	var candidate := _new_session_path()
	_file = FileAccess.open(candidate, FileAccess.WRITE)
	if _file == null:
		_report_failure("Could not create the playtest CSV (%s)." % error_string(FileAccess.get_open_error()))
		return false

	_file_path = candidate
	_session_active = true
	_friends_count = 0
	_file.store_csv_line(PackedStringArray(CSV_HEADER))
	_file.flush()
	record_event("session_started", {"run": _run_number})
	session_status.emit("Playtest #%d started · F10 ends · Ctrl+F10 opens the folder" % _run_number, true, _run_number)
	return true


func end_session(show_status: bool = true) -> void:
	if not _session_active or _file == null:
		return
	record_event("session_ended", {"run": _run_number})
	_file.flush()
	_file.close()
	_file = null
	_session_active = false
	if show_status:
		session_status.emit("Playtest #%d saved · %s" % [_run_number, _file_path], false, _run_number)


func toggle_session() -> void:
	if _session_active:
		end_session()
	else:
		start_session()


func open_log_directory() -> void:
	var absolute_directory := ProjectSettings.globalize_path(log_directory)
	var result := OS.shell_open(absolute_directory)
	if result != OK:
		_report_failure("Could not open the playtest folder (%s)." % error_string(result))


func record_action(action_name: String, payload: Dictionary = {}) -> void:
	_record("action", action_name, payload)


func record_event(event_name: String, payload: Dictionary = {}) -> void:
	_record("event", event_name, payload)


func record_state(state_name: String, payload: Dictionary = {}) -> void:
	_record("state", state_name, payload)


func record_interaction_started(interaction_id: String, npc_ids: Variant) -> void:
	record_event("interaction_started", {
		"interaction_id": interaction_id,
		"npc_id": _normalize_npc_ids(npc_ids),
	})


func record_interaction_finished(interaction_id: String, npc_ids: Variant) -> void:
	var unique_npcs := _normalize_npc_ids(npc_ids)
	var added_friends := unique_npcs.size()
	if added_friends > 0:
		_friends_count += added_friends
	record_event("interaction_finished", {
		"interaction_id": interaction_id,
		"npc_id": unique_npcs,
		"friends_added": added_friends,
	})
	if added_friends > 0:
		record_state("friendshipcreated", {"number_of_friends_added": added_friends})


func _normalize_npc_ids(npc_ids: Variant) -> Array[String]:
	var result: Array[String] = []
	if npc_ids is Array or npc_ids is PackedStringArray:
		for value in npc_ids:
			var npc_id := str(value)
			if not npc_id.is_empty() and not result.has(npc_id):
				result.append(npc_id)
	else:
		var single_id := str(npc_ids)
		if not single_id.is_empty():
			result.append(single_id)
	return result


func _record(category: String, record_type: String, payload: Dictionary) -> void:
	if not _session_active or _file == null:
		return
	var player := _find_player()
	var position := player.global_position if player != null else Vector2.ZERO
	var current_note := 0
	if player != null:
		var emitter := player.get_node_or_null("PingEmitter") as PingEmitter
		if emitter != null:
			current_note = emitter.ping_tone_index + 1
	var row := PackedStringArray([
		str(_run_number),
		String.num(position.x, 3),
		String.num(position.y, 3),
		str(current_note),
		str(_friends_count),
		_get_timestamp(),
		category,
		record_type,
		JSON.stringify(payload),
	])
	_file.store_csv_line(row)
	_file.flush()


func _find_player() -> Node2D:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player != null:
		return player
	return EchoBlob.player if is_instance_valid(EchoBlob.player) else null


func _get_timestamp() -> String:
	var value := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d %02d:%02d:%02d" % [
		value.year, value.month, value.day, value.hour, value.minute, value.second
	]


func _next_run_number() -> int:
	var previous := 0
	if FileAccess.file_exists(log_directory.path_join(COUNTER_FILE)):
		var counter := FileAccess.open(log_directory.path_join(COUNTER_FILE), FileAccess.READ)
		if counter != null:
			previous = maxi(int(counter.get_as_text().strip_edges()), 0)
	var next := previous + 1
	var counter_out := FileAccess.open(log_directory.path_join(COUNTER_FILE), FileAccess.WRITE)
	if counter_out != null:
		counter_out.store_string(str(next))
		counter_out.flush()
		counter_out.close()
	else:
		push_warning("Could not persist the playtest run number; deriving it from existing CSV files.")
		next = _count_csv_files() + 1
	return next


func _count_csv_files() -> int:
	var directory := DirAccess.open(log_directory)
	if directory == null:
		return 0
	var count := 0
	directory.list_dir_begin()
	var file_name := directory.get_next()
	while not file_name.is_empty():
		if not directory.current_is_dir() and file_name.begins_with("PlayTestAt_") and file_name.ends_with(".csv"):
			count += 1
		file_name = directory.get_next()
	directory.list_dir_end()
	return count


func _new_session_path() -> String:
	var unix_time := int(Time.get_unix_time_from_system())
	while true:
		var value := Time.get_datetime_dict_from_unix_time(unix_time)
		var timestamp := "%04d%02d%02d%02d%02d%02d" % [
			value.year, value.month, value.day, value.hour, value.minute, value.second
		]
		var path := "%s/PlayTestAt_%s.csv" % [log_directory, timestamp]
		if not FileAccess.file_exists(path):
			return path
		unix_time += 1
	return ""


func _report_failure(message: String) -> void:
	push_error(message)
	session_status.emit(message, false, _run_number)
