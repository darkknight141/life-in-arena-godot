extends Node2D
## Динамическая отрисовка: юниты, снаряды, зоны, эффекты, огонь в Hideout.

const D := preload("res://scripts/data.gd")

var game
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _c(hex: String, a: float = 1.0) -> Color:
	var col := Color(hex)
	col.a = clampf(a, 0.0, 1.0)
	return col


func _circle(pos: Vector2, r: float, col: Color) -> void:
	draw_circle(pos, max(r, 0.5), col, true, -1.0, true)


func _ring_arc(pos: Vector2, r: float, col: Color, w: float, segs: int = 48) -> void:
	draw_arc(pos, max(r, 0.5), 0.0, TAU, segs, col, w, true)


func _txt(pos: Vector2, text: String, size: int, col: Color, outline: bool = false) -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var base := Vector2(pos.x - w * 0.5, pos.y + size * 0.35)
	if outline:
		var oc := Color(0, 0, 0, col.a * 0.8)
		for o in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
			draw_string(_font, base + o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, oc)
	draw_string(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw() -> void:
	if game == null or game.state == "menu" or game.hero.is_empty():
		return
	var t: float = game.world_time
	if game.loc == "hideout":
		_draw_hideout_items(t)
	elif game.loc == "arena":
		_draw_barrels()
		for z in game.zones:
			_draw_zone(z, t)
		_draw_selection()
		for c in game.creeps:
			_draw_creep(c, t)
	elif game.loc == "boss":
		_draw_boss_bg(t)
		for z in game.zones:
			_draw_zone(z, t)
		_draw_selection()
		for c in game.creeps:
			_draw_creep(c, t)
	if not game.hero.dead:
		_draw_hero(t)
	for p in game.projectiles:
		_draw_projectile(p)
	for s in game.slashes:
		_draw_slash(s)
	for p in game.particles:
		_draw_particle(p)
	for r in game.rings:
		_draw_ring(r)
	for f in game.floats:
		_draw_float(f)


# ------------------------------------------------------------ фон-динамика
func _draw_hideout_items(t: float) -> void:
	# костёр
	var x := 700.0
	var y := 232.0
	for i in range(10):
		var a: float = i * TAU / 10.0
		_circle(Vector2(x + cos(a) * 40.0, y + sin(a) * 24.0), 11.0, Color("#5a5148") if i % 2 == 0 else Color("#6b6157"))
	draw_circle(Vector2(x, y), 34.0, Color("#2a160c"))
	draw_line(Vector2(x - 26.0, y + 6.0), Vector2(x + 22.0, y - 6.0), Color("#4a2d17"), 7.0, true)
	draw_line(Vector2(x - 20.0, y - 8.0), Vector2(x + 26.0, y + 8.0), Color("#4a2d17"), 7.0, true)
	for i in range(3):
		var f: float = 0.8 + 0.2 * sin(t * 9.0 + i * 2.1)
		var fh: float = (46.0 - i * 10.0) * f
		var fx: float = x + sin(t * 3.0 + i) * 4.0
		_circle(Vector2(fx, y - fh * 0.35), (18.0 - i * 4.0) * 1.15, Color(1.0, 0.55, 0.18, 0.45))
		_circle(Vector2(fx, y - fh * 0.35), (18.0 - i * 4.0) * 0.8, Color(1.0, 0.78, 0.4, 0.9 if i < 2 else 0.8))
		_circle(Vector2(fx, y - fh * 0.3), (10.0 - i * 3.0) * 0.9, Color(1.0, 0.95, 0.8, 0.95))
	draw_circle(Vector2(x, y - 10.0), 260.0, Color(1.0, 0.62, 0.28, 0.035))
	draw_circle(Vector2(x, y - 10.0), 150.0, Color(1.0, 0.62, 0.28, 0.035))
	# искры
	for i in range(5):
		var k: float = fmod(t * (0.6 + i * 0.13) + i * 0.37, 1.0)
		var sx: float = x + sin(t * 2.0 + i * 2.2) * 26.0 * k
		var sy: float = y - 20.0 - k * 90.0
		_circle(Vector2(sx, sy), 2.2, Color(1.0, 0.75, 0.35, 1.0 - k))

	# лавка (справа сверху)
	_draw_stall(1050.0, 250.0, t)

	# портал внизу по центру
	var pulse: float = 0.85 + 0.15 * sin(t * 4.0)
	draw_circle(Vector2(700, 692), 70.0 * pulse, Color(1.0, 0.6, 0.25, 0.25))
	draw_circle(Vector2(700, 692), 44.0 * pulse, Color(1.0, 0.75, 0.4, 0.5))
	draw_circle(Vector2(700, 692), 24.0 * pulse, Color(1.0, 0.95, 0.8, 0.9))
	draw_arc(Vector2(700, 692), 52.0, 0.0, TAU, 48, Color(1.0, 0.86, 0.6, 0.9), 4.0, true)
	var label := "НА АРЕНУ"
	if game.next_wave_timer >= 0.0:
		label = "ВОЛНА %d ЧЕРЕЗ %d с" % [game.wave + 1, int(ceil(max(0.0, game.next_wave_timer)))]
	_txt(Vector2(700, 604.0), label, 16, Color("#ffe3a1"), true)
	_txt(Vector2(700, 748.0), "Пробел / Enter — в бой досрочно", 12, Color(0.85, 0.78, 0.64, 0.9), true)


func _draw_stall(sx: float, sy: float, t: float) -> void:
	draw_rect(Rect2(sx - 92.0, sy - 56.0, 184.0, 66.0), Color("#5a2f28"))
	draw_rect(Rect2(sx - 92.0, sy - 56.0, 184.0, 66.0), Color("#c99a5a"), false, 3.0)
	for i in range(7):
		draw_rect(Rect2(sx - 88.0 + i * 25.2, sy - 52.0, 25.2, 22.0), Color("#7a3f33") if i % 2 == 0 else Color("#d9b27a"))
	draw_rect(Rect2(sx - 84.0, sy + 4.0, 168.0, 18.0), Color("#3a2414"))
	draw_rect(Rect2(sx - 84.0, sy + 20.0, 168.0, 6.0), Color("#6b4424"))
	_txt(Vector2(sx, sy - 78.0), "ЛАВКА", 16, Color("#ffe3a1"), true)
	_txt(Vector2(sx, sy + 66.0), "B — купить", 11, Color(0.9, 0.82, 0.66, 0.9), true)
	# факел у лавки
	_torch(sx - 130.0, sy - 20.0, t)


func _torch(x: float, y: float, t: float) -> void:
	var f: float = 0.8 + 0.2 * sin(t * 11.0 + x)
	draw_rect(Rect2(x - 3.0, y - 2.0, 6.0, 14.0), Color("#3a2a18"))
	_circle(Vector2(x, y - 4.0), 34.0 * f, Color(1.0, 0.5, 0.2, 0.25))
	_circle(Vector2(x, y - 4.0), 18.0 * f, Color(1.0, 0.75, 0.4, 0.6))
	_circle(Vector2(x, y - 4.0), 8.0 * f, Color(1.0, 0.95, 0.75, 0.9))


func _draw_boss_bg(t: float) -> void:
	var W: float = D.WORLDS.boss.w
	var H: float = D.WORLDS.boss.h
	var cx: float = W * 0.5
	var cy: float = H * 0.5
	var col_hex: String = "#b23a2a"
	if game.boss != null:
		col_hex = game.boss.color
	elif not game.wave_def.is_empty() and game.wave_def.get("boss", null) != null:
		col_hex = D.BOSSES[game.wave_def.boss].color
	var pulse: float = 0.5 + 0.3 * sin(t * 2.4)
	_circle(Vector2(cx, cy), 400.0, _c(col_hex, 0.05 + 0.04 * pulse))
	_circle(Vector2(cx, cy), 300.0, _c(col_hex, 0.04 + 0.03 * pulse))
	_ring_arc(Vector2(cx, cy), 352.0, _c(col_hex, 0.35 + 0.3 * pulse), 4.0)
	# чаши с огнём
	for p in [Vector2(cx - 330.0, cy - 250.0), Vector2(cx + 330.0, cy - 250.0), Vector2(cx - 330.0, cy + 250.0), Vector2(cx + 330.0, cy + 250.0)]:
		var f: float = 0.85 + 0.15 * sin(t * 8.0 + p.x * 0.13)
		_circle(p + Vector2(0, -22.0), 70.0 * f, _c(col_hex, 0.28))
		_circle(p + Vector2(0, -22.0), 38.0 * f, _c(col_hex, 0.55))
		_circle(p + Vector2(0, -20.0), 18.0 * f, Color(1.0, 0.9, 0.7, 0.85))
		draw_rect(Rect2(p.x - 30.0, p.y - 8.0, 60.0, 18.0), Color("#231812"))
		draw_rect(Rect2(p.x - 30.0, p.y - 8.0, 60.0, 18.0), Color("#c99a5a"), false, 3.0)
	# свечение входа
	var g: float = 0.4 + 0.2 * sin(t * 3.0)
	draw_rect(Rect2(cx - 66.0, H - D.WORLDS.boss.wall - 30.0, 132.0, D.WORLDS.boss.wall + 10.0), Color(1.0, 0.55, 0.24, g * 0.35))


# ------------------------------------------------------------ бочки / выделение
func _draw_barrels() -> void:
	for b in game.barrels:
		if b.dead:
			continue
		var wob: float = sin(b.wobble * 22.0) * 3.0 * b.wobble if b.wobble > 0.0 else 0.0
		var c := Vector2(b.x + wob, b.y)
		_circle(c + Vector2(3, 9), 23.0, Color(0, 0, 0, 0.35))
		var col := Color("#ffe0b0") if b.hit_flash > 0.0 else Color("#8a5a2c")
		_circle(c, 23.0, col)
		_circle(c + Vector2(-7, -7), 13.0, Color("#c08a4a") if b.hit_flash <= 0.0 else Color("#fff0d8"))
		_ring_arc(c, 23.0, Color("#3a2412"), 3.0, 32)
		_ring_arc(c, 16.0, Color("#2f1d0e"), 2.5, 28)
		draw_line(c + Vector2(-15, -5), c + Vector2(15, 5), Color("#2f1d0e"), 2.5, true)
		draw_line(c + Vector2(-15, 5), c + Vector2(15, -5), Color("#2f1d0e"), 2.5, true)
		if b.hp < b.max_hp:
			var w := 40.0
			var x0: float = b.x - w * 0.5
			var y0: float = b.y - 36.0
			draw_rect(Rect2(x0, y0, w, 5.0), Color(0, 0, 0, 0.65))
			draw_rect(Rect2(x0 + 1.0, y0 + 1.0, (w - 2.0) * (b.hp / b.max_hp), 3.0), Color("#caa46a"))


func _draw_selection() -> void:
	var t = game.hero.selected
	if t != null and not t.dead:
		var col := Color(0.91, 0.77, 0.54, 0.65 + 0.25 * sin(game.world_time * 7.0)) if t.get("kind", "") == "barrel" else Color(1.0, 0.35, 0.27, 0.65 + 0.25 * sin(game.world_time * 7.0))
		_ring_arc(Vector2(t.x, t.y + 6.0), t.radius + 9.0, col, 2.5)


# ------------------------------------------------------------ зоны
func _draw_zone(z: Dictionary, t: float) -> void:
	if z.kind == "telegraph":
		var k: float = clampf(z.time / z.duration, 0.0, 1.0)
		var col: Color = _c(z.color, 0.12)
		_circle(Vector2(z.x, z.y), z.r, col)
		_ring_arc(Vector2(z.x, z.y), z.r, _c(z.color, 0.85), 4.0, 56)
		_circle(Vector2(z.x, z.y), z.r * k, _c(z.color, 0.22))
		_ring_arc(Vector2(z.x, z.y), z.r * k, Color(1.0, 0.9, 0.82, 0.8), 2.5, 56)
	elif z.kind == "rain":
		var fade: float = min(1.0, z.time * 6.0)
		fade = min(fade, (z.duration - z.time) * 2.5)
		fade = clampf(fade, 0.0, 1.0)
		_circle(Vector2(z.x, z.y), z.r, _c(z.color, 0.09 * fade))
		_ring_arc(Vector2(z.x, z.y), z.r, _c(z.color, 0.6 * fade), 3.0, 56)
		_ring_arc(Vector2(z.x, z.y), z.r * 0.82, _c(z.color, 0.25 * fade), 2.0, 48)
	elif z.kind == "burn":
		var fade2: float = min(1.0, z.time * 5.0)
		fade2 = min(fade2, (z.duration - z.time) * 2.5)
		fade2 = clampf(fade2, 0.0, 1.0)
		_circle(Vector2(z.x, z.y), z.r, Color(1.0, 0.5, 0.15, 0.16 * fade2))
		_circle(Vector2(z.x, z.y), z.r * 0.7, Color(1.0, 0.62, 0.22, 0.16 * fade2))
		_ring_arc(Vector2(z.x, z.y), z.r, Color(1.0, 0.54, 0.24, 0.45 * fade2), 2.5, 56)
		for i in range(9):
			var a: float = i * 2.4 + t * 0.8
			var r: float = (i * 37 % 100) / 100.0 * z.r * 0.8
			var fx: float = z.x + cos(a) * r
			var fy: float = z.y + sin(a) * r
			var h: float = 12.0 + 7.0 * sin(t * 9.0 + i * 2.1)
			_circle(Vector2(fx, fy - h * 0.3), 7.0, Color(1.0, 0.67, 0.27, 0.30 * fade2))


# ------------------------------------------------------------ крипы и боссы
func _draw_creep(c: Dictionary, t: float) -> void:
	if c.dead:
		return
	var r: float = c.radius
	var col: Color = Color(c.color)
	var pos := Vector2(c.x, c.y)
	if c.is_boss:
		var pulse: float = 0.5 + 0.3 * sin(t * 4.0 + c.x)
		_circle(pos, r * 2.0, _c(c.color, 0.12))
		_ring_arc(pos, r * 1.45, _c(c.color, 0.35 + pulse * 0.25), 3.0, 40)
		if c.whirl_time > 0.0:
			_ring_arc(pos, 105.0, Color(1.0, 0.67, 0.31, 0.75), 5.0, 56)
			for i in range(3):
				var a: float = t * 14.0 + i * TAU / 3.0
				_ring_arc(pos, 62.0 + i * 16.0, Color(1.0, 0.82, 0.5, 0.8), 4.0, 12)
	# тень
	_circle(pos + Vector2(3, r * 0.55), r * 0.95, Color(0, 0, 0, 0.3))
	# замах — смещение
	var off := Vector2.ZERO
	if c.attack_anim > 0.0:
		var k: float = sin((1.0 - c.attack_anim / 0.25) * PI)
		off = Vector2(cos(c.facing), sin(c.facing)) * k * 7.0
	# замедление
	if c.slow_time > 0.0:
		_circle(pos, r + 5.0, Color(0.55, 0.82, 1.0, 0.16))
		_ring_arc(pos, r + 6.0, Color(0.55, 0.82, 1.0, 0.75), 3.0, 32)
	var p: Vector2 = pos + off
	var body: Color = Color("#fff3e0") if c.hit_flash > 0.0 else col
	if c.is_image:
		body.a = 0.72
	_circle(p, r, body)
	if c.is_boss:
		_ring_arc(p, r, Color("#f0c27a"), 4.0, 40)
	else:
		_ring_arc(p, r, Color(0.06, 0.04, 0.03, 0.85), 2.5, 32)
	# глаза
	var fx: float = cos(c.facing)
	var fy: float = sin(c.facing)
	var px: float = -fy
	var py: float = fx
	var eye_col := Color(1.0, 0.96, 0.86, 0.92)
	_circle(p + Vector2(fx * r * 0.45 + px * r * 0.28, fy * r * 0.45 + py * r * 0.28), max(2.0, r * 0.13), eye_col)
	_circle(p + Vector2(fx * r * 0.45 - px * r * 0.28, fy * r * 0.45 - py * r * 0.28), max(2.0, r * 0.13), eye_col)
	# оружие
	if c.ranged:
		_ring_arc(p + Vector2(fx * r * 1.05, fy * r * 1.05), r * 0.6, Color("#d8ffb0") if c.is_boss else Color("#e7c68a"), 4.0 if c.is_boss else 2.5, 14)
	else:
		var ln: float = r * 1.35 if c.is_boss else r * 0.95
		var sx: float = p.x + fx * r * 0.9 + px * r * 0.55
		var sy: float = p.y + fy * r * 0.9 + py * r * 0.55
		var ang: float = c.facing + (-0.9 * (c.attack_anim / 0.25) if c.attack_anim > 0.0 else -0.35)
		draw_line(Vector2(sx, sy), Vector2(sx + cos(ang) * ln, sy + sin(ang) * ln), Color("#ffe2a8") if c.is_boss else Color("#cfd3d8"), 6.0 if c.is_boss else 3.5, true)
	# корона босса
	if c.is_boss:
		var cy: float = p.y - r - 8.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(p.x - 14, cy + 10), Vector2(p.x - 16, cy - 4), Vector2(p.x - 7, cy + 3), Vector2(p.x, cy - 8),
			Vector2(p.x + 7, cy + 3), Vector2(p.x + 16, cy - 4), Vector2(p.x + 14, cy + 10),
		]), Color("#ffd86b"))
	# оглушение
	if c.stun > 0.0:
		for i in range(3):
			var a2: float = t * 6.0 + i * TAU / 3.0
			_circle(Vector2(c.x + cos(a2) * r * 0.7, c.y - r - 12.0 + sin(a2) * 4.0), 3.0, Color("#ffe27a"))
	# полоска здоровья (не у босса — у него полоса сверху экрана)
	if not c.is_boss:
		var w: float = max(34.0, r * 2.0)
		var x0: float = c.x - w * 0.5
		var y0: float = c.y - r - 14.0 - 6.0
		draw_rect(Rect2(x0 - 1.0, y0 - 1.0, w + 2.0, 8.0), Color(0.03, 0.02, 0.02, 0.82))
		draw_rect(Rect2(x0, y0, w, 6.0), Color("#2a1d15"))
		draw_rect(Rect2(x0, y0, w * clampf(c.hp / c.max_hp, 0.0, 1.0), 6.0), Color("#e6a85a") if c.is_image else Color("#e0503c"))


