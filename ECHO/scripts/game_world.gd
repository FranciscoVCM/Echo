class_name GameWorld
extends Node2D
## The Clearing leads to the Spring and its three sense areas
## (any order) -> vassals C/M/Y -> K's closing words -> ending.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const AIR_CURRENT_SCENE: PackedScene = preload("res://scripts/Environment/AirCurrentZone/AirCurrentZone.tscn")
const PAUSE_SCRIPT: Script = preload("res://scripts/UI/Menus/pause_menu.gd")
const DEBUG_SCRIPT: Script = preload("res://scripts/UI/Debug/debug_panel.gd")
const DEMO_END_CARD_SCRIPT: Script = preload("res://scripts/Demo/demo_end_card.gd")
const DEMO_LAYOUT_SCRIPT: Script = preload("res://scripts/Demo/demo_layout.gd")
const DEMO_CONTENT_SCRIPT: Script = preload("res://scripts/Demo/demo_content.gd")
const AMBIENT_PARTICLES_SCRIPT: Script = preload("res://scripts/Environment/ambient_particles.gd")
## K is the black ink: once it is back, the Nascente turns deep black.
const BLACK_NASCENTE := Color(0.11, 0.11, 0.13)
const K_REST := KElder.REST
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
## The ending's colour tiers (scripts/Ending/world_bloom.gd).
var world_bloom: WorldBloom
var hud: EchoHud
var dialogue: DialogueBox
var k_body: KElder
var campaign_vassal_b: VassalB
var _m_arena_active := false
const M_ARENA_VISION_RADIUS := 760.0
var _demo_vassal: VassalB
var _crystal_arena_visible := false
var _near_k := false
var vassals: Dictionary = {}
var current_region := ""

var _game: Node
var _creatures: Node2D
var _area_blobs: Dictionary = {"clearing": [], "vista": [], "som": [], "tato": []}
var _clearing_content: ClearingTutorial
var _chord_mode := false
var _debug_chords_enabled := false
var _final_fragments: Array[EchoBlob] = []
const DARK_PING_VISION_BONUS := 13.0
var _pause_menu: CanvasLayer
var _suspending := false
var _demo_reset_confirmation: ConfirmationDialog
var air_currents: Array[AirCurrentZone] = []
var _intro_running := false
var _ending_lock: bool:
	get:
		return is_instance_valid(k_body) and k_body.ending_locked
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
		ost_player.process_mode = Node.PROCESS_MODE_ALWAYS # keeps playing under menus / end card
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
	world_bloom = WorldBloom.new()
	world_bloom.setup(self)
	add_child(world_bloom)
	world_bloom.remember_floors(layout)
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
		_start_playtest_logging()
		emitter.ping_tone_changed.connect(func(_index: int, _name: String, _frequency: float) -> void: _apply_tone())
		_apply_tone()
		var demo_content: Node = DEMO_CONTENT_SCRIPT.new()
		demo_content.set("creatures", _creatures)
		demo_content.set("geometry", geometry)
		demo_content.set("player", player)
		demo_content.set("currents", air_currents)
		demo_content.connect("all_interactions_completed", _on_demo_interactions_completed)
		demo_content.connect("vassal_freed", _on_demo_vassal_freed)
		add_child(demo_content)
		demo_content.call("build")
		_demo_vassal = demo_content.vassal_b
		fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
		return
	dialogue = DialogueBox.new()
	add_child(dialogue)
	_pause_menu = PAUSE_SCRIPT.new()
	add_child(_pause_menu)
	if _game.test_mode:
		var debug_panel: CanvasLayer = DEBUG_SCRIPT.new()
		debug_panel.name = "CampaignDebugMenu"
		debug_panel.set("world", self)
		add_child(debug_panel)

	EchoBlob.hush = false
	_start_playtest_logging()
	_spawn_clearing()
	fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
	for area in _game.AREAS:
		for spec in SetPieces.for_area(area):
			for blob in EncounterSpawner.spawn(spec, _creatures, geometry):
				_register_blob(blob, area)
	for area in _game.AREAS:
		var saved: Array = _game.progress["area_specs"].get(area, [])
		if not saved.is_empty():
			_spawn_area(area, saved)
	_spawn_vassals()
	_spawn_k()
	world_bloom.restore()
	_update_grading(false)
	_game.chord_unlocked.connect(_on_chord_unlocked)
	emitter.ping_tone_changed.connect(func(_i: int, _n: String, _f: float) -> void: _apply_tone())
	emitter.ping_emitted.connect(_on_player_ping)
	_apply_tone()
	_refresh_area_ease()
	_intro_running = _clearing_content.start_intro(emitter, _finish_campaign_intro)


