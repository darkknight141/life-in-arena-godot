extends RefCounted
## Данные игры «Жизнь на Арене» (перенос прототипа v0.4 в Godot).

const VIEW_W := 1280.0
const VIEW_H := 720.0

const WORLDS := {
	"arena": {"w": 3600.0, "h": 2400.0, "wall": 100.0, "zoom": 0.82},
	"hideout": {"w": 1400.0, "h": 780.0, "wall": 70.0, "zoom": 1.0},
	"boss": {"w": 1800.0, "h": 1200.0, "wall": 80.0, "zoom": 0.86},
}

const TOTAL_WAVES := 10
const HIDEOUT_TIME := 15.0
const RESPAWN_TIME := 5.0
const RESPAWN_GOLD_LOSS := 0.15
const EDGE_SCROLL := 900.0
const EDGE_SIZE := 22.0
const START_GOLD := 120
const XP_BASE := 80.0
const XP_PER_LEVEL := 50.0
const ABILITY_MAX_LEVEL := 4
const ULT_MAX_LEVEL := 3
const HERO_SPAWN := Vector2(1800.0, 1200.0)
const HIDEOUT_SPAWN := Vector2(700.0, 440.0)
const BOSS_SPAWN := Vector2(900.0, 960.0)
const BOSS_BOSS_SPAWN := Vector2(900.0, 230.0)

const GATES := [
	{"x": 420.0, "y": 100.0, "dir": PI / 2.0, "spread": 150.0},
	{"x": 100.0, "y": 430.0, "dir": 0.0, "spread": 150.0},
	{"x": 1000.0, "y": 100.0, "dir": PI / 2.0, "spread": 140.0},
	{"x": 100.0, "y": 900.0, "dir": 0.0, "spread": 140.0},
	{"x": 1580.0, "y": 100.0, "dir": PI / 2.0, "spread": 130.0},
	{"x": 100.0, "y": 1370.0, "dir": 0.0, "spread": 130.0},
]

const ABILITIES := {
	"war_q": {"name": "Удар щитом", "short": "Щит", "cd": 6.0, "cost": 25.0, "range": 0.0, "ult": false,
		"desc": "Удар по дуге перед героем: урон и оглушение всех врагов в зоне."},
	"war_w": {"name": "Боевой клич", "short": "Клич", "cd": 14.0, "cost": 30.0, "range": 0.0, "ult": false,
		"desc": "Клич: на время усиливает урон и броню героя."},
	"war_e": {"name": "Рывок", "short": "Рывок", "cd": 9.0, "cost": 30.0, "range": 310.0, "ult": false,
		"desc": "Рывок к курсору сквозь врагов: наносит урон всем на пути."},
	"war_r": {"name": "Неистовство", "short": "Ярость", "cd": 50.0, "cost": 60.0, "range": 0.0, "ult": true,
		"desc": "Неистовство: выше скорость атаки и бега, вампиризм и стойкость к урону."},
	"arc_q": {"name": "Пронзающий выстрел", "short": "Прострел", "cd": 5.0, "cost": 22.0, "range": 720.0, "ult": false,
		"desc": "Пронзающая стрела: пробивает всех врагов на линии огня."},
	"arc_w": {"name": "Залп стрел", "short": "Залп", "cd": 9.0, "cost": 35.0, "range": 520.0, "ult": false,
		"desc": "Веер из пяти стрел в сторону курсора."},
	"arc_e": {"name": "Отскок", "short": "Отскок", "cd": 10.0, "cost": 20.0, "range": 250.0, "ult": false,
		"desc": "Отскок в сторону, противоположную курсору, и короткое ускорение."},
	"arc_r": {"name": "Дождь стрел", "short": "Ливень", "cd": 45.0, "cost": 70.0, "range": 520.0, "ult": true,
		"desc": "Ливень стрел: длительный обстрел области с уроном каждые 0.36 с."},
	"mag_q": {"name": "Огненный шар", "short": "Шар", "cd": 3.0, "cost": 25.0, "range": 600.0, "ult": false,
		"desc": "Огненный шар: взрывается по области при попадании."},
	"mag_w": {"name": "Ледяная нова", "short": "Нова", "cd": 9.0, "cost": 35.0, "range": 0.0, "ult": false,
		"desc": "Ледяная нова: урон и замедление всех врагов вокруг героя."},
	"mag_e": {"name": "Исцеление", "short": "Хил", "cd": 14.0, "cost": 45.0, "range": 0.0, "ult": false,
		"desc": "Исцеление: восстанавливает здоровье и часть маны."},
	"mag_r": {"name": "Метеор", "short": "Метеор", "cd": 45.0, "cost": 80.0, "range": 560.0, "ult": true,
		"desc": "Метеор: через секунду падает в точку курсора — большой урон и оглушение в области."},
}

