extends RefCounted
## Draws a dashed circle in one batch. The chord of each short segment stays close to the arc.


static func make_overlay(host: Node, overlay_name: String, on_draw: Callable) -> Node2D:
	var overlay := Node2D.new()
	overlay.name = overlay_name
	overlay.draw.connect(on_draw)
	var tree := host.get_tree()
	var layer := tree.get_first_node_in_group("ping_wave_layer")
	if layer == null:
		layer = tree.current_scene
	if layer == null:
		layer = host
	layer.add_child.call_deferred(overlay)
	host.tree_exiting.connect(overlay.queue_free, CONNECT_ONE_SHOT)
	return overlay


static func draw(canvas: CanvasItem, radius: float, color: Color, width: float = 1.5) -> void:
	if radius < 1.0:
		return
	var count := clampi(roundi(TAU * radius / 24.0), 12, 144)
	var step := TAU / count
	var lines := PackedVector2Array()
	lines.resize(count * 2)
	for index in range(count):
		lines[index * 2] = Vector2.from_angle(step * index) * radius
		lines[index * 2 + 1] = Vector2.from_angle(step * (index + 0.52)) * radius
	canvas.draw_multiline(lines, color, width, true)