func _finish_campaign_intro() -> void:
	_intro_running = false
	_clearing_content.finish_awakening()
	hud.show_message(_clearing_content.awakening_tip(), ClearingTutorial.AWAKENING_TIP_SECONDS)


func _start_playtest_logging() -> void:
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger == null:
		return
	if not logger.session_status.is_connected(_on_playtest_session_status):
		logger.session_status.connect(_on_playtest_session_status)
	logger.start_session()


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
	if _suspending:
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
				continue # keep the sanctum clear for K's finale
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
	emitter.chord_range_factor = 0.6 # chords carry three notes but reach less far
	var preview := emitter.get_node_or_null("TonePreview") as AudioStreamPlayer
	if preview != null:
		preview.volume_db = 5.0 # your own voice should stand out over the world's
	player.collision_mask = 2 | 1 | WorldGeometry.WATER_LAYER
	# A longer dash than the lab default: currents are crossed with it.
	player.max_dash_speed = 1000.0
	player.max_dash_duration = 0.40
	EchoBlob.player = player
	EchoBlob.always_show_note_names = _game.settings["note_names_always"]


func spawn_blob(data: Dictionary, area: String) -> EchoBlob:
	var blob := EncounterSpawner.make_blob(data, area, 0)
	_creatures.add_child(blob)
	return blob


func _spawn_currents() -> void:
	for region in geometry.regions:
		var i = 0
		for data in region.get("currents", []):
			var current: AirCurrentZone = AIR_CURRENT_SCENE.instantiate()
			current.name = "%s-AirCurrent-%02d" % [region["name"], i + 1]
			current.position = data[0]
			current.size = data[1]
			var orientation: Variant = data[2]
			if orientation is Vector2:
				current.rotation = (orientation as Vector2).angle() + PI * 0.5
			else:
				current.rotation_degrees = float(orientation)
			add_child(current)
			air_currents.append(current)
			i += 1


func _physics_process(delta: float) -> void:
	for current in get_tree().get_nodes_in_group("air_currents"):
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
func area_needed(_area: String) -> int:
	return 0


func _spawn_clearing() -> void:
	_clearing_content = ClearingTutorial.new()
	_clearing_content.name = "ClearingContent"
	add_child(_clearing_content)
	_clearing_content.build(_creatures, geometry, player, air_currents)
	for blob in _clearing_content.spawned_blobs:
		_register_blob(blob, "clearing")


func _spawn_area(area: String, specs: Array) -> void:
	for spec in specs:
		for blob in EncounterSpawner.spawn(spec, _creatures, geometry):
			_register_blob(blob, area)
	fov.set_world_segments(geometry.segments, geometry.get_vision_rock_polygons(), geometry.outer_loops)
	_refresh_area_ease()


