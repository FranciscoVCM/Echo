class_name CameraReveal
extends RefCounted
## One-shot cinematic "reveal" shared by K (big) and each vassal chamber (small).
## A temporary Camera2D eases out from the player's view towards a focus point, holds, and eases back,
## then hands control back to the player's camera. Nothing changes the player's own camera, so this can
## never get stuck zoomed out. Kept short and moderate on purpose: zooming far out (the old whole-map
## overview) was laggy, so `zoom_factor` should stay >= ~0.45.
##
## Usage (from any node in the tree):
##   await CameraReveal.play(self, player, focus_position, 0.6)          # small vassal reveal
##   await CameraReveal.play(self, player, k.global_position, 0.45, 2.2) # big K reveal
## While it runs the player's controls and pings are disabled; they are restored at the end.

static var _running := false
static var _shot: Camera2D
## True while a reveal plays. A reveal whose camera is gone (the scene was left mid-shot, e.g.
## back to the title screen) no longer counts, so later reveals are never blocked by it.
static var running: bool:
	get:
		return _running and is_instance_valid(_shot)
	set(value):
		_running = value


## zoom_factor: multiplies the player camera's current zoom (0.6 = see ~1.7x more). focus_weight: how far
## the camera drifts from the player towards `focus` (0 = stay on player, 1 = centre on focus).
static func play(host: Node, player: Node2D, focus: Vector2, zoom_factor := 0.6, ease_out_seconds := 1.4,
		hold_seconds := 1.0, ease_back_seconds := 1.1, focus_weight := 0.65) -> void:
	if running or host == null or not is_instance_valid(player) or not host.is_inside_tree():
		return
	var player_camera := player.get_node_or_null("Camera2D") as Camera2D
	if player_camera == null:
		return
	running = true
	var emitter := player.get_node_or_null("PingEmitter")
	var had_controls: bool = player.get("controls_enabled") if "controls_enabled" in player else true
	var had_input: bool = emitter.get("input_enabled") if emitter != null else true
	if "controls_enabled" in player:
		player.set("controls_enabled", false)
	if emitter != null:
		emitter.set("input_enabled", false)
	var shot_camera := Camera2D.new()
	shot_camera.name = "CameraReveal"
	shot_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_shot = shot_camera
	host.get_tree().current_scene.add_child(shot_camera)
	var start_position := player_camera.get_screen_center_position()
	shot_camera.global_position = start_position
	shot_camera.zoom = player_camera.zoom
	shot_camera.make_current()
	var target_position := start_position.lerp(focus, clampf(focus_weight, 0.0, 1.0))
	var tween := shot_camera.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(shot_camera, "zoom", player_camera.zoom * zoom_factor, ease_out_seconds)
	tween.parallel().tween_property(shot_camera, "global_position", target_position, ease_out_seconds)
	tween.tween_interval(hold_seconds)
	tween.tween_property(shot_camera, "zoom", player_camera.zoom, ease_back_seconds)
	tween.parallel().tween_property(shot_camera, "global_position", player.global_position, ease_back_seconds)
	await tween.finished
	if is_instance_valid(player_camera):
		player_camera.make_current()
	shot_camera.queue_free()
	if is_instance_valid(player) and "controls_enabled" in player:
		player.set("controls_enabled", had_controls)
	if is_instance_valid(emitter):
		emitter.set("input_enabled", had_input)
	running = false
