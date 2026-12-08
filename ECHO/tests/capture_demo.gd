extends Node
## Windowed capture of the demo map (no fog, no intro). Usage:
##   godot --path ECHO res://tests/capture_demo.tscn -- <out_dir> [cx cy zoom name]...

var _world: Node2D
var _out := "user://"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var logger := get_node_or_null("/root/PlaytestLogger")
	if logger != null:
		logger.set("log_directory", _out.path_join("logs"))
	_world = (load("res://scenes/world/demo_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	await get_tree().process_frame
	await get_tree().process_frame
	for child in _world.get_children():
		if child is DemoIntro:
			child.queue_free()
	var fov: Node = _world.get("fov")
	fov.visible = false
	var player: Node2D = _world.get("player")
	var camera := player.get_node("Camera2D") as Camera2D
	camera.position_smoothing_enabled = false
	var shots: Array = [[0.0, 900.0, 0.17, "overview"]]
	var index := 1
	while index + 3 < args.size():
		shots.append([float(args[index]), float(args[index + 1]), float(args[index + 2]), args[index + 3]])
		index += 4
	for shot in shots:
		camera.set_script(null)
		camera.top_level = true
		camera.global_position = Vector2(shot[0], shot[1])
		if shot[2] > 0.5:
			player.global_position = Vector2(shot[0], shot[1]) + Vector2(0.0, 300.0)
		camera.zoom = Vector2(shot[2], shot[2])
		for i in range(20):
			await get_tree().process_frame
		var image := get_viewport().get_texture().get_image()
		image.save_png("%s/%s.png" % [_out, shot[3]])
	get_tree().quit()
