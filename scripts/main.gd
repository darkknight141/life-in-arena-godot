extends Node2D
## «Жизнь на Арене» — игровая логика (перенос веб-прототипа v0.4 в Godot).

const D := preload("res://scripts/data.gd")
const BackgroundScript := preload("res://scripts/background.gd")
const DynamicScript := preload("res://scripts/dynamic.gd")
const UIScript := preload("res://scripts/ui.gd")
const AudioScript := preload("res://scripts/audio.gd")

# --- узлы ---
var bg: Node2D
var dyn: Node2D
var cam: Camera2D
var ui: CanvasLayer
var audio: Node

# --- состояние ---
var state := "menu"          # menu | playing | victory
var paused := false
var loc := "hideout"         # hideout | arena | boss
var world_time := 0.0
var elapsed := 0.0

var hero := {}
var creeps: Array = []
var barrels: Array = []
var projectiles: Array = []
var zones: Array = []
var floats: Array = []
var particles: Array = []
var rings: Array = []
var slashes: Array = []
var boss = null
var boss_clear_timer := 0.0
var victory_timer := 0.0

var wave := 0
var wave_state := "hideout"  # hideout | wave | done
var next_wave_timer := -1.0  # -1 — отсчёт не идёт, ждём кнопку
var wave_def := {}
var wave_spawns: Array = []
var spawn_idx := 0
var wave_time := 0.0
var total_kills := 0
var hold_timer := 0.0
var preview_slot := -1
var selected_hero_id := "warrior"
var rmb_down := false
var _last_hurt := 0.0
var _uid := 1
var mouse_world := Vector2.ZERO

# --- камера ---
var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var cam_w := 1280.0
var cam_h := 720.0
var cam_shake := 0.0
var shake_off := Vector2.ZERO


# ============================================================ запуск
func _ready() -> void:
	audio = AudioScript.new()
	add_child(audio)

	bg = BackgroundScript.new()
	bg.game = self
	bg.z_index = -10
	add_child(bg)

	dyn = DynamicScript.new()
	dyn.game = self
	dyn.z_index = 0
	add_child(dyn)

	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()

	ui = UIScript.new()
	add_child(ui)
	ui.setup(self)

	set_world("hideout")
	focus_cam(D.HIDEOUT_SPAWN)
	ui.show_menu()

	if "--smoke" in OS.get_cmdline_user_args():
		_smoke_test()


func bounds() -> Dictionary:
	return D.WORLDS[loc]


func sfx(sname: String, pitch: float = 1.0) -> void:
	if audio != null:
		audio.play(sname, pitch)


func _next_uid() -> int:
	_uid += 1
	return _uid


# ============================================================ камера
func set_world(name_: String) -> void:
	loc = name_
	var w: Dictionary = D.WORLDS[loc]
	cam_zoom = w["zoom"]
	cam_w = D.VIEW_W / cam_zoom
	cam_h = D.VIEW_H / cam_zoom
	if bg != null:
		bg.set_location(name_)


func clamp_cam(p: Vector2) -> Vector2:
	var w: Dictionary = D.WORLDS[loc]
	var hw: float = cam_w * 0.5
	var hh: float = cam_h * 0.5
	var x := p.x
	var y := p.y
	if w["w"] <= cam_w:
		x = w["w"] * 0.5
	else:
		x = clampf(x, hw, w["w"] - hw)
	if w["h"] <= cam_h:
		y = w["h"] * 0.5
	else:
		y = clampf(y, hh, w["h"] - hh)
	return Vector2(x, y)


func focus_cam(pos: Vector2) -> void:
	cam_pos = clamp_cam(pos)
	apply_cam()


func focus_hero() -> void:
	if hero.is_empty():
		return
	focus_cam(Vector2(hero.x, hero.y))


func apply_cam() -> void:
	if cam != null:
		cam.position = cam_pos + shake_off
		cam.zoom = Vector2(cam_zoom, cam_zoom)


func do_edge_scroll(dt: float) -> void:
	if ui.mouse_over_ui():
		return
	var m: Vector2 = get_viewport().get_mouse_position()
	var dx := 0.0
	var dy := 0.0
	if m.x <= D.EDGE_SIZE:
		dx = -1.0
	elif m.x >= D.VIEW_W - D.EDGE_SIZE:
		dx = 1.0
	if m.y <= D.EDGE_SIZE:
		dy = -1.0
	elif m.y >= D.VIEW_H - D.EDGE_SIZE:
		dy = 1.0
	if dx != 0.0 or dy != 0.0:
		cam_pos = clamp_cam(cam_pos + Vector2(dx, dy) * D.EDGE_SCROLL * dt)


# ============================================================ ввод
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if state != "playing":
			return
		if event.keycode == KEY_ESCAPE:
			on_escape()
			return
		if paused:
			return
		match event.keycode:
			KEY_Q: cast_ability(0)
			KEY_W: cast_ability(1)
			KEY_E: cast_ability(2)
			KEY_R: cast_ability(3)
			KEY_F: use_potion()
			KEY_B: ui.toggle_shop()
			KEY_ENTER, KEY_KP_ENTER:
				if loc == "hideout":
					try_start_wave()
			KEY_SPACE:
				if loc == "hideout":
					try_start_wave()
				else:
					focus_hero()
			KEY_C:
				focus_hero()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			rmb_down = event.pressed
			if event.pressed and state == "playing" and not paused:
				mouse_world = get_global_mouse_position()
				issue_order(mouse_world.x, mouse_world.y)
				hold_timer = 0.14
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if state == "playing" and not paused:
				mouse_world = get_global_mouse_position()
				hero.selected = enemy_at(mouse_world.x, mouse_world.y)


func on_escape() -> void:
	if paused:
		set_paused(false)
	elif ui.shop_open():
		ui.close_shop()
	else:
		set_paused(true)


func set_paused(v: bool) -> void:
	if state != "playing":
		return
	if paused == v:
		return
	paused = v
	if paused:
		rmb_down = false
	ui.on_pause_changed(paused)


func try_start_wave() -> void:
	if state != "playing" or loc != "hideout" or paused:
		return
	next_wave_timer = -1.0
	start_wave(wave + 1)


func return_to_menu() -> void:
	paused = false
	set_paused(false)
	state = "menu"
	ui.on_return_to_menu()


# ============================================================ математика
func dist2(ax: float, ay: float, bx: float, by: float) -> float:
	var dx: float = bx - ax
	var dy: float = by - ay
	return dx * dx + dy * dy


func dist(ax: float, ay: float, bx: float, by: float) -> float:
	return sqrt(dist2(ax, ay, bx, by))


func edge_dist(a, b) -> float:
	return dist(a.x, a.y, b.x, b.y) - a.radius - b.radius


func ang_diff(a: float, b: float) -> float:
	var d: float = fmod(b - a, TAU)
	if d > PI:
		d -= TAU
	if d < -PI:
		d += TAU
	return d


# ============================================================ старт игры
func start_game(hero_id: String) -> void:
	selected_hero_id = hero_id
	var def: Dictionary = D.HEROES[hero_id]
	hero = make_hero(def, D.HIDEOUT_SPAWN)
	creeps = []
	projectiles = []
	zones = []
	floats = []
	particles = []
	rings = []
	slashes = []
	boss = null
	boss_clear_timer = 0.0
	victory_timer = 0.0
	barrels = []
	build_barrels()
	wave = 0
	wave_state = "hideout"
	next_wave_timer = -1.0
	wave_def = {}
	wave_spawns = []
	spawn_idx = 0
	wave_time = 0.0
	elapsed = 0.0
	total_kills = 0
	hold_timer = 0.0
	preview_slot = -1
	paused = false
	rmb_down = false
	cam_shake = 0.0
	shake_off = Vector2.ZERO
	state = "playing"
	hero.stats = compute_stats(hero)
	set_world("hideout")
	focus_cam(Vector2(hero.x, hero.y))
	ui.on_game_start()
	add_toast("Ты в Hideout. У тебя %d золота — загляни в лавку, выбери способности («+») и жми «В бой»!" % D.START_GOLD, "big", 3600)


func build_barrels() -> void:
	var groups := [
		[700.0, 760.0, 4, 3], [1160.0, 520.0, 3, 2], [520.0, 1240.0, 2, 2], [1350.0, 980.0, 2, 2],
		[2200.0, 1000.0, 3, 2], [2600.0, 1650.0, 2, 2], [900.0, 1760.0, 2, 2], [2900.0, 650.0, 2, 2],
		[1840.0, 1880.0, 1, 3], [3180.0, 1300.0, 1, 3],
	]
	for g in groups:
		for r in range(g[3]):
			for c in range(g[2]):
				barrels.append(make_barrel(g[0] + c * 58.0, g[1] + r * 58.0))


func make_barrel(x: float, y: float) -> Dictionary:
	return {"kind": "barrel", "uid": _next_uid(), "x": x, "y": y, "radius": 24.0, "hp": 70.0, "max_hp": 70.0, "dead": false, "hit_flash": 0.0, "wobble": 0.0}


# ============================================================ герой
func make_hero(def: Dictionary, pos: Vector2) -> Dictionary:
	return {
		"kind": "hero", "def": def, "name": def["name"], "color": def["color"], "avatar": def["avatar"],
		"x": pos.x, "y": pos.y, "radius": def["radius"], "facing": -PI / 2.0,
		"level": 1, "xp": 0.0, "xp_next": D.xp_for_level(1),
		"max_hp": def["hp"], "hp": def["hp"], "max_mp": def["mp"], "mp": def["mp"],
		"gold": D.START_GOLD, "kills": 0,
		"inventory": [],
		"potions": 0,
		"cooldowns": [0.0, 0.0, 0.0, 0.0],
		"ability_levels": [0, 0, 0, 0],
		"skill_points": 1,
		"buffs": {"warcry": 0.0, "fury": 0.0, "arc_speed": 0.0},
		"warcry_mul": 1.3, "warcry_armor": 3.0, "fury_atk": 1.4, "fury_taken": 0.7,
		"stats": {},
		"move_target": null, "attack_target": null, "selected": null,
		"attack_cd": 0.0, "anim": 0.0, "attack_anim": 0.0, "cast_anim": 0.0, "hit_flash": 0.0,
		"dead": false, "respawn": 0.0, "stun": 0.0, "invuln": 0.0, "dash": null, "moving": false,
		"step": 0.0, "deaths": 0,
	}


func compute_stats(h: Dictionary) -> Dictionary:
	var d: Dictionary = h.def
	var g := {"sword": 0, "ring": 0, "armor": 0, "boots": 0, "gloves": 0, "crystal": 0, "fang": 0}
	for it in h.inventory:
		if g.has(it):
			g[it] += 1
	var lv: int = h.level - 1
	var b: Dictionary = h.buffs
	var max_hp: float = d.hp + d.growth.hp * lv
	var max_mp: float = d.mp + d.growth.mp * lv + g.crystal * 45.0
	var warcry_on: bool = b.warcry > 0.0
	var fury_on: bool = b.fury > 0.0
	var arc_on: bool = b.arc_speed > 0.0
	return {
		"max_hp": max_hp,
		"max_mp": max_mp,
		"hp_regen": d.hp_regen + d.growth.hp_regen * lv + g.ring * 2.5,
		"mp_regen": d.mp_regen + d.growth.mp_regen * lv + g.crystal * 1.4,
		"dmg": (d.dmg + d.growth.dmg * lv + g.sword * 9.0) * (h.warcry_mul if warcry_on else 1.0),
		"armor": d.armor + d.growth.armor * lv + g.armor * 3.0 + (h.warcry_armor if warcry_on else 0.0),
		"speed": d.speed * (1.0 + 0.12 * g.boots) * (1.25 if fury_on else 1.0) * (1.3 if arc_on else 1.0),
		"atk_interval": d.attack_interval / ((1.0 + 0.12 * g.gloves) * (h.fury_atk if fury_on else 1.0) * (1.15 if arc_on else 1.0)),
		"lifesteal": g.fang * 0.10 + (0.25 if fury_on else 0.0),
		"dmg_taken": h.fury_taken if fury_on else 1.0,
	}


