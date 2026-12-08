class_name GameWorld
extends Node2D
## The whole Echo world: Clareira (tutorial with K) -> Nascente (hub) -> three sense areas
## (any order) -> vassals C/M/Y -> K's final challenge -> ending.

const CURRENT_SCENE := preload("res://scripts/Environment/AirCurrentZone/AirCurrentZone.tscn")

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const ENDING_SCRIPT: Script = preload("res://scripts/UI/Screens/ending_screen.gd")
const PAUSE_SCRIPT: Script = preload("res://scripts/UI/Menus/pause_menu.gd")
const DEBUG_SCRIPT: Script = preload("res://scripts/UI/Debug/debug_panel.gd")
const DEMO_END_CARD_SCRIPT: Script = preload("res://scripts/Demo/demo_end_card.gd")
const DEMO_LAYOUT_SCRIPT: Script = preload("res://scripts/Demo/demo_layout.gd")
const DEMO_CONTENT_SCRIPT: Script = preload("res://scripts/Demo/demo_content.gd")
const AMBIENT_PARTICLES_SCRIPT: Script = preload("res://scripts/Environment/ambient_particles.gd")
## K is the black ink: once it is back, the Nascente turns deep black.
const BLACK_NASCENTE := Color(0.11, 0.11, 0.13)
## Where K rests at the end: the top of the sanctum (where the touch stage happens).
const K_REST := Vector2(0, -150)
const VASSAL_COLORS := {"C": Color(0.1, 0.85, 0.95), "M": Color(0.95, 0.22, 0.66), "Y": Color(1.0, 0.9, 0.15)}

var geometry: WorldGeometry
@export var demo_mode := false
var player: PlayerController
var emitter: PingEmitter
var fov: EchoFov
var _ambient_particles: Node2D
var _exterior_darkness := 0.0
var grading: ColorGrading
var bloom: ColorBloom
var hud: EchoHud
var dialogue: DialogueBox
var k_body: VassalBody
var vassals: Dictionary = {}
var current_region := ""

var _game: Node
var _creatures: Node2D
var _area_blobs: Dictionary = {"clearing": [], "vista": [], "som": [], "tato": []}
var _clearing_gate: MembraneGate
var _sanctum_gate: MembraneGate
var _chord_mode := false
var _debug_chords_enabled := false
var _final_stage := -1
var _final_fragments: Array[EchoBlob] = []
var _final_trio: EchoBlobGroup
const DARK_PING_VISION_BONUS := 13.0
var _pause_menu: CanvasLayer
var _suspending := false
var _demo_reset_confirmation: ConfirmationDialog
var companion: KCompanion
var currents: Array[CurrentZone] = []
var _intro_running := false
var _challenge_time := 0.0
const VASSAL_HINTS := {
	"C": [
		"Vai até cada pedra e chama-a de perto: cada uma toca a sua nota. Qual delas soa como a primeira nota da canção?",
		"Toca as pedras pela ordem da canção, uma de cada vez. Se te perderes, chama a vassala e ela canta outra vez.",
	],
	"Y": [
		"As faíscas estão escondidas aqui no escuro. Só um ping as revela.",
		"Quando as três faíscas voltarem, chama-a pela cor dela: o amarelo.",
	],
	"M": [
		"Ela assusta-se se chegares depressa, ou se gritares. Mantém %s para andar devagar.",
		"Fica junto dela, quieta, até os espinhos baixarem. Depois, um ping curto e de perto.",
	],
}
## [pattern, center, area] of the hand-made advanced challenges (for K's first-sight nudges).
var _set_piece_spots: Array = []
var _finale_gates: Array[MembraneGate] = []
## DEBUG: shows a given bloom level regardless of how many blobs were helped (-1 = real).
var _bloom_override := -1
## While the ending plays (explosion + K's words), no other dialogue may cut in.
var _ending_lock := false
var _celebration_id := 0
## Extra vision while the level-4 explosion plays (the fog lifts, the camera pulls back).
var _vision_boost := 0.0


func _ready() -> void:
	add_to_group("game_world")
	_game = get_node("/root/Game")
	var ost_stream := load("res://assets/audio/music/placeholder_ost.mp3") as AudioStreamMP3
	if ost_stream != null:
		ost_stream.loop = true
		var ost_player := AudioStreamPlayer.new()
		ost_player.name = "PlaceholderOST"
		ost_player.stream = ost_stream
		ost_player.bus = "Music"
		ost_player.volume_db = -11.7
		ost_player.add_to_group("game_music_player")
		ost_player.process_mode = Node.PROCESS_MODE_ALWAYS  # keeps playing under menus / end card
		add_child(ost_player)
		ost_player.play()
	_creatures = Node2D.new()
	_creatures.name = "Creatures"
	_creatures.y_sort_enabled = true
	add_child(_creatures)
	geometry = WorldGeometry.new()
	geometry.name = "Geometry"
	geometry.depth_sort_parent = _creatures
	add_child(geometry)
	var layout: Array = DEMO_LAYOUT_SCRIPT.regions() if demo_mode else WorldLayout.regions()
	if not demo_mode and _game.is_vassal_freed("K"):
		for region in layout:
			if region["name"] == "hub":
				region["floor_color"] = BLACK_NASCENTE
	geometry.build(layout)
	_spawn_currents()
	_scatter_flora()
	grading = ColorGrading.new()
	add_child(grading)
	var rects: Array = [Rect2(-2000.0, -1600.0, 4000.0, 3200.0)] if demo_mode else []
	if not demo_mode:
		for area in ["vista", "som", "tato"]:
			rects.append(_region_rect(area))
	grading.set_area_rects(rects)
	bloom = ColorBloom.new()
	bloom.name = "Bloom"
	add_child(bloom)
	if not demo_mode:
		bloom.build(geometry)
	var ambient_layer := CanvasLayer.new()
	ambient_layer.name = "AmbientParticleLayer"
	ambient_layer.layer = 2
	ambient_layer.follow_viewport_enabled = true
	_ambient_particles = AMBIENT_PARTICLES_SCRIPT.new() as Node2D
	_ambient_particles.name = "AmbientParticles"
	ambient_layer.add_child(_ambient_particles)
	add_child(ambient_layer)
	var ping_layer := CanvasLayer.new()
	ping_layer.name = "PingLayer"
	ping_layer.layer = 2
	ping_layer.follow_viewport_enabled = true
	ping_layer.add_to_group("ping_wave_layer")
	add_child(ping_layer)

	_spawn_player()
	fov = EchoFov.new()
	fov.name = "Fog"
	fov.target = player
	fov.add_to_group("player_fov")
	add_child(fov)
	fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
	hud = EchoHud.new()
	add_child(hud)
	if demo_mode:
		EchoBlob.hush = false

		#Intro setup
		var demo_intro := DemoIntro.new()
		demo_intro.setup(player, emitter)
		add_child(demo_intro)

		#Lock player actions
		player.controls_enabled = false
		emitter.input_enabled = false

		_pause_menu = PAUSE_SCRIPT.new()
		add_child(_pause_menu)
		var playtest_logger := get_node_or_null("/root/PlaytestLogger")
		if playtest_logger != null:
			var status_signal: Signal = playtest_logger.get("session_status")
			if not status_signal.is_connected(_on_playtest_session_status):
				status_signal.connect(_on_playtest_session_status)
			playtest_logger.call("start_session")
		emitter.ping_tone_changed.connect(func(_index: int, _name: String, _frequency: float) -> void: _apply_tone())
		_apply_tone()
		var demo_content: Node = DEMO_CONTENT_SCRIPT.new()
		demo_content.set("creatures", _creatures)
		demo_content.set("geometry", geometry)
		demo_content.set("player", player)
		demo_content.set("currents", currents)
		demo_content.connect("all_interactions_completed", _on_demo_interactions_completed)
		demo_content.connect("vassal_freed", _on_demo_vassal_freed)
		add_child(demo_content)
		demo_content.call("build")
		fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
		return
	dialogue = DialogueBox.new()
	add_child(dialogue)
	dialogue.finished.connect(_on_dialogue_finished)
	_pause_menu = PAUSE_SCRIPT.new()
	add_child(_pause_menu)
	var debug_panel: CanvasLayer = DEBUG_SCRIPT.new()
	debug_panel.set("world", self)
	add_child(debug_panel)

	_spawn_clearing()
	for area in _game.AREAS:
		for spec in SetPieces.for_area(area):
			var center := Vector2.ZERO
			for blob in EncounterSpawner.spawn(spec, _creatures, geometry):
				_register_blob(blob, area)
				center += blob.position
			center /= maxf(spec["blobs"].size(), 1)
			var pattern: String = spec.get("pattern", "")
			if str(spec["id"]).ends_with("current"):
				pattern = "current"
			_set_piece_spots.append([pattern, center, area])
	for area in _game.AREAS:
		var saved: Array = _game.progress["area_specs"].get(area, [])
		if not saved.is_empty():
			_spawn_area(area, saved)
	_spawn_vassals()
	_spawn_k()
	_spawn_gates()
	if _game.is_vassal_freed("K"):
		bloom.set_level(bloom_level())
	_update_grading(false)
	companion = KCompanion.new(self)
	add_child(companion)
	_game.chord_unlocked.connect(_on_chord_unlocked)
	emitter.ping_tone_changed.connect(func(_i: int, _n: String, _f: float) -> void: _apply_tone())
	emitter.ping_emitted.connect(_on_player_ping)
	_apply_tone()
	_refresh_area_ease()
	if not _game.progress["clearing_done"] and not _game.dialogue_seen("intro"):
		# No pinging until the opening speech is over (so nothing is solved before it's taught).
		emitter.input_enabled = false
		_intro_running = true
		_say_once("intro", [
			"...Olá, pequena. Consegues ouvir-me?",
			"Este mundo perdeu a cor. E as blobs perderam-se umas das outras.",
			"Mexe-te com %s %s %s %s. Para chamar, mantém %s e larga: é o teu ping." % [_key("echo_up"), _key("echo_left"), _key("echo_down"), _key("echo_right"), _key("echo_ping")],
		])
	elif _game.progress["clearing_done"]:
		hud.show_message(_region_title(geometry.region_at(player.global_position)), 3.0)
	#for current in get_tree().get_nodes_in_group("currents"):
		#current.push(player, 0.0)