func generate_area(area: String) -> void:
	var saved: Array = _game.progress["area_specs"].get(area, [])
	var sites: Array = geometry.region_data(area)["sites"]
	if saved.size() >= sites.size():
		return
	var generator := EncounterGenerator.new(geometry, int(_game.progress["seed"]) + hash(area))
	# Balance notes against what already exists, and let owned chords influence clusters.
	for blob in _all_blobs():
		generator.note_usage[EchoNotes.pitch_class(blob.note)] += 1
	generator.owned_chords = _game.unlocked_chords()
	var specs := generator.generate_area(area, sites, saved.size())
	saved.append_array(specs)
	_game.progress["area_specs"][area] = saved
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
		if letter == "C":
			campaign_vassal_b = VassalB.new()
			campaign_vassal_b.name = "VassalB"
			campaign_vassal_b.position = markers["vassal"]
			campaign_vassal_b.emitter = emitter
			campaign_vassal_b.player = player
			_creatures.add_child(campaign_vassal_b)
			vassals[letter] = campaign_vassal_b.body
			if _game.is_vassal_freed(letter):
				campaign_vassal_b.restore_freed()
			campaign_vassal_b.freed.connect(func(_boss: VassalB) -> void: on_vassal_completed("C"))
			continue
		var body = Vassals.create(letter, self)
		body.name = "Vassal" + letter
		body.position = markers["vassal"]
		match letter:
			"Y":
				for index in range(4):
					body.anchors.append(markers["y_anchor_%d" % index])
				for index in range(3):
					body.spark_positions.append(markers["spark_%d" % index])
			"M":
				for index in range(3):
					body.anchors.append(markers["m_anchor_%d" % index])
		_creatures.add_child(body)
		vassals[letter] = body
		if _game.is_vassal_freed(letter):
			body.awake = true
			body.completed = true
			body.glow = 1.0
		else:
			body.call_deferred("wake")


func _spawn_k() -> void:
	k_body = KElder.new()
	k_body.setup(self)
	_creatures.add_child(k_body)


# --- Frame update -----------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_crystal_arena()
	if demo_mode:
		_update_demo_fog(delta)
		return
	var region := geometry.region_at(player.global_position)
	if region == "hub" and _clearing_content.is_south_of_spring_mouth(player.global_position):
		region = "clearing"
	if region != "" and region != current_region:
		_enter_region(region)
	_update_exterior_darkness(delta)
	_update_theme(delta)
	_update_status()
	_update_k_interaction()
	EchoBlob.hush = in_themed_challenge()


func _enter_region(region: String) -> void:
	current_region = region
	if region == "hub":
		_clearing_content.reach_spring()
	hud.show_message(_region_title(region), 2.5)
	if region in _game.AREAS:
		generate_area(region)
		_game.note_area_entered(region)
	elif region == "hub" and _game.progress["clearing_done"] and not _game.progress.get("spring_seen", false):
		_show_spring_overview()


func _show_spring_overview() -> void:
	k_body.show_spring_overview()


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


func _update_crystal_arena() -> void:
	# M's chamber: wider sight, so its slow waves can be seen coming.
	var m_body := vassals.get("M") as VassalM
	_m_arena_active = not demo_mode and is_instance_valid(m_body) and m_body.is_wave_arena_active(player.global_position)
	var boss := _demo_vassal if demo_mode else campaign_vassal_b
	if not is_instance_valid(boss):
		return
	var distance := player.global_position.distance_to(boss.global_position)
	var near_arena := distance <= VassalB.CAMERA_FOCUS_VISIBILITY_RADIUS
	_crystal_arena_visible = near_arena and (
		geometry.has_line_of_sight(player.global_position, boss.global_position)
		or (boss.state != VassalB.State.ASLEEP and not boss.is_freed())
	)
	player.camera_focus_target = boss if _crystal_arena_visible else null
	for crystal in boss.crystals:
		crystal.arena_visible = _crystal_arena_visible