func update_hero(dt: float) -> void:
	var h: Dictionary = hero
	var b: Dictionary = h.buffs
	for k in b.keys():
		b[k] = max(0.0, b[k] - dt)
	for i in range(4):
		h.cooldowns[i] = max(0.0, h.cooldowns[i] - dt)
	h.attack_cd = max(0.0, h.attack_cd - dt)
	h.hit_flash = max(0.0, h.hit_flash - dt)
	h.invuln = max(0.0, h.invuln - dt)
	h.cast_anim = max(0.0, h.cast_anim - dt)
	h.attack_anim = max(0.0, h.attack_anim - dt)
	h.anim = max(0.0, h.anim - dt * 3.4)
	h.stun = max(0.0, h.stun - dt)

	if h.dead:
		h.moving = false
		return

	var s: Dictionary = compute_stats(h)
	if s.max_hp > h.max_hp:
		h.hp += s.max_hp - h.max_hp
	h.max_hp = s.max_hp
	h.max_mp = s.max_mp
	h.stats = s
	var regen_mul: float = 4.0 if loc == "hideout" else 1.0
	h.hp = min(s.max_hp, h.hp + s.hp_regen * regen_mul * dt)
	h.mp = min(s.max_mp, h.mp + s.mp_regen * regen_mul * dt)

	if h.dash != null:
		update_hero_dash(dt)
		return
	if h.stun > 0.0:
		h.moving = false
		return

	var moving := false
	if h.attack_target != null:
		var t = h.attack_target
		if t.dead or t.hp <= 0.0:
			h.attack_target = null
			h.selected = null
		else:
			var dd: float = edge_dist(h, t)
			if dd > h.def.attack_range:
				moving = move_toward_pt(h, t.x, t.y, s.speed, dt, 4.0)
			else:
				h.facing = atan2(t.y - h.y, t.x - h.x)
				try_hero_attack(t)
	elif h.move_target != null:
		var mt: Vector2 = h.move_target
		if dist2(h.x, h.y, mt.x, mt.y) < 64.0:
			h.move_target = null
		else:
			moving = move_toward_pt(h, mt.x, mt.y, s.speed, dt, 2.0)
	else:
		var t2 = nearest_enemy(h.x, h.y, h.def.attack_range)
		if t2 != null:
			h.facing = atan2(t2.y - h.y, t2.x - h.x)
			try_hero_attack(t2)
	h.moving = moving
	# пыль из-под ног при беге
	if moving and randf() < 10.0 * dt:
		particles.append({
			"x": h.x - cos(h.facing) * h.radius * 0.5 + randf_range(-5.0, 5.0),
			"y": h.y + h.radius * 0.55 + randf_range(-3.0, 3.0),
			"vx": -cos(h.facing) * randf_range(10.0, 28.0), "vy": -randf_range(8.0, 20.0),
			"life": 0.32, "max_life": 0.32, "size": randf_range(2.5, 4.5), "color": "#b9a888",
		})


func try_hero_attack(target) -> void:
	var h: Dictionary = hero
	if h.attack_cd > 0.0 or h.stun > 0.0 or h.dead:
		return
	var s: Dictionary = h.stats
	h.attack_cd = s.atk_interval
	h.anim = 1.0
	h.attack_anim = 0.26
	h.facing = atan2(target.y - h.y, target.x - h.x)
	var cx: float = cos(h.facing)
	var sy: float = sin(h.facing)
	if target.get("kind", "") == "barrel":
		h.moving = false
		damage_barrel(target, s.dmg)
		add_slash(h.x + cx * (h.radius + 16.0), h.y + sy * (h.radius + 16.0), h.facing, 46.0, h.color)
		sfx("swing")
		return
	if h.def.melee:
		h.moving = false
		damage_creep(target, s.dmg, {"lifesteal": true, "source": "hero", "from_hero": true})
		add_slash(h.x + cx * (h.radius + 16.0), h.y + sy * (h.radius + 16.0), h.facing, 46.0, h.color)
		sfx("swing")
	else:
		projectiles.append(make_homing_projectile(Vector2(h.x + cx * h.radius, h.y + sy * h.radius), target, {
			"team": "hero", "dmg": s.dmg, "speed": 820.0 if h.def.id == "archer" else 680.0,
			"ptype": "arrow" if h.def.id == "archer" else "orb", "color": h.color, "radius": 7.0, "lifesteal": true,
		}))
		sfx("shoot")


func start_dash(ux: float, uy: float, opts: Dictionary) -> void:
	var h: Dictionary = hero
	h.dash = {
		"vx": ux * opts.speed, "vy": uy * opts.speed, "time": opts.max_dist / opts.speed,
		"hit_set": {}, "dmg": opts.get("dmg", 0.0), "hit_radius": opts.get("hit_radius", 60.0),
		"stop_on_barrel": opts.get("stop_on_barrel", true),
	}
	h.facing = atan2(uy, ux)
	h.move_target = null
	h.attack_target = null


func update_hero_dash(dt: float) -> void:
	var h: Dictionary = hero
	var d: Dictionary = h.dash
	h.moving = true
	h.step += 12.0 * dt
	var br = move_entity(h, d.vx * dt, d.vy * dt)
	if br != null and d.stop_on_barrel:
		h.dash = null
		return
	if d.dmg > 0.0:
		for c in creeps:
			if c.dead or d.hit_set.has(c.uid):
				continue
			var rr: float = d.hit_radius + c.radius
			if dist2(h.x, h.y, c.x, c.y) <= rr * rr:
				d.hit_set[c.uid] = true
				damage_creep(c, d.dmg, {"from_hero": true, "lifesteal": true, "source": "ability"})
	if randf() < 0.8:
		particles.append({"x": h.x + randf_range(-8.0, 8.0), "y": h.y + randf_range(-8.0, 8.0), "vx": 0.0, "vy": 0.0, "life": 0.3, "max_life": 0.3, "size": randf_range(4.0, 8.0), "color": h.color, "glow": true})
	d.time -= dt
	if d.time <= 0.0:
		h.dash = null


# ============================================================ описание способностей для подсказки
func ability_stats_text(slot: int) -> String:
	var h: Dictionary = hero
	if h.is_empty():
		return ""
	var s: Dictionary = compute_stats(h)
	var al: int = max(1, h.ability_levels[slot])
	var lvl: int = h.level
	var id: String = h.def.abilities[slot]
	match id:
		"war_q":
			var dmg: float = (25.0 + s.dmg * 0.8 + lvl * 4.0) * (1.0 + 0.30 * (al - 1))
			return "урон %d · оглушение %.1f с" % [int(round(dmg)), 1.0 + 0.1 * al]
		"war_w":
			return "+%d%% к урону · +%d брони · %d с" % [int(round((1.22 + 0.08 * al - 1.0) * 100.0)), 2 + al, 5 + 3 * al]
		"war_e":
			var dmg2: float = (20.0 + s.dmg * 0.5 + lvl * 2.0) * (1.0 + 0.30 * (al - 1))
			return "урон %d · дальность до 310" % int(round(dmg2))
		"war_r":
			return "длительность %d с · +%d%% скорости атаки · -%d%% получаемого урона · вампиризм 25%%" % [6 + 2 * al, int(round((1.3 + 0.1 * al - 1.0) * 100.0)), int(round((1.0 - (0.8 - 0.1 * al)) * 100.0))]
		"arc_q":
			var dmg3: float = (28.0 + s.dmg * 0.95 + lvl * 3.0) * (1.0 + 0.30 * (al - 1))
			return "урон %d · дальность 720 · пробивает врагов" % int(round(dmg3))
		"arc_w":
			var dmg4: float = (15.0 + s.dmg * 0.42 + lvl * 1.6) * (1.0 + 0.25 * (al - 1))
			return "5 стрел по %d урона · дальность 520" % int(round(dmg4))
		"arc_e":
			return "отскок до 250 · ускорение %d с" % int(round(0.9 + 0.4 * al))
		"arc_r":
			var dmg5: float = (12.0 + s.dmg * 0.22 + lvl * 1.5) * (1.0 + 0.35 * (al - 1))
			return "урон %d каждые 0.36 с · 4.2 с · радиус 168 · дальность 520" % int(round(dmg5))
		"mag_q":
			var dmg6: float = (30.0 + s.dmg * 0.9 + lvl * 3.0) * (1.0 + 0.30 * (al - 1))
			return "урон %d · взрыв радиусом 100 · дальность 600" % int(round(dmg6))
		"mag_w":
			var dmg7: float = (18.0 + s.dmg * 0.5 + lvl * 2.0) * (1.0 + 0.30 * (al - 1))
			var slow: int = int(round(min(0.7, 0.35 + 0.05 * al) * 100.0))
			return "урон %d · замедление %d%% на 2.5 с · радиус 195" % [int(round(dmg7)), slow]
		"mag_e":
			var pct: float = 0.16 + 0.05 * al
			var heal: int = int(round(h.max_hp * pct + 25.0))
			var mana_pct: int = int(round((0.06 + 0.03 * al) * 100.0))
			return "лечит %d HP (%d%%) · возвращает %d%% маны" % [heal, int(round(pct * 100.0)), mana_pct]
		"mag_r":
			var mult: float = 1.0 + 0.35 * (al - 1)
			var dmg8: float = (90.0 + s.dmg * 1.8 + lvl * 8.0) * mult
			var burn: float = (10.0 + s.dmg * 0.2 + lvl * 1.2) * mult
			return "урон %d · горение %d каждые 0.5 с · радиус 170 · дальность 560" % [int(round(dmg8)), int(round(burn))]
	return ""


func ability_next_text(slot: int) -> String:
	var h: Dictionary = hero
	if h.is_empty():
		return ""
	var meta: Dictionary = D.ABILITIES[h.def.abilities[slot]]
	var rank: int = h.ability_levels[slot]
	var max_rank: int = D.ability_max_rank(meta)
	if rank >= max_rank:
		return "Максимальный ранг"
	var need: int = D.ability_rank_req(meta, rank + 1)
	if h.level < need:
		return "Ранг %d откроется на %d уровне героя" % [rank + 1, need]
	if h.skill_points <= 0:
		return "Ранг %d доступен — нужно очко умений (даётся за уровень)" % (rank + 1)
	return "Можно изучить ранг %d — нажми «+» на кнопке" % (rank + 1)


func use_potion() -> void:
	var h: Dictionary = hero
	if h.is_empty() or h.dead:
		return
	if h.potions <= 0:
		add_toast("Нет зелий — купи в лавке (B)", "bad", 1300)
		return
	if h.hp >= h.max_hp * 0.97:
		add_toast("Здоровье уже полное", "bad", 1000)
		return
	h.potions -= 1
	var heal: float = h.max_hp * 0.45
	h.hp = min(h.max_hp, h.hp + heal)
	add_float(h.x, h.y - 42.0, "+%d" % int(round(heal)), "#8ff09a", 18)
	add_ring(h.x, h.y, 8.0, 80.0, 0.45, "#8ff09a")
	sfx("potion")