## Demo only: back to the title screen without losing anything. The world is taken out of
## the tree and kept by Game; the title screen offers "Resume Demo".
func leave_demo_to_menu() -> void:
	var tree := get_tree()
	tree.paused = false
	_suspending = true
	_game.suspended_demo = self
	var title := (load("res://scenes/ui/title_screen.tscn") as PackedScene).instantiate()
	tree.root.add_child(title)
	tree.current_scene = title
	get_parent().remove_child(self)
	_suspending = false


## Comes back from the title screen exactly as it was left.
func resume_demo_from_menu() -> void:
	player.controls_enabled = true
	if not _locked_by_vassal():
		emitter.input_enabled = true


func _locked_by_vassal() -> bool:
	var vassal := get_tree().get_first_node_in_group("vassal_b")
	return vassal != null and bool(vassal.get("_locked_input"))


## A suspended demo that will never be resumed: close its playtest log and free it.
func discard_suspended() -> void:
	var playtest_logger := get_node_or_null("/root/PlaytestLogger")
	if playtest_logger != null:
		playtest_logger.call("end_session", false)
	free()


func _exit_tree() -> void:
	if not demo_mode or _suspending:
		return
	var playtest_logger := get_node_or_null("/root/PlaytestLogger")
	if playtest_logger != null:
		playtest_logger.call("end_session", false)


func _on_playtest_session_status(message: String, _active: bool, _run_number: int) -> void:
	if hud != null and is_instance_valid(hud):
		hud.show_message(message, 6.0)


## Every blob interaction of the demo is solved: the world gets its colour back.
## (Chord mode is the reward for vassal B only.)
func _on_demo_interactions_completed() -> void:
	if not demo_mode:
		return
	hud.show_message("Every blob has been heard.", 4.0)


## Vassal B is freed: end of the demo, and chord mode unlocks. The card always invites you to keep exploring; if some blobs are
## still waiting it hints at it without saying so outright.
func _on_demo_vassal_freed(all_done: bool) -> void:
	if not demo_mode:
		return
	_debug_chords_enabled = true
	_apply_tone()
	player.controls_enabled = false
	emitter.input_enabled = false
	var end_card := DEMO_END_CARD_SCRIPT.new() as CanvasLayer
	var message := "End of Demo. Thank you for playing our game!\nYou have unlocked chord mode (Q).\n\n"
	if all_done:
		message += "Every blob has been heard. Feel free to keep exploring."
	else:
		message += "Still, some voices out there have not been answered yet... Keep exploring."
	end_card.set("message", message)
	end_card.connect("continue_pressed", _on_demo_end_continue_pressed)
	add_child(end_card)
	get_tree().paused = true


func _on_demo_end_continue_pressed() -> void:
	get_tree().paused = false
	player.controls_enabled = true
	emitter.input_enabled = true
	hud.show_message("Q for chord mode", 4.0)


func _key(action: String) -> String:
	return _game.key_label(action)


func _region_rect(region_name: String) -> Rect2:
	var polygons: Array = geometry.region_data(region_name).get("polygons", [])
	if polygons.is_empty():
		return Rect2()
	var rect := Rect2((polygons[0] as PackedVector2Array)[0], Vector2.ZERO)
	for polygon in polygons:
		for point in polygon:
			rect = rect.expand(point)
	return rect


# --- Building ---------------------------------------------------------------------------

func _scatter_flora() -> void:
	var container := Node2D.new()
	container.name = "Flora"
	add_child(container)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for region in geometry.regions:
		var palette: Array = region.get("flora", [Color(0.5, 0.8, 0.6)])
		var target := 14 if region["name"] in ["clearing", "hub"] else 34
		var placed := 0
		var attempts := 0
		while placed < target and attempts < target * 20:
			attempts += 1
			var polygon: PackedVector2Array = region["polygons"][rng.randi() % region["polygons"].size()]
			var bounds := Rect2(polygon[0], Vector2.ZERO)
			for point in polygon:
				bounds = bounds.expand(point)
			var at := Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))
			if not Geometry2D.is_point_in_polygon(at, polygon) or not geometry.is_walkable(at, 50.0):
				continue
			if region["name"] == "hub" and at.length() < 360.0:
				continue  # keep the sanctum clear for K's finale
			var patch := FloraPatch.new()
			patch.position = at
			patch.flora_color = palette[rng.randi() % palette.size()]
			patch.count = rng.randi_range(4, 9)
			patch.spread = rng.randf_range(30.0, 70.0)
			patch.bulb_size = rng.randf_range(5.0, 10.0)
			patch.seed_value = rng.randi()
			patch.restoration = 1.0
			container.add_child(patch)
			patch.z_index = -6
			placed += 1


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as PlayerController
	player.name = "Player"
	player.collision_mask = 3
	var start: Vector2
	if demo_mode:
		start = geometry.region_data("demo")["markers"]["start"]
	else:
		start = geometry.region_data("clearing")["markers"]["start"]
		if _game.progress["clearing_done"]:
			start = geometry.region_data("hub")["markers"]["test_start"]
	player.position = start
	_creatures.add_child(player)
	var camera := Camera2D.new()
	camera.name = "Camera2D"
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	camera.zoom = Vector2(1.15, 1.15)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	player.add_child(camera)
	camera.make_current()
	emitter = player.get_node("PingEmitter") as PingEmitter
	emitter.tone_count = 8
	emitter.chord_range_factor = 0.6  # chords carry three notes but reach less far
	var preview := emitter.get_node_or_null("TonePreview") as AudioStreamPlayer
	if preview != null:
		preview.volume_db = 5.0  # your own voice should stand out over the world's
	player.collision_mask = 2 | 1 | WorldGeometry.WATER_LAYER
	# A longer dash than the lab default: currents are crossed with it.
	player.max_dash_speed = 1000.0
	player.max_dash_duration = 0.40
	EchoBlob.player = player
	EchoBlob.always_show_note_names = _game.settings["note_names_always"]