func _crystal_vision_radius(normal_radius: float) -> float:
	var boss := _demo_vassal if demo_mode else campaign_vassal_b
	if not is_instance_valid(boss):
		return normal_radius
	if boss.is_freed() and boss.is_inside_camera_zone(player.global_position):
		return VassalB.COMPLETED_ZONE_VISION_RADIUS
	if _crystal_arena_visible:
		return maxf(normal_radius, VassalB.ARENA_VISION_RADIUS)
	return normal_radius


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
	var arena_vision := _crystal_vision_radius(target_vision)
	fov.vision_radius = arena_vision if arena_vision == VassalB.COMPLETED_ZONE_VISION_RADIUS else lerpf(fov.vision_radius, arena_vision, blend)
	fov.fog_opacity = lerpf(fov.fog_opacity, target_opacity, blend)
	fov.lights = [[_demo_vassal.global_position, VassalB.ARENA_LIGHT_RADIUS, 1.0]] if _crystal_arena_visible else []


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
				opacity = 0.66 # the light came back to the caves
		"som", "tato":
			vision = 397.0
			opacity = 0.7
	if current_region == "clearing" and is_in_dark_zone(player.global_position):
		vision = 143.0
		opacity = 0.97
	if _game.is_vassal_freed("K"):
		vision = world_bloom.vision() + _vision_boost
		opacity = 0.35 - _vision_boost / 3000.0
	vision += _dark_ping_vision_bonus(opacity)
	if _m_arena_active:
		vision = maxf(vision, M_ARENA_VISION_RADIUS)
	var arena_vision := _crystal_vision_radius(vision)
	fov.vision_radius = arena_vision if arena_vision == VassalB.COMPLETED_ZONE_VISION_RADIUS else lerpf(fov.vision_radius, arena_vision, 1.0 - exp(-delta * 2.0))
	fov.fog_opacity = lerpf(fov.fog_opacity, opacity, 1.0 - exp(-delta * 2.0))
	var lights: Array = []
	for blob in _area_blobs["vista"]:
		if blob.is_light_source() and blob.global_position.distance_to(player.global_position) < 1600.0:
			lights.append([blob.global_position, 190.0, 0.85])
	var y: VassalY = vassals.get("Y")
	if y != null and y.awake and y.global_position.distance_to(player.global_position) < 1800.0:
		var radius := y.light_radius()
		if radius > 0.0:
			lights.append([y.global_position, radius, 0.9])
		y.append_mote_lights(lights)
	if _crystal_arena_visible:
		lights.append([campaign_vassal_b.global_position, VassalB.ARENA_LIGHT_RADIUS, 1.0])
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
		if _game.is_vassal_freed("K"):
			letters.append("K")
		for letter in letters:
			cmy.append(letter if _game.is_vassal_freed(letter) else "·")
		lines.append("Colours: " + " ".join(cmy))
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
	hud.show_message("New chord: %s (%s · %s · %s)\nSelect %s and press %s." % [
		EchoNotes.chord_name_for(pc), EchoNotes.name_for(pc), EchoNotes.name_for(extras[0]),
		EchoNotes.name_for(extras[1]), EchoNotes.name_for(pc), _key("echo_chord")], 6.0)
	_apply_tone()


func _on_player_ping(_origin: Vector2, is_echo: bool, _charge: float, _tone: int, _frequency: float) -> void:
	if is_echo:
		return
	_game.add_stat("pings")
	if not emitter.chord_tone_indices.is_empty():
		_game.add_stat("chord_pings")


func _input(event: InputEvent) -> void:
	if not demo_mode:
		return
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B):
		return
	if _demo_vassal != null and _demo_vassal.is_inside_camera_zone(player.global_position):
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
	if area in _game.AREAS:
		_check_area_full(area)
	if is_instance_valid(_ambient_particles):
		var totals := blob_totals()
		_ambient_particles.call("set_progress", float(totals.x) / maxf(totals.y, 1.0))
	world_bloom.on_blob_freed(blob.global_position)


func on_vassal_completed(letter: String) -> void:
	_game.free_vassal(letter)
	_update_grading(true)
	var vassal: VassalBody = vassals[letter]
	if letter != "C":
		bloom.restore_vassal_area(vassal.global_position, VASSAL_COLORS[letter], "vassal_%s" % letter, 900.0)
		EchoMarker.spawn(vassal.global_position, VASSAL_COLORS[letter], 90.0, get_tree(), true)
	_check_area_full(_area_of(letter))
	if letter == "Y":
		return
	var color_name: String = {"C": "Cyan", "M": "Magenta"}[letter]
	var message := "%s has returned to the world." % color_name
	if _game.cmy_freed_count() >= 3 and not _game.is_vassal_freed("K"):
		message += "\nK is waiting at the Spring."
	hud.show_message(message, 6.0)


## An area is "full" when every blob in it AND its vassal were helped: its ink gets stronger.
func area_full(area: String) -> bool:
	return _area_complete(area) and _game.is_vassal_freed(_game.AREA_VASSAL[area])


func _check_area_full(area: String) -> void:
	if not area in _game.AREAS or not area_full(area) or _game.dialogue_seen("full_" + area):
		return
	_game.mark_dialogue("full_" + area)
	_game.save_game()
	_update_grading(true)
	EchoMarker.spawn(player.global_position, VASSAL_COLORS[_game.AREA_VASSAL[area]], 120.0, get_tree(), true)
	hud.show_message("%s: all blobs helped." % _region_title(area), 5.0)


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


