extends Node
## Процедурный звук: короткие тона/шумы синтезируются в AudioStreamWAV при старте (без внешних файлов).

const RATE := 22050
const POOL := 10

var streams := {}
var players: Array = []
var _next := 0
var _last := {}
var enabled := true
var music_player: AudioStreamPlayer
var music_stream: AudioStreamWAV
var music_wanted := false


func _ready() -> void:
	for i in range(POOL):
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_build()
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -2.0
	add_child(music_player)
	var t0: int = Time.get_ticks_msec()
	music_stream = _make_ambient()
	print("Ambient music built in %d ms" % (Time.get_ticks_msec() - t0))
	music_player.stream = music_stream


func start_music() -> void:
	music_wanted = true
	if not enabled or music_player == null or music_player.stream == null:
		return
	if not music_player.playing:
		music_player.stream_paused = false
		music_player.play()


func stop_music() -> void:
	music_wanted = false
	if music_player != null and music_player.playing:
		music_player.stop()


func set_enabled(v: bool) -> void:
	enabled = v
	if music_player == null:
		return
	if not v:
		music_player.stream_paused = true
	else:
		music_player.stream_paused = false
		if music_wanted and not music_player.playing:
			music_player.play()


# ------------------------------------------------------------ эмбиент для главного меню
## Бесшовный 24-секундный луп: мягкий пэд (Am → Fmaj7 → C → G), низкий дрон и редкие колокольчики.
## Генерируется один раз при старте, наружу (в WAV) хвосты заворачиваются по кругу.
func _make_ambient() -> AudioStreamWAV:
	var rate := 8000
	var dur := 24.0
	var n: int = int(rate * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	var tab := PackedFloat32Array()
	tab.resize(2048)
	for i in range(2048):
		tab[i] = sin(TAU * float(i) / 2048.0)

	# пэд: 4 аккорда по 6 с, каждый звучит 8.4 с (перекрытие 1.2 с с заворотом по кругу)
	var chords := [
		[110.0, 164.81, 220.0, 261.63, 329.63],     # Am
		[87.31, 130.81, 174.61, 220.0, 329.63],     # Fmaj7
		[130.81, 196.0, 261.63, 329.63, 392.0],     # C
		[98.0, 146.83, 196.0, 246.94, 293.66],      # G
	]
	for ci in range(4):
		var st: float = float(ci) * 6.0 - 1.2
		for fi in range(chords[ci].size()):
			_add_pad_note(buf, rate, tab, st, 8.4, chords[ci][fi], 0.085 if fi == 0 else 0.06, 1.6, 2.0)
	# низкий дрон A1 с медленной пульсацией
	_add_drone(buf, rate, tab, 55.0, 0.06)
	# колокольчики (пентатоника), каждые 1.5 с, с лёгким смещением
	var bells := [440.0, 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5]
	var pattern := [0, 2, 4, 3, 1, 5, 2, 4, 0, 3, 5, 2, 4, 1, 3, 0]
	for bi in range(16):
		var t0: float = float(bi) * 1.5 + (0.25 if bi % 4 == 1 else 0.0)
		_add_bell(buf, rate, tab, t0, bells[pattern[bi]], 0.05 + 0.015 * float((bi * 7) % 3))

	# нормализация
	var mx := 0.0
	for i in range(n):
		var av: float = absf(buf[i])
		if av > mx:
			mx = av
	if mx > 0.8:
		var k: float = 0.8 / mx
		for i in range(n):
			buf[i] *= k
	# в WAV (16 бит, моно, 8 кГц) с закольцовыванием
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var st2 := AudioStreamWAV.new()
	st2.format = AudioStreamWAV.FORMAT_16_BITS
	st2.mix_rate = rate
	st2.stereo = false
	st2.data = bytes
	st2.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st2.loop_begin = 0
	st2.loop_end = n
	return st2


func _add_pad_note(buf: PackedFloat32Array, rate: int, tab: PackedFloat32Array, start_sec: float, dur: float, freq: float, amp: float, attack: float, release: float) -> void:
	var n: int = buf.size()
	var start: int = posmod(int(round(start_sec * float(rate))), n)
	var cnt: int = int(dur * float(rate))
	var idx: int = start
	var inc: float = freq / float(rate) * 2048.0
	var inc2: float = inc * 2.0
	var ph := 0.0
	var ph2 := 0.0
	var a_k: float = 1.0 / max(1.0, attack * float(rate))
	var r_k: float = 1.0 / max(1.0, release * float(rate))
	for i in range(cnt):
		var e: float = minf(1.0, float(i) * a_k) * minf(1.0, float(cnt - i) * r_k)
		var s: float = (tab[int(ph) & 2047] + 0.22 * tab[int(ph2) & 2047]) * amp * e
		buf[idx] += s
		ph += inc
		ph2 += inc2
		idx += 1
		if idx >= n:
			idx = 0


func _add_drone(buf: PackedFloat32Array, _rate: int, tab: PackedFloat32Array, freq: float, amp: float) -> void:
	var n: int = buf.size()
	var inc: float = freq / 8000.0 * 2048.0
	var linc: float = 2048.0 / float(n)   # один цикл пульсации за весь луп
	var ph := 0.0
	var lp := 0.0
	for i in range(n):
		var a: float = amp * (0.72 + 0.28 * tab[int(lp) & 2047])
		buf[i] += (tab[int(ph) & 2047] + 0.3 * tab[(int(ph) * 2) & 2047]) * a
		ph += inc
		lp += linc


func _add_bell(buf: PackedFloat32Array, rate: int, tab: PackedFloat32Array, start_sec: float, freq: float, amp: float) -> void:
	var n: int = buf.size()
	var cnt: int = int(2.2 * float(rate))
	var idx: int = posmod(int(round(start_sec * float(rate))), n)
	var inc: float = freq / float(rate) * 2048.0
	var inc2: float = inc * 2.0
	var ph := 0.0
	var ph2 := 0.0
	var env := 1.0
	var dk: float = exp(-3.8 / float(cnt))
	for i in range(cnt):
		var e: float = env
		if i < 48:
			e *= float(i) / 48.0
		buf[idx] += (tab[int(ph) & 2047] + 0.22 * tab[int(ph2) & 2047]) * amp * e
		ph += inc
		ph2 += inc2
		env *= dk
		idx += 1
		if idx >= n:
			idx = 0


func _build() -> void:
	streams["click"] = _make([
		{"f": 620.0, "dur": 0.05, "wave": "sine", "vol": 0.22, "slide": 0.25},
	])
	streams["swing"] = _make([
		{"f": 260.0, "dur": 0.08, "wave": "tri", "vol": 0.22, "slide": -0.5},
		{"f": 900.0, "dur": 0.05, "wave": "noise", "vol": 0.10},
	])
	streams["hit"] = _make([
		{"f": 140.0, "dur": 0.08, "wave": "square", "vol": 0.16, "slide": -0.4},
		{"f": 800.0, "dur": 0.06, "wave": "noise", "vol": 0.20},
	])
	streams["shoot"] = _make([
		{"f": 720.0, "dur": 0.09, "wave": "tri", "vol": 0.20, "slide": -0.55},
	])
	streams["cast"] = _make([
		{"f": 420.0, "dur": 0.15, "wave": "tri", "vol": 0.22, "slide": 0.8},
	])
	streams["dash"] = _make([
		{"f": 1400.0, "dur": 0.15, "wave": "noise", "vol": 0.14},
		{"f": 300.0, "dur": 0.14, "wave": "sine", "vol": 0.14, "slide": 0.9},
	])
	streams["explode"] = _make([
		{"f": 220.0, "dur": 0.32, "wave": "noise", "vol": 0.38},
		{"f": 95.0, "dur": 0.3, "wave": "sine", "vol": 0.32, "slide": -0.55},
	])
	streams["nova"] = _make([
		{"f": 900.0, "dur": 0.3, "wave": "sine", "vol": 0.22, "slide": -0.75},
		{"f": 2400.0, "dur": 0.2, "wave": "noise", "vol": 0.08},
	])
	streams["heal"] = _make([
		{"f": 520.0, "dur": 0.15, "wave": "sine", "vol": 0.22, "slide": 0.5},
		{"f": 780.0, "dur": 0.22, "wave": "sine", "vol": 0.2, "slide": 0.33, "delay": 0.1},
	])
	streams["potion"] = _make([
		{"f": 380.0, "dur": 0.13, "wave": "sine", "vol": 0.22, "slide": 0.8},
		{"f": 700.0, "dur": 0.16, "wave": "sine", "vol": 0.18, "slide": 0.35, "delay": 0.1},
	])
	streams["levelup"] = _make([
		{"f": 523.25, "dur": 0.15, "wave": "tri", "vol": 0.24},
		{"f": 659.25, "dur": 0.15, "wave": "tri", "vol": 0.24, "delay": 0.1},
		{"f": 783.99, "dur": 0.26, "wave": "tri", "vol": 0.26, "delay": 0.2},
	])
	streams["coin"] = _make([
		{"f": 1050.0, "dur": 0.06, "wave": "tri", "vol": 0.16, "slide": 0.15},
	])
	streams["buy"] = _make([
		{"f": 880.0, "dur": 0.07, "wave": "tri", "vol": 0.2},
		{"f": 1175.0, "dur": 0.11, "wave": "tri", "vol": 0.2, "delay": 0.06},
	])
	streams["error"] = _make([
		{"f": 160.0, "dur": 0.14, "wave": "square", "vol": 0.16, "slide": -0.25},
	])
	streams["death"] = _make([
		{"f": 300.0, "dur": 0.5, "wave": "saw", "vol": 0.24, "slide": -0.75},
	])
	streams["wave"] = _make([
		{"f": 196.0, "dur": 0.22, "wave": "saw", "vol": 0.16, "slide": 0.05},
		{"f": 294.0, "dur": 0.3, "wave": "saw", "vol": 0.16, "slide": 0.05, "delay": 0.18},
	])
	streams["roar"] = _make([
		{"f": 140.0, "dur": 0.32, "wave": "saw", "vol": 0.22, "slide": -0.5},
		{"f": 300.0, "dur": 0.2, "wave": "noise", "vol": 0.1},
	])
	streams["boss"] = _make([
		{"f": 110.0, "dur": 0.5, "wave": "saw", "vol": 0.24, "slide": -0.25},
		{"f": 82.0, "dur": 0.6, "wave": "saw", "vol": 0.24, "slide": -0.3, "delay": 0.35},
		{"f": 150.0, "dur": 0.45, "wave": "noise", "vol": 0.18, "delay": 0.2},
	])
	streams["victory"] = _make([
		{"f": 523.25, "dur": 0.16, "wave": "tri", "vol": 0.24},
		{"f": 659.25, "dur": 0.16, "wave": "tri", "vol": 0.24, "delay": 0.14},
		{"f": 783.99, "dur": 0.16, "wave": "tri", "vol": 0.24, "delay": 0.28},
		{"f": 1046.5, "dur": 0.34, "wave": "tri", "vol": 0.26, "delay": 0.42},
	])


## parts: массив {f, dur, wave(sine/square/saw/tri/noise), vol, slide, delay}
func _make(parts: Array) -> AudioStreamWAV:
	var total := 0.0
	for pt in parts:
		total = max(total, float(pt.get("delay", 0.0)) + float(pt.dur))
	var n: int = int(total * RATE) + 1
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	for pt in parts:
		var f: float = pt.f
		var dur: float = pt.dur
		var vol: float = pt.get("vol", 0.5)
		var slide: float = pt.get("slide", 0.0)
		var wave: String = pt.get("wave", "sine")
		var start: int = int(float(pt.get("delay", 0.0)) * RATE)
		var cnt: int = max(1, int(dur * RATE))
		var phase := 0.0
		for i in range(cnt):
			var idx: int = start + i
			if idx >= n:
				break
			var k: float = float(i) / float(cnt)
			var fr: float = f * (1.0 + slide * k)
			phase += fr / RATE
			var s := 0.0
			match wave:
				"sine":
					s = sin(TAU * phase)
				"square":
					s = 1.0 if fposmod(phase, 1.0) < 0.5 else -1.0
				"saw":
					s = 2.0 * fposmod(phase, 1.0) - 1.0
				"tri":
					s = 2.0 * abs(2.0 * fposmod(phase, 1.0) - 1.0) - 1.0
				"noise":
					s = randf_range(-1.0, 1.0)
			var env: float = 1.0
			if i < 40:
				env = float(i) / 40.0
			env *= exp(-3.2 * k)
			buf[idx] += s * vol * env
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var v: float = clampf(buf[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 32000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = bytes
	return st


func play(sname: String, pitch: float = 1.0) -> void:
	if not enabled or not streams.has(sname):
		return
	var now: int = Time.get_ticks_msec()
	var gap: int = 15
	match sname:
		"hit":
			gap = 45
		"swing":
			gap = 60
		"shoot":
			gap = 70
		"click":
			gap = 35
		"coin":
			gap = 60
		"death":
			gap = 45
	if _last.has(sname) and now - int(_last[sname]) < gap:
		return
	_last[sname] = now
	if players.is_empty():
		return
	var p: AudioStreamPlayer = players[_next]
	_next = (_next + 1) % players.size()
	p.stream = streams[sname]
	p.pitch_scale = pitch
	p.play()