func spawn_blob(data: Dictionary, area: String) -> EchoBlob:
	var blob := EncounterSpawner.make_blob(data, area)
	_creatures.add_child(blob)
	return blob


func _spawn_currents() -> void:
	for region in geometry.regions:
		for data in region.get("currents", []):
			var current: CurrentZone = CURRENT_SCENE.instantiate()
			current.position = data[0]
			current.size = data[1]
			current.rotation_degrees = data[2]
			add_child(current)
			currents.append(current)


func _physics_process(delta: float) -> void:
	for current in currents:
		current.push(player, delta)


func area_freed(area: String) -> int:
	var count := 0
	for blob in _area_blobs.get(area, []):
		if blob.is_freed():
			count += 1
	return count


func area_total(area: String) -> int:
	return _area_blobs.get(area, []).size()


## Creatures that must be helped before the guardian wakes (not all of them).
func area_needed(area: String) -> int:
	return ceili(area_total(area) * _game.AREA_WAKE_RATIO)


func area_ready(area: String) -> bool:
	if _game.progress["area_specs"].get(area, []).is_empty():
		return false
	return area_freed(area) >= area_needed(area)


func region_title(region: String) -> String:
	return _region_title(region)


func say_once(key: String, lines: Array, speaker: String = "K") -> void:
	_say_once(key, lines, speaker)


func _spawn_clearing() -> void:
	var m: Dictionary = geometry.region_data("clearing")["markers"]
	var specs := [
		{"id": "clearing:fa", "area": "clearing", "blobs": [{"id": "clearing:fa", "pos": _p(m["fa"]), "note": 3, "need": "NOTE"}]},
		{"id": "clearing:mi", "area": "clearing", "blobs": [{"id": "clearing:mi", "pos": _p(m["mi"]), "note": 2, "need": "NOTE"}]},
		{"id": "clearing:shy", "area": "clearing", "blobs": [{"id": "clearing:shy", "pos": _p(m["shy"]), "note": 0, "need": "SHY", "shy_silence": 5.0}]},
		{"id": "clearing:pair", "area": "clearing", "group": "same_wave", "blobs": [
			{"id": "clearing:pair_a", "pos": _p(m["pair_a"]), "note": 4, "need": "NOTE"},
			{"id": "clearing:pair_b", "pos": _p(m["pair_b"]), "note": 4, "need": "NOTE"},
		]},
		{"id": "clearing:stim", "area": "clearing", "blobs": [{"id": "clearing:stim", "pos": _p(m["stim"]), "note": 1, "need": "STIMULATED", "hits": 3, "stim_window": 9.0}]},
		{"id": "clearing:hidden", "area": "clearing", "blobs": [{"id": "clearing:hidden", "pos": _p(m["hidden"]), "note": 5, "need": "NOTE", "hidden": true}]},
	]
	for spec in specs:
		for blob in EncounterSpawner.spawn(spec, _creatures, geometry):
			_register_blob(blob, "clearing")


func _p(point: Vector2) -> Array:
	return [point.x, point.y]


func _spawn_area(area: String, specs: Array) -> void:
	for spec in specs:
		if spec.get("group", "") in ["cluster", "same_wave", "window"]:
			var center := Vector2.ZERO
			for data in spec["blobs"]:
				center += Vector2(data["pos"][0], data["pos"][1])
			_set_piece_spots.append([spec["group"], center / spec["blobs"].size(), area])
		for blob in EncounterSpawner.spawn(spec, _creatures, geometry):
			_register_blob(blob, area)
	fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
	_refresh_area_ease()


func generate_area(area: String) -> void:
	if not _game.progress["area_specs"].get(area, []).is_empty():
		return
	var generator := EncounterGenerator.new(geometry, int(_game.progress["seed"]) + hash(area))
	# Balance notes against what already exists, and let owned chords influence clusters.
	for blob in _all_blobs():
		generator.note_usage[EchoNotes.pitch_class(blob.note)] += 1
	generator.owned_chords = _game.unlocked_chords()
	var specs := generator.generate_area(area, geometry.region_data(area)["sites"])
	_game.progress["area_specs"][area] = specs
	_game.save_game()
	_spawn_area(area, specs)


func _register_blob(blob: EchoBlob, area: String) -> void:
	_area_blobs[area].append(blob)
	blob.freed.connect(_on_blob_freed)


func _all_blobs() -> Array[EchoBlob]:
	var all: Array[EchoBlob] = []
	for area in _area_blobs:
		for blob in _area_blobs[area]:
			all.append(blob)
	return all


func _spawn_vassals() -> void:
	for area in _game.AREAS:
		var letter: String = _game.AREA_VASSAL[area]
		var markers: Dictionary = geometry.region_data(area)["markers"]
		var body = Vassals.create(letter, self)
		body.name = "Vassal" + letter
		body.position = markers["vassal"]
		match letter:
			"Y":
				for index in range(4):
					body.anchors.append(markers["y_anchor_%d" % index])
				for index in range(3):
					body.spark_positions.append(markers["spark_%d" % index])
			"C":
				for index in range(3):
					body.stone_positions.append(markers["stone_%d" % index])
			"M":
				for index in range(3):
					body.anchors.append(markers["m_anchor_%d" % index])
		_creatures.add_child(body)
		vassals[letter] = body
		if _game.is_vassal_freed(letter):
			body.awake = true
			body.completed = true
			body.glow = 1.0
		elif area_ready(area):
			body.call_deferred("wake")


func _spawn_k() -> void:
	k_body = VassalBody.new()
	k_body.name = "K"
	k_body.letter = "K"
	k_body.base_color = Color(0.1, 0.1, 0.12)
	k_body.radius = 34.0
	k_body.grey_until_freed = false
	k_body.always_visible = true
	k_body.glow = 0.3
	k_body.collision_layer = 0
	# K is never seen until it reveals itself during the finale.
	k_body.visible = _game.is_vassal_freed("K")
	if _game.is_vassal_freed("K"):
		k_body.position = K_REST
		k_body.radius = 80.0
		k_body.completed = true
		k_body.awake = true
		k_body.glow = 1.0
		k_body.base_color = Color(0.05, 0.05, 0.07)
	elif _game.progress["clearing_done"]:
		k_body.position = Vector2(140, 140) if _game.cmy_freed_count() < 3 else Vector2(0, 0)
	else:
		k_body.position = geometry.region_data("clearing")["markers"]["k_start"]
	_creatures.add_child(k_body)
	k_body.collision_layer = 0
	k_body.remove_from_group("ping_blobs")
	k_body.mode_completed.connect(_on_k_mode_completed)


func _spawn_gates() -> void:
	if not _game.progress["clearing_done"]:
		_clearing_gate = MembraneGate.new()
		_clearing_gate.size = Vector2(300, 44)
		_clearing_gate.position = geometry.region_data("clearing")["markers"]["gate"]
		add_child(_clearing_gate)
	if _game.cmy_freed_count() < 3:
		_sanctum_gate = MembraneGate.new()
		_sanctum_gate.size = Vector2(300, 56)
		_sanctum_gate.color = Color(0.35, 0.35, 0.4)
		_sanctum_gate.position = geometry.region_data("hub")["markers"]["sanctum_gate"]
		add_child(_sanctum_gate)