const ABILITY_ICONS := {
	"war_q": "res://icons/ab_war_q.svg",
	"war_w": "res://icons/ab_war_w.svg",
	"war_e": "res://icons/ab_war_e.svg",
	"war_r": "res://icons/ab_war_r.svg",
	"arc_q": "res://icons/ab_arc_q.svg",
	"arc_w": "res://icons/ab_arc_w.svg",
	"arc_e": "res://icons/ab_arc_e.svg",
	"arc_r": "res://icons/ab_arc_r.svg",
	"mag_q": "res://icons/ab_mag_q.svg",
	"mag_w": "res://icons/ab_mag_w.svg",
	"mag_e": "res://icons/ab_mag_e.svg",
	"mag_r": "res://icons/ab_mag_r.svg",
}

const HEROES := {
	"warrior": {
		"id": "warrior", "name": "Воин", "role": "Танк · Ближний бой", "avatar": "В", "color": "#c9483a",
		"desc": "Крепкий боец передовой. Держит удар, оглушает врагов и врывается в самую гущу.",
		"hp": 600.0, "mp": 150.0, "hp_regen": 2.2, "mp_regen": 1.1, "dmg": 27.0, "attack_range": 80.0,
		"attack_interval": 0.95, "speed": 170.0, "armor": 3.2, "radius": 22.0, "melee": true,
		"growth": {"hp": 52.0, "mp": 12.0, "hp_regen": 0.30, "mp_regen": 0.07, "dmg": 4.4, "armor": 0.42},
		"abilities": ["war_q", "war_w", "war_e", "war_r"],
	},
	"archer": {
		"id": "archer", "name": "Лучник", "role": "Стрелок · Дальний бой", "avatar": "Л", "color": "#4e9b5f",
		"desc": "Мастер дальнего боя. Хрупкий, но наносит огромный урон с расстояния и уходит от угрозы.",
		"hp": 400.0, "mp": 190.0, "hp_regen": 1.6, "mp_regen": 1.3, "dmg": 25.0, "attack_range": 370.0,
		"attack_interval": 0.8, "speed": 182.0, "armor": 1.4, "radius": 20.0, "melee": false,
		"growth": {"hp": 32.0, "mp": 16.0, "hp_regen": 0.18, "mp_regen": 0.08, "dmg": 4.2, "armor": 0.22},
		"abilities": ["arc_q", "arc_w", "arc_e", "arc_r"],
	},
	"mage": {
		"id": "mage", "name": "Маг", "role": "Заклинатель · Поддержка", "avatar": "М", "color": "#5a7fd6",
		"desc": "Повелитель стихий. Сжигает толпы заклинаниями и лечится прямо в бою.",
		"hp": 360.0, "mp": 260.0, "hp_regen": 1.4, "mp_regen": 1.9, "dmg": 21.0, "attack_range": 320.0,
		"attack_interval": 1.0, "speed": 176.0, "armor": 1.2, "radius": 20.0, "melee": false,
		"growth": {"hp": 28.0, "mp": 24.0, "hp_regen": 0.16, "mp_regen": 0.12, "dmg": 3.4, "armor": 0.20},
		"abilities": ["mag_q", "mag_w", "mag_e", "mag_r"],
	},
}

const GEAR := [
	{"id": "potion", "name": "Зелье здоровья", "short": "Зелье", "price": 45, "desc": "Восстанавливает 45% HP. Максимум 5 шт. (F)", "stack": 5, "icon": "res://icons/potion.svg"},
	{"id": "sword", "name": "Меч силы", "short": "Меч", "price": 120, "desc": "+9 к урону атак", "icon": "res://icons/sword.svg"},
	{"id": "ring", "name": "Кольцо регенерации", "short": "Кольцо", "price": 100, "desc": "+2.5 к восстановлению HP в секунду", "icon": "res://icons/ring.svg"},
	{"id": "armor", "name": "Щит арены", "short": "Щит", "price": 110, "desc": "+3 к броне", "icon": "res://icons/armor.svg"},
	{"id": "boots", "name": "Сапоги скорости", "short": "Сапоги", "price": 90, "desc": "+12% к скорости передвижения", "icon": "res://icons/boots.svg"},
	{"id": "gloves", "name": "Перчатки ярости", "short": "Перчатки", "price": 110, "desc": "+12% к скорости атаки", "icon": "res://icons/gloves.svg"},
	{"id": "crystal", "name": "Кристалл маны", "short": "Кристалл", "price": 90, "desc": "+45 к мане, +1.4 к регенерации маны", "icon": "res://icons/crystal.svg"},
	{"id": "fang", "name": "Клык вампира", "short": "Клык", "price": 140, "desc": "+10% вампиризма (лечение от урона)", "icon": "res://icons/fang.svg"},
]
const INVENTORY_SLOTS := 6
const SELL_RATIO := 0.7

