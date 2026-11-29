class_name BlobLongPingInteraction
extends BlobInteraction
## A blob asks for and recognizes a fully charged Ping.

@export_range(2.0, 15.0, 0.5) var call_interval := 6.5
@export_range(0.9, 1.0, 0.01) var minimum_charge := 0.95

var _call_timer := 2.0


func _process(delta: float) -> void:
	if is_completed or blob == null:
		return
	_call_timer -= delta
	if _call_timer <= 0.0 and emitter != null:
		_call_timer = call_interval
		emitter.emit_ping(true, emitter.maximum_ping_range, 1.0)
		blob.play_creature_voice(blob.note, -12.0)


func _on_ping_wave(wave: PingWave) -> void:
	if is_completed or wave == null or wave.is_echo():
		return
	_start_interaction_tracking()
	if wave.get_charge() >= minimum_charge:
		_complete_interaction()
	else:
		_react_negative(0.35)