# ============================================================ способности: изучение
func can_learn(slot: int) -> bool:
	var h: Dictionary = hero
	if h.is_empty():
		return false
	var meta: Dictionary = D.ABILITIES[h.def.abilities[slot]]
	var rank: int = h.ability_levels[slot]
	if h.skill_points <= 0:
		return false
	if rank >= D.ability_max_rank(meta):
		return false
	return h.level >= D.ability_rank_req(meta, rank + 1)


func learn_ability(slot: int) -> bool:
	if hero.is_empty() or hero.dead:
		return false
	var h: Dictionary = hero
	var meta: Dictionary = D.ABILITIES[h.def.abilities[slot]]
	var rank: int = h.ability_levels[slot]
	var max_rank: int = D.ability_max_rank(meta)
	if rank >= max_rank:
		add_toast("Способность уже максимального ранга", "bad", 1200)
		return false
	var need: int = D.ability_rank_req(meta, rank + 1)
	if h.level < need:
		add_toast("«%s» (ранг %d) откроется на %d уровне героя" % [meta.name, rank + 1, need], "bad", 1700)
		return false
	if h.skill_points <= 0:
		add_toast("Нет очков умений — получи их за новые уровни", "bad", 1400)
		return false
	h.ability_levels[slot] = rank + 1
	h.skill_points -= 1
	add_ring(h.x, h.y, 10.0, 90.0, 0.45, "#ffd86b")
	for i in range(14):
		var a: float = randf() * TAU
		var r: float = randf_range(8.0, 36.0)
		particles.append({"x": h.x + cos(a) * r, "y": h.y + sin(a) * r, "vx": cos(a) * randf_range(30.0, 90.0), "vy": -randf_range(50.0, 130.0), "life": randf_range(0.4, 0.7), "max_life": 0.7, "size": randf_range(4.0, 7.0), "color": "#ffe08a", "glow": true})
	add_float(h.x, h.y - 46.0, "%s %d/%d" % [meta.name, rank + 1, max_rank], "#ffe08a", 15)
	add_toast("Изучено: %s (ранг %d/%d)" % [meta.name, rank + 1, max_rank], "good", 1600)
	sfx("buy")
	return true


# ============================================================ способности: каст
func aim_dir() -> Vector2:
	var v: Vector2 = mouse_world - Vector2(hero.x, hero.y)
	if v.length() > 8.0:
		return v.normalized()
	return Vector2(cos(hero.facing), sin(hero.facing))


func aim_dist() -> float:
	return dist(hero.x, hero.y, mouse_world.x, mouse_world.y)


func aim_point(rng: float) -> Vector2:
	var v: Vector2 = mouse_world - Vector2(hero.x, hero.y)
	if v.length() < 1.0:
		v = Vector2(cos(hero.facing), sin(hero.facing))
	if v.length() > rng:
		v = v.normalized() * rng
	return Vector2(hero.x, hero.y) + v


func cast_ability(slot: int) -> bool:
	if hero.is_empty() or hero.dead or hero.stun > 0.0 or hero.dash != null:
		return false
	if paused:
		return false
	var h: Dictionary = hero
	var id: String = h.def.abilities[slot]
	var meta: Dictionary = D.ABILITIES[id]
	var lvl: int = h.ability_levels[slot]
	if lvl <= 0:
		var need: int = D.ability_rank_req(meta, 1)
		sfx("error")
		if h.level < need:
			add_toast("«%s» откроется на %d уровне героя" % [meta.name, need], "bad", 1400)
		else:
			add_toast("Способность не изучена — нажми «+» на её кнопке", "bad", 1500)
		return false
	if h.cooldowns[slot] > 0.0:
		return false
	if h.mp < meta.cost:
		sfx("error")
		add_toast("Не хватает маны!", "bad", 900)
		return false
	var dir: Vector2 = aim_dir()
	var ok: bool = false
	match id:
		"war_q": ok = _ab_war_q(meta, lvl, dir)
		"war_w": ok = _ab_war_w(meta, lvl, dir)
		"war_e": ok = _ab_war_e(meta, lvl, dir)
		"war_r": ok = _ab_war_r(meta, lvl, dir)
		"arc_q": ok = _ab_arc_q(meta, lvl, dir)
		"arc_w": ok = _ab_arc_w(meta, lvl, dir)
		"arc_e": ok = _ab_arc_e(meta, lvl, dir)
		"arc_r": ok = _ab_arc_r(meta, lvl, dir)
		"mag_q": ok = _ab_mag_q(meta, lvl, dir)
		"mag_w": ok = _ab_mag_w(meta, lvl, dir)
		"mag_e": ok = _ab_mag_e(meta, lvl, dir)
		"mag_r": ok = _ab_mag_r(meta, lvl, dir)
	if ok:
		h.mp = max(0.0, h.mp - meta.cost)
		h.cooldowns[slot] = meta.cd
		h.cast_anim = 0.35
		if id != "arc_e":
			h.facing = atan2(dir.y, dir.x)
		match id:
			"war_q", "war_w":
				sfx("hit" if id == "war_q" else "cast")
			"war_e", "arc_e":
				sfx("dash")
			"war_r":
				sfx("roar")
			"arc_q", "arc_w":
				sfx("shoot")
			"arc_r", "mag_q", "mag_r":
				sfx("cast")
			"mag_w":
				sfx("nova")
			"mag_e":
				sfx("heal")
	return ok


