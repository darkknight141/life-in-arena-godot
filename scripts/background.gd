extends Node2D
## Статичный фон локаций (рисуется один раз при смене локации, дальше кэшируется движком).

const D := preload("res://scripts/data.gd")

var game
var loc := ""

const C_BG := Color("#241e18")
const C_TILE_A := Color("#3a3128")
const C_TILE_B := Color("#352c24")
const C_WALL := Color("#17120e")
const C_BRICK := Color("#4a3a28")
const C_EDGE := Color("#6e5b3e")
const C_GOLD := Color("#c99a5a")


func set_location(name_: String) -> void:
	loc = name_
	queue_redraw()


func _draw() -> void:
	match loc:
		"arena": _draw_arena()
		"boss": _draw_boss()
		_: _draw_hideout()


func _c(hex: String, a: float = 1.0) -> Color:
	var col := Color(hex)
	col.a = a
	return col


func _text(pos: Vector2, text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, width: float = -1.0) -> void:
	var font: Font = ThemeDB.fallback_font
	if width < 0.0:
		width = 600.0
		pos = Vector2(pos.x - width * 0.5, pos.y)
	draw_string(font, pos, text, align, width, size, color)


func _draw_arena() -> void:
	var W: float = D.WORLDS.arena.w
	var H: float = D.WORLDS.arena.h
	var T: float = D.WORLDS.arena.wall
	draw_rect(Rect2(0, 0, W, H), C_BG)
	# плитка
	var ts := 80.0
	var cols := int(ceil((W - 2.0 * T) / ts))
	var rows := int(ceil((H - 2.0 * T) / ts))
	for r in range(rows):
		for c in range(cols):
			var x: float = T + c * ts
			var y: float = T + r * ts
			var wdt: float = min(ts, W - T - x)
			var hgt: float = min(ts, H - T - y)
			draw_rect(Rect2(x + 1.0, y + 1.0, wdt - 2.0, hgt - 2.0), C_TILE_A if (r + c) % 2 == 0 else C_TILE_B)
	# стены
	draw_rect(Rect2(0, 0, W, T), C_WALL)
	draw_rect(Rect2(0, H - T, W, T), C_WALL)
	draw_rect(Rect2(0, T, T, H - 2.0 * T), C_WALL)
	draw_rect(Rect2(W - T, T, T, H - 2.0 * T), C_WALL)
	var bx := 0.0
	while bx < W:
		draw_rect(Rect2(bx + 4.0, 14.0, 102.0, 34.0), C_BRICK)
		draw_rect(Rect2(bx + 4.0, H - 46.0, 102.0, 34.0), C_BRICK)
		bx += 110.0
	var by := T
	while by < H - T:
		draw_rect(Rect2(14.0, by + 4.0, 34.0, 102.0), C_BRICK)
		draw_rect(Rect2(W - 46.0, by + 4.0, 34.0, 102.0), C_BRICK)
		by += 110.0
	draw_rect(Rect2(T, T, W - 2.0 * T, H - 2.0 * T), C_EDGE, false, 5.0)

	# ворота-спавны
	for g in D.GATES:
		var sp: float = g.spread
		if g.dir == PI / 2.0:
			draw_rect(Rect2(g.x - sp, 0.0, sp * 2.0, T + 16.0), Color("#0d0906"))
			draw_rect(Rect2(g.x - sp, 0.0, sp * 2.0, T + 16.0), C_GOLD, false, 5.0)
			draw_rect(Rect2(g.x - sp - 16.0, 0.0, 16.0, T + 34.0), Color("#3d2f1f"))
			draw_rect(Rect2(g.x + sp, 0.0, 16.0, T + 34.0), Color("#3d2f1f"))
			draw_rect(Rect2(g.x - sp + 2.0, 2.0, sp * 2.0 - 4.0, T + 30.0), Color(1.0, 0.48, 0.2, 0.16))
			_text(Vector2(g.x, T + 62.0), "СПАВН", 14, Color(1.0, 0.68, 0.42, 0.78))
		else:
			draw_rect(Rect2(0.0, g.y - sp, T + 16.0, sp * 2.0), Color("#0d0906"))
			draw_rect(Rect2(0.0, g.y - sp, T + 16.0, sp * 2.0), C_GOLD, false, 5.0)
			draw_rect(Rect2(0.0, g.y - sp - 16.0, T + 34.0, 16.0), Color("#3d2f1f"))
			draw_rect(Rect2(0.0, g.y + sp, T + 34.0, 16.0), Color("#3d2f1f"))
			draw_rect(Rect2(2.0, g.y - sp + 2.0, T + 30.0, sp * 2.0 - 4.0), Color(1.0, 0.48, 0.2, 0.16))
			_text(Vector2(T + 60.0, g.y + 5.0), "СПАВН", 13, Color(1.0, 0.68, 0.42, 0.7))

	# эмблема в центре арены
	var cx: float = W * 0.5
	var cy: float = H * 0.5
	draw_circle(Vector2(cx, cy), 470.0, Color(0.78, 0.66, 0.42, 0.05))
	draw_arc(Vector2(cx, cy), 430.0, 0.0, TAU, 96, Color(0.59, 0.48, 0.31, 0.5), 7.0)
	draw_arc(Vector2(cx, cy), 385.0, 0.0, TAU, 96, Color(0.59, 0.48, 0.31, 0.32), 3.0)
	draw_arc(Vector2(cx, cy), 150.0, 0.0, TAU, 64, Color(0.59, 0.48, 0.31, 0.32), 3.0)
	draw_arc(Vector2(cx, cy), 66.0, 0.0, TAU, 48, Color(0.47, 0.66, 0.47, 0.5), 5.0)
	draw_arc(Vector2(cx, cy), 48.0, 0.0, TAU, 48, Color(0.47, 0.66, 0.47, 0.26), 3.0)
	for i in range(12):
		var a: float = i * TAU / 12.0
		draw_line(Vector2(cx + cos(a) * 150.0, cy + sin(a) * 150.0), Vector2(cx + cos(a) * 385.0, cy + sin(a) * 385.0), Color(0.59, 0.48, 0.31, 0.24), 4.0)


