class_name EchoBlobGroup
extends Node2D
## Blobs that are helped together. Put EchoBlob instances as children.
##
## SAME_WAVE - members share one colour; ONE wave must reach all of them
##             (e.g. blobs around a rock: find the spot where a single Ping touches all).
## CLUSTER   - members of different colours huddled together; each needs its own note,
##             in any order, no time limit. A chord holding their notes does it in one Ping.

signal resolved(group: EchoBlobGroup)

enum Mode {
	SAME_WAVE,
	CLUSTER,
	TOGETHER,  ## shy chorus: ONE wave must wake them all; a startle resets them all; freed together
	TIME_WINDOW,  ## each colour stays lit for `window_seconds` after its most recent matching ping
}

@export var mode: Mode = Mode.SAME_WAVE
@export var interaction_id := ""
## How long a partial SAME_WAVE mark stays visible before the blob feels alone again.
@export_range(0.3, 4.0, 0.1) var partial_mark_duration := 1.6
@export var draw_links := true
## TIME_WINDOW: always long enough to do it note by note (chords only make it easier).
@export_range(4.0, 30.0, 0.5) var window_seconds := 13.0
var _window_hits: Dictionary = {}

var members: Array[EchoBlob] = []
var failed_attempts := 0
var _failed_wave_ids: Array[int] = []
var _resolved := false
var _wave_hits: Dictionary = {}
var _wave_remaining: Dictionary = {}
var _cluster_hits: Dictionary = {}
var _time := 0.0
var _interaction_tracking_started := false
var _interaction_tracking_finished := false


func _ready() -> void:
	for child in get_children():
		if child is EchoBlob:
			var blob := child as EchoBlob
			blob.group = self
			members.append(blob)
	var all_freed := not members.is_empty()
	for member in members:
		all_freed = all_freed and member.is_freed()
	_resolved = all_freed


func is_resolved() -> bool:
	return _resolved


func record_failed_attempt(source: EchoBlob, wave_id: int = 0) -> void:
	if _resolved or (wave_id != 0 and _failed_wave_ids.has(wave_id)):
		return
	if wave_id != 0:
		_failed_wave_ids.append(wave_id)
		if _failed_wave_ids.size() > 16:
			_failed_wave_ids.pop_front()
	failed_attempts += 1
	if failed_attempts == EchoBlob.FAILURES_BEFORE_MIME:
		source.queue_interaction_mime()


func should_play_completion_sound(member: EchoBlob) -> bool:
	return members.is_empty() or members[0] == member


func begin_interaction_tracking() -> void:
	if _interaction_tracking_started or interaction_id.is_empty():
		return
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	_interaction_tracking_started = true
	var npc_ids: Array[String] = []
	for member in members:
		npc_ids.append(member._playtest_npc_id())
	logger.call("record_interaction_started", interaction_id, npc_ids)


func _finish_interaction_tracking() -> void:
	if not _interaction_tracking_started or _interaction_tracking_finished:
		return
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null or not bool(logger.call("is_session_active")):
		return
	_interaction_tracking_finished = true
	var npc_ids: Array[String] = []
	for member in members:
		npc_ids.append(member._playtest_npc_id())
	logger.call("record_interaction_finished", interaction_id, npc_ids)


func on_member_pinged(blob: EchoBlob, matched: bool, wave_id: int) -> void:
	if _resolved or not matched or mode == Mode.TOGETHER:
		return
	match mode:
		Mode.SAME_WAVE:
			var hits := _record_wave_hit(blob, wave_id)
			blob.group_mark = 1.0
			if hits.size() >= members.size():
				_resolve()
			else:
				blob.play_interaction_feedback("progress", 0.55)
		Mode.CLUSTER:
			_cluster_hits[blob] = true
			blob.group_mark = 1.0
			if _cluster_hits.size() >= members.size():
				_resolve()
			else:
				blob.play_interaction_feedback("progress", 0.55)
				blob._ready_player_for_next_note()
		Mode.TIME_WINDOW:
			_window_hits[blob] = window_seconds
			blob.group_mark = 1.0
			blob.group_window_ratio = 1.0
			if _window_hits.size() >= members.size():
				_resolve()
			else:
				blob.play_interaction_feedback("progress", 0.55)
				blob._ready_player_for_next_note()


