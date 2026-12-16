class_name Synth
## Kódból generált hangok: chiptune-szerű effektek és dallamok (nincsenek hangfájlok).

const RATE := 22050
const NOTES := {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


## Hangjegy frekvenciája, pl. "A4" -> 440, "C#5".
static func freq(note: String) -> float:
	var octave := int(note.right(1))
	var n: int = NOTES[note.left(note.length() - 1)]
	return 440.0 * pow(2.0, (n - 9) / 12.0 + octave - 4)


## Egy minta a hullámformából; ph a fázis 0..1 között, dt = frekvencia / RATE.
## A négyszög és fűrész élei PolyBLEP-pel simítottak (kevésbé recsegős, nem "digitális" zaj).
static func osc(wave: String, ph: float, dt := 0.0) -> float:
	match wave:
		"square":
			return _sq(ph, dt, 0.5)
		"pulse":
			return _sq(ph, dt, 0.25)
		"tri":
			return 4.0 * absf(ph - 0.5) - 1.0
		"saw":
			return 2.0 * ph - 1.0 - _blep(ph, dt)
		"noise":
			return randf() * 2.0 - 1.0
	return sin(TAU * ph)


static func _sq(ph: float, dt: float, duty: float) -> float:
	return (1.0 if ph < duty else -1.0) + _blep(ph, dt) - _blep(fmod(ph + 1.0 - duty, 1.0), dt)


static func _blep(t: float, dt: float) -> float:
	if dt <= 0.0:
		return 0.0
	if t < dt:
		t /= dt
		return t + t - t * t - 1.0
	if t > 1.0 - dt:
		t = (t - 1.0) / dt
		return t * t + t + t + 1.0
	return 0.0


## Lágyabb hangszín: a "chip" hullámhoz kevés szinusz keverve (melegebb, kevésbé gépies).
static func _voice(wave: String, ph: float, dt: float) -> float:
	if wave == "" or wave == "sine" or wave == "tri" or wave == "noise":
		return osc(wave, ph, dt)
	return osc(wave, ph, dt) * 0.72 + sin(TAU * ph) * 0.38


## Egypólusú aluláteresztő szűrő helyben (cutoff Hz).
static func _lowpass(buf: PackedFloat32Array, cutoff: float) -> void:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in buf.size():
		y += (buf[i] - y) * a
		buf[i] = y


## Rövid "szobavisszhang": két késleltetett, halkuló másolat, a puffer meghosszabbodik.
static func _room(buf: PackedFloat32Array, amt := 1.0) -> PackedFloat32Array:
	var d1 := int(RATE * 0.037)
	var d2 := int(RATE * 0.083)
	var out := buf.duplicate()
	out.resize(buf.size() + d2)
	for i in range(buf.size(), out.size()):
		out[i] = 0.0
	for i in buf.size():
		out[i + d1] += buf[i] * 0.22 * amt
		out[i + d2] += buf[i] * 0.11 * amt
	return out


## Effekt: a hang f0-ról f1-re csúszik (exponenciálisan, mint egy valódi hang), gyors felfutással
## és ívesen halkuló lecsengéssel; a zajos effektek tompítva (morajlás a sistergés helyett).
static func sfx(wave: String, f0: float, f1: float, dur: float, vol := 0.35) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	var ratio := f1 / f0 if f0 > 0.0 else 1.0
	for i in n:
		var k := float(i) / n
		var f := f0 * pow(ratio, k)
		ph = fmod(ph + f / RATE, 1.0)
		var env := minf(1.0, i / (RATE * 0.004)) * pow(1.0 - k, 1.6)
		buf[i] = _voice(wave, ph, f / RATE) * env * vol
	_lowpass(buf, 1800.0 if wave == "noise" else 6000.0)
	var gain := 2.2 if wave == "noise" else 1.4  # a lágyítás után visszahangosítva
	for i in n:
		buf[i] *= gain
	return to_wav(_room(buf, 0.8))


## Hangjegyek egymás után (pl. győzelmi dallam): pengetett, egymásba csengő hangok, két
## kicsit elhangolt szólammal (kórus), szobavisszhanggal.
static func jingle(notes: Array, step: float, wave := "square", vol := 0.3) -> AudioStreamWAV:
	var sn := int(RATE * step)
	var ring := int(RATE * maxf(step * 2.5, 0.16))
	var buf := PackedFloat32Array()
	buf.resize(sn * (notes.size() - 1) + ring)
	for j in notes.size():
		var f := freq(notes[j])
		var last := j == notes.size() - 1
		var len := ring * 2 if last else ring  # az utolsó hang tovább cseng
		if sn * j + len > buf.size():
			buf.resize(sn * j + len)
		var ph := 0.0
		var ph2 := 0.0
		for i in len:
			ph = fmod(ph + f / RATE, 1.0)
			ph2 = fmod(ph2 + f * 1.004 / RATE, 1.0)
			var t := float(i) / RATE
			var env := minf(1.0, i / (RATE * 0.003)) * exp(-t * (5.0 if last else 9.0)) * (1.0 - float(i) / len)
			buf[sn * j + i] += (_voice(wave, ph, f / RATE) + 0.45 * _voice(wave, ph2, f / RATE)) * env * vol * 0.75
	_lowpass(buf, 5500.0)
	return to_wav(_room(buf))


## Ismétlődő zene. tracks: [{wave, vol, steps}] ahol steps szóközzel elválasztott lépések:
## hangjegy (C4), "-" az előző hang kitartása, "." szünet; dobsávon "k" lábdob, "s" pergő, "h" cin.
## A rövidebb sáv a leghosszabb végéig ismétlődik. Minden sáv külön szűrve; a dallam visszhangot kap
## (körbeérve, így az ismétlésnél sincs vágás), a végén lágy telítés.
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
	var total := count * step_len
	var buf := PackedFloat32Array()
	buf.resize(total)
	for ti in tracks.size():
		var t: Dictionary = tracks[ti]
		var s: PackedStringArray = parsed[ti]
		var tb := PackedFloat32Array()
		tb.resize(total)
		var drums := false
		var i := 0
		while i < s.size():
			var tok := s[i]
			var len := 1
			while i + len < s.size() and s[i + len] == "-":
				len += 1
			if tok in ["k", "s", "h"]:
				_drum(tb, i * step_len, tok, t.vol)
				drums = true
			elif tok != "." and tok != "-":
				_note(tb, i * step_len, len * step_len, freq(tok), t.wave, t.vol, ti == 0)
			i += len
		if not drums:
			_lowpass(tb, 3200.0 if t.wave in ["square", "pulse", "saw"] else 7000.0)
		if ti == 0:
			_echo(tb, step_len * 3, 0.32)
		for j in total:
			buf[j] += tb[j]
	for j in total:
		buf[j] = tanh(buf[j] * 1.4) * 0.9
	var wav := to_wav(buf)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = buf.size() - 1  # a keverő a loop_end mintát is olvassa: buf.size() a pufferen túl lenne (Androidon összeomlás)
	return wav


## Visszhang körbeérő pufferen (a dal ismétlődik, így a vége a elejére cseng át).
static func _echo(buf: PackedFloat32Array, delay: int, fb: float) -> void:
	var n := buf.size()
	var wet := PackedFloat32Array()
	wet.resize(n)
	for pass_i in 2:  # a második kör a körbeérő részt pótolja
		for i in n:
			var j := i - delay
			if j < 0:
				j += n
			wet[i] = (buf[j] + wet[j]) * fb
	for i in n:
		buf[i] += wet[i] * 0.8


## Egy hang: pengetés-szerű felfutás és lecsengés kitartásra, hosszú hangon finom vibrato;
## a dallamszólam kap egy enyhén elhangolt második hangot is (élőbb, kórusos).
static func _note(buf: PackedFloat32Array, start: int, n: int, f: float, wave: String, vol: float, lead := false) -> void:
	var rel := mini(n, int(RATE * 0.04))
	n = mini(n, buf.size() - start)
	var duty := 0.5 if wave == "square" else 0.25 if wave == "pulse" else -1.0  # -1: nem négyszög
	var mix_sin := 0.38 if duty > 0.0 else 0.0
	var amp := 0.72 if duty > 0.0 else 1.0
	var tri := wave == "tri"
	var voices := 2 if lead else 1
	var decay := 1.0
	var dk := exp(-9.0 / RATE)
	var vib := 1.0
	for vi in voices:  # a második szólam kicsit elhangolva, halkabban (kórus)
		var ph := 0.0
		var detune := 1.0 if vi == 0 else 1.005
		var g := (0.8 if lead else 1.0) if vi == 0 else 0.35
		decay = 1.0
		for i in n:
			if lead and (i & 63) == 0:
				var t := float(i) / RATE
				vib = 1.0 + 0.005 * sin(TAU * 5.5 * t) * clampf((t - 0.18) * 4.0, 0.0, 1.0)
			var dt := f * detune * vib / RATE
			ph += dt
			if ph >= 1.0:
				ph -= 1.0
			var v: float
			if duty > 0.0:
				v = 1.0 if ph < duty else -1.0
				if ph < dt or ph > 1.0 - dt:
					v += _blep(ph, dt)
				var q := ph - duty
				if q < 0.0:
					q += 1.0
				if q < dt or q > 1.0 - dt:
					v -= _blep(q, dt)
				v = v * amp + sin(TAU * ph) * mix_sin
			elif tri:
				v = 4.0 * absf(ph - 0.5) - 1.0
			else:
				v = osc(wave, ph, dt)
			decay *= dk
			var env := minf(1.0, i / (RATE * 0.006)) * (0.62 + 0.38 * decay)
			if i > n - rel:
				env *= float(n - i) / rel
			buf[start + i] += v * env * vol * g


## Dobok: lábdob hangmagasság-eséssel és "kattanással", pergő tónus + tompított zaj, cin éles zaj.
static func _drum(buf: PackedFloat32Array, start: int, kind: String, vol: float) -> void:
	var n := mini(int(RATE * (0.16 if kind == "k" else 0.11 if kind == "s" else 0.04)), buf.size() - start)
	var ph := 0.0
	var lp := 0.0
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := float(i) / n
		var v := 0.0
		var noise := randf() * 2.0 - 1.0
		match kind:
			"k":
				ph = fmod(ph + (45.0 + 120.0 * exp(-t * 30.0)) / RATE, 1.0)
				v = sin(TAU * ph) * exp(-t * 18.0) * 1.2 + noise * exp(-t * 400.0) * 0.3
			"s":
				ph = fmod(ph + 185.0 / RATE, 1.0)
				lp += (noise - lp) * 0.45
				v = sin(TAU * ph) * exp(-t * 35.0) * 0.5 + lp * exp(-t * 22.0) * 0.9
			_:
				v = (noise - prev) * 0.5 * exp(-t * 70.0)  # felüláteresztő: csak a "csiszolás"
				prev = noise
		buf[start + i] += v * (1.0 - k * k) * vol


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