# --- Frame update -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if demo_mode:
		_update_demo_fog(delta)
		return
	var region := geometry.region_at(player.global_position)
	if region != "" and region != current_region:
		_enter_region(region)
	_update_exterior_darkness(delta)
	_update_theme(delta)
	_update_final(delta)
	_update_status()
	_update_k_pointer()
	_update_proximity_comments()
	_update_vassal_hints(delta)


func _enter_region(region: String) -> void:
	current_region = region
	hud.show_message(_region_title(region), 2.5)
	if region in _game.AREAS:
		generate_area(region)
		_game.note_area_entered(region)
		match region:
			"vista":
				_say_once("vista_intro", [
					"As Grutas da Vista. Aqui quase nada se vê.",
					"O teu ping é os teus olhos. E cada blob que ajudares aqui vai deixar-te ver mais longe.",
				])
			"som":
				_say_once("som_intro", [
					"O Vale dos Ecos. Aqui as blobs perderam a cor... mas não a voz.",
					"Ouve bem o que cantam. Compara com as tuas notas antes de responder.",
				])
			"tato":
				_say_once("tato_intro", [
					"O Bosque do Toque. Aqui sente-se mais do que se ouve.",
					"Algumas assustam-se com pressa e com barulho. Há quem só precise que fiques perto.",
				])
	elif region == "hub" and _game.progress["clearing_done"]:
		_say_once("hub_first", [
			"Esta é a Nascente. Daqui saem três caminhos: o Vale a oeste, o Bosque a norte, as Grutas a este.",
			"Em cada lugar há muitas blobs perdidas... e um vassalo adormecido.",
			"Vai pela ordem que quiseres. Entra e sai quando quiseres.",
		])


func _region_title(region: String) -> String:
	var data := geometry.region_data(region)
	return data.get("title", "")


## Checks dark-zone data on every world region, independent of the active scene layout.
func is_in_dark_zone(point: Vector2) -> bool:
	if geometry == null:
		return false
	for region in geometry.regions:
		for zone in region.get("dark_zones", []):
			var zone_polygon: PackedVector2Array = zone
			if zone_polygon.size() >= 3 and Geometry2D.is_point_in_polygon(point, zone_polygon):
				return true
		if bool(region.get("dark_region", false)):
			for region_polygon in region.get("polygons", []):
				if region_polygon.size() >= 3 and Geometry2D.is_point_in_polygon(point, region_polygon):
					return true
	return false


func _player_ping_is_propagating() -> bool:
	for candidate in get_tree().get_nodes_in_group("active_ping_waves"):
		if not candidate is PingWave:
			continue
		var wave := candidate as PingWave
		if wave.get_origin_kind() == PingWave.Origin.PLAYER and wave.get_source() == player and wave.is_propagating():
			return true
	return false


func _dark_ping_vision_bonus(fog_opacity: float) -> float:
	if player == null or fog_opacity < 0.8 or not is_in_dark_zone(player.global_position):
		return 0.0
	return DARK_PING_VISION_BONUS if _player_ping_is_propagating() else 0.0


func _update_demo_fog(delta: float) -> void:
	if fov == null or player == null or geometry == null:
		return
	_update_exterior_darkness(delta)
	var target_vision := 397.0
	var target_opacity := 0.7
	if is_in_dark_zone(player.global_position):
		target_vision = 143.0
		target_opacity = 0.97
	target_vision += _dark_ping_vision_bonus(target_opacity)
	var blend := 1.0 - exp(-delta * 2.0)
	var demo_vassal_c := _nearby_demo_vassal_c()
	if demo_vassal_c != null and demo_vassal_c.is_freed():
		target_vision = VassalB.COMPLETED_ZONE_VISION_RADIUS
		# Keep the completed zone radius fixed to avoid repeated long raycasts while it grows.
		fov.vision_radius = target_vision
	else:
		fov.vision_radius = lerpf(fov.vision_radius, target_vision, blend)
	fov.fog_opacity = lerpf(fov.fog_opacity, target_opacity, blend)


func _update_exterior_darkness(delta: float) -> void:
	if fov == null or player == null:
		return
	var dark := is_in_dark_zone(player.global_position)
	if not demo_mode and (_game.is_vassal_freed("Y") or _game.is_vassal_freed("K")):
		dark = false
	var target := 1.0 if dark else 0.0
	_exterior_darkness = lerpf(_exterior_darkness, target, 1.0 - exp(-delta * 2.0))
	fov.exterior_fog = _exterior_darkness
	if is_instance_valid(_ambient_particles):
		_ambient_particles.call("set_darkness", _exterior_darkness)


func _update_theme(delta: float) -> void:
	var vision := 397.0
	var opacity := 0.7
	match current_region:
		"clearing":
			vision = 423.0
			opacity = 0.6
		"hub":
			vision = 449.0
			opacity = 0.58
		"vista":
			var area_attunement := _area_ease("vista")
			vision = lerpf(143.0, 384.0, area_attunement)
			opacity = lerpf(0.97, 0.86, area_attunement)
			if _game.is_vassal_freed("Y"):
				vision = 436.0
				opacity = 0.66  # the light came back to the caves
		"som", "tato":
			vision = 397.0
			opacity = 0.7
	if _final_stage == 1:
		vision = 176.0
		opacity = 0.96
	if _game.is_vassal_freed("K"):
		vision = 605.0 + _vision_boost
		opacity = 0.35 - _vision_boost / 3000.0
	vision += _dark_ping_vision_bonus(opacity)
	fov.vision_radius = lerpf(fov.vision_radius, vision, 1.0 - exp(-delta * 2.0))
	fov.fog_opacity = lerpf(fov.fog_opacity, opacity, 1.0 - exp(-delta * 2.0))
	var lights: Array = []
	for blob in _area_blobs["vista"]:
		if blob.is_light_source() and blob.global_position.distance_to(player.global_position) < 1600.0:
			lights.append([blob.global_position, 190.0, 0.85])
	var y: VassalY = vassals.get("Y")
	if y != null and y.awake and y.global_position.distance_to(player.global_position) < 1800.0:
		lights.append([y.global_position, y.light_radius(), 0.9])
	fov.lights = lights


func _area_ease(area: String) -> float:
	var blobs: Array = _area_blobs.get(area, [])
	if blobs.is_empty():
		return 0.0
	var freed := 0
	for blob in blobs:
		if blob.is_freed():
			freed += 1
	return float(freed) / blobs.size()


func _area_complete(area: String) -> bool:
	var blobs: Array = _area_blobs.get(area, [])
	if blobs.is_empty():
		return false
	for blob in blobs:
		if not blob.is_freed():
			return false
	return true


func _refresh_area_ease() -> void:
	for area in ["vista", "som", "tato"]:
		var area_attunement := _area_ease(area)
		for blob in _area_blobs[area]:
			blob.attunement = area_attunement
			# Hearing area: once you are attuned enough, blobs vibrate when your note matches.
			blob.resonance_hint = area == "som" and area_attunement >= 0.35
	var c: VassalBody = vassals.get("C")
	if c != null:
		c.resonance_hint = _area_ease("som") >= 0.35


func _update_status() -> void:
	# No blob counter on purpose: the areas are for exploring, not for collecting.
	var lines: Array[String] = [_region_title(current_region)]
	# The colours are only mentioned once the first guardian has given one back.
	if _game.cmy_freed_count() > 0:
		var cmy: Array[String] = []
		var letters := ["C", "M", "Y"]
		if _final_stage >= 2 or _game.is_vassal_freed("K"):
			letters.append("K")
		for letter in letters:
			cmy.append(letter if _game.is_vassal_freed(letter) else "·")
		lines.append("Cores: " + " ".join(cmy))
	if _game.test_mode:
		lines.append("[TEST] B debug panel")
	hud.set_status("\n".join(lines))


# --- Notes and chords -------------------------------------------------------------------

