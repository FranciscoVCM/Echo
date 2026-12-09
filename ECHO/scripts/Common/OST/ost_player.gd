extends AudioStreamPlayer
class_name OstPlayer

const MUSIC_PATH := "res://assets/audio/music/placeholder_ost.mp3"

func _ready() -> void:
	name = "PlaceholderOST"
	bus = "Music"
	volume_db = -11.7
	process_mode = Node.PROCESS_MODE_ALWAYS

	add_to_group("game_music_player")

	var ost_stream := load(MUSIC_PATH) as AudioStreamMP3

	if ost_stream == null:
		push_warning("Could not load music: " + MUSIC_PATH)
		return

	ost_stream.loop = true
	stream = ost_stream
	play()
