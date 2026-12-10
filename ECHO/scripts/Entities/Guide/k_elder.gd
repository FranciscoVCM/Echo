class_name KElder
extends VassalBody
## The Spring's elder. K shares the guardian silhouette and never obstructs travel.

const REST := Vector2(0, -150)
const RADIUS := 230.0
const TALK_MARGIN := 140.0
const REVEAL_OUT := 1.8
const REVEAL_HOLD := 1.0
const REVEAL_BACK := 1.1
const ENDING_SEQUENCE := "ending"
const INITIAL_COLOR := Color(0.10, 0.10, 0.12)
const RESTORED_COLOR := Color(0.05, 0.05, 0.07)

const GREETINGS := {
	0: [
		"Welcome to the Spring. I have been listening for footsteps.",
		"I am K. The Spring remembers every voice that passes through.",
	],
	1: [
		"I heard %s return. Even here, the water sounds a little different.",
		"The Spring carries %s again. I wondered when I would hear it.",
	],
	2: [
		"%s have found their voices again. They carry a long way together.",
		"The Spring sings with %s. I can hear the space between them filling.",
	],
	3: [
		"The Spring sounds different now. Sometimes I stay still just to hear it.",
		"Welcome back. The colours keep changing in the water.",
	],
}
const COLORS := {"C": "cyan", "M": "magenta", "Y": "yellow"}
const AREA_NAMES := {
	"clearing": "the Clearing", "som": "the Echo Valley",
	"tato": "the Forest of Touch", "vista": "the Caves of Sight",
}
const AREA_HINTS := {
	"som": "West of here, the Echo Valley carries voices farther than you'd think.",
	"tato": "To the north, the Forest of Touch is never quite still.",
	"vista": "The Caves of Sight lie east. Give your eyes time to settle there.",
}
const QUIET_HINTS := [
	"Some voices only come when there is room for the quiet.",
	"The smallest voices can be easier to hear if you slow down.",
]
const FEEDBACK := {
	"clear_notes": [
		"Your notes land true. Many voices hear you at once.",
		"I hear how closely you listen before you answer.",
	],
	"repeated_tries": [
		"Some voices took many tries. Listening is also an answer.",
		"You have met some difficult voices. There is time to hear them again.",
	],
	"patient": [
		"Word travels of someone who knows how to approach softly.",
		"The smallest voices remember when you give them room.",
	],
	"long_pause": [
		"It has been quiet for a while. A path you know can sound different the second time.",
		"The Spring has been still. There is time to listen wherever you go next.",
	],
	"quick_progress": [
		"Several voices found their way here in what felt like a single breath.",
		"One voice after another has reached the Spring. Their echoes are still close.",
	],
	"steady_progress": [
		"Colour returns slowly, the way dawn takes its time.",
		"You have kept listening. The Spring remembers each small change.",
	],
	"area": [
		"I hear the voices you helped in %s, even from here.",
		"The Spring carries new voices from %s. They sound at home again.",
	],
	"many_helped": [
		"The voices you helped have begun to carry one another.",
		"There is a whole chorus where there used to be a few scattered notes.",
	],
	"few_helped": [
		"Even a single voice travels far enough to change this place.",
		"The little changes you made are already reaching the Spring.",
	],
	"beginning": [
		"The Spring is quiet. For now, there is room to listen.",
		"Every voice sounds a little different when you give it time.",
	],
}

var ending_locked := false
var _world: GameWorld
var _game: Node
var _nearby := false
var _showing_spring := false
var _ending_level := 1


func setup(world: GameWorld) -> void:
	_world = world
	_game = world.get_node("/root/Game")
	name = "K"
	letter = "K"
	position = REST
	radius = RADIUS
	grey_until_freed = false
	always_visible = true
	completed = _game.is_vassal_freed("K")
	glow = 1.0 if completed else 0.3
	base_color = RESTORED_COLOR if completed else INITIAL_COLOR
	visible = not completed  # K gave itself to the world at the end


func _ready() -> void:
	super._ready()
	collision_layer = 0
	# Always under the player (and other creatures): K is huge, and with y-sorting the
	# player was sometimes drawn behind it.
	z_index = -1
	remove_from_group("ping_blobs")
	_world.dialogue.finished.connect(_on_dialogue_finished)