func _apply_tone() -> void:
	var tone := emitter.ping_tone_index
	emitter.ping_color = EchoNotes.color_for(tone)
	var extras := PackedInt32Array()
	if _chord_mode and (_debug_chords_enabled or _game.is_chord_unlocked(EchoNotes.pitch_class(tone))):
		extras = EchoNotes.triad_extras(tone)
	emitter.chord_tone_indices = extras
	var colors: Array[Color] = []
	for degree in extras:
		colors.append(EchoNotes.color_for(degree))
	emitter.chord_colors = colors
	hud.chords_available = _debug_chords_enabled or not _game.unlocked_chords().is_empty()
	hud.set_tone(tone, extras)


func _toggle_chord() -> void:
	var pc := EchoNotes.pitch_class(emitter.ping_tone_index)
	if not _debug_chords_enabled and _game.unlocked_chords().is_empty():
		return
	if not _debug_chords_enabled and not _game.is_chord_unlocked(pc):
		var known: Array[String] = []
		for root in _game.unlocked_chords():
			known.append(EchoNotes.chord_name_for(root))
		hud.show_message("Known chords: %s. Select that note to use one." % ", ".join(known), 3.0)
		return
	_chord_mode = not _chord_mode
	_apply_tone()
	emitter.stop_note_preview()
	hud.show_message("Chord mode" if _chord_mode else "Single-note mode", 1.5)


func _on_chord_unlocked(pc: int) -> void:
	var extras := EchoNotes.triad_extras(pc)
	hud.show_message("New chord: %s (%s · %s · %s)\nSelect %s and hold %s." % [
		EchoNotes.chord_name_for(pc), EchoNotes.name_for(pc), EchoNotes.name_for(extras[0]),
		EchoNotes.name_for(extras[1]), EchoNotes.name_for(pc), _key("echo_chord")], 6.0)
	if _final_stage < 0:
		companion.on_chord_unlocked(pc)
	hud.set_tone(emitter.ping_tone_index, emitter.chord_tone_indices)


func _on_player_ping(_origin: Vector2, is_echo: bool, _charge: float, _tone: int, _frequency: float) -> void:
	if is_echo:
		return
	_game.add_stat("pings")
	if not emitter.chord_tone_indices.is_empty():
		_game.add_stat("chord_pings")
	if not _game.progress["clearing_done"]:
		_say_once("first_ping", [
			"Isso. O ping viaja, bate nas paredes... e tudo o que toca responde.",
			"Escolhe a nota com 1 a 8, ou com a roda do rato. Cada nota tem uma cor." ,
		])


func _input(event: InputEvent) -> void:
	if not (demo_mode or _game.test_mode):
		return
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B):
		return
	if _nearby_demo_vassal_c() != null:
		return
	if _debug_chords_enabled:
		return
	_debug_chords_enabled = true
	_apply_tone()
	hud.show_message("Debug chords unlocked · Q toggles modes.", 3.0)


# --- Blob events ------------------------------------------------------------------------

func _on_blob_freed(blob: EchoBlob) -> void:
	_refresh_area_ease()
	var area := blob.area
	companion.on_blob_freed(blob)
	if area == "clearing":
		if _area_complete("clearing") and not _game.progress["clearing_done"]:
			_finish_clearing()
	elif area in _game.AREAS:
		if area_ready(area):
			var vassal: VassalBody = vassals[_game.AREA_VASSAL[area]]
			if not vassal.awake:
				# Silently: nobody announces it. The player finds it awake (it looks different).
				vassal.wake()
		_check_area_full(area)
	if _game.is_vassal_freed("K"):
		_raise_bloom(blob.global_position)


func _finish_clearing() -> void:
	_game.progress["clearing_done"] = true
	_game.save_game()
	if _clearing_gate != null:
		_clearing_gate.open()
	_say_once("clearing_done", [
		"A clareira respira outra vez.",
		"Mais à frente há três lugares onde muitas blobs se perderam. Segue o caminho para norte.",
	])
	k_body.glide_to(Vector2(140, 140), 6.0)


func on_vassal_completed(letter: String) -> void:
	_game.free_vassal(letter)
	_update_grading(true)
	var vassal: VassalBody = vassals[letter]
	if letter in VASSAL_COLORS:
		bloom.restore_vassal_area(vassal.global_position, VASSAL_COLORS[letter], "vassal_%s" % letter, 900.0)
	EchoMarker.spawn(vassal.global_position, VASSAL_COLORS[letter], 90.0, get_tree(), true)
	companion.on_vassal_completed(letter)
	var color_name: String = {"C": "o ciano", "M": "o magenta", "Y": "o amarelo"}[letter]
	hud.show_message("The world is brighter: %s has returned." % color_name, 6.0)
	match letter:
		"Y":
			say([["Y", "Obrigada por me encontrares... sem me obrigares a ser vista."]], "Y")
		"C":
			say([["C", "A minha voz... ouviste-a antes de mim."]], "C")
		"M":
			say([["M", "Esperaste por mim. Ninguém tinha esperado."]], "M")
	_check_area_full(_area_of(letter))
	if _game.cmy_freed_count() >= 3:
		k_body.glide_to(Vector2(0, 0), 4.0)
		if _sanctum_gate != null:
			_sanctum_gate.open()
		say([
			["K", "Três cores voltaram. Falta uma... a mais escura."],
			["K", "Vem ao centro da Nascente. Estou à tua espera."],
		])


## An area is "full" when every blob in it AND its vassal were helped: its ink gets stronger.
func area_full(area: String) -> bool:
	return _area_complete(area) and _game.is_vassal_freed(_game.AREA_VASSAL[area])


func _check_area_full(area: String) -> void:
	if not area in _game.AREAS or not area_full(area) or _game.dialogue_seen("full_" + area):
		return
	var color_name: String = {"vista": "O amarelo", "som": "O ciano", "tato": "O magenta"}[area]
	_update_grading(true)
	EchoMarker.spawn(player.global_position, VASSAL_COLORS[_game.AREA_VASSAL[area]], 120.0, get_tree(), true)
	hud.show_message("%s: all blobs helped." % _region_title(area), 5.0)
	_say_once("full_" + area, [
		"Ajudaste todas as blobs de %s. Não ficou ninguém perdido aqui." % _region_title(area),
		"%s voltou a este lugar por inteiro. Repara como está mais forte." % color_name,
	])


func _area_full_vector() -> Vector3:
	return Vector3(
		1.0 if area_full("vista") else 0.0,
		1.0 if area_full("som") else 0.0,
		1.0 if area_full("tato") else 0.0)


## Every blob of the world (Clareira + the three areas) and how many were helped.
func blob_totals() -> Vector2i:
	var freed := 0
	var total := 0
	for area in ["clearing", "vista", "som", "tato"]:
		freed += area_freed(area)
		total += area_total(area)
	return Vector2i(freed, total)


## 1..4: how much colour bursts out at the end (and after it), from the blobs helped.
func bloom_level() -> int:
	if _bloom_override > 0:
		return _bloom_override
	var totals := blob_totals()
	if totals.y == 0:
		return 1
	var ratio := float(totals.x) / totals.y
	var level := 1
	for threshold in _game.BLOOM_THRESHOLDS:
		if ratio >= threshold - 0.0001:
			level += 1
	return level


## Rainbow wash / extra vividness per level. Level 1 adds (almost) nothing: the world just has
## its four inks back. 2 is a clear step, 3 a little more, 4 (every blob) is the big one.
func _bloom_strength(level: int) -> float:
	return [0.0, 0.05, 0.4, 0.52, 1.0][clampi(level, 0, 4)]