func _draw_hideout() -> void:
	var W: float = D.WORLDS.hideout.w
	var H: float = D.WORLDS.hideout.h
	var T: float = D.WORLDS.hideout.wall
	draw_rect(Rect2(0, 0, W, H), Color("#2a2018"))
	# доски
	var plank_h := 46.0
	var row := 0
	var y: float = T
	while y < H - T:
		var x: float = T - (90.0 if row % 2 == 1 else 0.0)
		while x < W - T:
			var x0: float = max(x, T)
			var x1: float = min(x + 180.0, W - T)
			if x1 > x0:
				draw_rect(Rect2(x0 + 1.0, y + 1.0, x1 - x0 - 2.0, plank_h - 2.0), Color("#4a3726") if row % 2 == 0 else Color("#43311f"))
				draw_rect(Rect2(x0, y, 2.0, plank_h), Color(0, 0, 0, 0.18))
			x += 180.0
		y += plank_h
		row += 1
	# тёплый круг у костра
	draw_circle(Vector2(700, 240), 340.0, Color(1.0, 0.66, 0.3, 0.05))
	draw_circle(Vector2(700, 240), 220.0, Color(1.0, 0.66, 0.3, 0.05))
	# ковёр
	draw_rect(Rect2(700 - 190.0, 470 - 95.0, 380.0, 190.0), Color(0.35, 0.14, 0.12, 0.75))
	draw_rect(Rect2(700 - 190.0, 470 - 95.0, 380.0, 190.0), C_GOLD, false, 6.0)
	draw_rect(Rect2(700 - 168.0, 470 - 73.0, 336.0, 146.0), Color(0.79, 0.6, 0.35, 0.5), false, 3.0)
	# стены
	draw_rect(Rect2(0, 0, W, T), C_WALL)
	draw_rect(Rect2(0, H - T, W, T), C_WALL)
	draw_rect(Rect2(0, T, T, H - 2.0 * T), C_WALL)
	draw_rect(Rect2(W - T, T, T, H - 2.0 * T), C_WALL)
	var bx := 0.0
	while bx < W:
		draw_rect(Rect2(bx + 4.0, 12.0, 102.0, 26.0), C_BRICK)
		draw_rect(Rect2(bx + 4.0, H - 36.0, 102.0, 26.0), C_BRICK)
		bx += 110.0
	var by := T
	while by < H - T:
		draw_rect(Rect2(12.0, by + 4.0, 26.0, 102.0), C_BRICK)
		draw_rect(Rect2(W - 36.0, by + 4.0, 26.0, 102.0), C_BRICK)
		by += 110.0
	draw_rect(Rect2(T, T, W - 2.0 * T, H - 2.0 * T), C_EDGE, false, 5.0)
	# сундук слева
	draw_rect(Rect2(280 - 56.0, 250 - 22.0, 112.0, 48.0), Color("#6b4424"))
	draw_rect(Rect2(280 - 56.0, 250 - 22.0, 112.0, 48.0), C_GOLD, false, 4.0)
	draw_rect(Rect2(280 - 56.0, 250 - 22.0, 112.0, 18.0), Color("#54331a"))
	draw_rect(Rect2(280 - 8.0, 250 - 8.0, 16.0, 16.0), Color("#ffd86b"))
	# основание портала
	draw_rect(Rect2(700 - 70.0, H - T, 140.0, T), Color("#0d0906"))
	draw_rect(Rect2(700 - 70.0, H - T + 4.0, 140.0, T - 4.0), C_GOLD, false, 4.0)


