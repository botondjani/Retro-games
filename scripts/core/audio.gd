extends Node
## Hangkezelő: effektek (több egyszerre) és egy zenecsatorna, a be/ki állapot mentve.

var sfx_on := true
var music_on := true
var click: AudioStreamWAV

var _sfx: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _song_id := ""
var _tasks: Array[int] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sfx_on = Save.get_value("settings", "sfx", true)
	music_on = Save.get_value("settings", "music", true)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx.append(p)
	_music.volume_db = -6.0
	add_child(_music)
	click = Synth.sfx("pulse", 900.0, 1200.0, 0.05, 0.2)


func play_sfx(stream: AudioStream) -> void:
	if not sfx_on or stream == null:
		return
	for p in _sfx:
		if not p.playing:
			p.stream = stream
			p.pitch_scale = randf_range(0.95, 1.05)  # minden lejátszás kicsit más: kevésbé gépies ismétlés
			p.play()
			return


func play_music(stream: AudioStream) -> void:
	_music.stream = stream
	if music_on and stream:
		_music.play()


## Zene név szerint (Music.SONGS); az első rendereléskor háttérszálon készül, hogy ne akadjon a kép.
func play_song(id: String) -> void:
	if id == _song_id:
		return
	_song_id = id
	_music.stop()
	for t in _tasks.filter(WorkerThreadPool.is_task_completed):
		WorkerThreadPool.wait_for_task_completion(t)  # kész feladat lezárása, nem vár
		_tasks.erase(t)
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var wav := Music.get_song(id)
		_song_ready.call_deferred(id, wav)))


func _exit_tree() -> void:
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)  # kilépéskor ne fusson tovább a renderelés
	Music.clear_cache()


func _song_ready(id: String, wav: AudioStreamWAV) -> void:
	if id == _song_id:
		play_music(wav)


func stop_music() -> void:
	_song_id = ""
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