## The colour animation of a level (see ColorBloom.Burst): flowers open in a wave from
## `origin`, the grading follows; at level 4 the camera pulls back, the fog lifts and every
## helped blob nearby answers with its colour and voice.
func _play_color_animation(level: int, origin: Vector2) -> void:
	ColorBloom.Burst.spawn(origin, level, get_tree())
	bloom.set_level(level, origin)
	_update_grading(true)
	if level < 4:
		return
	var camera := get_viewport().get_camera_2d()
	if camera != null:
		var zoom := camera.create_tween()
		zoom.tween_property(camera, "zoom", Vector2(0.62, 0.62), 1.8).set_trans(Tween.TRANS_SINE)
		zoom.tween_interval(5.0)
		zoom.tween_property(camera, "zoom", Vector2(1.15, 1.15), 2.5).set_trans(Tween.TRANS_SINE)
	var lift := create_tween()
	lift.tween_property(self, "_vision_boost", 700.0, 1.8)
	lift.tween_interval(5.0)
	lift.tween_property(self, "_vision_boost", 0.0, 2.5)
	var answering: Array = []
	for blob in _all_blobs():
		if blob.is_freed() and not blob.dormant and blob.global_position.distance_to(origin) < 1700.0:
			answering.append(blob)
	answering.sort_custom(func(a: EchoBlob, b: EchoBlob) -> bool:
		return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))
	for index in range(answering.size()):
		var blob: EchoBlob = answering[index]
		var timer := get_tree().create_timer(0.5 + blob.global_position.distance_to(origin) / 650.0)
		var with_voice := index < 10
		timer.timeout.connect(func() -> void:
			if not is_instance_valid(blob):
				return
			EchoMarker.spawn(blob.global_position, EchoNotes.color_for(blob.note), blob.body_radius * 1.4, get_tree(), true)
			if with_voice:
				blob.call("_play_voice", blob.note, -8.0))


## After the ending, helping more blobs can raise the bloom level: more flowers, more colour.
func _raise_bloom(at: Vector2) -> void:
	var level := bloom_level()
	if level <= bloom.level:
		return
	_play_color_animation(level, at)
	hud.show_message("The world has more colour.", 4.0)
	var lines := {
		2: "Sentes? Cada blob que ouves deixa o mundo mais vivo.",
		3: "Já quase todas cantam contigo. Nunca vi tantas cores juntas.",
		4: "Todas. Não ficou ninguém para trás. Agora sim, o mundo inteiro tem cor.",
	}
	if lines.has(level):
		_say_once("bloom_%d" % level, [lines[level]])


func _update_grading(animate: bool) -> void:
	grading.set_extras(_area_full_vector(), _bloom_strength(bloom.level) if _game.is_vassal_freed("K") else 0.0, animate, 4.0)
	if _game.is_vassal_freed("K"):
		grading.set_state(1.0, 1.0, 1.0, 1.05 + [0.0, 0.0, 0.04, 0.06, 0.14][bloom.level], animate)
		return
	var c := 1.0 if _game.is_vassal_freed("C") else 0.0
	var m := 1.0 if _game.is_vassal_freed("M") else 0.0
	var y := 1.0 if _game.is_vassal_freed("Y") else 0.0
	grading.set_state(c, m, y, 0.5 + 0.13 * _game.cmy_freed_count(), animate)


# --- K: tutorial triggers ---------------------------------------------------------------

## K is only a voice ("Voz") until it reveals itself at the very end.
func say(lines: Array, speaker: String = "K", sequence_id: String = "") -> void:
	if _ending_lock and sequence_id != "ending":
		return
	var revealed: bool = _final_stage >= 2 or _game.is_vassal_freed("K")
	var voice := "K" if revealed else "Voz"
	var mapped: Array = []
	for line in lines:
		if line is Array:
			mapped.append([voice if line[0] == "K" else line[0], line[1]])
		else:
			mapped.append(line)
	dialogue.say(mapped, voice if speaker == "K" else speaker, sequence_id)


func _say_once(key: String, lines: Array, speaker: String = "K") -> void:
	if _game.dialogue_seen(key) or _ending_lock:
		return
	_game.mark_dialogue(key)
	say(lines, speaker, key)


## K comments when you first come near a sleeping guardian or an advanced challenge.
func _update_proximity_comments() -> void:
	if dialogue.is_busy() or not current_region in _game.AREAS:
		return
	var player_position := player.global_position
	var letter: String = _game.AREA_VASSAL[current_region]
	var vassal: VassalBody = vassals[letter]
	if not vassal.awake and not vassal.completed and vassal.global_position.distance_to(player_position) < 520.0:
		companion.on_near_sleeping_vassal(current_region)
		return
	if vassal.awake and not vassal.completed and vassal.global_position.distance_to(player_position) < 650.0:
		if not _game.dialogue_seen("meet_" + letter):
			# The first vassal you meet (asleep or awake) comes with what vassals are.
			var lines: Array = companion.vassal_intro_lines()
			for line in vassal.call("meet_lines"):
				lines.append([line[0], str(line[1]).replace("%SLOW%", _key("echo_slow"))])
			_say_once("meet_" + letter, lines)
		return
	for blob in _area_blobs[current_region]:
		if blob.state == EchoBlob.State.LOST and not blob.dormant and blob.visible and blob.global_position.distance_to(player_position) < 330.0:
			if not _game.dialogue_seen("need_%d" % blob.need):
				companion.on_first_need(blob.need)
				if dialogue.is_busy():
					return
	for spot in _set_piece_spots:
		if spot[2] == current_region and (spot[1] as Vector2).distance_to(player_position) < 360.0:
			companion.on_near_set_piece(spot[0])
			return


## If you stay stuck near an awake vassal, K offers a gentle hint, then a clearer one.
func _update_vassal_hints(delta: float) -> void:
	EchoBlob.hush = in_themed_challenge()
	var active := ""
	for letter in vassals:
		var vassal: VassalBody = vassals[letter]
		if vassal.awake and not vassal.completed and vassal.global_position.distance_to(player.global_position) < 900.0:
			active = letter
	if active == "":
		_challenge_time = 0.0
		return
	_challenge_time += delta
	var hints: Array = VASSAL_HINTS[active]
	if _challenge_time > 50.0 and not dialogue.is_busy():
		_say_once("stuck1_" + active, [str(hints[0]).replace("%s", _key("echo_slow"))])
	if _challenge_time > 120.0 and not dialogue.is_busy():
		_say_once("stuck2_" + active, [str(hints[1])])


## True while a guardian's challenge (or K's finale) is in progress around the player.
func in_themed_challenge() -> bool:
	if _final_stage >= 1 and _final_stage <= 5:
		return true
	for letter in vassals:
		var vassal: VassalBody = vassals[letter]
		if vassal.awake and not vassal.completed and vassal.global_position.distance_to(player.global_position) < 900.0:
			return true
	return false


func _update_k_pointer() -> void:
	if _game.progress["clearing_done"] or current_region != "clearing":
		hud.set_pointer(Vector2.INF)
		return
	var target := companion.guide_target()
	if target == Vector2.INF:
		hud.set_pointer(Vector2.INF)
		return
	var canvas := get_viewport().get_canvas_transform()
	var screen := canvas * target
	var size := get_viewport().get_visible_rect().size
	if Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(screen):
		hud.set_pointer(Vector2.INF)
	else:
		hud.set_pointer(screen)


func _on_dialogue_finished(sequence_id: String) -> void:
	if sequence_id == "intro":
		_intro_running = false
		emitter.input_enabled = true
		hud.show_message("You can now use Ping (%s)." % _key("echo_ping"), 3.0)


func intro_running() -> bool:
	return _intro_running


# --- K: final challenge -----------------------------------------------------------------

func _update_final(_delta: float) -> void:
	if _game.is_vassal_freed("K") or _game.cmy_freed_count() < 3:
		return
	if _final_stage == -1 and player.global_position.length() < 250.0:
		_start_final_stage(1)