# ------------------------------------------------------------ герой
func _draw_hero(t: float) -> void:
	var h: Dictionary = game.hero
	var r: float = h.radius
	var pos := Vector2(h.x, h.y)
	var col: Color = Color(h.color)
	var fx: float = cos(h.facing)
	var fy: float = sin(h.facing)
	var px: float = -fy
	var py: float = fx
	# ауры
	if h.buffs.fury > 0.0:
		_circle(pos, r * 2.2, Color(1.0, 0.43, 0.2, 0.16))
		_ring_arc(pos, r + 11.0 + sin(t * 12.0) * 2.0, Color(1.0, 0.59, 0.27, 0.85), 3.0, 30)
	if h.buffs.warcry > 0.0:
		_ring_arc(pos, r + 15.0, Color(1.0, 0.67, 0.35, 0.6), 2.5, 30)
	if h.buffs.arc_speed > 0.0:
		_ring_arc(pos, r + 14.0, Color(0.59, 0.92, 0.55, 0.65), 2.5, 30)
	if h.invuln > 0.0:
		_ring_arc(pos, r + 8.0, Color(1.0, 1.0, 0.86, 0.35 + 0.3 * sin(t * 18.0)), 3.0, 30)
	# выделение
	draw_arc(pos + Vector2(0, 8.0), r + 12.0, 0.0, TAU, 36, Color(0.47, 0.86, 0.51, 0.55), 2.5, true)
	# тень
	_circle(pos + Vector2(3, r * 0.6), r, Color(0, 0, 0, 0.32))
	# шлейф рывка
	if h.dash != null:
		for i in range(1, 5):
			_circle(pos - Vector2(fx, fy) * i * 18.0, r * (1.0 - i * 0.1), _c(h.color, 0.10 * (5 - i)))
	var off := Vector2.ZERO
	if h.attack_anim > 0.0:
		var k: float = sin((1.0 - h.attack_anim / 0.26) * PI)
		off = Vector2(fx, fy) * k * 8.0
	var p: Vector2 = pos + off
	var body: Color = Color("#ffe9e0") if h.hit_flash > 0.0 else col
	_circle(p, r, body)
	_ring_arc(p, r, Color("#f0d08a"), 3.0, 36)
	# буква-аватар
	_txt(p + Vector2(0, 1.0), h.avatar, int(r * 1.05), Color("#fff6e0"), false)
	# оружие
	if h.def.id == "warrior":
		var shp := p + Vector2(px * r * 0.95 - fx * r * 0.1, py * r * 0.95 - fy * r * 0.1)
		_circle(shp, r * 0.52, Color("#8f959e"))
		_ring_arc(shp, r * 0.52, Color("#f0d08a"), 2.5, 24)
		var ang: float = h.facing + (-1.0 * (h.attack_anim / 0.26) if h.attack_anim > 0.0 else 0.45)
		var sx: float = p.x - px * r * 0.9 + fx * r * 0.2
		var sy: float = p.y - py * r * 0.9 + fy * r * 0.2
		draw_line(Vector2(sx, sy), Vector2(sx + cos(ang) * r * 1.5, sy + sin(ang) * r * 1.5), Color("#e8edf2"), 5.0, true)
	elif h.def.id == "archer":
		var bp := p + Vector2(fx * r * 0.95, fy * r * 0.95)
		draw_arc(bp, r * 0.78, h.facing - 1.05, h.facing + 1.05, 16, Color("#d8b06a"), 4.0, true)
		if h.attack_anim > 0.0:
			draw_line(bp - Vector2(fx, fy) * r * 0.4, bp + Vector2(fx, fy) * r * 1.0, Color("#ffe6a0"), 2.5, true)
	else:
		var sxp: float = p.x + px * r * 1.05 + fx * r * 0.25
		var syp: float = p.y + py * r * 1.05 + fy * r * 0.25
		var tx: float = sxp + fx * r * 0.7 + px * r * 0.25
		var ty: float = syp + fy * r * 0.7 + py * r * 0.25
		draw_line(Vector2(sxp, syp), Vector2(tx, ty), Color("#8a5a2e"), 4.5, true)
		var pulse: float = 0.85 + 0.15 * sin(t * 6.0)
		_circle(Vector2(tx, ty), r * 0.55 * pulse, Color(1.0, 0.72, 0.35, 0.6))
		_circle(Vector2(tx, ty), r * 0.3 * pulse, Color(1.0, 0.95, 0.8, 0.95))
	if h.cast_anim > 0.0:
		var ck: float = h.cast_anim / 0.35
		_circle(p + Vector2(fx, fy) * r, r * 1.6 * ck, Color(1.0, 0.9, 0.6, 0.45))