## 1..4: the colour tier at the end (see WorldBloom).
func bloom_level() -> int:
	return world_bloom.tier()


func _update_grading(animate: bool) -> void:
	grading.set_extras(_area_full_vector(), world_bloom.strength(bloom.level) if _game.is_vassal_freed("K") else 0.0, animate, 4.0)
	if _game.is_vassal_freed("K"):
		grading.set_state(1.0, 1.0, 1.0, 1.05 + world_bloom.saturation_boost(bloom.level), animate)
		return
	var c := 1.0 if _game.is_vassal_freed("C") else 0.0
	var m := 1.0 if _game.is_vassal_freed("M") else 0.0
	var y := 1.0 if _game.is_vassal_freed("Y") else 0.0
	grading.set_state(c, m, y, 0.5 + 0.13 * _game.cmy_freed_count(), animate)


# --- Dialogue ---------------------------------------------------------------

func say(lines: Array, speaker: String = "K", sequence_id: String = "") -> void:
	if not _ending_lock or sequence_id == "ending":
		dialogue.say(lines, speaker, sequence_id)


func in_themed_challenge() -> bool:
	if is_instance_valid(campaign_vassal_b) and campaign_vassal_b.state not in [VassalB.State.ASLEEP, VassalB.State.FREED] and campaign_vassal_b.global_position.distance_to(player.global_position) < VassalB.LOCK_RADIUS:
		return true
	for letter in vassals:
		var vassal: VassalBody = vassals[letter]
		if vassal.awake and not vassal.completed and vassal.global_position.distance_to(player.global_position) < 900.0:
			return true
	return false


func intro_running() -> bool:
	return _intro_running


# --- K at the Spring -----------------------------------------------------------------

func _update_k_interaction() -> void:
	_near_k = k_body.update_interaction(current_region == "hub")


func _talk_to_k() -> void:
	k_body.talk()


## Continue Exploring from the ending card.
func resume_after_ending() -> void:
	player.controls_enabled = true
	emitter.input_enabled = true


# --- Input ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if demo_mode and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		if _demo_vassal != null and _demo_vassal.is_inside_camera_zone(player.global_position):
			_demo_vassal.finish_challenge()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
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
	if not demo_mode and _near_k and event.is_action_pressed("echo_dialogue"):
		_talk_to_k()
	elif event.is_action_pressed("echo_chord"):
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
	if letter != "C" and not vassal.awake:
		vassal.wake()
	debug_teleport(area, "vassal")
	hud.show_message("[DEBUG] Vassal %s awakened." % letter, 2.5)


func debug_free_vassal(letter: String) -> void:
	if letter == "C":
		campaign_vassal_b.finish_challenge()
		return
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
	var needed := area_total(area)
	for blob in _area_blobs[area]:
		if needed <= 0:
			break
		if not blob.is_freed():
			blob.set_dormant(false)
			blob.free_blob()
			needed -= 1
	hud.show_message("[DEBUG] All blobs helped in %s." % _region_title(area), 2.5)


func debug_finish_clearing() -> void:
	_clearing_content.debug_complete()
	_intro_running = false
	emitter.input_enabled = true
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
	world_bloom.override = -1
	var fractions := [0.0, 0.1, 0.3, 0.6, 0.9]
	var totals := blob_totals()
	var target := ceili(totals.y * float(fractions[level]))
	var progressed := true
	while blob_totals().x < target and progressed:
		progressed = false
		for area in _game.AREAS: # round robin, so every area gets its share
			for blob in _area_blobs[area]:
				if not blob.is_freed():
					_debug_free_blob(blob)
					progressed = true
					break
			if blob_totals().x >= target:
				break
	if bloom_level() != level:
		world_bloom.override = level
	for letter in ["Y", "C", "M"]:
		debug_free_vassal(letter)
	_game.progress["spring_seen"] = true
	current_region = "hub"
	player.global_position = K_REST + Vector2(0, KElder.RADIUS + 80.0)
	player.velocity = Vector2.ZERO
	k_body.start_ending(level)