func _exit_tree() -> void:
	# The shot's tween cannot finish if the campaign is closed from the pause menu.
	if _showing_spring:
		CameraReveal.running = false


func update_interaction(in_spring: bool) -> bool:
	if is_gone():
		_nearby = false
		return false
	if in_spring:
		show_spring_overview()
	var nearby := in_spring and _world.player.controls_enabled and _in_talk_range()
	if nearby and not _nearby:
		var key: String = _game.key_label("echo_dialogue")
		_world.hud.show_message("Press %s to talk to K." % key, 5.0)
	_nearby = nearby
	return nearby


func show_spring_overview() -> void:
	if _game.progress.get("spring_seen", false) or CameraReveal.running or not _world.player.controls_enabled:
		return
	_game.progress["spring_seen"] = true
	_game.save_game()
	_world.fov.add_temporary_light(global_position, 900.0, 1.0, 5.2)
	_showing_spring = true
	await CameraReveal.play(self, _world.player, global_position, 0.45, REVEAL_OUT, REVEAL_HOLD, REVEAL_BACK, 1.0)
	_showing_spring = false


func talk() -> void:
	if _world.current_region != "hub" or not _world.player.controls_enabled or not _in_talk_range():
		return
	if _world.dialogue.is_busy() or ending_locked or is_gone():
		return
	var guardians: Array[String] = []
	for guardian in COLORS:
		if _game.is_vassal_freed(guardian):
			guardians.append(COLORS[guardian])
	if guardians.size() == 3 and not completed:
		start_ending()
		return
	var previous: Array = _game.progress.get("k_last_lines", [])
	var greetings: Array = GREETINGS[guardians.size()]
	if guardians.size() in [1, 2]:
		greetings = _with_detail(greetings, " and ".join(guardians))
	var lines := [_pick(greetings, previous), _feedback_line(previous)]
	if guardians.size() < 3:
		lines.append(_hint_line(previous))
	lines = capitalised(lines)
	_remember(lines)
	_world.dialogue.say(lines, "K")


## Every K line starts with a capital letter, even when it opens with a colour name.
static func capitalised(lines: Array) -> Array:
	var result := []
	for line in lines:
		var text := str(line)
		result.append(text.left(1).to_upper() + text.substr(1) if not text.is_empty() else text)
	return result


func _in_talk_range() -> bool:
	return global_position.distance_squared_to(_world.player.global_position) < (radius + TALK_MARGIN) ** 2


func _feedback_line(previous: Array) -> String:
	var stats: Dictionary = _game.progress["stats"]
	var candidates: Array = []
	var matched := int(stats.get("matched_blob_notes", 0))
	var missed := int(stats.get("missed_blob_notes", 0))
	var wrong := int(stats.get("wrong_notes", 0))
	var disruptions := int(stats.get("startles", 0)) + int(stats.get("scares", 0))
	var many_misses := missed >= 4 and missed > matched
	var legacy_retries := matched + missed == 0 and wrong >= 6
	if many_misses or disruptions >= 5 or legacy_retries:
		candidates.append(FEEDBACK["repeated_tries"])
	elif matched >= 5 and float(matched) / (matched + missed) >= 0.8:
		candidates.append(FEEDBACK["clear_notes"])
	if int(stats.get("gentle_approaches", 0)) >= 3:
		candidates.append(FEEDBACK["patient"])

	var play_time := float(stats.get("play_time", 0.0))
	var last_progress := float(stats.get("last_progress_time", play_time))
	if play_time - last_progress >= 120.0:
		candidates.append(FEEDBACK["long_pause"])
	var helped := 0
	var most_helped := 0
	var strongest_area := ""
	for area in AREA_NAMES:
		var count: int = _game.freed_count_in_area(area)
		helped += count
		if count > most_helped:
			most_helped = count
			strongest_area = area
	var milestones: int = helped + _game.cmy_freed_count()
	if milestones >= 3 and last_progress > 0.0:
		var seconds_per_milestone := last_progress / milestones
		if seconds_per_milestone <= 24.0:
			candidates.append(FEEDBACK["quick_progress"])
		elif seconds_per_milestone >= 80.0:
			candidates.append(FEEDBACK["steady_progress"])
	if most_helped >= 2:
		candidates.append(_with_detail(FEEDBACK["area"], AREA_NAMES[strongest_area]))
	if helped >= 8:
		candidates.append(FEEDBACK["many_helped"])
	elif helped > 0:
		candidates.append(FEEDBACK["few_helped"])
	if candidates.is_empty():
		candidates.append(FEEDBACK["beginning"])

	var fresh_topics: Array = []
	for lines in candidates:
		if not previous.any(func(line: String) -> bool: return line in lines):
			fresh_topics.append(lines)
	var topic: Array = fresh_topics.pick_random() if not fresh_topics.is_empty() else candidates[0]
	return _pick(topic, previous)