# ------------------------------------------------------------ снаряды / взмахи / частицы / кольца / текст
func _draw_projectile(p: Dictionary) -> void:
	var col: Color = Color(p.color)
	if p.trail.size() > 1 and p.ptype != "arrow":
		for i in range(p.trail.size()):
			var k: float = float(i + 1) / float(p.trail.size())
			_circle(p.trail[i], p.radius * (0.4 + 0.5 * k), Color(col.r, col.g, col.b, 0.22 * k))
	var pos := Vector2(p.x, p.y)
	var dir := Vector2(cos(p.angle), sin(p.angle))
	match p.ptype:
		"arrow":
			draw_line(pos - dir * 20.0, pos + dir * 8.0, col, 3.0, true)
			draw_colored_polygon(PackedVector2Array([pos + dir * 13.0, pos + dir * 4.0 + Vector2(-dir.y, dir.x) * 4.5, pos + dir * 4.0 - Vector2(-dir.y, dir.x) * 4.5]), Color("#fff0b0"))
		"pierce":
			draw_line(pos - dir * 42.0, pos + dir * 10.0, Color(1.0, 0.9, 0.55, 0.6), 7.0, true)
			draw_line(pos - dir * 26.0, pos + dir * 12.0, Color("#fff3c4"), 4.0, true)
			_circle(pos + dir * 12.0, 6.0, Color("#ffffff"))
		"creepArrow":
			draw_line(pos - dir * 14.0, pos + dir * 7.0, col, 2.5, true)
			draw_colored_polygon(PackedVector2Array([pos + dir * 11.0, pos + dir * 3.0 + Vector2(-dir.y, dir.x) * 3.5, pos + dir * 3.0 - Vector2(-dir.y, dir.x) * 3.5]), Color("#ffe3b0"))
		"fireball":
			_circle(pos, p.radius * 1.9, Color(1.0, 0.45, 0.15, 0.45))
			_circle(pos, p.radius * 1.25, Color(1.0, 0.7, 0.28, 0.95))
			_circle(pos, p.radius * 0.6, Color("#fff1c0"))
		"poison":
			_circle(pos, p.radius * 2.0, Color(0.5, 0.85, 0.45, 0.4))
			_circle(pos, p.radius * 1.2, Color(0.72, 0.94, 0.6, 0.95))
			_circle(pos, p.radius * 0.55, Color(0.93, 1.0, 0.82))
		_:
			_circle(pos, p.radius * 1.8, Color(col.r, col.g, col.b, 0.35))
			_circle(pos, p.radius * 1.05, col)
			_circle(pos, p.radius * 0.5, Color("#ffffff"))


