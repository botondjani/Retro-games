class_name Synth
## Kódból generált hangok: chiptune-szerű effektek és dallamok (nincsenek hangfájlok).

const RATE := 22050
const NOTES := {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


## Hangjegy frekvenciája, pl. "A4" -> 440, "C#5".
static func freq(note: String) -> float:
	var octave := int(note.right(1))
	var n: int = NOTES[note.left(note.length() - 1)]
	return 440.0 * pow(2.0, (n - 9) / 12.0 + octave - 4)


## Egy minta a hullámformából; ph a fázis 0..1 között.
static func osc(wave: String, ph: float) -> float:
	match wave:
		"square":
			return 1.0 if ph < 0.5 else -1.0
		"pulse":
			return 1.0 if ph < 0.25 else -1.0
		"tri":
			return 4.0 * absf(ph - 0.5) - 1.0
		"saw":
			return 2.0 * ph - 1.0
		"noise":
			return randf() * 2.0 - 1.0
	return sin(TAU * ph)


## Effekt: a hang f0-ról f1-re csúszik, gyors felfutással és lecsengéssel.
static func sfx(wave: String, f0: float, f1: float, dur: float, vol := 0.35) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		ph = fmod(ph + lerpf(f0, f1, k) / RATE, 1.0)
		var env := minf(1.0, i / (RATE * 0.004)) * (1.0 - k)
		buf[i] = osc(wave, ph) * env * vol
	return to_wav(buf)


## Hangjegyek egymás után (pl. győzelmi dallam).
static func jingle(notes: Array, step: float, wave := "square", vol := 0.3) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	for note: String in notes:
		var part := PackedFloat32Array()
		part.resize(int(RATE * step))
		_note(part, 0, part.size(), freq(note), wave, vol)
		buf.append_array(part)
	return to_wav(buf)


## Ismétlődő zene. tracks: [{wave, vol, steps}] ahol steps szóközzel elválasztott lépések:
## hangjegy (C4), "-" az előző hang kitartása, "." szünet; dobsávon "k" lábdob, "s" pergő, "h" cin.
## A rövidebb sáv a leghosszabb végéig ismétlődik.
static func song(bpm: float, steps_per_beat: int, tracks: Array) -> AudioStreamWAV:
	var step_len := int(RATE * 60.0 / bpm / steps_per_beat)
	var count := 0
	var parsed := []
	for t: Dictionary in tracks:
		var s := (t.steps as String).split(" ", false)
		parsed.append(s)
		count = maxi(count, s.size())
	for k in parsed.size():  # a PackedStringArray érték szerint másolódik, ezért index szerint írjuk vissza
		var s: PackedStringArray = parsed[k]
		var one := s.duplicate()
		while s.size() < count:
			s.append_array(one)
		parsed[k] = s
	var buf := PackedFloat32Array()
	buf.resize(count * step_len)
	for ti in tracks.size():
		var t: Dictionary = tracks[ti]
		var s: PackedStringArray = parsed[ti]
		var i := 0
		while i < s.size():
			var tok := s[i]
			var len := 1
			while i + len < s.size() and s[i + len] == "-":
				len += 1
			if tok in ["k", "s", "h"]:
				_drum(buf, i * step_len, tok, t.vol)
			elif tok != "." and tok != "-":
				_note(buf, i * step_len, len * step_len, freq(tok), t.wave, t.vol)
			i += len
	var wav := to_wav(buf)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = buf.size()
	return wav


static func _note(buf: PackedFloat32Array, start: int, n: int, f: float, wave: String, vol: float) -> void:
	var ph := 0.0
	var rel := mini(n, int(RATE * 0.03))
	for i in n:
		ph = fmod(ph + f / RATE, 1.0)
		var env := minf(1.0, i / (RATE * 0.005)) * (0.75 + 0.25 * (1.0 - float(i) / n))
		if i > n - rel:
			env *= float(n - i) / rel
		buf[start + i] += osc(wave, ph) * env * vol


static func _drum(buf: PackedFloat32Array, start: int, kind: String, vol: float) -> void:
	var n := mini(int(RATE * (0.12 if kind == "k" else 0.07 if kind == "s" else 0.03)), buf.size() - start)
	var ph := 0.0
	for i in n:
		var k := float(i) / n
		var v := 0.0
		if kind == "k":
			ph = fmod(ph + lerpf(150.0, 40.0, k) / RATE, 1.0)
			v = sin(TAU * ph)
		else:
			v = randf() * 2.0 - 1.0
		buf[start + i] += v * (1.0 - k) * vol


static func to_wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