func _start_final_stage(stage: int) -> void:
	_final_stage = stage
	var markers: Dictionary = geometry.region_data("hub")["markers"]
	match stage:
		1:
			# No leaving the Nascente once K's challenge has begun.
			for exit in [["exit_s", Vector2(320, 44)], ["exit_n", Vector2(320, 44)], ["exit_w", Vector2(44, 320)], ["exit_e", Vector2(44, 320)]]:
				var gate := MembraneGate.new()
				gate.size = exit[1]
				gate.color = Color(0.3, 0.3, 0.35)
				gate.position = markers[exit[0]]
				add_child(gate)
				_finale_gates.append(gate)
			var missing: Array[int] = _game.grant_all_chords()
			if not missing.is_empty():
				var names: Array[String] = []
				for pc in missing:
					names.append(EchoNotes.chord_name_for(pc))
				say([["K", "Antes de começares... leva também as vozes que ainda não aprendeste: %s." % ", ".join(names)]])
				_apply_tone()
			say([
				["K", "Então chegaste."],
				["K", "Antes de me veres, tens de me encontrar. Parti-me em quatro... algures nesta escuridão."],
				["K", "Usa tudo o que aprendeste. Os teus acordes também."],
			])
			k_body.visible = false
			k_body.always_visible = false
			var parts := [
				{"note": 0, "need": "SHY", "shy_silence": 5.0},
				{"note": 2, "need": "STIMULATED", "hits": 3, "stim_window": 9.5},
				{"note": 4, "need": "NOTE", "hits": 2},
				{"note": 5, "need": "GENTLE", "hits": 2},
			]
			for index in range(4):
				var data: Dictionary = parts[index].duplicate()
				var at: Vector2 = markers["k_fragment_%d" % index]
				data["id"] = ""  # final pieces are not saved: the finale restarts cleanly
				data["pos"] = [at.x, at.y]
				data["hidden"] = true
				data["singer"] = true
				var blob := spawn_blob(data, "k")
				blob.freed.connect(_on_final_fragment_freed)
				_final_fragments.append(blob)
		2:
			for blob in _final_fragments:
				# Flying back into K: no longer part of the world (can't be pinged or leave echoes).
				blob.remove_from_group("ping_blobs")
				var tween := blob.create_tween()
				tween.tween_property(blob, "global_position", Vector2.ZERO, 1.5).set_trans(Tween.TRANS_SINE)
				tween.tween_callback(blob.set_dormant.bind(true))
			k_body.visible = true
			k_body.always_visible = true
			k_body.modulate.a = 1.0
			k_body.add_to_group("ping_blobs")
			k_body.grey_until_freed = true
			k_body.start_melody(PackedInt32Array([5, 2, 0]))
			say([["K", "Agora ouve a minha canção... e devolve-ma."]])
		3:
			say([["K", "Ninguém se encontra sozinho. Chama as três ao mesmo tempo."]])
			for pillar in [Vector2(-95, -40), Vector2(95, -40)]:
				geometry.add_dynamic_obstacle(WorldGeometry.noisy_ellipse(pillar, 34, 34, 0.15, 999, 16))
			fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
			var spec := {"id": "k:trio", "area": "k", "group": "same_wave", "blobs": [
				{"id": "", "pos": [-205, -70], "note": 6, "need": "NOTE"},
				{"id": "", "pos": [205, -70], "note": 6, "need": "NOTE"},
				{"id": "", "pos": [0, 210], "note": 6, "need": "NOTE"},
			]}
			var blobs := EncounterSpawner.spawn(spec, _creatures, geometry)
			_final_trio = blobs[0].group
			_final_trio.resolved.connect(func(_g: EchoBlobGroup) -> void: _start_final_stage(4))
			k_body.global_position = Vector2(0, -235)  # out of the way of the trio and pillars
		4:
			# Touch, last of all: the spikes grow if you rush. Come close calmly and stay.
			k_body.glide_to(Vector2(0, -150), 1.5)
			say([
				["K", "Falta o último sentido. Chega-te a mim... devagar."],
				["K", "Tenho espinhos, como a vassala do Bosque. Crescem quando me apressam. Fica perto até baixarem."],
			])
			k_body.start_approach()
		5:
			k_body.soft_max_charge = 0.4
			k_body.soft_distance = 170.0
			k_body.start_soft()
			say([["K", "Agora estás perto. Chama-me uma última vez... baixinho, como quem toca."]])


func _on_final_fragment_freed(_blob: EchoBlob) -> void:
	for blob in _final_fragments:
		if not blob.is_freed():
			return
	_start_final_stage(2)


func _on_k_mode_completed(mode: int) -> void:
	if mode == VassalBody.Mode.MELODY and _final_stage == 2:
		_start_final_stage(3)
	elif mode == VassalBody.Mode.APPROACH and _final_stage == 4:
		_start_final_stage(5)
	elif mode == VassalBody.Mode.SOFT and _final_stage == 5:
		_complete_game()


func _complete_game() -> void:
	_final_stage = 6
	for gate in _finale_gates:
		if is_instance_valid(gate):
			gate.open()
	k_body.visible = true
	k_body.always_visible = true
	k_body.modulate.a = 1.0
	k_body.mode = VassalBody.Mode.IDLE
	k_body.completed = true
	k_body.remove_from_group("ping_blobs")
	_game.free_vassal("K")
	_game.progress["ended"] = true
	var totals := blob_totals()
	_game.progress["ending_blobs"] = [totals.x, totals.y]
	_game.save_game()
	player.controls_enabled = false
	emitter.input_enabled = false
	var grow := k_body.create_tween().set_parallel(true)
	grow.tween_property(k_body, "radius", 80.0, 3.0).set_trans(Tween.TRANS_SINE)
	k_body.glow = 1.0
	k_body.base_color = Color(0.05, 0.05, 0.07)
	geometry.set_floor_color("hub", BLACK_NASCENTE)
	_celebrate(bloom_level())


## K always ends at the top of the sanctum (also when the ending is reached from the debug).
func _place_k_at_rest() -> void:
	k_body.stop_glide()
	k_body.global_position = K_REST


## The colour explosion: bigger (rings, sparks, flowers, saturation) the more blobs were
## helped along the journey. Then K's closing words, which mention it.
func _celebrate(level: int) -> void:
	_place_k_at_rest()
	dialogue.clear()
	_ending_lock = true
	_celebration_id += 1
	var celebration := _celebration_id
	var origin := k_body.global_position
	bloom.set_level(0)
	var timer := get_tree().create_timer(1.6)
	timer.timeout.connect(func() -> void:
		if celebration != _celebration_id:
			return  # a newer ending (debug) replaced this one
		_play_color_animation(level, origin)
		hud.show_message("Colour has returned to the world.", 5.0))
	var talk := get_tree().create_timer(10.5 if level == 4 else 5.5)
	talk.timeout.connect(func() -> void:
		if celebration != _celebration_id:
			return
		dialogue.clear()
		var totals := blob_totals()
		say(ElderSpeech.lines(_game.progress, totals.x, totals.y, level), "K", "ending"))
	if not dialogue.finished.is_connected(_on_ending_dialogue):
		dialogue.finished.connect(_on_ending_dialogue)


func _on_ending_dialogue(sequence: String) -> void:
	if sequence == "ending":
		_ending_lock = false
		var ending := ENDING_SCRIPT.new() as CanvasLayer
		ending.set("world", self)
		add_child(ending)


## "Continuar a explorar" on the ending card: walk the coloured world, help who is left.
func resume_after_ending() -> void:
	player.controls_enabled = true
	emitter.input_enabled = true


