extends Node
## Процедурный звук: короткие тона/шумы синтезируются в AudioStreamWAV при старте (без внешних файлов).

const RATE := 22050
const POOL := 10

var streams := {}
var players: Array = []
var _next := 0
var _last := {}
var enabled := true


func _ready() -> void:
	for i in range(POOL):
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_build()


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