func _draw_slash(s: Dictionary) -> void:
	var k: float = s.life / s.max_life
	var pos := Vector2(s.x, s.y)
	var ang: float = s.angle
	var arc: float = s.arc * (1.0 - k * 0.35)
	var rr: float = s.r * 0.72
	draw_arc(pos, rr, ang - arc, ang + arc, 16, _c(s.color, 0.85 * k), max(1.0, s.r * 0.32 * (0.6 + 0.4 * k)), true)
	draw_arc(pos, rr, ang - arc * 0.85, ang + arc * 0.85, 14, Color(1.0, 0.96, 0.85, 0.7 * k), 3.0, true)


func _draw_particle(p: Dictionary) -> void:
	var a: float = clampf(p.life / p.max_life, 0.0, 1.0)
	var col: Color = _c(p.color, a)
	var pos := Vector2(p.x, p.y)
	if p.has("streak"):
		draw_line(pos - Vector2(0, p.streak), pos, col, p.size, true)
		return
	var size: float = p.size * (0.5 + 0.5 * a)
	if p.get("glow", false):
		_circle(pos, size * 1.8 + 1.0, _c(p.color, a * 0.25))
	_circle(pos, size, col)


func _draw_ring(r: Dictionary) -> void:
	var k: float = 1.0 - r.life / r.max_life
	var e: float = 1.0 - (1.0 - k) * (1.0 - k)
	var rad: float = lerpf(r.r0, r.r1, e)
	var a: float = clampf(r.life / r.max_life, 0.0, 1.0)
	_ring_arc(Vector2(r.x, r.y), rad, _c(r.color, a * 0.9), max(1.5, 5.0 * a), 48)


func _draw_float(f: Dictionary) -> void:
	var a: float = clampf(f.life / (f.max_life * 0.35), 0.0, 1.0)
	_txt(Vector2(f.x, f.y), f.text, f.size, _c(f.color, a), true)