# --- Input ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if demo_mode and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		var demo_vassal_c := _nearby_demo_vassal_c()
		if demo_vassal_c != null:
			demo_vassal_c.complete_immediately()
			get_viewport().set_input_as_handled()
			return
	if demo_mode and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
		var playtest_logger := get_node_or_null("/root/PlaytestLogger")
		if playtest_logger != null:
			if event.ctrl_pressed:
				playtest_logger.call("open_log_directory")
			else:
				playtest_logger.call("toggle_session")
		get_viewport().set_input_as_handled()
		return
	if demo_mode and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_show_demo_reset_confirmation()
		return
	if event.is_action_pressed("echo_chord"):
		_toggle_chord()
	elif event.is_action_pressed("echo_note_names"):
		EchoBlob.always_show_note_names = not EchoBlob.always_show_note_names
		_game.settings["note_names_always"] = EchoBlob.always_show_note_names
		_game.save_settings()
		hud.show_message("Note names: " + ("always visible" if EchoBlob.always_show_note_names else "only when a blob responds"), 2.5)
	elif event.is_action_pressed("echo_pause"):
		_pause_menu.call("open")
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).physical_keycode
		if key == KEY_H:
			hud.toggle_help()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _nearby_demo_vassal_c() -> VassalB:
	if not demo_mode or not is_instance_valid(player):
		return null
	var candidate := get_tree().get_first_node_in_group("vassal_b") as VassalB
	if candidate == null or not candidate.is_inside_camera_zone(player.global_position):
		return null
	return candidate


func _show_demo_reset_confirmation() -> void:
	if is_instance_valid(_demo_reset_confirmation):
		_demo_reset_confirmation.popup_centered()
		return
	_demo_reset_confirmation = ConfirmationDialog.new()
	_demo_reset_confirmation.title = "Reset Demo"
	_demo_reset_confirmation.dialog_text = "Are you sure you want to reset the demo?"
	_demo_reset_confirmation.ok_button_text = "Yes"
	_demo_reset_confirmation.cancel_button_text = "No"
	_demo_reset_confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
	_demo_reset_confirmation.confirmed.connect(_confirm_demo_reset)
	_demo_reset_confirmation.canceled.connect(_cancel_demo_reset)
	add_child(_demo_reset_confirmation)
	get_tree().paused = true
	_demo_reset_confirmation.popup_centered()


func _confirm_demo_reset() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _cancel_demo_reset() -> void:
	get_tree().paused = false
	if is_instance_valid(_demo_reset_confirmation):
		_demo_reset_confirmation.queue_free()
	_demo_reset_confirmation = null


# --- DEBUG (B panel; testing only) ---------------------------------------------------------

func _walkable_near(target: Vector2, distance: float) -> Vector2:
	for ring in [distance, distance * 0.6, distance * 1.4]:
		for index in range(16):
			var probe: Vector2 = target + Vector2.RIGHT.rotated(TAU * index / 16.0) * float(ring)
			if geometry.is_walkable(probe, 30.0):
				return probe
	return target


func debug_teleport(region: String, marker: String) -> void:
	var target: Vector2 = geometry.region_data(region)["markers"][marker]
	if marker == "vassal":
		target = _walkable_near(target, 320.0)
	elif marker == "center":
		target = Vector2(0, 180)
	player.global_position = target
	player.velocity = Vector2.ZERO


func _area_of(letter: String) -> String:
	for area in _game.AREA_VASSAL:
		if _game.AREA_VASSAL[area] == letter:
			return area
	return ""


func debug_wake_vassal(letter: String) -> void:
	var area := _area_of(letter)
	generate_area(area)
	var vassal: VassalBody = vassals[letter]
	if not vassal.awake:
		vassal.wake()
	debug_teleport(area, "vassal")
	hud.show_message("[DEBUG] Vassal %s awakened." % letter, 2.5)


func debug_free_vassal(letter: String) -> void:
	var vassal: VassalBody = vassals[letter]
	if vassal.completed:
		return
	if not vassal.awake:
		vassal.wake()
	vassal.call("_finish_mode")


func debug_free_current_area() -> void:
	var area := current_region
	if not area in _area_blobs:
		return
	var needed := area_needed(area) - area_freed(area) if area in _game.AREAS else area_total(area)
	for blob in _area_blobs[area]:
		if needed <= 0:
			break
		if not blob.is_freed():
			blob.set_dormant(false)
			blob.free_blob()
			needed -= 1
	hud.show_message("[DEBUG] Enough blobs helped in %s." % _region_title(area), 2.5)


func debug_finish_clearing() -> void:
	for blob in _area_blobs["clearing"]:
		if not blob.is_freed():
			blob.set_dormant(false)
			blob.free_blob()
	# Skipping the tutorial: its speeches and the guide light are no longer relevant.
	for key in ["intro", "first_ping", "clearing_done"]:
		_game.mark_dialogue(key)
	_intro_running = false
	emitter.input_enabled = true
	if companion.marker != null:
		companion.marker.visible = false
	dialogue.clear()
	debug_teleport("hub", "test_start")


func debug_grant_chords() -> void:
	_game.grant_all_chords()
	_apply_tone()
	hud.show_message("[DEBUG] All chords unlocked.", 2.5)


func debug_go_final() -> void:
	if not _game.progress["clearing_done"]:
		debug_finish_clearing()
	for letter in ["Y", "C", "M"]:
		debug_free_vassal(letter)
	debug_teleport("hub", "test_start")


func _debug_free_blob(blob: EchoBlob) -> void:
	if not blob.is_freed():
		blob.set_dormant(false)
		blob.free_blob()


## DEBUG: an area "normal clear" (just enough blobs to wake the vassal, vassal freed) or
## "full clear" (every blob and the vassal: the stronger colour).
func debug_clear_area(area: String, full: bool) -> void:
	if not _game.progress["clearing_done"]:
		debug_finish_clearing()
	generate_area(area)
	var target := area_total(area) if full else area_needed(area)
	for blob in _area_blobs[area]:
		if area_freed(area) >= target:
			break
		_debug_free_blob(blob)
	dialogue.clear()
	debug_free_vassal(_game.AREA_VASSAL[area])
	debug_teleport(area, "entry")
	hud.show_message("[DEBUG] %s: %s." % [_region_title(area), "all helped" if full else "vassal freed"], 3.0)


## DEBUG: jump to the ending at a bloom level (1..4) to see the colour explosion and K's
## words. Frees blobs up to that level; if more are already helped, the level is forced.
func debug_ending(level: int) -> void:
	if not _game.progress["clearing_done"]:
		debug_finish_clearing()
	for area in _game.AREAS:
		generate_area(area)
		for blob in _area_blobs[area]:
			if area_freed(area) >= area_needed(area):
				break
			_debug_free_blob(blob)
	_bloom_override = -1
	var fractions := [0.0, 0.0, 0.5, 0.75, 1.0]
	var totals := blob_totals()
	var target := ceili(totals.y * float(fractions[level]))
	var progressed := true
	while blob_totals().x < target and progressed:
		progressed = false
		for area in _game.AREAS:  # round robin, so every area gets its share
			for blob in _area_blobs[area]:
				if not blob.is_freed():
					_debug_free_blob(blob)
					progressed = true
					break
			if blob_totals().x >= target:
				break
	if bloom_level() != level:
		_bloom_override = level
	for letter in ["Y", "C", "M"]:
		debug_free_vassal(letter)
	for blob in _final_fragments:
		blob.set_dormant(true)
	# Arrival speeches (Nascente, areas, vassals) would otherwise play over the ending.
	for key in ["hub_first", "vista_intro", "som_intro", "tato_intro", "vassal_intro"]:
		_game.mark_dialogue(key)
	for area in _game.AREAS:
		_game.mark_dialogue("asleep_" + area)
		_game.mark_dialogue("meet_" + _game.AREA_VASSAL[area])
	current_region = "hub"
	dialogue.clear()
	# Just below K (as in the real ending, where you end up beside it), so both are in view.
	player.global_position = K_REST + Vector2(0, 140)
	player.velocity = Vector2.ZERO
	if _game.is_vassal_freed("K"):
		_celebrate(level)
	else:
		_complete_game()
