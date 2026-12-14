extends Node
## Hangkezelő: effektek (több egyszerre) és egy zenecsatorna, a be/ki állapot mentve.

var sfx_on := true
var music_on := true
var click: AudioStreamWAV

var _sfx: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sfx_on = Save.get_value("settings", "sfx", true)
	music_on = Save.get_value("settings", "music", true)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx.append(p)
	add_child(_music)
	click = tone(880.0, 0.06)


func play_sfx(stream: AudioStream) -> void:
	if not sfx_on or stream == null:
		return
	for p in _sfx:
		if not p.playing:
			p.stream = stream
			p.play()
			return


func play_music(stream: AudioStream) -> void:
	_music.stream = stream
	if music_on and stream:
		_music.play()


func stop_music() -> void:
	_music.stop()


func set_sfx(on: bool) -> void:
	sfx_on = on
	Save.set_value("settings", "sfx", on)


func set_music(on: bool) -> void:
	music_on = on
	Save.set_value("settings", "music", on)
	if not on:
		_music.stop()
	elif _music.stream:
		_music.play()


## Rövid, lecsengő szinuszhang kódból (amíg nincsenek hangfájlok).
static func tone(freq: float, duration: float, volume := 0.4) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var env := 1.0 - float(i) / n
		bytes.encode_s16(i * 2, int(sin(TAU * freq * i / rate) * env * volume * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	return wav
