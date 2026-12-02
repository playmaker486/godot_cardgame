extends Node

const NAMES := ["click", "card_draw", "card_play", "hit", "block", "heal",
		"buff", "turn_end", "victory", "defeat"]
const VOICES := 12
var streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in NAMES.size():
		var path := "res://assets/sfx/%s.wav" % NAMES[i]
		var stream: AudioStreamWAV
		if ResourceLoader.exists(path, "AudioStreamWAV"):
			stream = load(path) as AudioStreamWAV
		elif FileAccess.file_exists(path):
			stream = AudioStreamWAV.load_from_file(path)
		if stream == null:
			stream = _chime(380.0 + 42.0 * i)
		streams[NAMES[i]] = stream
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.volume_db = -7.0
		add_child(player)
		_players.append(player)


func play(id: String) -> void:
	if not streams.has(id):
		return
	for offset in VOICES:
		var index := (_next + offset) % VOICES
		if not _players[index].playing:
			_next = index
			break
	var player := _players[_next]
	player.stream = streams[id]
	player.play()
	_next = (_next + 1) % VOICES


func _chime(frequency: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var samples := 2205
	var pcm := PackedByteArray()
	pcm.resize(samples * 2)
	for i in samples:
		var t := float(i) / stream.mix_rate
		var envelope := sin(PI * i / samples) * exp(-20.0 * t)
		pcm.encode_s16(i * 2, roundi(10000.0 * envelope * sin(TAU * frequency * t)))
	stream.data = pcm
	return stream
