class_name Music
## Saját szerzésű, kódból renderelt zenék (8 ütem, ismétlődik). 1 ütem = 8 nyolcad; a rövidebb (dob)sáv ismétlődik.

const SONGS := {
	"menu": {"bpm": 120, "tracks": [
		{"wave": "pulse", "vol": 0.14, "steps":
			"C5 - E5 G5 C6 - G5 E5  F5 - A5 - G5 - E5 -  D5 - F5 A5 D6 - C6 A5  G5 - - - . . . .  " +
			"C5 - E5 G5 C6 - D6 E6  F6 - E6 D6 C6 - A5 -  B5 - G5 - D6 - B5 -  C6 - - - . . . ."},
		{"wave": "tri", "vol": 0.22, "steps":
			"C3 . C4 . C3 . C4 .  F2 . F3 . F2 . F3 .  D3 . D4 . D3 . D4 .  G2 . G3 . G2 . G3 .  " +
			"C3 . C4 . C3 . C4 .  F2 . F3 . F2 . F3 .  G2 . G3 . G2 . G3 .  C3 . C4 . C3 . G2 ."},
		{"wave": "", "vol": 0.22, "steps": "k . h . s . h . "},
	]},
	"chain": {"bpm": 132, "tracks": [
		{"wave": "square", "vol": 0.1, "steps":
			"A4 - C5 - E5 - D5 C5  D5 - - - C5 - A4 -  G4 - A4 - C5 - D5 E5  E5 - - - . . . .  " +
			"A5 - G5 - E5 - D5 E5  C5 - - - D5 - C5 A4  G4 - A4 C5 D5 - C5 G4  A4 - - - . . . ."},
		{"wave": "tri", "vol": 0.24, "steps":
			"A2 . A2 E3 A2 . A2 E3  D3 . D3 A3 D3 . D3 A3  G2 . G2 D3 G2 . G2 D3  A2 . A2 E3 A2 . E2 G2  " +
			"A2 . A2 E3 A2 . A2 E3  D3 . D3 A3 D3 . D3 A3  G2 . G2 D3 G2 . G2 D3  A2 . E3 . A2 . . ."},
		{"wave": "", "vol": 0.24, "steps": "k . . k s . k . "},
	]},
	"ball": {"bpm": 140, "tracks": [
		{"wave": "pulse", "vol": 0.13, "steps":
			"G4 B4 D5 G5 - D5 B4 D5  C5 E5 G5 - E5 - C5 -  D5 F#5 A5 - F#5 D5 A4 -  G4 B4 D5 - . . D5 E5  " +
			"G5 - F#5 E5 D5 - B4 -  C5 - E5 - G5 - A5 -  B5 - A5 G5 F#5 - A5 -  G5 - - - . . . ."},
		{"wave": "tri", "vol": 0.22, "steps":
			"G2 . D3 . G2 . D3 .  C3 . G3 . C3 . G3 .  D3 . A3 . D3 . A3 .  G2 . D3 . G2 . D3 .  " +
			"E3 . B3 . E3 . B3 .  C3 . G3 . C3 . G3 .  D3 . A3 . D3 . A3 .  G2 . D3 . G2 . . ."},
		{"wave": "", "vol": 0.22, "steps": "k . s . k k s . "},
	]},
	"cave": {"bpm": 96, "tracks": [
		{"wave": "tri", "vol": 0.2, "steps":
			"D5 - - - F5 - E5 -  D5 - - - A4 - - -  A#4 - - - D5 - C5 -  A4 - - - - - . .  " +
			"D5 - F5 - A5 - G5 F5  E5 - - - C#5 - - -  D5 - E5 - F5 - E5 C#5  D5 - - - . . . ."},
		{"wave": "square", "vol": 0.08, "steps":
			"D2 - - - A2 - - -  D2 - - - A2 - - -  A#1 - - - F2 - - -  A1 - - - E2 - - -  " +
			"D2 - - - A2 - - -  A1 - - - C#2 - - -  A#1 - - - G2 - - -  A1 - - - D2 - - -"},
		{"wave": "", "vol": 0.18, "steps": "k . . . h . . . "},
	]},
}

static var _cache := {}
static var _lock := Mutex.new()  # háttérszálról is hívják


static func clear_cache() -> void:
	_lock.lock()
	_cache.clear()
	_lock.unlock()


static func get_song(id: String) -> AudioStreamWAV:
	_lock.lock()
	if not _cache.has(id):
		var s: Dictionary = SONGS[id]
		_cache[id] = Synth.song(s.bpm, 2, s.tracks)
	var wav: AudioStreamWAV = _cache[id]
	_lock.unlock()
	return wav