const CREEPS := {
	"melee": {"name": "Пехотинец", "color": "#9c453a", "hp": 55.0, "dmg": 9.0, "interval": 1.15, "range": 50.0, "speed": 124.0, "radius": 17.0, "gold": 6, "xp": 12.0, "ranged": false},
	"ranged": {"name": "Лучник", "color": "#8b7a35", "hp": 40.0, "dmg": 11.0, "interval": 1.35, "range": 245.0, "speed": 116.0, "radius": 15.0, "gold": 7, "xp": 14.0, "ranged": true, "proj_speed": 430.0},
	"fast": {"name": "Бешеный", "color": "#8a4b8f", "hp": 44.0, "dmg": 7.0, "interval": 0.7, "range": 46.0, "speed": 188.0, "radius": 14.0, "gold": 8, "xp": 14.0, "ranged": false},
	"brute": {"name": "Громила", "color": "#7a5632", "hp": 150.0, "dmg": 18.0, "interval": 1.5, "range": 58.0, "speed": 98.0, "radius": 24.0, "gold": 13, "xp": 26.0, "ranged": false},
	"shaman": {"name": "Шаман", "color": "#3f74b0", "hp": 72.0, "dmg": 16.0, "interval": 1.65, "range": 300.0, "speed": 108.0, "radius": 17.0, "gold": 12, "xp": 22.0, "ranged": true, "proj_speed": 350.0},
	"assassin": {"name": "Убийца", "color": "#2f9c8c", "hp": 68.0, "dmg": 15.0, "interval": 0.55, "range": 48.0, "speed": 218.0, "radius": 15.0, "gold": 11, "xp": 20.0, "ranged": false},
}

const BOSSES := {
	"boss1": {"id": "boss1", "name": "Кровавый громила", "color": "#b23a2a", "hp": 1500.0, "dmg": 28.0, "interval": 1.3, "range": 74.0, "speed": 108.0, "radius": 38.0, "gold": 120, "xp": 240.0, "ranged": false},
	"boss2": {"id": "boss2", "name": "Королева змей", "color": "#35916f", "hp": 2100.0, "dmg": 25.0, "interval": 1.2, "range": 310.0, "speed": 104.0, "radius": 32.0, "gold": 160, "xp": 380.0, "ranged": true, "proj_speed": 420.0},
	"boss3": {"id": "boss3", "name": "Блейдмастер", "color": "#d07a2a", "hp": 4200.0, "dmg": 42.0, "interval": 0.75, "range": 78.0, "speed": 165.0, "radius": 32.0, "gold": 300, "xp": 800.0, "ranged": false},
}


# ---------------------------------------------------------------- волны
static func wave_hp_mul(n: int) -> float:
	var k := float(n - 1)
	return 1.0 + 0.26 * k + 0.045 * k * k

static func wave_dmg_mul(n: int) -> float:
	return 1.0 + 0.19 * (n - 1)

static func wave_gold_mul(n: int) -> float:
	return 1.0 + 0.10 * (n - 1)

static func wave_xp_mul(n: int) -> float:
	return 1.0 + 0.18 * (n - 1)

static func xp_for_level(level: int) -> float:
	return XP_BASE + XP_PER_LEVEL * (level - 1)

static func ability_rank_req(meta: Dictionary, rank: int) -> int:
	if meta.get("ult", false):
		return rank * 6
	return 2 * rank - 1

static func ability_max_rank(meta: Dictionary) -> int:
	if meta.get("ult", false):
		return ULT_MAX_LEVEL
	return ABILITY_MAX_LEVEL

static func active_gate_count(n: int) -> int:
	if n <= 2:
		return 2
	if n <= 4:
		return 3
	if n <= 6:
		return 4
	if n <= 8:
		return 5
	return 6

static func get_wave_def(n: int) -> Dictionary:
	var boss_of := {5: "boss1", 8: "boss2", 10: "boss3"}
	if boss_of.has(n):
		var bid: String = boss_of[n]
		return {"name": BOSSES[bid]["name"], "boss": bid, "spawns": [{"type": bid, "t": 0.5, "gate": 0}]}

	var total := 6 + n * 2
	var gates := active_gate_count(n)
	var pool: Array = [{"type": "melee", "w": 10.0}]
	if n >= 2:
		pool.append({"type": "ranged", "w": 4.0 + n * 0.3})
	if n >= 3:
		pool.append({"type": "fast", "w": 3.0 + n * 0.3})
	if n >= 4:
		pool.append({"type": "brute", "w": 2.0 + n * 0.3})
	if n >= 6:
		pool.append({"type": "shaman", "w": 1.5 + n * 0.3})
	if n >= 7:
		pool.append({"type": "assassin", "w": 1.5 + n * 0.3})

	var seed_val := 1234 + n * 977
	var names := ["", "Разминка", "Первый натиск", "Давление", "Тяжёлая пехота", "", "", "Смешанные силы", "", "Всё или ничего"]
	var spawns: Array = []
	var t := 0.3
	for i in range(total):
		var pick := "melee"
		if i >= 2:
			seed_val = (seed_val * 16807) % 2147483647
			var r: float = float(seed_val - 1) / 2147483646.0 * _pool_sum(pool)
			for p in pool:
				r -= p["w"]
				if r <= 0.0:
					pick = p["type"]
					break
		spawns.append({"type": pick, "t": t, "gate": (i + n) % gates})
		t += max(0.28, 0.55 - n * 0.02)
	var wname: String = names[n] if n < names.size() and names[n] != "" else "Натиск"
	return {"name": wname, "boss": null, "spawns": spawns}

static func _pool_sum(pool: Array) -> float:
	var s := 0.0
	for p in pool:
		s += p["w"]
	return s