# --- Воин ---
func _ab_war_q(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var ang: float = atan2(dir.y, dir.x)
	var R := 130.0
	var half := 1.05
	var dmg: float = (25.0 + s.dmg * 0.8 + h.level * 4.0) * (1.0 + 0.30 * (al - 1))
	var stun: float = 1.0 + 0.1 * al
	for c in creeps:
		if c.dead:
			continue
		var d: float = dist(h.x, h.y, c.x, c.y)
		if d > R + c.radius:
			continue
		var a: float = atan2(c.y - h.y, c.x - h.x)
		if abs(ang_diff(ang, a)) > half + (c.radius / max(d, 1.0)) * 0.6:
			continue
		damage_creep(c, dmg, {"from_hero": true, "lifesteal": true, "source": "ability"})
		c.stun = max(c.stun, stun)
		spawn_hit_spark(c.x, c.y, "#ffd98a")
	add_slash(h.x + cos(ang) * 42.0, h.y + sin(ang) * 42.0, ang, 88.0, "#ffd27a", 1.9)
	add_ring(h.x, h.y, 20.0, R, 0.28, "#ffd27a")
	cam_shake = max(cam_shake, 4.0)
	return true


func _ab_war_w(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var dur: float = 5.0 + 3.0 * al
	h.warcry_mul = 1.22 + 0.08 * al
	h.warcry_armor = 2.0 + al
	h.buffs.warcry = dur
	add_ring(h.x, h.y, 12.0, 130.0, 0.5, "#ff9a5a")
	for i in range(16):
		var a: float = randf() * TAU
		particles.append({"x": h.x + cos(a) * 26.0, "y": h.y + sin(a) * 26.0, "vx": cos(a) * randf_range(60.0, 140.0), "vy": sin(a) * randf_range(60.0, 140.0), "life": 0.45, "max_life": 0.45, "size": randf_range(4.0, 8.0), "color": "#ffb066", "glow": true})
	add_toast("Боевой клич: +%d%% урона, +%d брони на %d с" % [int(round((h.warcry_mul - 1.0) * 100.0)), int(h.warcry_armor), int(dur)], "good", 1500)
	return true


func _ab_war_e(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var length: float = clampf(aim_dist(), 140.0, meta.range)
	start_dash(dir.x, dir.y, {
		"max_dist": length, "speed": 980.0,
		"dmg": (20.0 + s.dmg * 0.5 + h.level * 2.0) * (1.0 + 0.30 * (al - 1)), "hit_radius": 64.0,
	})
	cam_shake = max(cam_shake, 3.0)
	return true


func _ab_war_r(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var dur: float = 6.0 + 2.0 * al
	h.fury_atk = 1.3 + 0.1 * al
	h.fury_taken = 0.8 - 0.1 * al
	h.buffs.fury = dur
	add_ring(h.x, h.y, 14.0, 150.0, 0.55, "#ff5a3c")
	for i in range(22):
		var a: float = randf() * TAU
		particles.append({"x": h.x + cos(a) * 24.0, "y": h.y + sin(a) * 24.0, "vx": cos(a) * randf_range(80.0, 200.0), "vy": sin(a) * randf_range(80.0, 200.0), "life": 0.6, "max_life": 0.6, "size": randf_range(5.0, 10.0), "color": "#ff5a3c" if i % 2 == 0 else "#ffd05a", "glow": true})
	cam_shake = max(cam_shake, 8.0)
	add_toast("Неистовство на %d с: +%d%% скорости атаки, 25%% вампиризма, -%d%% получаемого урона" % [int(dur), int(round((h.fury_atk - 1.0) * 100.0)), int(round((1.0 - h.fury_taken) * 100.0))], "good", 1800)
	return true


# --- Лучник ---
func _ab_arc_q(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var sp := 1080.0
	projectiles.append(make_projectile({
		"x": h.x + dir.x * h.radius, "y": h.y + dir.y * h.radius, "vx": dir.x * sp, "vy": dir.y * sp,
		"team": "hero", "dmg": (28.0 + s.dmg * 0.95 + h.level * 3.0) * (1.0 + 0.30 * (al - 1)),
		"radius": 12.0, "life": meta.range / sp, "pierce": true, "ptype": "pierce", "color": "#ffe08a", "lifesteal": true,
	}))
	spawn_muzzle(h.x + dir.x * 30.0, h.y + dir.y * 30.0, "#ffe08a")
	cam_shake = max(cam_shake, 3.0)
	return true


func _ab_arc_w(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var base: float = atan2(dir.y, dir.x)
	var sp := 880.0
	for i in range(-2, 3):
		var a: float = base + i * 0.2
		projectiles.append(make_projectile({
			"x": h.x + cos(a) * h.radius, "y": h.y + sin(a) * h.radius, "vx": cos(a) * sp, "vy": sin(a) * sp,
			"team": "hero", "dmg": (15.0 + s.dmg * 0.42 + h.level * 1.6) * (1.0 + 0.25 * (al - 1)),
			"radius": 7.0, "life": meta.range / sp, "ptype": "arrow", "color": "#b8e986", "lifesteal": true,
		}))
	spawn_muzzle(h.x + dir.x * 30.0, h.y + dir.y * 30.0, "#b8e986")
	return true


func _ab_arc_e(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	add_ring(h.x, h.y, 8.0, 70.0, 0.3, "#9fe08a")
	start_dash(-dir.x, -dir.y, {"max_dist": meta.range, "speed": 1050.0, "dmg": 0.0})
	h.buffs.arc_speed = 0.9 + 0.4 * al
	return true


func _ab_arc_r(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var pt: Vector2 = aim_point(meta.range)
	zones.append({
		"kind": "rain", "x": pt.x, "y": pt.y, "r": 168.0, "time": 0.0, "duration": 4.2,
		"tick": 0.05, "tick_every": 0.36,
		"dmg": (12.0 + s.dmg * 0.22 + h.level * 1.5) * (1.0 + 0.35 * (al - 1)),
		"color": "#ffd27a",
	})
	add_ring(pt.x, pt.y, 168.0, 172.0, 0.35, "#ffd27a")
	cam_shake = max(cam_shake, 4.0)
	return true


# --- Маг ---
func _ab_mag_q(meta: Dictionary, al: int, dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var sp := 660.0
	var rng: float = clampf(aim_dist(), 140.0, meta.range)
	projectiles.append(make_projectile({
		"x": h.x + dir.x * h.radius, "y": h.y + dir.y * h.radius, "vx": dir.x * sp, "vy": dir.y * sp,
		"team": "hero", "dmg": (30.0 + s.dmg * 0.9 + h.level * 3.0) * (1.0 + 0.30 * (al - 1)),
		"radius": 12.0, "life": rng / sp, "ptype": "fireball", "color": "#ff8a3c", "lifesteal": true,
		"explode_radius": 100.0,
	}))
	spawn_muzzle(h.x + dir.x * 30.0, h.y + dir.y * 30.0, "#ffb066")
	return true


func _ab_mag_w(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var R := 195.0
	var dmg: float = (18.0 + s.dmg * 0.5 + h.level * 2.0) * (1.0 + 0.30 * (al - 1))
	var slow_factor: float = min(0.7, 0.35 + 0.05 * al)
	for c in creeps:
		if c.dead:
			continue
		if dist(h.x, h.y, c.x, c.y) <= R + c.radius:
			damage_creep(c, dmg, {"from_hero": true, "source": "ability"})
			c.slow_time = max(c.slow_time, 2.5)
			c.slow_factor = max(c.slow_factor, slow_factor)
	add_ring(h.x, h.y, 16.0, R, 0.45, "#8fd8ff")
	add_ring(h.x, h.y, 8.0, R * 0.7, 0.55, "#d6f2ff")
	for i in range(18):
		var a: float = randf() * TAU
		var r: float = randf_range(30.0, R)
		particles.append({"x": h.x + cos(a) * r, "y": h.y + sin(a) * r, "vx": randf_range(-20.0, 20.0), "vy": randf_range(-70.0, -20.0), "life": randf_range(0.35, 0.7), "max_life": 0.7, "size": randf_range(3.0, 7.0), "color": "#bfe9ff" if i % 2 == 0 else "#7fc8ff", "glow": true})
	cam_shake = max(cam_shake, 4.0)
	return true


func _ab_mag_e(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var heal: float = h.max_hp * (0.16 + 0.05 * al) + 25.0
	var mana: float = h.max_mp * (0.06 + 0.03 * al)
	h.hp = min(h.max_hp, h.hp + heal)
	h.mp = min(h.max_mp, h.mp + mana)
	add_float(h.x, h.y - 40.0, "+%d" % int(round(heal)), "#8ff09a", 18)
	add_ring(h.x, h.y, 10.0, 90.0, 0.5, "#8ff09a")
	for i in range(14):
		var a: float = randf() * TAU
		var r: float = randf_range(10.0, 40.0)
		particles.append({"x": h.x + cos(a) * r, "y": h.y + sin(a) * r, "vx": randf_range(-15.0, 15.0), "vy": randf_range(-110.0, -50.0), "life": randf_range(0.5, 0.9), "max_life": 0.9, "size": randf_range(4.0, 8.0), "color": "#9ff0a4", "glow": true})
	return true


func _ab_mag_r(meta: Dictionary, al: int, _dir: Vector2) -> bool:
	var h: Dictionary = hero
	var s: Dictionary = h.stats
	var pt: Vector2 = aim_point(meta.range)
	var mult: float = 1.0 + 0.35 * (al - 1)
	var dmg: float = (90.0 + s.dmg * 1.8 + h.level * 8.0) * mult
	var burn_dmg: float = (10.0 + s.dmg * 0.2 + h.level * 1.2) * mult
	zones.append({
		"kind": "telegraph", "x": pt.x, "y": pt.y, "r": 170.0, "time": 0.0, "duration": 1.05, "tick": 0.0,
		"color": "#ff7a3c", "effect": "meteor", "dmg": dmg, "burn_dmg": burn_dmg,
	})
	add_toast("Метеор летит!", "big", 900)
	return true


# ============================================================ магазин и инвентарь
func item_def(id: String) -> Dictionary:
	for g in D.GEAR:
		if g.id == id:
			return g
	return {}


func gear_count(id: String) -> int:
	if id == "potion":
		return hero.potions
	var n := 0
	for it in hero.inventory:
		if it == id:
			n += 1
	return n


func inv_full() -> bool:
	return hero.inventory.size() >= D.INVENTORY_SLOTS


func sell_price(id: String) -> int:
	var item: Dictionary = item_def(id)
	if item.is_empty():
		return 0
	return int(round(item.price * D.SELL_RATIO))


func buy_gear(id: String) -> bool:
	if hero.is_empty() or hero.dead:
		return false
	if loc != "hideout":
		sfx("error")
		add_toast("Лавка работает только в Hideout!", "bad", 1400)
		return false
	var item: Dictionary = item_def(id)
	if item.is_empty():
		return false
	if hero.gold < item.price:
		sfx("error")
		add_toast("Не хватает золота!", "bad", 1000)
		return false
	if id == "potion":
		if hero.potions >= item.stack:
			sfx("error")
			add_toast("Максимум зелий (5)", "bad", 1100)
			return false
		hero.potions += 1
	else:
		if inv_full():
			sfx("error")
			add_toast("Инвентарь заполнен (6 слотов) — продай что-нибудь (ПКМ по предмету)", "bad", 1800)
			return false
		hero.inventory.append(id)
		if id == "crystal":
			var before: Dictionary = compute_stats(hero)
			hero.max_mp = before.max_mp
			hero.mp = min(hero.max_mp, hero.mp + 45.0)
	hero.gold -= item.price
	sfx("buy")
	return true


# Продажа предмета из инвентаря по индексу слота (70% цены, только в Hideout)
func sell_gear(index: int) -> bool:
	if hero.is_empty() or hero.dead:
		return false
	if loc != "hideout":
		add_toast("Продажа работает только в Hideout!", "bad", 1400)
		return false
	if index < 0 or index >= hero.inventory.size():
		return false
	var id: String = hero.inventory[index]
	var item: Dictionary = item_def(id)
	if item.is_empty():
		return false
	var refund: int = sell_price(id)
	hero.inventory.remove_at(index)
	hero.gold += refund
	# пересчёт статов после снятия предмета (мана не должна превысить новый максимум)
	var st: Dictionary = compute_stats(hero)
	hero.max_mp = st.max_mp
	hero.mp = min(hero.mp, hero.max_mp)
	hero.max_hp = st.max_hp
	hero.hp = min(hero.hp, hero.max_hp)
	hero.stats = st
	add_toast("Продано: %s (+%d золота)" % [item.name, refund], "good", 1600)
	add_float(hero.x, hero.y - 44.0, "+%d золота" % refund, "#ffd86b", 15)
	sfx("coin")
	return true


# ============================================================ бой: крипы
func nearest_enemy(x: float, y: float, rng: float):
	var best = null
	var best_d := INF
	for c in creeps:
		if c.dead:
			continue
		var d: float = dist(x, y, c.x, c.y) - c.radius
		if d <= rng and d < best_d:
			best_d = d
			best = c
	return best


func enemy_at(wx: float, wy: float):
	if loc == "hideout":
		return null
	var best = null
	var best_d := INF
	for c in creeps:
		if c.dead:
			continue
		var d: float = dist(wx, wy, c.x, c.y)
		if d <= c.radius + 10.0 and d < best_d:
			best = c
			best_d = d
	# бочки-препятствия есть только на основной арене (в арене босса их нет)
	if loc == "arena":
		for b in barrels:
			if b.dead:
				continue
			var d2v: float = dist(wx, wy, b.x, b.y)
			if d2v <= b.radius + 8.0 and d2v < best_d:
				best = b
				best_d = d2v
	return best


func issue_order(wx: float, wy: float) -> void:
	if hero.is_empty() or hero.dead:
		return
	var target = enemy_at(wx, wy)
	if target != null:
		hero.attack_target = target
		hero.move_target = null
		hero.selected = target
		add_ring(target.x, target.y, target.radius + 6.0, target.radius + 2.0, 0.25, "#e7c48a" if target.get("kind", "") == "barrel" else "#ff6a55")
	else:
		hero.attack_target = null
		var w: Dictionary = D.WORLDS[loc]
		var wall: float = w["wall"]
		var r: float = hero.radius
		hero.move_target = Vector2(clampf(wx, wall + r, w["w"] - wall - r), clampf(wy, wall + r, w["h"] - wall - r))
		add_ring(hero.move_target.x, hero.move_target.y, 3.0, 15.0, 0.3, "#9fe08a")


func create_creep(type_id: String, x: float, y: float, wave_num: int, gate: int, custom: Dictionary = {}) -> Dictionary:
	var boss_def = D.BOSSES.get(type_id, null)
	var is_boss: bool = boss_def != null
	var def: Dictionary = boss_def if is_boss else D.CREEPS[type_id]
	var hp: float
	var dmg: float
	var gold: int
	var xp: float
	if not custom.is_empty():
		hp = custom.get("hp", 10.0)
		dmg = custom.get("dmg", 5.0)
		gold = 0
		xp = 0.0
	elif is_boss:
		hp = def.hp
		dmg = def.dmg
		gold = def.gold
		xp = def.xp
	else:
		hp = def.hp * D.wave_hp_mul(wave_num)
		dmg = def.dmg * D.wave_dmg_mul(wave_num)
		gold = int(round(def.gold * D.wave_gold_mul(wave_num)))
		xp = round(def.xp * D.wave_xp_mul(wave_num))
	var c := {
		"kind": "boss" if is_boss else "creep", "uid": _next_uid(), "type": type_id, "sprite": custom.get("sprite", type_id),
		"name": def.name, "color": def.color, "x": x, "y": y, "radius": def.radius, "facing": 0.0,
		"max_hp": hp, "hp": hp, "dmg": dmg, "gold": gold, "xp": xp,
		"speed": def.speed, "ranged": def.get("ranged", false), "range": def.range, "interval": def.interval,
		"proj_speed": def.get("proj_speed", 430.0),
		"attack_cd": randf_range(0.3, 0.9), "anim": 0.0, "attack_anim": 0.0, "cast_anim": 0.0, "hit_flash": 0.0,
		"stun": 0.0, "slow_time": 0.0, "slow_factor": 0.0, "dead": false, "is_boss": is_boss, "is_image": false,
		"gate": gate, "wave": wave_num, "windup": -1.0, "moving": false, "step": randf_range(0.0, 6.0),
		"enraged": false, "whirl_time": 0.0, "whirl_tick": 0.0, "mirror_stage": 2,
		"ab": {"slam": 3.5, "fan": 3.2, "summon": 6.5, "whirl": 4.5},
	}
	if not custom.is_empty():
		if custom.get("is_image", false):
			c.is_image = true
			c.kind = "creep"
		if custom.has("name"):
			c.name = custom["name"]
		if custom.has("color"):
			c.color = custom["color"]
	if not is_boss and not hero.is_empty():
		c.facing = atan2(hero.y - y, hero.x - x)
	return c


func update_creeps(dt: float) -> void:
	for c in creeps:
		update_creep(c, dt)
		# тяжёлая поступь босса — пыль из-под ног
		if c.moving and c.is_boss and not c.dead and randf() < 7.0 * dt:
			particles.append({
				"x": c.x + randf_range(-c.radius * 0.6, c.radius * 0.6),
				"y": c.y + c.radius * 0.6, "vx": randf_range(-15.0, 15.0), "vy": -randf_range(6.0, 18.0),
				"life": 0.4, "max_life": 0.4, "size": randf_range(3.5, 6.5), "color": "#a89880",
			})


func update_creep(c: Dictionary, dt: float) -> void:
	c.hit_flash = max(0.0, c.hit_flash - dt)
	c.attack_cd = max(0.0, c.attack_cd - dt)
	c.anim = max(0.0, c.anim - dt * 3.4)
	c.attack_anim = max(0.0, c.attack_anim - dt)
	c.cast_anim = max(0.0, c.cast_anim - dt)
	if c.dead:
		return
	if c.stun > 0.0:
		c.stun -= dt
		c.moving = false
		c.windup = -1.0
		return
	var speed: float = c.speed
	if c.slow_time > 0.0:
		c.slow_time -= dt
		speed *= 1.0 - c.slow_factor
		if c.slow_time <= 0.0:
			c.slow_factor = 0.0
	c["_speed"] = speed

	if c.is_boss:
		update_boss_abilities(c, dt)

	# Вихрь Блейдмастера
	if c.whirl_time > 0.0:
		c.whirl_time -= dt
		c.whirl_tick -= dt
		c.facing += dt * 20.0
		if not hero.dead:
			move_toward_pt(c, hero.x, hero.y, speed * 1.3, dt, 10.0)
			c.moving = true
			if edge_dist(c, hero) <= 105.0 and c.whirl_tick <= 0.0:
				c.whirl_tick = 0.28
				damage_hero(c.dmg * 0.62, c, {})
		if c.whirl_time <= 0.0:
			c.ab.whirl = 8.0
		c.windup = -1.0
		return

	if hero.dead:
		c.moving = false
		c.windup = -1.0
		return

	# Замах ближнего боя: удар проходит только если герой не вышел из радиуса
	if c.windup >= 0.0:
		c.windup -= dt
		c.facing = atan2(hero.y - c.y, hero.x - c.x)
		if c.windup <= 0.0:
			c.windup = -1.0
			c.attack_cd = c.interval
			c.anim = 1.0
			c.attack_anim = 0.25
			if edge_dist(c, hero) <= c.range + 10.0:
				damage_hero(c.dmg, c, {"melee": true})
				add_slash(c.x + cos(c.facing) * (c.radius + 14.0), c.y + sin(c.facing) * (c.radius + 14.0), c.facing, 52.0 if c.is_boss else 32.0, "#ffb15a" if c.is_boss else "#e7c48a")
			else:
				add_float(c.x, c.y - c.radius - 10.0, "мимо", "#9d9d9d", 12)
		return

	var e_dist: float = edge_dist(c, hero)
	if c.ranged:
		if e_dist <= c.range:
			c.facing = atan2(hero.y - c.y, hero.x - c.x)
			if e_dist < c.range * 0.42:
				move_toward_pt(c, c.x - cos(c.facing) * 100.0, c.y - sin(c.facing) * 100.0, speed * 0.85, dt, 0.0)
				c.moving = true
			if c.attack_cd <= 0.0:
				c.attack_cd = c.interval
				c.anim = 1.0
				c.attack_anim = 0.25
				var ang: float = c.facing
				var ox: float = cos(ang) * (c.radius + 6.0)
				var oy: float = sin(ang) * (c.radius + 6.0)
				var sp: float = c.proj_speed
				projectiles.append(make_projectile({
					"x": c.x + ox, "y": c.y + oy, "vx": cos(ang) * sp, "vy": sin(ang) * sp,
					"team": "enemy", "dmg": c.dmg, "radius": 6.0, "life": max(0.9, c.range * 1.9 / sp),
					"ptype": "creepArrow", "color": "#8be07a" if c.type == "boss2" else "#f0a04a", "lifesteal": false,
				}))
		else:
			move_toward_pt(c, hero.x, hero.y, speed, dt, 0.0)
			c.moving = true
	else:
		if e_dist <= c.range:
			c.facing = atan2(hero.y - c.y, hero.x - c.x)
			if c.attack_cd <= 0.0:
				c.windup = 0.38 if c.is_boss else 0.27
		else:
			move_toward_pt(c, hero.x, hero.y, speed, dt, 0.0)
			c.moving = true


func update_boss_abilities(c: Dictionary, dt: float) -> void:
	if hero.dead:
		return
	var ab: Dictionary = c.ab
	if c.type == "boss1":
		if not c.enraged and c.hp / c.max_hp < 0.4:
			c.enraged = true
			c.speed *= 1.35
			c.dmg *= 1.2
			add_toast("%s впадает в ярость!" % c.name, "boss")
			sfx("roar")
			cam_shake = max(cam_shake, 8.0)
			add_ring(c.x, c.y, 20.0, 160.0, 0.5, "#ff5a3c")
		ab.slam -= dt
		if ab.slam <= 0.0 and c.stun <= 0.0:
			ab.slam = 4.3 if c.enraged else 5.6
			if dist(c.x, c.y, hero.x, hero.y) < 560.0:
				c.cast_anim = 0.6
				zones.append({
					"kind": "telegraph", "x": hero.x, "y": hero.y, "r": 135.0, "time": 0.0, "duration": 0.9,
					"tick": 0.0, "color": "#ff5a3c", "effect": "boss_slam", "source": c, "dmg": c.dmg * 1.1,
				})
				sfx("roar")
		return

	if c.type == "boss2":
		ab.fan -= dt
		if ab.fan <= 0.0 and c.stun <= 0.0:
			ab.fan = 4.8
			c.cast_anim = 0.5
			var base: float = atan2(hero.y - c.y, hero.x - c.x)
			for i in range(-2, 3):
				var a: float = base + i * 0.16
				var sp := 370.0
				projectiles.append(make_projectile({
					"x": c.x + cos(a) * c.radius, "y": c.y + sin(a) * c.radius,
					"vx": cos(a) * sp, "vy": sin(a) * sp, "team": "enemy", "dmg": c.dmg * 0.62,
					"radius": 9.0, "life": 2.6, "ptype": "poison", "color": "#8be07a",
				}))
			sfx("cast")
			add_ring(c.x, c.y, 10.0, 70.0, 0.35, "#8be07a")
		ab.summon -= dt
		if ab.summon <= 0.0 and c.stun <= 0.0:
			ab.summon = 11.0
			var adds := 0
			for o in creeps:
				if not o.dead and not o.is_boss and not o.is_image:
					adds += 1
			if adds < 7:
				var w: Dictionary = D.WORLDS[loc]
				var wall: float = w["wall"]
				for i in range(2):
					var a: float = randf() * TAU
					var nx: float = clampf(c.x + cos(a) * 70.0, wall + 30.0, w.w - wall - 30.0)
					var ny: float = clampf(c.y + sin(a) * 70.0, wall + 30.0, w.h - wall - 30.0)
					creeps.append(create_creep("melee", nx, ny, c.wave, c.gate, {"hp": D.CREEPS.melee.hp * D.wave_hp_mul(c.wave) * 0.9, "dmg": D.CREEPS.melee.dmg * D.wave_dmg_mul(c.wave), "name": "Змеиный страж", "color": "#4fae7f"}))
					add_ring(nx, ny, 6.0, 44.0, 0.4, "#8be07a")
				add_toast("Королева змей призывает стражей!", "bad")
		return

	if c.type == "boss3":
		var frac: float = c.hp / c.max_hp
		var threshold: float = 0.66 if c.mirror_stage == 2 else 0.33
		if c.mirror_stage > 0 and frac <= threshold:
			c.mirror_stage -= 1
			c.cast_anim = 0.6
			var w2: Dictionary = D.WORLDS[loc]
			var wall2: float = w2["wall"]
			for i in range(2):
				var a: float = randf() * TAU
				var nx: float = clampf(c.x + cos(a) * 90.0, wall2 + 40.0, w2.w - wall2 - 40.0)
				var ny: float = clampf(c.y + sin(a) * 90.0, wall2 + 40.0, w2.h - wall2 - 40.0)
				var img: Dictionary = create_creep("melee", nx, ny, c.wave, c.gate, {"hp": c.max_hp * 0.18, "dmg": c.dmg * 0.38, "is_image": true, "name": "Иллюзия", "color": "#e6a85a", "sprite": "boss3"})
				img.radius = c.radius * 0.9
				img.speed = c.speed * 0.88
				img.interval = 0.8
				img.range = c.range
				creeps.append(img)
				add_ring(nx, ny, 8.0, 60.0, 0.4, "#ffd28a")
			add_toast("Блейдмастер создаёт зеркальные копии!", "boss")
			sfx("cast")
		if c.whirl_time <= 0.0:
			ab.whirl -= dt
			if ab.whirl <= 0.0 and c.stun <= 0.0 and edge_dist(c, hero) < 460.0:
				c.whirl_time = 2.4
				c.whirl_tick = 0.1
				c.cast_anim = 0.5
				add_toast("Блейдмастер: Вихрь клинков!", "bad")
				sfx("roar")


func separate_units() -> void:
	var list: Array = []
	if not hero.is_empty() and not hero.dead:
		list.append(hero)
	for c in creeps:
		if not c.dead:
			list.append(c)
	for i in range(list.size()):
		var a = list[i]
		for j in range(i + 1, list.size()):
			var b = list[j]
			var min_d: float = a.radius + b.radius
			var dx: float = b.x - a.x
			var dy: float = b.y - a.y
			var d2v: float = dx * dx + dy * dy
			if d2v >= min_d * min_d:
				continue
			var dv: float = sqrt(d2v)
			if dv < 0.01:
				dx = randf_range(-1.0, 1.0)
				dy = randf_range(-1.0, 1.0)
				dv = sqrt(dx * dx + dy * dy)
				if dv < 0.001:
					dv = 0.001
			var nx: float = dx / dv
			var ny: float = dy / dv
			var overlap: float = min_d - dv
			var wa := 0.5
			var wb := 0.5
			if a.kind == "hero" and b.kind != "hero":
				wa = 0.15
				wb = 0.85
			if b.kind == "hero" and a.kind != "hero":
				wa = 0.85
				wb = 0.15
			if a.is_boss:
				wa = min(wa, 0.2)
				wb = 1.0 - wa
			if b.is_boss:
				wb = min(wb, 0.2)
				wa = 1.0 - wb
			a.x -= nx * overlap * wa
			a.y -= ny * overlap * wa
			b.x += nx * overlap * wb
			b.y += ny * overlap * wb
	var w: Dictionary = D.WORLDS[loc]
	var wall: float = w["wall"]
	for e in list:
		e.x = clampf(e.x, wall + e.radius, w.w - wall - e.radius)
		e.y = clampf(e.y, wall + e.radius, w.h - wall - e.radius)


func move_entity(ent, dx: float, dy: float):
	ent.x += dx
	ent.y += dy
	var w: Dictionary = D.WORLDS[loc]
	var wall: float = w["wall"]
	var r: float = ent.radius
	ent.x = clampf(ent.x, wall + r, w.w - wall - r)
	ent.y = clampf(ent.y, wall + r, w.h - wall - r)
	var hit = null
	# бочки-препятствия существуют только на основной арене; на арене босса их нет
	# (раньше невидимые бочки с основной арены стопорили здесь и героя, и боссов)
	if loc == "arena":
		for br in barrels:
			if br.dead:
				continue
			var rr: float = ent.radius + br.radius
			var ddx: float = ent.x - br.x
			var ddy: float = ent.y - br.y
			var d2v: float = ddx * ddx + ddy * ddy
			if d2v < rr * rr:
				var dv: float = sqrt(d2v)
				if dv < 0.001:
					dv = 0.001
				ent.x = br.x + ddx / dv * rr
				ent.y = br.y + ddy / dv * rr
				hit = br
	return hit


func move_toward_pt(ent, tx: float, ty: float, speed: float, dt: float, stop_dist: float) -> bool:
	var dx: float = tx - ent.x
	var dy: float = ty - ent.y
	var d: float = sqrt(dx * dx + dy * dy)
	if d <= stop_dist or d < 0.001:
		return false
	var ux: float = dx / d
	var uy: float = dy / d
	ent.facing = atan2(uy, ux)
	var step: float = min(speed * dt, d)
	move_entity(ent, ux * step, uy * step)
	ent.step += step * 0.045
	return true


# ============================================================ урон
func damage_creep(c, amount: float, opts: Dictionary = {}) -> void:
	if c.dead or amount <= 0.0:
		return
	var from_hero: bool = opts.get("from_hero", false)
	c.hp -= amount
	c.hit_flash = 0.12
	if not opts.get("no_text", false):
		add_float(c.x + randf_range(-10.0, 10.0), c.y - c.radius - 10.0, str(int(round(amount))), "#ffe08a" if from_hero else "#ffffff", 16 if c.is_boss else 14)
	if opts.get("lifesteal", false) and not hero.is_empty() and not hero.dead and hero.stats.get("lifesteal", 0.0) > 0.0:
		var heal: float = amount * hero.stats.lifesteal
		hero.hp = min(hero.max_hp, hero.hp + heal)
	spawn_hit_spark(c.x, c.y, "#ffd98a" if from_hero else "#ffffff")
	if c.hp <= 0.0:
		kill_creep(c)


func kill_creep(c) -> void:
	if c.dead:
		return
	c.dead = true
	c.hp = 0.0
	var gold := 0
	if not c.is_image:
		gold = c.gold
		hero.gold += gold
		hero.kills += 1
		total_kills += 1
		add_xp(c.xp)
		add_float(c.x + randf_range(-6.0, 6.0), c.y - c.radius - 24.0, "+%d золота" % gold, "#ffd86b", 13)
	for i in range(26 if c.is_boss else 9):
		var a: float = randf() * TAU
		var sp: float = randf_range(40.0, 260.0 if c.is_boss else 150.0)
		particles.append({"x": c.x, "y": c.y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.3, 0.7), "max_life": 0.7, "size": randf_range(3.0, 9.0 if c.is_boss else 6.0), "color": c.color, "glow": true})
	add_ring(c.x, c.y, c.radius * 0.4, c.radius * (4.2 if c.is_boss else 2.2), 0.7 if c.is_boss else 0.35, c.color)
	sfx("explode" if c.is_boss else "death")
	if c.is_boss:
		cam_shake = max(cam_shake, 14.0)
		if boss == c:
			boss = null
			add_toast("%s повержен!" % c.name, "big", 2600)
			if c.type == "boss3":
				victory_timer = 1.7
			else:
				boss_clear_timer = 1.3


func damage_barrel(br, amount: float) -> void:
	if br.dead:
		return
	br.hp -= amount
	br.hit_flash = 0.1
	br.wobble = 1.0
	if br.hp <= 0.0:
		br.dead = true
		for i in range(12):
			var a: float = randf() * TAU
			var sp: float = randf_range(40.0, 190.0)
			particles.append({"x": br.x, "y": br.y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.3, 0.6), "max_life": 0.6, "size": randf_range(3.0, 7.0), "color": "#3a2a18" if i % 3 == 0 else "#a8793f"})
		add_ring(br.x, br.y, 8.0, 46.0, 0.3, "#c99a5a")
		sfx("hit")


func damage_hero(amount: float, _source, opts: Dictionary = {}) -> void:
	if hero.is_empty() or hero.dead or hero.invuln > 0.0 or loc == "hideout":
		return
	var armor: float = hero.stats.get("armor", 0.0)
	var red: float = armor * 0.06 / (1.0 + armor * 0.06)
	var dmg: float = max(1.0, amount * (1.0 - red) * hero.stats.get("dmg_taken", 1.0))
	hero.hp -= dmg
	hero.hit_flash = 0.14
	sfx("hit")
	if not opts.get("silent", false):
		add_float(hero.x + randf_range(-10.0, 10.0), hero.y - hero.radius - 12.0, "-%d" % int(round(dmg)), "#ff6a55" if opts.get("heavy", false) else "#ff9a8a", 19 if opts.get("heavy", false) else 14)
	if opts.get("heavy", false):
		cam_shake = max(cam_shake, 11.0)
	else:
		cam_shake = max(cam_shake, 1.5)
	if hero.hp <= 0.0:
		hero.hp = 0.0
		hero_dies()


func hero_dies() -> void:
	var h: Dictionary = hero
	h.dead = true
	h.deaths += 1
	h.respawn = D.RESPAWN_TIME
	h.attack_target = null
	h.move_target = null
	h.dash = null
	h.selected = null
	h.buffs.warcry = 0.0
	h.buffs.fury = 0.0
	h.buffs.arc_speed = 0.0
	var lost: int = int(floor(h.gold * D.RESPAWN_GOLD_LOSS))
	h.gold -= lost
	cam_shake = max(cam_shake, 12.0)
	for i in range(20):
		var a: float = randf() * TAU
		var sp: float = randf_range(40.0, 200.0)
		particles.append({"x": h.x, "y": h.y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.4, 0.9), "max_life": 0.9, "size": randf_range(4.0, 9.0), "color": h.color, "glow": true})
	add_ring(h.x, h.y, 10.0, 120.0, 0.6, "#ff6b55")
	if lost > 0:
		add_toast("Потеряно %d золота" % lost, "bad", 1800)
	sfx("death")


func respawn_hero() -> void:
	var h: Dictionary = hero
	if loc == "hideout":
		h.dead = false
		h.hp = h.max_hp
		return
	h.dead = false
	h.hp = h.max_hp
	h.mp = h.max_mp
	h.invuln = 2.5
	var sp: Vector2 = D.BOSS_SPAWN if loc == "boss" else D.HERO_SPAWN
	h.x = sp.x
	h.y = sp.y
	h.facing = -PI / 2.0
	add_ring(h.x, h.y, 150.0, 12.0, 0.5, "#8ff09a")
	add_toast("Герой возрождён!", "good", 1600)
	sfx("heal")
	focus_cam(Vector2(h.x, h.y))


func add_xp(amount: float) -> void:
	if hero.is_empty():
		return
	hero.xp += amount
	while hero.xp >= hero.xp_next:
		level_up()


func level_up() -> void:
	var h: Dictionary = hero
	h.xp -= h.xp_next
	h.level += 1
	h.xp_next = D.xp_for_level(h.level)
	h.skill_points += 1
	var st: Dictionary = compute_stats(h)
	h.hp = min(st.max_hp, h.hp + st.max_hp * 0.3)
	h.mp = min(st.max_mp, h.mp + st.max_mp * 0.3)
	add_ring(h.x, h.y, 12.0, 130.0, 0.65, "#ffd86b")
	add_float(h.x, h.y - 56.0, "УРОВЕНЬ %d!" % h.level, "#ffd86b", 20)
	for i in range(20):
		var a: float = randf() * TAU
		var r: float = randf_range(10.0, 40.0)
		particles.append({"x": h.x + cos(a) * r, "y": h.y + sin(a) * r, "vx": cos(a) * randf_range(30.0, 90.0), "vy": -randf_range(60.0, 160.0), "life": randf_range(0.5, 0.9), "max_life": 0.9, "size": randf_range(4.0, 8.0), "color": "#ffe08a", "glow": true})
	var msg: String = "Уровень %d! +1 очко умений" % h.level
	sfx("levelup")
	if h.level == 6:
		msg += " — открыта ульта (R)!"
	elif h.level == 12 or h.level == 18:
		msg += " — новый ранг ульты (R)!"
	elif h.level == 3 or h.level == 5 or h.level == 7:
		msg += " — доступен новый ранг способностей"
	add_toast(msg, "good", 2400)


# ============================================================ снаряды / зоны / эффекты
func make_projectile(o: Dictionary) -> Dictionary:
	var p := {
		"kind": "proj", "x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "radius": 8.0, "team": "hero", "dmg": 0.0, "life": 2.5,
		"ptype": "orb", "color": "#ffcf6b", "pierce": false, "hit_set": {}, "explode_radius": 0.0,
		"lifesteal": false, "homing": null, "speed": 0.0, "trail": [], "trail_len": 8, "angle": 0.0,
		"slow_time": 0.0, "slow_factor": 0.0, "stun": 0.0, "no_text": false,
	}
	for k in o.keys():
		p[k] = o[k]
	p.angle = atan2(p.vy, p.vx)
	return p


func make_homing_projectile(pos: Vector2, target, o: Dictionary) -> Dictionary:
	var d: Dictionary = o.duplicate()
	d["x"] = pos.x
	d["y"] = pos.y
	d["homing"] = target
	return make_projectile(d)


func _add_trail(p: Dictionary) -> void:
	p.trail.append(Vector2(p.x, p.y))
	while p.trail.size() > p.trail_len:
		p.trail.pop_front()


func update_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		if not update_projectile(projectiles[i], dt):
			projectiles.remove_at(i)


func update_projectile(p: Dictionary, dt: float) -> bool:
	p.life -= dt
	if p.homing != null:
		var t = p.homing
		if t.dead or t.hp <= 0.0:
			return false
		var ang: float = atan2(t.y - p.y, t.x - p.x)
		var step: float = p.speed * dt
		var dd: float = dist(p.x, p.y, t.x, t.y)
		p.angle = ang
		if dd <= step + t.radius * 0.6:
			hit_projectile(p, t)
			return false
		p.x += cos(ang) * step
		p.y += sin(ang) * step
		_add_trail(p)
		return true

	p.x += p.vx * dt
	p.y += p.vy * dt
	p.angle = atan2(p.vy, p.vx)
	_add_trail(p)
	var w: Dictionary = D.WORLDS[loc]
	var wmin: float = w["wall"]
	var wmaxx: float = w["w"] - w["wall"]
	var wmaxy: float = w["h"] - w["wall"]
	if p.team == "hero":
		for c in creeps:
			if c.dead:
				continue
			if p.pierce and p.hit_set.has(c.uid):
				continue
			var rr: float = p.radius + c.radius
			if dist2(p.x, p.y, c.x, c.y) <= rr * rr:
				if p.pierce:
					p.hit_set[c.uid] = true
					hit_projectile(p, c)
				else:
					hit_projectile(p, c)
					if p.explode_radius > 0.0:
						_explode_from_projectile(p, p.x, p.y)
					return false
	else:
		if not hero.is_empty() and not hero.dead:
			var rr2: float = p.radius + hero.radius * 0.75
			if dist2(p.x, p.y, hero.x, hero.y) <= rr2 * rr2:
				hit_projectile(p, hero)
				return false
	if p.x < wmin or p.x > wmaxx or p.y < wmin or p.y > wmaxy:
		if p.explode_radius > 0.0:
			_explode_from_projectile(p, clampf(p.x, wmin + 5.0, wmaxx - 5.0), clampf(p.y, wmin + 5.0, wmaxy - 5.0))
		return false
	if p.life <= 0.0:
		if p.explode_radius > 0.0:
			_explode_from_projectile(p, p.x, p.y)
		return false
	return true


func _explode_from_projectile(p: Dictionary, x: float, y: float) -> void:
	explode(x, y, p.explode_radius, p.dmg, {"team": p.team, "color": p.color, "lifesteal": p.lifesteal, "slow_time": p.slow_time, "slow_factor": p.slow_factor, "stun": p.stun, "no_text": p.no_text})


func hit_projectile(p: Dictionary, target) -> void:
	if p.explode_radius > 0.0 and target.get("kind", "") != "barrel":
		explode(target.x, target.y, p.explode_radius, p.dmg, {"team": p.team, "color": p.color, "lifesteal": p.lifesteal, "slow_time": p.slow_time, "slow_factor": p.slow_factor, "stun": p.stun, "no_text": p.no_text})
		return
	if p.team == "hero":
		if target.get("kind", "") == "barrel":
			damage_barrel(target, p.dmg)
		else:
			damage_creep(target, p.dmg, {"from_hero": true, "lifesteal": p.lifesteal, "no_text": p.no_text, "source": "ability"})
			if p.slow_time > 0.0:
				target.slow_time = max(target.slow_time, p.slow_time)
				target.slow_factor = max(target.slow_factor, p.slow_factor)
			if p.stun > 0.0:
				target.stun = max(target.stun, p.stun)
	else:
		if target.get("kind", "") == "barrel":
			damage_barrel(target, p.dmg)
		else:
			damage_hero(p.dmg, p, {"ranged": true})
	spawn_hit_spark(p.x, p.y, p.color)


func explode(x: float, y: float, radius: float, dmg: float, opts: Dictionary = {}) -> void:
	var color: String = opts.get("color", "#ff8a3c")
	explode_visual(x, y, radius, color)
	cam_shake = max(cam_shake, 7.0)
	sfx("explode")
	if opts.get("team", "hero") == "hero":
		for c in creeps:
			if c.dead:
				continue
			if dist(c.x, c.y, x, y) <= radius + c.radius * 0.4:
				damage_creep(c, dmg, {"from_hero": true, "lifesteal": opts.get("lifesteal", false), "no_text": opts.get("no_text", false), "source": "ability"})
				if opts.get("slow_time", 0.0) > 0.0:
					c.slow_time = max(c.slow_time, opts.slow_time)
					c.slow_factor = max(c.slow_factor, opts.slow_factor)
				if opts.get("stun", 0.0) > 0.0:
					c.stun = max(c.stun, opts.stun)
	else:
		if not hero.is_empty() and not hero.dead and dist(hero.x, hero.y, x, y) <= radius + hero.radius * 0.3:
			damage_hero(dmg, null, {"heavy": true})


func update_zones(dt: float) -> void:
	for i in range(zones.size() - 1, -1, -1):
		if not update_zone(zones[i], dt):
			zones.remove_at(i)


func update_zone(z: Dictionary, dt: float) -> bool:
	z.time += dt
	if z.kind == "telegraph":
		if z.time >= z.duration:
			execute_zone(z)
			return false
		return true
	if z.kind == "rain" or z.kind == "burn":
		z.tick -= dt
		if z.tick <= 0.0:
			z.tick += z.tick_every
			for c in creeps:
				if c.dead:
					continue
				var rr: float = z.r + c.radius * 0.4
				if dist2(c.x, c.y, z.x, z.y) <= rr * rr:
					damage_creep(c, z.dmg, {"from_hero": true, "no_text": true, "source": "ability"})
			if z.kind == "rain":
				for i in range(4):
					var a: float = randf() * TAU
					var r: float = sqrt(randf()) * z.r
					var px: float = z.x + cos(a) * r
					var py: float = z.y + sin(a) * r
					particles.append({"x": px, "y": py - 110.0, "vx": 0.0, "vy": 620.0, "life": 0.18, "max_life": 0.18, "size": 3.0, "color": "#ffe6a0", "streak": 18.0})
					particles.append({"x": px + randf_range(-10.0, 10.0), "y": py + randf_range(-10.0, 10.0), "vx": randf_range(-50.0, 50.0), "vy": randf_range(-70.0, -10.0), "life": 0.3, "max_life": 0.3, "size": 3.0, "color": "#ffd27a"})
			else:
				for i in range(4):
					var a: float = randf() * TAU
					var r: float = sqrt(randf()) * z.r
					particles.append({"x": z.x + cos(a) * r, "y": z.y + sin(a) * r, "vx": randf_range(-20.0, 20.0), "vy": randf_range(-90.0, -30.0), "life": 0.6, "max_life": 0.6, "size": randf_range(5.0, 11.0), "color": "#ff8a3c" if i % 2 == 0 else "#ffd05a", "glow": true})
		return z.time < z.duration
	return false


func execute_zone(z: Dictionary) -> void:
	var effect: String = z.get("effect", "")
	if effect == "boss_slam":
		cam_shake = max(cam_shake, 11.0)
		explode_visual(z.x, z.y, z.r, "#ff6a3c")
		if not hero.dead and dist(hero.x, hero.y, z.x, z.y) < z.r + hero.radius * 0.4:
			damage_hero(z.dmg, z.source, {"heavy": true})
	elif effect == "meteor":
		cam_shake = max(cam_shake, 15.0)
		explode_visual(z.x, z.y, z.r, "#ff8a3c")
		for c in creeps:
			if c.dead:
				continue
			if dist(c.x, c.y, z.x, z.y) <= z.r + c.radius * 0.4:
				damage_creep(c, z.dmg, {"from_hero": true, "lifesteal": true, "source": "ability"})
				c.stun = max(c.stun, 1.0)
		zones.append({"kind": "burn", "x": z.x, "y": z.y, "r": 150.0, "time": 0.0, "duration": 3.2, "tick": 0.2, "tick_every": 0.5, "dmg": z.burn_dmg, "color": "#ff8a3c"})


func add_float(x: float, y: float, text: String, color: String, size: int = 14) -> void:
	if floats.size() > 80:
		floats.pop_front()
	floats.append({"x": x, "y": y, "text": text, "color": color, "size": size, "vy": -34.0, "life": 0.85, "max_life": 0.85})


func add_ring(x: float, y: float, r0: float, r1: float, life: float, color: String) -> void:
	rings.append({"x": x, "y": y, "r0": r0, "r1": r1, "life": life, "max_life": life, "color": color})


func add_slash(x: float, y: float, angle: float, r: float, color: String, arc: float = 1.15) -> void:
	slashes.append({"x": x, "y": y, "angle": angle, "r": r, "color": color, "arc": arc, "life": 0.22, "max_life": 0.22})


func spawn_hit_spark(x: float, y: float, color: String) -> void:
	for i in range(4):
		var a: float = randf() * TAU
		var sp: float = randf_range(50.0, 170.0)
		particles.append({"x": x, "y": y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.15, 0.3), "max_life": 0.3, "size": randf_range(2.0, 4.0), "color": color, "glow": true})


func spawn_muzzle(x: float, y: float, color: String) -> void:
	for i in range(5):
		var a: float = randf() * TAU
		var sp: float = randf_range(30.0, 110.0)
		particles.append({"x": x, "y": y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.12, 0.24), "max_life": 0.24, "size": randf_range(3.0, 6.0), "color": color, "glow": true})


func explode_visual(x: float, y: float, radius: float, color: String) -> void:
	add_ring(x, y, radius * 0.25, radius * 1.05, 0.4, color)
	add_ring(x, y, radius * 0.1, radius * 0.7, 0.55, "#ffe6b0")
	for i in range(26):
		var a: float = randf() * TAU
		var r: float = sqrt(randf()) * radius * 0.8
		particles.append({"x": x + cos(a) * r, "y": y + sin(a) * r, "vx": cos(a) * randf_range(30.0, 180.0), "vy": sin(a) * randf_range(30.0, 180.0), "life": randf_range(0.3, 0.7), "max_life": 0.7, "size": randf_range(4.0, 10.0), "color": "#fff0d0" if i % 3 == 0 else color, "glow": true})


func update_fx(dt: float) -> void:
	for i in range(floats.size() - 1, -1, -1):
		var f = floats[i]
		f.life -= dt
		f.y += f.vy * dt
		f.vy *= max(0.0, 1.0 - 2.2 * dt)
		if f.life <= 0.0:
			floats.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		var p = particles[i]
		p.life -= dt
		if p.life <= 0.0:
			particles.remove_at(i)
			continue
		p.x += p.vx * dt
		p.y += p.vy * dt
		var drag: float = max(0.0, 1.0 - 3.2 * dt)
		p.vx *= drag
		p.vy *= drag
	for i in range(rings.size() - 1, -1, -1):
		rings[i].life -= dt
		if rings[i].life <= 0.0:
			rings.remove_at(i)
	for i in range(slashes.size() - 1, -1, -1):
		slashes[i].life -= dt
		if slashes[i].life <= 0.0:
			slashes.remove_at(i)


func toast(text: String, cls: String = "", ms: int = 3200) -> void:
	if ui != null:
		ui.add_toast(text, cls, ms)


func add_toast(text: String, cls: String = "", ms: int = 3200) -> void:
	toast(text, cls, ms)


# ============================================================ волны
func update_waves(dt: float) -> void:
	if victory_timer > 0.0 or boss_clear_timer > 0.0:
		return
	if wave_state != "wave":
		return
	wave_time += dt
	while spawn_idx < wave_spawns.size() and wave_time >= wave_spawns[spawn_idx].t:
		spawn_from_wave(wave_spawns[spawn_idx])
		spawn_idx += 1
	var all_spawned: bool = spawn_idx >= wave_spawns.size()
	if all_spawned and creeps.is_empty():
		complete_wave()


func start_wave(n: int) -> void:
	if hero.is_empty() or state != "playing":
		return
	if n > D.TOTAL_WAVES:
		return
	wave = n
	wave_def = D.get_wave_def(n)
	wave_spawns = wave_def.spawns
	spawn_idx = 0
	wave_time = 0.0
	wave_state = "wave"
	next_wave_timer = -1.0
	boss_clear_timer = 0.0
	boss = null

	var is_boss_wave: bool = wave_def.boss != null
	set_world("boss" if is_boss_wave else "arena")
	ui.close_shop()

	var sp: Vector2 = D.BOSS_SPAWN if is_boss_wave else D.HERO_SPAWN
	hero.x = sp.x
	hero.y = sp.y
	hero.facing = -PI / 2.0
	hero.move_target = null
	hero.attack_target = null
	hero.selected = null
	hero.dash = null
	focus_cam(sp)
	add_ring(sp.x, sp.y, 160.0, 16.0, 0.6, "#9fe08a")
	add_ring(sp.x, sp.y, 120.0, 12.0, 0.45, "#fff3c4")
	spawn_muzzle(sp.x, sp.y, "#bff0a8")
	ui.on_enter_arena()

	if is_boss_wave:
		add_toast("Волна %d — БОСС: %s!" % [n, wave_def.name], "boss", 2600)
		sfx("boss")
	else:
		add_toast("Волна %d: %s" % [n, wave_def.name], "big", 1800)
		sfx("wave")


func spawn_from_wave(entry: Dictionary) -> void:
	var is_boss: bool = D.BOSSES.has(entry.type)
	var w: Dictionary = D.WORLDS[loc]
	var wall: float = w["wall"]
	var x := 0.0
	var y := 0.0
	if loc == "boss":
		x = D.BOSS_BOSS_SPAWN.x
		y = D.BOSS_BOSS_SPAWN.y
	else:
		var gate: Dictionary = D.GATES[entry.gate % D.GATES.size()]
		if gate.dir == PI / 2.0:
			x = gate.x if is_boss else gate.x + randf_range(-gate.spread, gate.spread)
			y = wall + 44.0 + randf_range(0.0, 26.0)
		else:
			x = wall + 44.0 + randf_range(0.0, 26.0)
			y = gate.y if is_boss else gate.y + randf_range(-gate.spread, gate.spread)
	var c: Dictionary = create_creep(entry.type, x, y, wave, entry.gate)
	creeps.append(c)
	add_ring(x, y, 8.0, 54.0, 0.45, "#ff5a3c" if is_boss else "#d9b06a")
	if is_boss:
		boss = c
		cam_shake = max(cam_shake, 10.0)
		add_toast("Босс: %s" % c.name, "boss", 2400)


func complete_wave() -> void:
	if wave_state != "wave":
		return
	wave_state = "done"
	boss_clear_timer = 0.0
	var bonus: int = 25 + wave * 12
	hero.gold += bonus
	sfx("coin")
	add_toast("Волна %d зачищена! +%d золота" % [wave, bonus], "good", 2000)
	add_float(hero.x, hero.y - 52.0, "+%d золота" % bonus, "#ffd86b", 17)
	if wave >= D.TOTAL_WAVES:
		if victory_timer <= 0.0:
			victory_timer = 0.1
		return
	enter_hideout()


func enter_hideout() -> void:
	loc = "hideout"
	wave_state = "hideout"
	projectiles = []
	zones = []
	creeps = []
	boss = null
	hero.attack_target = null
	hero.move_target = null
	hero.selected = null
	hero.dash = null
	hero.x = D.HIDEOUT_SPAWN.x
	hero.y = D.HIDEOUT_SPAWN.y
	hero.facing = -PI / 2.0
	hero.hp = min(hero.max_hp, hero.hp + hero.max_hp * 0.15)
	hero.mp = min(hero.max_mp, hero.mp + hero.max_mp * 0.15)
	set_world("hideout")
	focus_cam(D.HIDEOUT_SPAWN)
	next_wave_timer = D.HIDEOUT_TIME
	add_ring(hero.x, hero.y, 140.0, 18.0, 0.55, "#9fe08a")
	add_toast("Hideout — передышка! Закупись в лавке и отдохни", "big", 2600)
	ui.on_enter_hideout()


func clear_summons() -> void:
	for c in creeps:
		if c.dead:
			continue
		c.dead = true
		for i in range(8):
			var a: float = randf() * TAU
			var sp: float = randf_range(30.0, 130.0)
			particles.append({"x": c.x, "y": c.y, "vx": cos(a) * sp, "vy": sin(a) * sp, "life": randf_range(0.3, 0.6), "max_life": 0.6, "size": randf_range(3.0, 6.0), "color": c.color, "glow": true})
		add_ring(c.x, c.y, 6.0, c.radius * 2.4, 0.35, c.color)
	creeps = []
	projectiles = []
	boss = null


func victory() -> void:
	if state == "victory":
		return
	state = "victory"
	hero.attack_target = null
	hero.move_target = null
	sfx("victory")
	ui.show_victory()


# ============================================================ главный цикл
func _process(dt: float) -> void:
	if state == "menu" or paused:
		return
	world_time += dt
	mouse_world = get_global_mouse_position()

	if state == "playing":
		elapsed += dt
		do_edge_scroll(dt)
		if rmb_down:
			hold_timer -= dt
			if hold_timer <= 0.0:
				hold_timer = 0.14
				issue_order(mouse_world.x, mouse_world.y)

		update_hero(dt)
		if hero.dead:
			hero.respawn -= dt
			if hero.respawn <= 0.0:
				respawn_hero()

		if loc != "hideout":
			update_creeps(dt)
			separate_units()
			for b in barrels:
				b.hit_flash = max(0.0, b.hit_flash - dt)
				b.wobble = max(0.0, b.wobble - dt * 4.0)
			update_projectiles(dt)
			update_zones(dt)
			update_waves(dt)

			if boss_clear_timer > 0.0:
				boss_clear_timer -= dt
				if boss_clear_timer <= 0.0:
					boss_clear_timer = 0.0
					clear_summons()
					complete_wave()

			if not creeps.is_empty():
				var any_dead := false
				for c in creeps:
					if c.dead:
						any_dead = true
						break
				if any_dead:
					var alive: Array = []
					for c in creeps:
						if not c.dead:
							alive.append(c)
					creeps = alive
			if not barrels.is_empty():
				var any_gone := false
				for b in barrels:
					if b.dead:
						any_gone = true
						break
				if any_gone:
					var alive_b: Array = []
					for b in barrels:
						if not b.dead:
							alive_b.append(b)
					barrels = alive_b
			if hero.selected != null and hero.selected.dead:
				hero.selected = null

			if victory_timer > 0.0:
				victory_timer -= dt
				if victory_timer <= 0.0:
					victory()
		else:
			if next_wave_timer >= 0.0:
				next_wave_timer -= dt
				if next_wave_timer <= 0.0:
					next_wave_timer = -1.0
					start_wave(wave + 1)

	update_fx(dt)

	if cam_shake > 0.0:
		cam_shake = max(0.0, cam_shake - dt * 22.0)
		if cam_shake > 0.0:
			shake_off = Vector2(randf_range(-cam_shake, cam_shake), randf_range(-cam_shake, cam_shake))
		else:
			shake_off = Vector2.ZERO
	apply_cam()

	if dyn != null:
		dyn.queue_redraw()
	if ui != null:
		ui.refresh()


# ============================================================ smoke-тест (headless)
func _smoke_test() -> void:
	Engine.time_scale = 12.0
	await get_tree().process_frame
	start_game("warrior")
	await get_tree().process_frame
	assert(audio != null and audio.music_stream != null and audio.music_player != null, "эмбиент меню сгенерирован")
	var md: PackedByteArray = audio.music_stream.data
	var mcount: int = md.size() / 2
	var sum_sq := 0.0
	for i in range(0, mcount, 7):
		var mv: float = float(md.decode_s16(i * 2)) / 32000.0
		sum_sq += mv * mv
	var rms: float = sqrt(sum_sq / float(max(1, mcount / 7)))
	assert(rms > 0.02 and rms < 0.6, "эмбиент не тишина (rms=%.3f)" % rms)
	print("music rms=%.3f" % rms)
	assert(state == "playing" and loc == "hideout", "start в Hideout")
	assert(hero.gold == D.START_GOLD, "стартовое золото")
	assert(can_learn(0) and can_learn(1) and can_learn(2) and not can_learn(3), "на 1 уровне доступны только базовые")
	assert(learn_ability(0), "учить Q")
	assert(hero.ability_levels[0] == 1 and hero.skill_points == 0, "ранг Q и очки")
	hero.skill_points = 6
	hero.level = 2
	assert(not can_learn(0), "ранг 2 Q недоступен на 2 уровне")
	hero.level = 3
	assert(can_learn(0), "ранг 2 Q доступен на 3 уровне")
	hero.level = 5
	assert(not can_learn(3), "ульта недоступна на 5 уровне")
	hero.level = 6
	assert(can_learn(3), "ульта доступна на 6 уровне")
	assert(buy_gear("boots"), "покупка сапог")
	assert(hero.inventory.size() == 1 and hero.inventory[0] == "boots", "сапоги в инвентаре")
	assert(not buy_gear("sword"), "не хватает золота на меч")
	# инвентарь: 6 слотов, повторные покупки, продажа 70%
	hero.gold += 1000
	for i in range(5):
		assert(buy_gear("sword"), "докупка меча %d" % i)
	assert(hero.inventory.size() == D.INVENTORY_SLOTS, "инвентарь заполнен (6 слотов)")
	assert(not buy_gear("sword"), "7-й предмет не влезает в инвентарь")
	assert(buy_gear("potion"), "зелье не занимает слот инвентаря")
	var gold_before_sell: int = hero.gold
	assert(sell_gear(1), "продажа меча из инвентаря")
	assert(hero.inventory.size() == 5, "после продажи слот освободился")
	assert(hero.gold == gold_before_sell + sell_price("sword"), "продажа за 70% цены (84)")
	assert(sell_price("boots") == 63, "70% от 90 = 63")
	assert(buy_gear("sword"), "после продажи снова есть слот для покупки")
	assert(buy_gear("ring") == false, "слотов опять нет (6)")
	# вернём деньги/инвентарь в исходное для дальнейших проверок
	hero.gold = 0
	hero.inventory = []
	# волна 1
	try_start_wave()
	await get_tree().process_frame
	assert(loc == "arena" and wave == 1 and wave_state == "wave", "старт волны 1")
	assert(abs(hero.x - D.HERO_SPAWN.x) < 1.0, "герой в центре арены")
	assert(not buy_gear("potion"), "вне Hideout покупка запрещена")
	# прокрутим время: убиваем мобов
	for i in range(500):
		if loc != "arena":
			break
		for c in creeps:
			if not c.dead:
				damage_creep(c, 99999.0, {"from_hero": true})
		await get_tree().process_frame
	assert(loc == "hideout" and wave == 1, "после зачистки — Hideout (loc=%s, wave=%d)" % [loc, wave])
	# босс 5
	hero.level = 10
	hero.invuln = 9999.0
	hero.ability_levels[3] = 1
	start_wave(5)
	await get_tree().process_frame
	assert(loc == "boss", "боссовая волна — на арене босса")
	# в арене босса не должно быть невидимых бочек-препятствий с основной арены
	var probe := {"x": 800.0, "y": 700.0, "radius": 20.0}
	move_entity(probe, 0.0, 200.0)
	assert(probe.y > 890.0, "герой свободно проходит зону бочек в арене босса (y=%.0f)" % probe.y)
	var bprobe := {"x": 800.0, "y": 700.0, "radius": 38.0}
	move_entity(bprobe, 0.0, 250.0)
	assert(bprobe.y > 940.0, "босс свободно проходит зону бочек в арене босса (y=%.0f)" % bprobe.y)
	assert(wave_def.boss == "boss1", "волна 5 — boss1")
	for i in range(300):
		if boss != null:
			break
		await get_tree().process_frame
	assert(boss != null, "босс появился")
	assert(creeps.size() == 1, "на арене босса только босс")
	damage_creep(boss, 99999.0, {"from_hero": true})
	for i in range(300):
		if loc == "hideout":
			break
		await get_tree().process_frame
	assert(loc == "hideout" and wave == 5, "после босса — Hideout")
	# пауза
	set_paused(true)
	var t0 := world_time
	for i in range(10):
		await get_tree().process_frame
	assert(paused and abs(world_time - t0) < 0.001, "пауза замораживает время")
	set_paused(false)
	# волна 10 -> победа
	hero.invuln = 99999.0
	start_wave(10)
	for i in range(300):
		if boss != null:
			break
		await get_tree().process_frame
	assert(boss != null and wave_def.boss == "boss3", "волна 10 — Блейдмастер")
	damage_creep(boss, 999999.0, {"from_hero": true})
	for i in range(400):
		if state == "victory":
			break
		await get_tree().process_frame
	assert(state == "victory", "победа после Блейдмастера")
	print("SMOKE_OK")
	get_tree().quit(0)