func _record_wave_hit(blob: EchoBlob, wave_id: int) -> Dictionary:
	if not _wave_hits.has(wave_id):
		_wave_hits[wave_id] = {}
	var hits: Dictionary = _wave_hits[wave_id]
	hits[blob] = true
	_wave_remaining[wave_id] = partial_mark_duration
	return hits


## Shy chorus: only a single wave that reaches every sleeping member wakes them.
func on_chorus_pinged(blob: EchoBlob, wave_id: int) -> void:
	if _resolved:
		return
	var hits := _record_wave_hit(blob, wave_id)
	var sleeping := 0
	for member in members:
		if member.state == EchoBlob.State.LOST:
			sleeping += 1
	if hits.size() >= sleeping:
		_wave_hits.clear()
		_wave_remaining.clear()
		for member in members:
			member.group_mark = 0.0
			member.wake_up()
	else:
		blob.stir()


## Startle one and the whole chorus starts its calm over again.
func on_chorus_startled(source: EchoBlob) -> void:
	for member in members:
		if member != source and member.state == EchoBlob.State.WAKING:
			member.startle(false)


func _process(delta: float) -> void:
	_time += delta
	if not _resolved and not _wave_hits.is_empty():
		_update_wave_marks(delta)
	if mode == Mode.TOGETHER and not _resolved:
		var all_freed := true
		for member in members:
			all_freed = all_freed and member.is_freed()
		if all_freed:
			_resolved = true
			failed_attempts = 0
			_failed_wave_ids.clear()
			_finish_interaction_tracking()
			resolved.emit(self)
	if not _resolved and not _window_hits.is_empty():
		_update_window_marks(delta)
	queue_redraw()


func _update_window_marks(delta: float) -> void:
	for member: EchoBlob in _window_hits.keys():
		var remaining: float = _window_hits[member] - delta
		if remaining <= 0.0:
			_window_hits.erase(member)
			member.group_mark = 0.0
			member.group_window_ratio = -1.0
			record_failed_attempt(member)
			member.droop()
		else:
			_window_hits[member] = remaining
			member.group_window_ratio = remaining / window_seconds


func _update_wave_marks(delta: float) -> void:
	for member in members:
		member.group_mark = 0.0
	for wave_id in _wave_remaining.keys():
		var remaining: float = _wave_remaining[wave_id] - delta
		var hits: Dictionary = _wave_hits[wave_id]
		if remaining <= 0.0:
			var first_hit: EchoBlob = hits.keys()[0]
			record_failed_attempt(first_hit, wave_id)
			first_hit.droop()
			_wave_remaining.erase(wave_id)
			_wave_hits.erase(wave_id)
		else:
			_wave_remaining[wave_id] = remaining
			for member: EchoBlob in hits:
				member.group_mark = maxf(member.group_mark, remaining / partial_mark_duration)


func _resolve() -> void:
	_resolved = true
	failed_attempts = 0
	_failed_wave_ids.clear()
	_window_hits.clear()
	_wave_hits.clear()
	_wave_remaining.clear()
	_finish_interaction_tracking()
	for member in members:
		member.free_blob()
	resolved.emit(self)


func _draw() -> void:
	if not draw_links or members.size() < 2:
		return
	# Soft threads between visible members: a hint that they belong together.
	for index in range(members.size()):
		if members.size() == 2 and index == 1:
			break
		var first := members[index]
		var second := members[(index + 1) % members.size()]
		if not _is_shown(first) or not _is_shown(second):
			continue
		var alpha := minf(first.modulate.a, second.modulate.a)
		var lit := maxf(first.group_mark, second.group_mark)
		if _resolved:
			lit = 0.6 + sin(_time * 2.5) * 0.2
		var color := first._display_color().lerp(second._display_color(), 0.5)
		_draw_dotted(to_local(first.global_position), to_local(second.global_position), Color(color, (0.18 + lit * 0.6) * alpha), 2.0 + lit * 1.5)


func _is_shown(blob: EchoBlob) -> bool:
	return blob.visible and blob.modulate.a > 0.05


func _draw_dotted(start: Vector2, finish: Vector2, color: Color, width: float) -> void:
	var length := start.distance_to(finish)
	var direction := (finish - start) / maxf(length, 0.001)
	var distance := fmod(_time * 18.0, 18.0)
	while distance < length:
		var segment_end := minf(distance + 9.0, length)
		draw_line(start + direction * distance, start + direction * segment_end, color, width, true)
		distance += 18.0
