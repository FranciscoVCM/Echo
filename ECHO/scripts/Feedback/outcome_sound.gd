extends RefCounted
## Short, cached cues voiced around the creature's own note.

const SAMPLE_RATE := 22050
static var _streams: Dictionary = {}


static func play(voice: AudioStreamPlayer2D, kind: String, note: int, voice_volume_db: float) -> void:
	var key := "%s:%d" % [kind, note]
	if not _streams.has(key):
		_streams[key] = _make_stream(kind, note)
	voice.stream = _streams[key]
	match kind:
		"negative":
			voice.volume_db = voice_volume_db - 5.0
		"progress":
			voice.volume_db = voice_volume_db - 3.0
		"completed":
			voice.volume_db = voice_volume_db - 1.0
	voice.play()


static func _make_stream(kind: String, note: int) -> AudioStreamWAV:
	var pitches: Array[float] = []
	var root := EchoNotes.frequency_for_degree(note)
	var partial := 0.26
	var decay := 14.0
	match kind:
		"negative":
			pitches = [root * 0.75, root * 0.7071]
			partial = 0.12
			decay = 24.0
		"progress":
			pitches = [root, EchoNotes.frequency_for_degree(note + 4)]
		"completed":
			pitches = [root, EchoNotes.frequency_for_degree(note + 2), EchoNotes.frequency_for_degree(note + 4)]
	var step := roundi(SAMPLE_RATE * 0.083)
	var note_frames := roundi(SAMPLE_RATE * 0.19)
	var frames := step * (pitches.size() - 1) + note_frames
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for index in range(pitches.size()):
		for frame in range(note_frames):
			var time := float(frame) / SAMPLE_RATE
			var phase := TAU * pitches[index] * time
			var envelope := minf(time / 0.006, 1.0) * exp(-time * decay)
			envelope *= minf(float(note_frames - frame) / 400.0, 1.0)
			samples[index * step + frame] += (sin(phase) + sin(phase * 2.0) * partial) * envelope * 0.56
	var data := PackedByteArray()
	data.resize(frames * 2)
	for frame in range(frames):
		data.encode_s16(frame * 2, roundi(clampf(samples[frame], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	return stream