func _draw_boss() -> void:
	var W: float = D.WORLDS.boss.w
	var H: float = D.WORLDS.boss.h
	var T: float = D.WORLDS.boss.wall
	draw_rect(Rect2(0, 0, W, H), Color("#1a1310"))
	var ts := 80.0
	var cols := int(ceil((W - 2.0 * T) / ts))
	var rows := int(ceil((H - 2.0 * T) / ts))
	for r in range(rows):
		for c in range(cols):
			var x: float = T + c * ts
			var y: float = T + r * ts
			var wdt: float = min(ts, W - T - x)
			var hgt: float = min(ts, H - T - y)
			draw_rect(Rect2(x + 1.0, y + 1.0, wdt - 2.0, hgt - 2.0), Color("#2f2520") if (r + c) % 2 == 0 else Color("#2a201c"))
	# яма
	var c0 := Vector2(W * 0.5, H * 0.5)
	draw_circle(c0, 430.0, Color("#3a2822"))
	draw_circle(c0, 330.0, Color("#422d27"))
	draw_arc(c0, 430.0, 0.0, TAU, 96, Color("#7a5236"), 9.0)
	draw_arc(c0, 400.0, 0.0, TAU, 96, Color(0.79, 0.6, 0.35, 0.35), 4.0)
	draw_arc(c0, 240.0, 0.0, TAU, 72, Color(0.79, 0.6, 0.35, 0.22), 3.0)
	draw_arc(c0, 110.0, 0.0, TAU, 48, Color(0.79, 0.6, 0.35, 0.22), 3.0)
	for i in range(16):
		var a: float = i * TAU / 16.0
		var p := c0 + Vector2(cos(a), sin(a)) * 352.0
		draw_line(p + Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0)) * 14.0, p - Vector2(cos(a + PI / 2.0), sin(a + PI / 2.0)) * 14.0, Color(1.0, 0.59, 0.35, 0.35), 6.0)
	# стены
	draw_rect(Rect2(0, 0, W, T), Color("#140f0c"))
	draw_rect(Rect2(0, H - T, W, T), Color("#140f0c"))
	draw_rect(Rect2(0, T, T, H - 2.0 * T), Color("#140f0c"))
	draw_rect(Rect2(W - T, T, T, H - 2.0 * T), Color("#140f0c"))
	draw_rect(Rect2(T, T, W - 2.0 * T, H - 2.0 * T), Color("#5e3a2a"), false, 5.0)
	# вход
	draw_rect(Rect2(W * 0.5 - 70.0, H - T, 140.0, T), Color("#0d0906"))
	draw_rect(Rect2(W * 0.5 - 70.0, H - T + 4.0, 140.0, T - 4.0), C_GOLD, false, 4.0)
	_text(Vector2(W * 0.5, T - 34.0 + 80.0), "АРЕНА БОССА", 14, Color(1.0, 0.7, 0.47, 0.75))