func _hint_line(previous: Array) -> String:
	var entered: Array = _game.progress["areas_entered"]
	var hints: Array = []
	for area in AREA_HINTS:
		if area not in entered and not _game.is_vassal_freed(_game.AREA_VASSAL[area]):
			hints.append(AREA_HINTS[area])
	if hints.is_empty() or hints.any(func(line: String) -> bool: return line in previous):
		hints.append_array(QUIET_HINTS)
	return _pick(hints, previous)


func _with_detail(lines: Array, detail: String) -> Array:
	return lines.map(func(line: String) -> String: return line % detail)


func _pick(lines: Array, previous: Array) -> String:
	var fresh := lines.filter(func(line: String) -> bool: return line not in previous)
	return fresh.pick_random() if not fresh.is_empty() else lines.pick_random()


func _remember(lines: Array) -> void:
	_game.progress["k_last_lines"] = lines
	_game.save_game()


func start_ending(level: int = -1) -> void:
	if ending_locked:
		return
	_ending_level = _world.bloom_level() if level < 0 else level
	ending_locked = true
	_world.player.controls_enabled = false
	_world.emitter.input_enabled = false
	_world.dialogue.clear()
	stop_glide()
	position = REST
	var previous: Array = _game.progress.get("k_last_lines", [])
	var lines := capitalised(ElderSpeech.lines(_ending_level, _feedback_line(previous), journey_stats()))
	_remember(lines)
	_world.dialogue.say(lines, "K", ENDING_SEQUENCE)


## The numbers K mentions in the closing speech.
func journey_stats() -> Dictionary:
	var stats: Dictionary = _game.progress["stats"]
	var totals := _world.blob_totals()
	var by_area := {}
	for area in ["clearing", "som", "tato", "vista"]:
		var total: int = _world.area_total(area)
		if total > 0:
			by_area[area] = [_world.area_freed(area), total]
	return {
		"helped": totals.x, "total": totals.y, "by_area": by_area,
		"pings": int(stats.get("pings", 0)), "play_minutes": int(float(stats.get("play_time", 0.0)) / 60.0),
		"scares": int(stats.get("scares", 0)) + int(stats.get("startles", 0)),
		"gentle": int(stats.get("gentle_approaches", 0)),
	}


func _on_dialogue_finished(sequence: String) -> void:
	if sequence != ENDING_SEQUENCE or not ending_locked:
		return
	completed = true
	_game.progress["ended"] = true
	var totals := _world.blob_totals()
	_game.progress["ending_blobs"] = [totals.x, totals.y]
	_game.free_vassal("K")
	_world.bloom.set_level(0)
	# K swells with every colour it kept, then bursts and is gone.
	var swell := create_tween()
	swell.tween_property(self, "glow", 1.0, 0.4)
	swell.parallel().tween_property(self, "scale", Vector2(1.18, 1.18), 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	swell.parallel().tween_property(self, "base_color", RESTORED_COLOR.lerp(Color(0.6, 0.6, 0.7), 0.5), 1.5)
	swell.tween_callback(_burst)
	var card_delay: float = 1.5 + 4.0 + (WorldBloom.BURST_HOLD[_ending_level] + 3.0 if WorldBloom.BURST_ZOOM[_ending_level] < 1.0 else 0.0)
	swell.tween_interval(card_delay - 1.5)
	swell.tween_callback(func() -> void:
		ending_locked = false
		var card := EndingScreen.new()
		card.world = _world
		_world.add_child(card))


func _burst() -> void:
	visible = false
	scale = Vector2.ONE
	_world.world_bloom.play_burst(_ending_level, global_position)
	_world.world_bloom.place_k_mark()
	_world.hud.show_message("K gave all of its colour back to the world.", 6.0)
	_game.save_game()


## After the ending K is gone (its colour is everywhere now).
func is_gone() -> bool:
	return completed and not ending_locked
