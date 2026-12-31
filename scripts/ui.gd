extends CanvasLayer
## Интерфейс игры: меню выбора героя, нижний HUD (в духе Dota 2), лавка, пауза, победа, миникарта.

const D := preload("res://scripts/data.gd")
const TEX_GOLD := preload("res://icons/gold.svg")
const TEX_KILLS := preload("res://icons/kills.svg")
const TEX_TIME := preload("res://icons/time.svg")
const TEX_SHOP := preload("res://icons/shop.svg")
const HERO_TEX := {
	"warrior": preload("res://sprites/hero_warrior.svg"),
	"archer": preload("res://sprites/hero_archer.svg"),
	"mage": preload("res://sprites/hero_mage.svg"),
}

const C_GOLD := Color("#ffd86b")
const C_CREAM := Color("#f4e6c4")
const C_MUTED := Color("#b9a988")
const C_DIM := Color("#8f8268")

var game

var root: Control
var hud: Control
var menu_overlay: Control
var pause_overlay: Control
var victory_overlay: Control
var death_overlay: Control

var wave_title: Label
var wave_sub: Label
var ready_btn: Button
var boss_panel: Panel
var boss_name: Label
var boss_bar: ProgressBar
var boss_text: Label
var toasts_box: VBoxContainer

var avatar_panel: Panel
var avatar_label: Label
var avatar_tex: TextureRect
var hero_name: Label
var hero_level: Label
var hp_bar: ProgressBar
var hp_text: Label
var mp_bar: ProgressBar
var mp_text: Label
var xp_bar: ProgressBar
var stats_label: Label

var ability_boxes: Array = []   # Control-обёртки
var ability_btns: Array = []    # Button
var ability_plus: Array = []    # Button «+»
var cd_overlays: Array = []     # CdOverlay поверх кнопок способностей
var _hover_ability := -1        # слот способности под курсором (для всплывашки)
var ability_tip: Panel          # всплывающая подсказка НАД наведённой способностью
var tip_title: Label
var tip_stats: Label
var tip_desc: Label
var tip_next: Label
var potion_btn: Button

var inv_panel: Panel
var inv_slots: Array = []
var inv_menu: PopupMenu
var inv_menu_slot := -1
var _tex_cache := {}

var shop_btn: Button
var gold_label: Label
var kills_label: Label
var time_label: Label

var minimap_panel: Panel
var minimap: Control
var shop_panel: Panel
var shop_list: VBoxContainer
var shop_buttons: Array = []
var shop_price_labels: Array = []
var shop_open_flag := false

var pause_resume: Button
var pause_sound: Button
var pause_menu: Button

var victory_stats: Label
var victory_restart: Button

var hero_cards: Array = []
var menu_start_btn: Button
var menu_main: Control
var menu_select: Control
var menu_settings: Control
var fullscreen_btn: Button
var volume_slider: HSlider
var volume_label: Label
var settings := {"fullscreen": false, "volume": 80.0, "muted": false}

var toasts: Array = []
var _last := {}


# ------------------------------------------------------------ утилиты UI
func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 8, margin: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	return sb


func _panel(parent: Control, pos: Vector2, sz: Vector2, sb: StyleBoxFlat) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _label(parent: Control, text: String, pos: Vector2, sz: Vector2, fsize: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.text = text
	l.position = pos
	l.size = sz
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, sz: Vector2, fsize: int, cb: Callable, gold: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fsize)
	var base := Color("#5c4526") if gold else Color("#3a3226")
	var hov := Color("#7a5c31") if gold else Color("#4a4132")
	var prs := Color("#3d2c14") if gold else Color("#2a251c")
	var edge := Color("#b08a4a") if gold else Color("#7a6a4a")
	b.add_theme_stylebox_override("normal", _sb(base, edge, 1, 8, 8.0))
	b.add_theme_stylebox_override("hover", _sb(hov, edge, 1, 8, 8.0))
	b.add_theme_stylebox_override("pressed", _sb(prs, edge, 1, 8, 8.0))
	b.add_theme_stylebox_override("disabled", _sb(Color("#2c261d"), Color("#4a4234"), 1, 8, 8.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color("#f3e7cc"))
	b.add_theme_color_override("font_hover_color", Color("#fff3d6"))
	b.add_theme_color_override("font_pressed_color", Color("#e6d5b0"))
	b.add_theme_color_override("font_disabled_color", Color("#7d7462"))
	if cb.is_valid():
		b.pressed.connect(func():
			if game != null:
				game.sfx("click")
			cb.call())
	parent.add_child(b)
	return b


func _setup_bar(bar: ProgressBar, fill: Color, bg: Color = Color("#0b0907")) -> void:
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.add_theme_stylebox_override("background", _sb(bg, Color("#4a3d28"), 1, 4, 0.0))
	bar.add_theme_stylebox_override("fill", _sb(fill, Color(0, 0, 0, 0), 0, 3, 0.0))


func _fmt_time(sec: float) -> String:
	var s: int = int(max(0.0, floor(sec)))
	return "%d:%02d" % [s / 60, s % 60]


# ------------------------------------------------------------ построение UI
func setup(g) -> void:
	game = g
	layer = 10
	_load_settings()
	root = Control.new()
	root.position = Vector2.ZERO
	root.size = Vector2(D.VIEW_W, D.VIEW_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	inv_menu = PopupMenu.new()
	inv_menu.id_pressed.connect(_on_inv_menu_id)
	# компактное контекстное меню (как в Dota 2), а не огромное дефолтное
	inv_menu.add_theme_font_size_override("font_size", 12)
	inv_menu.add_theme_constant_override("v_separation", 2)
	inv_menu.add_theme_constant_override("h_separation", 4)
	inv_menu.add_theme_constant_override("item_start_padding", 6)
	inv_menu.add_theme_constant_override("item_end_padding", 6)
	inv_menu.add_theme_stylebox_override("panel", _sb(Color(0.07, 0.06, 0.045, 0.98), Color("#8a7044"), 1, 5, 4.0))
	inv_menu.add_theme_stylebox_override("hover", _sb(Color(0.24, 0.19, 0.12, 0.95), Color("#c99a5a"), 1, 4, 2.0))
	inv_menu.add_theme_color_override("font_color", Color("#f0e4c8"))
	inv_menu.add_theme_color_override("font_hover_color", Color("#fff3d6"))
	inv_menu.add_theme_color_override("font_disabled_color", Color("#8a7f6a"))
	inv_menu.add_theme_color_override("font_separator_color", Color("#8a7f6a"))
	add_child(inv_menu)
	_build_hud()
	_build_shop()
	_build_overlays()
	_build_menu()
	_apply_volume()
	refresh_sound_label()


func _build_hud() -> void:
	hud = Control.new()
	hud.position = Vector2.ZERO
	hud.size = Vector2(D.VIEW_W, D.VIEW_H)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)

	# --- верх: волна, босс, тосты ---
	wave_title = _label(hud, "", Vector2(340, 8), Vector2(600, 30), 22, C_CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	wave_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	wave_title.add_theme_constant_override("outline_size", 5)
	wave_sub = _label(hud, "", Vector2(340, 38), Vector2(600, 20), 13, Color("#d7c9a8"), HORIZONTAL_ALIGNMENT_CENTER)
	wave_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	wave_sub.add_theme_constant_override("outline_size", 4)

	ready_btn = _button(hud, "В БОЙ!  (Пробел / Enter)", Vector2(500, 64), Vector2(280, 38), 17, Callable(game, "try_start_wave"))

	boss_panel = _panel(hud, Vector2(390, 62), Vector2(500, 54), _sb(Color(0.04, 0.03, 0.02, 0.82), Color("#7a3d2d"), 1, 8, 0.0))
	boss_name = _label(boss_panel, "", Vector2(8, 2), Vector2(484, 20), 13, Color("#ffb59e"), HORIZONTAL_ALIGNMENT_CENTER)
	boss_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	boss_name.add_theme_constant_override("outline_size", 3)
	boss_bar = ProgressBar.new()
	boss_bar.position = Vector2(10, 26)
	boss_bar.size = Vector2(480, 18)
	boss_panel.add_child(boss_bar)
	_setup_bar(boss_bar, Color("#c0392b"), Color("#2a1512"))
	boss_text = _label(boss_panel, "", Vector2(10, 25), Vector2(480, 20), 11, Color("#ffffff"), HORIZONTAL_ALIGNMENT_CENTER)
	boss_panel.visible = false

	toasts_box = VBoxContainer.new()
	toasts_box.position = Vector2(320, 138)
	toasts_box.size = Vector2(640, 80)
	toasts_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts_box.add_theme_constant_override("separation", 4)
	hud.add_child(toasts_box)

	# --- нижний HUD (в духе Dota 2): герой + способности + инвентарь ---
	var hud_panel := _panel(hud, Vector2(252, 594), Vector2(876, 114), _sb(Color(0.055, 0.045, 0.033, 0.95), Color("#6f5c3a"), 1, 12, 0.0))
	hud_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	avatar_panel = Panel.new()
	avatar_panel.position = Vector2(14, 29)
	avatar_panel.size = Vector2(56, 56)
	avatar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(avatar_panel)
	avatar_label = _label(avatar_panel, "В", Vector2(0, 0), Vector2(56, 56), 28, Color("#fff8e7"), HORIZONTAL_ALIGNMENT_CENTER)
	avatar_tex = TextureRect.new()
	avatar_tex.position = Vector2(3, 3)
	avatar_tex.size = Vector2(50, 50)
	avatar_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_tex.visible = false
	avatar_panel.add_child(avatar_tex)

	hero_name = _label(hud_panel, "", Vector2(80, 5), Vector2(250, 21), 16, Color("#f6e3b4"))
	hero_level = _label(hud_panel, "", Vector2(80, 25), Vector2(250, 16), 11, C_MUTED)

	hp_bar = ProgressBar.new()
	hp_bar.position = Vector2(80, 46)
	hp_bar.size = Vector2(250, 17)
	hud_panel.add_child(hp_bar)
	_setup_bar(hp_bar, Color("#b8331f"))
	hp_text = _label(hp_bar, "", Vector2(0, 0), Vector2(250, 17), 11, Color("#ffffff"), HORIZONTAL_ALIGNMENT_CENTER)

	mp_bar = ProgressBar.new()
	mp_bar.position = Vector2(80, 66)
	mp_bar.size = Vector2(250, 17)
	hud_panel.add_child(mp_bar)
	_setup_bar(mp_bar, Color("#2f55b0"))
	mp_text = _label(mp_bar, "", Vector2(0, 0), Vector2(250, 17), 11, Color("#ffffff"), HORIZONTAL_ALIGNMENT_CENTER)

	xp_bar = ProgressBar.new()
	xp_bar.position = Vector2(80, 86)
	xp_bar.size = Vector2(250, 7)
	hud_panel.add_child(xp_bar)
	_setup_bar(xp_bar, Color("#c99a3a"), Color("#191410"))

	stats_label = _label(hud_panel, "", Vector2(80, 94), Vector2(250, 16), 11, Color("#c8b996"))

	var sep := ColorRect.new()
	sep.position = Vector2(342, 12)
	sep.size = Vector2(1, 90)
	sep.color = Color(0.7, 0.59, 0.37, 0.35)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(sep)

	# слоты способностей
	var keys := ["Q", "W", "E", "R"]
	for i in range(4):
		var x0: float = 356.0 + i * 72.0
		var box := Control.new()
		box.position = Vector2(x0, 22)
		box.size = Vector2(68, 74)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud_panel.add_child(box)
		var btn := AbilitySlot.new()
		btn.game = game
		btn.slot = i
		btn.position = Vector2(0, 0)
		btn.size = Vector2(68, 68)
		box.add_child(btn)
		btn.mouse_entered.connect(_on_ability_hover.bind(i, true))
		btn.mouse_exited.connect(_on_ability_hover.bind(i, false))
		# оверлей кулдауна: затемнение + радиальный таймер + обратный отсчёт
		var cdov := CdOverlay.new()
		cdov.game = game
		cdov.slot = i
		cdov.position = Vector2.ZERO
		cdov.size = Vector2(68, 68)
		cdov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cdov)
		cd_overlays.append(cdov)
		var plus := Button.new()
		plus.text = "+"
		plus.position = Vector2(44, -10)
		plus.size = Vector2(26, 26)
		plus.focus_mode = Control.FOCUS_NONE
		plus.add_theme_font_size_override("font_size", 17)
		plus.add_theme_stylebox_override("normal", _sb(Color("#e0a32e"), Color("#fff3c4"), 2, 13, 0.0))
		plus.add_theme_stylebox_override("hover", _sb(Color("#ffd060"), Color("#ffffff"), 2, 13, 0.0))
		plus.add_theme_stylebox_override("pressed", _sb(Color("#9c6a12"), Color("#fff3c4"), 2, 13, 0.0))
		plus.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		plus.add_theme_color_override("font_color", Color("#2a1a05"))
		plus.add_theme_color_override("font_hover_color", Color("#2a1a05"))
		plus.add_theme_color_override("font_pressed_color", Color("#2a1a05"))
		plus.pressed.connect(_on_plus_pressed.bind(i))
		plus.mouse_entered.connect(_on_ability_hover.bind(i, true))
		plus.mouse_exited.connect(_on_ability_hover.bind(i, false))
		box.add_child(plus)
		ability_boxes.append(box)
		ability_btns.append(btn)
		ability_plus.append(plus)

	potion_btn = Button.new()
	potion_btn.position = Vector2(652, 22)
	potion_btn.size = Vector2(60, 68)
	potion_btn.focus_mode = Control.FOCUS_NONE
	potion_btn.add_theme_font_size_override("font_size", 10)
	potion_btn.add_theme_stylebox_override("normal", _sb(Color("#2a2016"), Color("#8a7044"), 2, 9, 3.0))
	potion_btn.add_theme_stylebox_override("hover", _sb(Color("#3b2e1e"), Color("#d9b66a"), 2, 9, 3.0))
	potion_btn.add_theme_stylebox_override("pressed", _sb(Color("#1c150e"), Color("#d9b66a"), 2, 9, 3.0))
	potion_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	potion_btn.add_theme_color_override("font_color", Color("#f8ecd2"))
	potion_btn.pressed.connect(func(): if game.state == "playing" and not game.paused: game.use_potion())
	hud_panel.add_child(potion_btn)

	# --- правый нижний блок: лавка + золото/убийства/время + инвентарь ---
	shop_btn = _button(hud, "ЛАВКА  (B)", Vector2(1138, 570), Vector2(128, 30), 13, Callable(self, "toggle_shop"))
	shop_btn.icon = TEX_SHOP
	shop_btn.add_theme_constant_override("icon_max_width", 18)
	shop_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_panel_ref = hud_panel

	gold_label = _res_label(hud, TEX_GOLD, Vector2(1138, 604), "Золото: 0", C_GOLD, 15)
	kills_label = _res_label(hud, TEX_KILLS, Vector2(1138, 634), "Убито: 0", C_CREAM, 13)
	time_label = _res_label(hud, TEX_TIME, Vector2(1138, 664), "Время: 0:00", C_CREAM, 13)

	# --- инвентарь: 6 слотов, 2 ряда по 3 — справа от способностей, внутри нижнего HUD ---
	var inv_sep := ColorRect.new()
	inv_sep.position = Vector2(722, 12)
	inv_sep.size = Vector2(1, 90)
	inv_sep.color = Color(0.7, 0.59, 0.37, 0.35)
	inv_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(inv_sep)
	for i in range(D.INVENTORY_SLOTS):
		var col: int = i % 3
		var row: int = i / 3
		var sl := Button.new()
		sl.position = Vector2(736 + col * 40, 19 + row * 40)
		sl.size = Vector2(36, 36)
		sl.focus_mode = Control.FOCUS_NONE
		sl.expand_icon = true
		sl.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.add_theme_stylebox_override("normal", _sb(Color(0.11, 0.09, 0.065, 0.92), Color("#4f4331"), 1, 6, 2.0))
		sl.add_theme_stylebox_override("hover", _sb(Color(0.2, 0.16, 0.105, 0.95), Color("#c99a5a"), 1, 6, 2.0))
		sl.add_theme_stylebox_override("pressed", _sb(Color(0.09, 0.075, 0.055, 0.95), Color("#c99a5a"), 1, 6, 2.0))
		sl.add_theme_stylebox_override("disabled", _sb(Color(0.08, 0.07, 0.055, 0.7), Color("#332c21"), 1, 6, 2.0))
		sl.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		sl.tooltip_text = "Пустой слот"
		sl.gui_input.connect(_on_inv_slot_input.bind(i))
		hud_panel.add_child(sl)
		inv_slots.append(sl)

	# --- миникарта слева снизу ---
	minimap_panel = _panel(hud, Vector2(14, 546), Vector2(226, 158), _sb(Color(0.05, 0.04, 0.03, 0.9), Color("#6f5c3a"), 1, 10, 0.0))
	minimap = MinimapControl.new()
	minimap.game = game
	minimap.position = Vector2(6, 6)
	minimap.size = Vector2(214, 146)
	minimap_panel.add_child(minimap)

	# --- оверлей смерти ---
	death_overlay = Control.new()
	death_overlay.position = Vector2.ZERO
	death_overlay.size = Vector2(D.VIEW_W, D.VIEW_H)
	death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(death_overlay)
	var dcol := ColorRect.new()
	dcol.position = Vector2.ZERO
	dcol.size = Vector2(D.VIEW_W, D.VIEW_H)
	dcol.color = Color(0.25, 0.03, 0.02, 0.35)
	dcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.add_child(dcol)
	var dtitle := _label(death_overlay, "ВЫ ПОГИБЛИ", Vector2(0, 280), Vector2(1280, 70), 54, Color("#ff6b55"), HORIZONTAL_ALIGNMENT_CENTER)
	dtitle.add_theme_color_override("font_outline_color", Color(0.23, 0.04, 0.02, 0.9))
	dtitle.add_theme_constant_override("outline_size", 8)
	death_sub = _label(death_overlay, "", Vector2(0, 356), Vector2(1280, 30), 20, Color("#f3d9b0"), HORIZONTAL_ALIGNMENT_CENTER)
	death_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	death_sub.add_theme_constant_override("outline_size", 5)
	death_overlay.visible = false

	# --- всплывающая подсказка способности: показывается НАД наведённой кнопкой ---
	ability_tip = Panel.new()
	ability_tip.position = Vector2(400, 400)
	ability_tip.size = Vector2(440, 126)
	ability_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_tip.add_theme_stylebox_override("panel", _sb(Color(0.055, 0.045, 0.033, 0.97), Color("#c99a5a"), 1, 8, 0.0))
	ability_tip.visible = false
	hud.add_child(ability_tip)
	tip_title = _label(ability_tip, "", Vector2(14, 6), Vector2(412, 22), 16, C_GOLD)
	tip_stats = _label(ability_tip, "", Vector2(14, 28), Vector2(412, 32), 12, Color("#bfe0ff"), HORIZONTAL_ALIGNMENT_LEFT, true)
	tip_desc = _label(ability_tip, "", Vector2(14, 62), Vector2(412, 34), 12, Color("#d7c9a8"), HORIZONTAL_ALIGNMENT_LEFT, true)
	tip_next = _label(ability_tip, "", Vector2(14, 100), Vector2(412, 18), 11, Color("#9ff0a4"))


var hud_panel_ref: Panel
var death_sub: Label


func _res_label(parent: Control, tex: Texture2D, pos: Vector2, text: String, col: Color, fsize: int) -> Label:
	var ic := TextureRect.new()
	ic.texture = tex
	ic.position = pos + Vector2(2, 2)
	ic.size = Vector2(23, 23)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(ic)
	var l := Label.new()
	l.text = text
	l.position = pos + Vector2(28, 0)
	l.size = Vector2(100, 27)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.add_theme_stylebox_override("normal", _sb(Color(0.055, 0.045, 0.033, 0.85), Color("#5c4b30"), 1, 7, 8.0))
	parent.add_child(l)
	return l


func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


func _build_shop() -> void:
	# окно лавки: заголовок, список через VBox (без ручных координат — ничего не наползает),
	# без кнопки «X» (закрытие: Esc / B / кнопка «ЛАВКА»), внизу — подсказка на всю ширину слева
	shop_panel = _panel(root, Vector2(936, 66), Vector2(330, 434), _sb(Color(0.055, 0.045, 0.033, 0.97), Color("#6f5c3a"), 1, 10, 0.0))
	shop_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_label(shop_panel, "ЛАВКА АРЕНЫ", Vector2(16, 9), Vector2(298, 24), 16, Color("#f4d892"))
	_label(shop_panel, "закрыть: Esc или B", Vector2(150, 13), Vector2(164, 18), 10, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	shop_list = VBoxContainer.new()
	shop_list.position = Vector2(15, 54)
	shop_list.size = Vector2(300, 350)
	shop_list.add_theme_constant_override("separation", 4)
	shop_panel.add_child(shop_list)
	for g in D.GEAR:
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", _sb(Color(0.16, 0.13, 0.09, 0.8), Color(0.47, 0.38, 0.24, 0.5), 1, 7, 8.0))
		b.add_theme_stylebox_override("hover", _sb(Color(0.24, 0.19, 0.12, 0.9), Color("#b08a4a"), 1, 7, 8.0))
		b.add_theme_stylebox_override("pressed", _sb(Color(0.12, 0.1, 0.07, 0.9), Color("#b08a4a"), 1, 7, 8.0))
		b.add_theme_stylebox_override("disabled", _sb(Color(0.11, 0.1, 0.085, 0.7), Color(0.3, 0.27, 0.2, 0.5), 1, 7, 8.0))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", Color("#f5e8cd"))
		b.add_theme_color_override("font_hover_color", Color("#fff3d6"))
		b.add_theme_color_override("font_pressed_color", Color("#f0dcb0"))
		b.add_theme_color_override("font_disabled_color", Color("#8a8070"))
		b.tooltip_text = g.desc
		b.icon = _tex(g.icon)
		b.add_theme_constant_override("icon_max_width", 26)
		b.pressed.connect(_on_shop_item.bind(g.id))
		shop_list.add_child(b)
		shop_buttons.append(b)
		# цена — справа в строке (отдельная метка поверх кнопки, клики пропускает)
		var price_lbl := Label.new()
		price_lbl.position = Vector2(186, 0)
		price_lbl.size = Vector2(100, 40)
		price_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		price_lbl.add_theme_font_size_override("font_size", 11)
		price_lbl.add_theme_color_override("font_color", C_GOLD)
		b.add_child(price_lbl)
		shop_price_labels.append(price_lbl)
	# нижняя подсказка — на всю ширину окна, по левому краю (как в Dota)
	_label(shop_panel, "Покупки применяются сразу. Продажа предметов — ПКМ по слоту инвентаря (70% цены). Только в Hideout.", Vector2(16, 408), Vector2(298, 24), 10, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	shop_panel.visible = false


func _on_shop_item(id: String) -> void:
	game.buy_gear(id)
	shop_open_flag = shop_panel.visible


# ------------------------------------------------------------ инвентарь: ПКМ → контекстное меню продажи
func _on_inv_slot_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		open_inv_menu(i)


func open_inv_menu(i: int) -> void:
	if game.state != "playing" or game.paused or game.hero.is_empty():
		return
	if i < 0 or i >= game.hero.inventory.size():
		return
	inv_menu_slot = i
	var id: String = game.hero.inventory[i]
	var item: Dictionary = game.item_def(id)
	inv_menu.clear()
	var sale: int = game.sell_price(id)
	inv_menu.add_item("Продать: %s — %d золота (70%%)" % [item.name, sale], 0)
	inv_menu.set_item_tooltip(0, "Цена покупки: %d · продажа 70%%" % int(item.price))
	if game.loc != "hideout":
		inv_menu.set_item_disabled(0, true)
		inv_menu.add_item("Продажа только в Hideout", 1)
		inv_menu.set_item_disabled(1, true)
	inv_menu.add_item("Закрыть", 2)
	inv_menu.reset_size()
	var m: Vector2 = get_viewport().get_mouse_position()
	inv_menu.reset_size()
	inv_menu.position = Vector2i(int(m.x), int(m.y))
	inv_menu.popup()


func _on_inv_menu_id(id: int) -> void:
	if id == 0 and inv_menu_slot >= 0:
		game.sell_gear(inv_menu_slot)
	inv_menu_slot = -1
	refresh()


func _build_overlays() -> void:
	# --- пауза ---
	pause_overlay = Control.new()
	pause_overlay.position = Vector2.ZERO
	pause_overlay.size = Vector2(D.VIEW_W, D.VIEW_H)
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(pause_overlay)
	var pcol := ColorRect.new()
	pcol.position = Vector2.ZERO
	pcol.size = Vector2(D.VIEW_W, D.VIEW_H)
	pcol.color = Color(0.02, 0.018, 0.015, 0.74)
	pcol.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_overlay.add_child(pcol)
	var pc := _panel(pause_overlay, Vector2(360, 132), Vector2(560, 456), _sb(Color(0.07, 0.06, 0.045, 0.98), Color("#6f5c3a"), 1, 12, 0.0))
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	var ptitle := _label(pc, "ПАУЗА", Vector2(0, 12), Vector2(560, 56), 42, C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_label(pc, "Волна остановлена. Можно выдохнуть.", Vector2(0, 64), Vector2(560, 20), 14, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	pause_resume = _button(pc, "ПРОДОЛЖИТЬ (Esc)", Vector2(36, 94), Vector2(190, 42), 15, _on_pause_resume)
	pause_sound = _button(pc, "ЗВУК: ВКЛ", Vector2(234, 94), Vector2(140, 42), 13, _on_sound_toggle, false)
	pause_menu = _button(pc, "В МЕНЮ", Vector2(382, 94), Vector2(142, 42), 13, _on_pause_menu, false)
	var controls := "ПКМ — идти / атаковать (в т.ч. бочки); держи ПКМ — герой идёт за курсором\n" \
		+ "Q W E R — способности (летят в сторону курсора)\n" \
		+ "+ на кнопке способности — вложить очко умений\n" \
		+ "F — выпить зелье\n" \
		+ "B — лавка (только в Hideout)\n" \
		+ "Пробел / Enter — в Hideout: начать волну; в бою: камера к герою\n" \
		+ "C — камера к герою\n" \
		+ "Края экрана — скролл камеры\n" \
		+ "Клик по миникарте — перенести камеру\n" \
		+ "Esc — пауза / закрыть лавку"
	_label(pc, controls, Vector2(34, 156), Vector2(494, 280), 12, C_MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)
	pause_overlay.visible = false

	# --- победа ---
	victory_overlay = Control.new()
	victory_overlay.position = Vector2.ZERO
	victory_overlay.size = Vector2(D.VIEW_W, D.VIEW_H)
	victory_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(victory_overlay)
	var vcol := ColorRect.new()
	vcol.position = Vector2.ZERO
	vcol.size = Vector2(D.VIEW_W, D.VIEW_H)
	vcol.color = Color(0.02, 0.015, 0.01, 0.66)
	vcol.mouse_filter = Control.MOUSE_FILTER_STOP
	victory_overlay.add_child(vcol)
	var vc := _panel(victory_overlay, Vector2(380, 180), Vector2(520, 350), _sb(Color(0.07, 0.06, 0.045, 0.98), Color("#6f5c3a"), 1, 12, 0.0))
	_label(vc, "АРЕНА ПОКОРЕНА!", Vector2(0, 22), Vector2(520, 48), 34, C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_label(vc, "Блейдмастер повержен", Vector2(0, 70), Vector2(520, 22), 15, Color("#e7d5ae"), HORIZONTAL_ALIGNMENT_CENTER)
	victory_stats = _label(vc, "", Vector2(60, 104), Vector2(400, 160), 15, Color("#e7d5ae"), HORIZONTAL_ALIGNMENT_LEFT, true)
	victory_restart = _button(vc, "ИГРАТЬ СНОВА", Vector2(150, 282), Vector2(220, 46), 18, _on_victory_restart)
	victory_overlay.visible = false


func _build_menu() -> void:
	menu_overlay = Control.new()
	menu_overlay.position = Vector2.ZERO
	menu_overlay.size = Vector2(D.VIEW_W, D.VIEW_H)
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(menu_overlay)
	var bg := ColorRect.new()
	bg.position = Vector2.ZERO
	bg.size = Vector2(D.VIEW_W, D.VIEW_H)
	bg.color = Color(0.045, 0.035, 0.025, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_overlay.add_child(bg)

	# ================= главное меню: 3 кнопки =================
	menu_main = Control.new()
	menu_main.position = Vector2.ZERO
	menu_main.size = Vector2(D.VIEW_W, D.VIEW_H)
	menu_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_overlay.add_child(menu_main)
	var mtitle := _label(menu_main, "ЖИЗНЬ НА АРЕНЕ", Vector2(0, 150), Vector2(1280, 80), 64, Color("#f6d68c"), HORIZONTAL_ALIGNMENT_CENTER)
	mtitle.add_theme_color_override("font_outline_color", Color(0.23, 0.15, 0.05, 0.9))
	mtitle.add_theme_constant_override("outline_size", 7)
	_label(menu_main, "прототип · выживи 10 волн и одолей Блейдмастера", Vector2(0, 238), Vector2(1280, 24), 16, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_button(menu_main, "ИГРАТЬ", Vector2(500, 330), Vector2(280, 58), 24, _on_menu_play)
	_button(menu_main, "НАСТРОЙКИ", Vector2(500, 404), Vector2(280, 52), 20, _on_menu_settings)
	_button(menu_main, "ВЫХОД", Vector2(500, 470), Vector2(280, 52), 20, _on_menu_quit, false)
	_label(menu_main, "v0.8 · Godot 4.8", Vector2(0, 676), Vector2(1280, 20), 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)

	# ================= выбор героя =================
	menu_select = Control.new()
	menu_select.visible = false
	menu_select.position = Vector2.ZERO
	menu_select.size = Vector2(D.VIEW_W, D.VIEW_H)
	menu_select.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_overlay.add_child(menu_select)
	var title := _label(menu_select, "ВЫБЕРИ ГЕРОЯ", Vector2(0, 40), Vector2(1280, 64), 48, Color("#f6d68c"), HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color(0.23, 0.15, 0.05, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	_label(menu_select, "прототип · выживи 10 волн", Vector2(0, 104), Vector2(1280, 20), 14, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)

	var idx := 0
	for id in D.HEROES.keys():
		var def: Dictionary = D.HEROES[id]
		var x0: float = 160.0 + idx * 325.0
		var card := PanelContainer.new()
		card.position = Vector2(x0, 138)
		card.size = Vector2(310, 414)
		card.custom_minimum_size = Vector2(310, 414)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		menu_select.add_child(card)
		var mc := MarginContainer.new()
		mc.add_theme_constant_override("margin_left", 16)
		mc.add_theme_constant_override("margin_right", 16)
		mc.add_theme_constant_override("margin_top", 14)
		mc.add_theme_constant_override("margin_bottom", 12)
		mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(mc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mc.add_child(vb)
		# шапка карточки
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(head)
		var av := Panel.new()
		av.custom_minimum_size = Vector2(48, 48)
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av.add_theme_stylebox_override("panel", _sb(Color(def.color).darkened(0.25), Color("#c9a55e"), 2, 9, 0.0))
		head.add_child(av)
		var avtex := TextureRect.new()
		avtex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avtex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avtex.position = Vector2(2, 2)
		avtex.size = Vector2(44, 44)
		avtex.texture = HERO_TEX.get(id, null)
		avtex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av.add_child(avtex)
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 0)
		hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(hv)
		var nm := _label(hv, def.name, Vector2.ZERO, Vector2(210, 26), 22, Color("#f8e7bd"))
		nm.custom_minimum_size = Vector2(210, 26)
		var rl := _label(hv, def.role, Vector2.ZERO, Vector2(210, 18), 12, C_MUTED)
		rl.custom_minimum_size = Vector2(210, 18)
		# описание
		var desc := _label(vb, def.desc, Vector2.ZERO, Vector2(278, 52), 12, Color("#c8bb9f"), HORIZONTAL_ALIGNMENT_LEFT, true)
		desc.custom_minimum_size = Vector2(278, 52)
		# статы
		var st := "HP %d   Урон %d   Броня %.1f   Скор. %d" % [int(def.hp), int(def.dmg), def.armor, int(def.speed)]
		var stl := _label(vb, st, Vector2.ZERO, Vector2(278, 18), 12, Color("#e6d6b4"))
		stl.custom_minimum_size = Vector2(278, 18)
		# способности
		var keys2 := ["Q", "W", "E", "R"]
		for i in range(4):
			var a: Dictionary = D.ABILITIES[def.abilities[i]]
			var suffix := " (ульта, с 6 ур.)" if a.ult else ""
			var line: String = "[%s] %s%s — %s" % [keys2[i], a.name, suffix, a.desc]
			var al := _label(vb, line, Vector2.ZERO, Vector2(278, 40), 10, Color("#a99c81"), HORIZONTAL_ALIGNMENT_LEFT, true)
			al.custom_minimum_size = Vector2(278, 40)
		card.gui_input.connect(_on_card_input.bind(id))
		hero_cards.append(card)
		idx += 1

	_label(menu_select, "ПКМ — идти / атаковать   ·   Q W E R — способности   ·   + — изучать способности   ·   F — зелье   ·   B — лавка (в Hideout)   ·   C — к герою   ·   Esc — пауза", Vector2(0, 566), Vector2(1280, 20), 12, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_button(menu_select, "НАЗАД", Vector2(60, 640), Vector2(170, 44), 16, _on_select_back, false)
	menu_start_btn = _button(menu_select, "В БОЙ!", Vector2(510, 616), Vector2(260, 52), 22, _on_menu_start)

	# ================= настройки =================
	menu_settings = Control.new()
	menu_settings.visible = false
	menu_settings.position = Vector2.ZERO
	menu_settings.size = Vector2(D.VIEW_W, D.VIEW_H)
	menu_settings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_overlay.add_child(menu_settings)
	var settitle := _label(menu_settings, "НАСТРОЙКИ", Vector2(0, 70), Vector2(1280, 60), 46, Color("#f6d68c"), HORIZONTAL_ALIGNMENT_CENTER)
	settitle.add_theme_color_override("font_outline_color", Color(0.23, 0.15, 0.05, 0.9))
	settitle.add_theme_constant_override("outline_size", 6)
	var sp := _panel(menu_settings, Vector2(390, 180), Vector2(500, 360), _sb(Color(0.06, 0.05, 0.037, 0.97), Color("#6f5c3a"), 1, 12, 0.0))
	sp.mouse_filter = Control.MOUSE_FILTER_STOP
	_label(sp, "Полноэкранный режим", Vector2(36, 38), Vector2(290, 36), 17, C_CREAM)
	fullscreen_btn = _button(sp, "ВЫКЛ", Vector2(328, 36), Vector2(136, 40), 15, _on_fullscreen_toggle)
	volume_label = _label(sp, "Громкость: 80%", Vector2(36, 118), Vector2(428, 30), 17, C_CREAM)
	volume_slider = HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 100.0
	volume_slider.step = 1.0
	volume_slider.position = Vector2(36, 158)
	volume_slider.size = Vector2(428, 28)
	volume_slider.focus_mode = Control.FOCUS_NONE
	volume_slider.value = settings.volume
	volume_slider.value_changed.connect(_on_volume_changed)
	sp.add_child(volume_slider)
	_label(sp, "Громкость меняется сразу и сохраняется автоматически (шина Master).", Vector2(36, 200), Vector2(428, 36), 11, C_DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
	_button(sp, "НАЗАД", Vector2(170, 290), Vector2(160, 46), 16, _on_settings_back, false)

	refresh_menu()
	refresh_settings()


func _on_card_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		game.selected_hero_id = id
		refresh_menu()
		if event.double_click:
			_on_menu_start()


func _on_menu_start() -> void:
	menu_overlay.visible = false
	game.start_game(game.selected_hero_id)


func refresh_menu() -> void:
	for i in range(hero_cards.size()):
		var id: String = D.HEROES.keys()[i]
		var card: PanelContainer = hero_cards[i]
		var sel: bool = id == game.selected_hero_id
		var sb := _sb(Color(0.15, 0.12, 0.085, 0.96), Color("#ffd86b") if sel else Color("#5d4b30"), 2 if sel else 2, 14, 0.0)
		if sel:
			sb.shadow_color = Color(1.0, 0.8, 0.35, 0.3)
			sb.shadow_size = 14
		card.add_theme_stylebox_override("panel", sb)


# ------------------------------------------------------------ страницы меню и настройки
func _show_menu_page(page: String) -> void:
	# на вебе звук просыпается только после первого клика — повторный запуск музыки безопасен
	if game != null and game.audio != null and menu_overlay.visible:
		game.audio.start_music()
	menu_main.visible = page == "main"
	menu_select.visible = page == "select"
	menu_settings.visible = page == "settings"
	if page == "select":
		refresh_menu()
	elif page == "settings":
		refresh_settings()


func _on_menu_play() -> void:
	_show_menu_page("select")


func _on_menu_settings() -> void:
	_show_menu_page("settings")


func _on_menu_quit() -> void:
	get_tree().quit()


func _on_select_back() -> void:
	_show_menu_page("main")


func _on_settings_back() -> void:
	_show_menu_page("main")


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		settings.fullscreen = bool(cf.get_value("display", "fullscreen", false))
		settings.volume = clampf(float(cf.get_value("audio", "volume", 80.0)), 0.0, 100.0)
		settings.muted = bool(cf.get_value("audio", "muted", false))


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("display", "fullscreen", settings.fullscreen)
	cf.set_value("audio", "volume", settings.volume)
	cf.set_value("audio", "muted", settings.muted)
	cf.save("user://settings.cfg")


func _apply_volume() -> void:
	var v: float = clampf(settings.volume / 100.0, 0.0, 1.0)
	var off: bool = v <= 0.001 or settings.muted
	AudioServer.set_bus_mute(0, off)
	AudioServer.set_bus_volume_db(0, linear_to_db(max(v, 0.001)))
	if game != null and game.audio != null:
		game.audio.set_enabled(not off)


func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func _on_fullscreen_toggle() -> void:
	settings.fullscreen = not settings.fullscreen
	_apply_fullscreen()
	_save_settings()
	refresh_settings()


func _on_volume_changed(v: float) -> void:
	settings.volume = clampf(v, 0.0, 100.0)
	_apply_volume()
	_save_settings()
	if volume_label != null:
		volume_label.text = "Громкость: %d%%" % int(settings.volume)


func refresh_settings() -> void:
	if fullscreen_btn != null:
		fullscreen_btn.text = "ВКЛ" if settings.fullscreen else "ВЫКЛ"
	if volume_label != null:
		volume_label.text = "Громкость: %d%%" % int(settings.volume)
	if volume_slider != null:
		volume_slider.set_value_no_signal(settings.volume)


func _on_pause_resume() -> void:
	game.set_paused(false)


func _on_sound_toggle() -> void:
	settings.muted = not settings.muted
	_apply_volume()
	_save_settings()
	refresh_sound_label()


func refresh_sound_label() -> void:
	if pause_sound != null:
		pause_sound.text = "ЗВУК: ВЫКЛ" if settings.muted else "ЗВУК: ВКЛ"


func _on_pause_menu() -> void:
	game.return_to_menu()


func _on_victory_restart() -> void:
	victory_overlay.visible = false
	game.start_game(game.selected_hero_id)


func _on_ability_pressed(slot: int) -> void:
	if game.state == "playing" and not game.paused and not game.hero.is_empty():
		game.cast_ability(slot)


func _on_plus_pressed(slot: int) -> void:
	if game.state == "playing" and not game.paused and not game.hero.is_empty():
		game.learn_ability(slot)


# ------------------------------------------------------------ управление оверлеями
func show_menu() -> void:
	menu_overlay.visible = true
	if game != null and game.audio != null:
		game.audio.start_music()
	_show_menu_page("main")
	hud.visible = false
	pause_overlay.visible = false
	victory_overlay.visible = false
	refresh_menu()


func mouse_over_ui() -> bool:
	if get_viewport() == null:
		return false
	return get_viewport().gui_get_hovered_control() != null


func shop_open() -> bool:
	return shop_panel.visible


func toggle_shop() -> void:
	if game.state != "playing" or game.paused:
		return
	if game.loc != "hideout":
		add_toast("Лавка работает только в Hideout!", "bad", 1400)
		return
	shop_panel.visible = not shop_panel.visible
	shop_open_flag = shop_panel.visible


func close_shop() -> void:
	shop_panel.visible = false
	shop_open_flag = false


func on_pause_changed(paused: bool) -> void:
	pause_overlay.visible = paused
	if paused:
		_hover_ability = -1
		ability_tip.visible = false


func on_return_to_menu() -> void:
	pause_overlay.visible = false
	victory_overlay.visible = false
	death_overlay.visible = false
	_hover_ability = -1
	ability_tip.visible = false
	close_shop()
	hud.visible = false
	menu_overlay.visible = true
	_show_menu_page("main")
	clear_toasts()
	refresh_menu()


func on_game_start() -> void:
	menu_overlay.visible = false
	if game != null and game.audio != null:
		game.audio.stop_music()
	victory_overlay.visible = false
	pause_overlay.visible = false
	death_overlay.visible = false
	_hover_ability = -1
	ability_tip.visible = false
	hud.visible = true
	clear_toasts()
	_last = {}
	var def: Dictionary = game.hero.def
	avatar_label.text = def.avatar
	avatar_panel.add_theme_stylebox_override("panel", _sb(Color(def.color).darkened(0.25), Color("#c9a55e"), 2, 9, 0.0))
	avatar_label.visible = false
	avatar_tex.visible = true
	avatar_tex.texture = HERO_TEX.get(def.id, null)
	hero_name.text = def.name
	on_enter_hideout()


func on_enter_hideout() -> void:
	close_shop()
	shop_panel.visible = false
	shop_btn.visible = true
	ready_btn.visible = true
	# сразу открываем лавку в Hideout (как в веб-версии)
	open_shop_auto()


func open_shop_auto() -> void:
	shop_panel.visible = true
	shop_open_flag = true


func on_enter_arena() -> void:
	close_shop()
	shop_btn.visible = false
	ready_btn.visible = false


func show_victory() -> void:
	close_shop()
	var h: Dictionary = game.hero
	var rows := [
		["Волн пройдено", "%d / %d" % [game.wave, D.TOTAL_WAVES]],
		["Время", _fmt_time(game.elapsed)],
		["Уровень героя", str(h.level)],
		["Убито врагов", str(game.total_kills)],
		["Смертей", str(h.deaths)],
		["Золота на руках", str(h.gold)],
	]
	var s := ""
	for r in rows:
		s += "%s:  %s\n" % [r[0], r[1]]
	victory_stats.text = s
	victory_overlay.visible = true


# ------------------------------------------------------------ тосты
func add_toast(text: String, cls: String = "", ms: int = 3200) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsize := 14
	var col := Color("#fff3d6")
	var border := Color(0.75, 0.61, 0.35, 0.45)
	match cls:
		"big":
			fsize = 20; col = C_GOLD
		"boss":
			fsize = 20; col = Color("#ff9277"); border = Color(0.9, 0.35, 0.24, 0.65)
		"good":
			col = Color("#9ff0a4")
		"bad":
			col = Color("#ffb0a0")
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.add_theme_stylebox_override("normal", _sb(Color(0.06, 0.05, 0.035, 0.8), border, 1, 14, 14.0))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(640, 0)
	l.size = Vector2(640, 0)
	toasts_box.add_child(l)
	toasts.append({"node": l, "until": Time.get_ticks_msec() + ms})
	while toasts.size() > 4:
		var old = toasts.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()


func clear_toasts() -> void:
	for t in toasts:
		if is_instance_valid(t.node):
			t.node.queue_free()
	toasts.clear()


# ------------------------------------------------------------ обновление каждый кадр
func refresh() -> void:
	if game.state == "menu":
		return
	# тосты
	var now_ms := Time.get_ticks_msec()
	while not toasts.is_empty() and now_ms > toasts[0].until:
		var t = toasts.pop_front()
		if is_instance_valid(t.node):
			t.node.queue_free()
	for t in toasts:
		var left: float = float(t.until - now_ms) / 1000.0
		if is_instance_valid(t.node):
			t.node.modulate.a = clampf(left / 0.5, 0.0, 1.0)

	if game.state == "playing" or game.state == "victory":
		var h: Dictionary = game.hero
		if h.is_empty():
			return
		var s: Dictionary = h.stats
		# --- герой ---
		hp_bar.value = clampf(h.hp / h.max_hp, 0.0, 1.0)
		hp_text.text = "%d / %d" % [int(ceil(h.hp)), int(round(h.max_hp))]
		mp_bar.value = clampf(h.mp / h.max_mp, 0.0, 1.0)
		mp_text.text = "%d / %d" % [int(floor(h.mp)), int(round(h.max_mp))]
		xp_bar.value = clampf(h.xp / h.xp_next, 0.0, 1.0)
		var lvl_txt := "Уровень %d" % h.level
		if h.deaths > 0:
			lvl_txt += "  ·  смертей: %d" % h.deaths
		if h.skill_points > 0:
			lvl_txt += "  ·  Очки умений: %d" % h.skill_points
		if _last.get("lvl") != lvl_txt:
			_last["lvl"] = lvl_txt
			hero_level.text = lvl_txt
			hero_level.add_theme_color_override("font_color", C_GOLD if h.skill_points > 0 else C_MUTED)
		var st := "Урон %d   Броня %.1f" % [int(round(s.dmg)), s.armor]
		if s.lifesteal > 0.0:
			st += "   Вампиризм %d%%" % int(round(s.lifesteal * 100.0))
		if h.buffs.warcry > 0.0:
			st += "   Клич %dс" % int(ceil(h.buffs.warcry))
		if h.buffs.fury > 0.0:
			st += "   Ярость %dс" % int(ceil(h.buffs.fury))
		if h.buffs.arc_speed > 0.0:
			st += "   Ускорение %dс" % int(ceil(h.buffs.arc_speed))
		if _last.get("stats") != st:
			_last["stats"] = st
			stats_label.text = st

		# --- ресурсы ---
		var gold_txt := "Золото: %d" % h.gold
		if _last.get("gold") != gold_txt:
			_last["gold"] = gold_txt
			gold_label.text = gold_txt
		var kills_txt := "Убито: %d" % h.kills
		if _last.get("kills") != kills_txt:
			_last["kills"] = kills_txt
			kills_label.text = kills_txt
		var time_txt := "Время: %s" % _fmt_time(game.elapsed)
		if _last.get("time") != time_txt:
			_last["time"] = time_txt
			time_label.text = time_txt

		# --- волна / Hideout ---
		var w_title := ""
		var sub := ""
		if game.loc == "hideout":
			w_title = "ХИДОУТ" if game.wave == 0 else "ХИДОУТ — ВОЛНА %d / %d" % [game.wave + 1, D.TOTAL_WAVES]
			if game.next_wave_timer >= 0.0:
				sub = "Следующая волна через %.1f с · Пробел — в бой досрочно" % max(0.0, game.next_wave_timer)
			else:
				sub = "Передышка: закупись в лавке и жми «В бой»"
		else:
			w_title = "ВОЛНА %d / %d%s" % [game.wave, D.TOTAL_WAVES, " · БОСС" if game.loc == "boss" else ""]
			if game.state == "victory":
				sub = "Арена покорена!"
			elif game.boss_clear_timer > 0.0:
				sub = "Босс повержен! Возвращение в Hideout..."
			else:
				sub = "Осталось врагов: %d" % ((game.wave_spawns.size() - game.spawn_idx) + game.creeps.size())
		if _last.get("wtitle") != w_title:
			_last["wtitle"] = w_title
			wave_title.text = w_title
		if _last.get("wsub") != sub:
			_last["wsub"] = sub
			wave_sub.text = sub
		var show_ready: bool = game.loc == "hideout"
		if ready_btn.visible != show_ready:
			ready_btn.visible = show_ready

		# --- босс ---
		var has_boss: bool = game.boss != null and not game.boss.dead and game.loc != "hideout"
		if boss_panel.visible != has_boss:
			boss_panel.visible = has_boss
		if has_boss:
			var bname := "%s — %s" % [game.boss.name, "ЯРОСТЬ" if game.boss.enraged else "БОСС"]
			if _last.get("bname") != bname:
				_last["bname"] = bname
				boss_name.text = bname
			boss_bar.value = clampf(game.boss.hp / game.boss.max_hp, 0.0, 1.0)
			boss_text.text = "%d / %d" % [int(max(0.0, game.boss.hp)), int(game.boss.max_hp)]

		# --- способности (слоты рисуют себя сами: AbilitySlot + CdOverlay) ---
		for i in range(4):
			var learnable: bool = game.can_learn(i)
			var plus: Button = ability_plus[i]
			if plus.visible != learnable:
				plus.visible = learnable
			ability_btns[i].queue_redraw()
			cd_overlays[i].queue_redraw()
		_update_ability_tip()
		var pot_txt := "F\nЗелье\nx%d" % h.potions
		if potion_btn.text != pot_txt:
			potion_btn.text = pot_txt

		# --- смерть ---
		var dead_show: bool = h.dead
		if death_overlay.visible != dead_show:
			death_overlay.visible = dead_show
		if dead_show:
			death_sub.text = "Возрождение через %.1f с" % max(0.0, h.respawn)

		# --- инвентарь: 6 слотов ---
		var inv: Array = h.inventory
		for i in range(D.INVENTORY_SLOTS):
			var sl: Button = inv_slots[i]
			if i < inv.size():
				var iid: String = inv[i]
				var iitem: Dictionary = game.item_def(iid)
				if sl.icon == null or sl.icon.resource_path != iitem.icon:
					sl.icon = _tex(iitem.icon)
				sl.text = ""
				var tip: String = "%s · %s\nПродажа: %d золота (70%%) — ПКМ" % [iitem.name, iitem.desc, game.sell_price(iid)]
				if sl.tooltip_text != tip:
					sl.tooltip_text = tip
			else:
				if sl.icon != null:
					sl.icon = null
				if sl.tooltip_text != "Пустой слот":
					sl.tooltip_text = "Пустой слот"

		# --- лавка ---
		for i in range(D.GEAR.size()):
			var g: Dictionary = D.GEAR[i]
			var btn2: Button = shop_buttons[i]
			var plbl: Label = shop_price_labels[i]
			var n: int = game.gear_count(g.id)
			var name_txt: String = " " + g.name
			if btn2.text != name_txt:
				btn2.text = name_txt
			var price_txt: String = "%d з." % int(g.price)
			if g.id == "potion":
				price_txt += " [%d/5]" % n
			elif n > 0:
				price_txt += "  x%d" % n
			if plbl.text != price_txt:
				plbl.text = price_txt
			var dis: bool = h.gold < g.price or h.dead or game.loc != "hideout"
			if g.id == "potion" and n >= g.stack:
				dis = true
			if g.id != "potion" and inv.size() >= D.INVENTORY_SLOTS:
				dis = true
			if btn2.disabled != dis:
				btn2.disabled = dis
			var pcol: Color = Color("#7d7462") if dis else C_GOLD
			if _last.get("shopcol%d" % i) != pcol:
				_last["shopcol%d" % i] = pcol
				plbl.add_theme_color_override("font_color", pcol)

		# --- миникарта ---
		minimap.queue_redraw()


func _on_ability_hover(slot: int, entered: bool) -> void:
	if entered:
		_hover_ability = slot
	elif _hover_ability == slot:
		# не прячем подсказку, если курсор перешёл на кнопку «+» того же слота
		if not ability_plus[slot].is_hovered() and not ability_btns[slot].is_hovered():
			_hover_ability = -1
	var slot_ctl = ability_btns[slot]
	if slot_ctl is AbilitySlot:
		slot_ctl.hovered = (_hover_ability == slot) or slot_ctl.is_hovered()
		slot_ctl.queue_redraw()


func _update_ability_tip() -> void:
	# всплывашка способности: показывается НАД наведённой кнопкой (не у курсора),
	# поэтому не закрывает соседние умения
	var slot: int = _hover_ability
	if slot < 0 or game.state != "playing" or game.paused or not hud.visible or death_overlay.visible or menu_overlay.visible or victory_overlay.visible or game.hero.is_empty():
		if ability_tip.visible:
			ability_tip.visible = false
		return
	var h: Dictionary = game.hero
	var meta: Dictionary = D.ABILITIES[h.def.abilities[slot]]
	var rank: int = h.ability_levels[slot]
	var max_rank: int = D.ability_max_rank(meta)
	if rank == 0:
		tip_title.text = "%s  ·  не изучено" % meta.name
	else:
		tip_title.text = "%s  ·  ранг %d / %d" % [meta.name, rank, max_rank]
	var stats: String = "Мана %d · КД %d с" % [int(meta.cost), int(meta.cd)]
	var extra: String = game.ability_stats_text(slot)
	if extra != "":
		stats += " · " + extra
	tip_stats.text = stats
	tip_desc.text = meta.desc
	tip_next.text = game.ability_next_text(slot)
	var r: Rect2 = ability_btns[slot].get_global_rect()
	var w := 440.0
	var x: float = clampf(r.position.x + r.size.x * 0.5 - w * 0.5, 10.0, D.VIEW_W - w - 10.0)
	ability_tip.position = Vector2(x, r.position.y - ability_tip.size.y - 10.0)
	ability_tip.visible = true


func loc_shop_changed() -> bool:
	return false


# ============================================================ миникарта
class MinimapControl extends Control:
	const D := preload("res://scripts/data.gd")
	var game

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _map(kind: String) -> Dictionary:
		var b: Dictionary = game.bounds()
		var cw: float = size.x
		var ch: float = size.y
		var k: float = min(cw / b.w, ch / b.h)
		return {"k": k, "ox": (cw - b.w * k) * 0.5, "oy": (ch - b.h * k) * 0.5, "b": b}

	func _draw() -> void:
		if game == null or game.state == "menu":
			return
		var m := _map("all")
		var k: float = m.k
		var ox: float = m.ox
		var oy: float = m.oy
		var b: Dictionary = m.b
		var cw: float = size.x
		var ch: float = size.y
		draw_rect(Rect2(0, 0, cw, ch), Color("#0b0907"))
		var inner := Rect2(ox + b.wall * k, oy + b.wall * k, (b.w - 2.0 * b.wall) * k, (b.h - 2.0 * b.wall) * k)
		var fcol := Color("#3a3128")
		if game.loc == "boss":
			fcol = Color("#33261f")
		elif game.loc == "hideout":
			fcol = Color("#4a3726")
		draw_rect(inner, fcol)
		# стены
		draw_rect(Rect2(ox + b.wall * 0.5 * k, oy + b.wall * 0.5 * k, (b.w - b.wall) * k, (b.h - b.wall) * k), Color("#17120e"), false, max(2.0, b.wall * k))
		var c0 := Vector2(ox + b.w * 0.5 * k, oy + b.h * 0.5 * k)
		if game.loc == "arena":
			var active: int = D.active_gate_count(min(D.TOTAL_WAVES, game.wave + 1))
			for i in range(D.GATES.size()):
				var g: Dictionary = D.GATES[i]
				var col := Color("#ff8a3c") if i < active else Color(0.63, 0.47, 0.35, 0.35)
				if g.dir == PI / 2.0:
					draw_rect(Rect2(ox + (g.x - g.spread) * k, oy + b.wall * k - 2.0, g.spread * 2.0 * k, 4.0), col)
				else:
					draw_rect(Rect2(ox + b.wall * k - 2.0, oy + (g.y - g.spread) * k, 4.0, g.spread * 2.0 * k), col)
			draw_arc(c0, 90.0 * k, 0.0, TAU, 24, Color(0.78, 0.67, 0.43, 0.4), 1.0, true)
			for br in game.barrels:
				if not br.dead:
					draw_rect(Rect2(ox + br.x * k - 1.0, oy + br.y * k - 1.0, 2.4, 2.4), Color("#b98544"))
		elif game.loc == "boss":
			var col2 := Color("#b23a2a")
			if game.boss != null:
				col2 = Color(game.boss.color)
			draw_arc(c0, 430.0 * k, 0.0, TAU, 40, Color(col2.r, col2.g, col2.b, 0.7), 1.5, true)
		else:
			for p in [[700.0, 232.0, Color("#ff9a3c"), 4.0], [1050.0, 250.0, Color("#ffd86b"), 3.0], [700.0, 692.0, Color("#ffb066"), 4.0]]:
				draw_circle(Vector2(ox + p[0] * k, oy + p[1] * k), p[3], p[2])
			draw_circle(Vector2(ox + 1050.0 * k, oy + 250.0 * k), 3.0, Color("#ffd86b"))
		if game.loc != "hideout":
			for c in game.creeps:
				if c.dead:
					continue
				var r: float = 5.0 if c.is_boss else 2.4
				draw_circle(Vector2(ox + c.x * k, oy + c.y * k), r, Color("#ffd86b") if c.is_boss else Color("#ff5a44"))
				if c.is_boss:
					draw_arc(Vector2(ox + c.x * k, oy + c.y * k), r + 2.5, 0.0, TAU, 16, Color("#ff3a20"), 1.5, true)
		if not game.hero.is_empty() and not game.hero.dead:
			var hp := Vector2(ox + game.hero.x * k, oy + game.hero.y * k)
			draw_circle(hp, 3.4, Color("#8ff09a"))
			draw_arc(hp, 3.4, 0.0, TAU, 16, Color("#ffffff"), 1.2, true)
		# прямоугольник камеры
		var cam_pos: Vector2 = game.cam_pos
		var cw2: float = game.cam_w
		var ch2: float = game.cam_h
		draw_rect(Rect2(ox + (cam_pos.x - cw2 * 0.5) * k, oy + (cam_pos.y - ch2 * 0.5) * k, cw2 * k, ch2 * k), Color(1, 1, 1, 0.85), false, 1.4)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if game.state != "playing":
				return
			var m := _map("all")
			var wx: float = (event.position.x - m.ox) / m.k
			var wy: float = (event.position.y - m.oy) / m.k
			game.focus_cam(Vector2(wx, wy))


# ============================================================ оверлей кулдауна способности
class CdOverlay extends Control:
	const D := preload("res://scripts/data.gd")
	var game
	var slot := 0

	func _draw() -> void:
		if game == null or game.hero.is_empty():
			return
		var cd: float = game.hero.cooldowns[slot]
		if cd <= 0.02:
			return
		var meta: Dictionary = D.ABILITIES[game.hero.def.abilities[slot]]
		var total: float = max(0.1, meta.cd)
		var frac: float = clampf(cd / total, 0.0, 1.0)
		# затемнение кнопки
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.02, 0.02, 0.02, 0.70)
		sb.set_corner_radius_all(8)
		draw_style_box(sb, Rect2(1, 1, 66, 66))
		var c := Vector2(34, 34)
		# радиальный таймер: золотая дуга оставшегося времени (по часовой от 12 часов)
		draw_arc(c, 27.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, Color("#ffd86b"), 5.0, true)
		draw_arc(c, 27.0, -PI / 2.0, -PI / 2.0 + TAU, 48, Color(1.0, 0.85, 0.45, 0.22), 5.0, true)
		# обратный отсчёт крупно по центру
		var txt: String = str(int(ceil(cd))) if cd >= 3.0 else ("%.1f" % cd)
		var fs: int = 24 if txt.length() <= 2 else 19
		var font: Font = ThemeDB.fallback_font
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(c.x - w * 0.5 + 1.0, c.y + fs * 0.35 + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(c.x - w * 0.5, c.y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#ffffff"))


# ============================================================ слот способности (иконка + клавиша + мана + ранг)
class AbilitySlot extends Control:
	const D := preload("res://scripts/data.gd")
	const TEX := {
		"war_q": preload("res://icons/ab_war_q.svg"),
		"war_w": preload("res://icons/ab_war_w.svg"),
		"war_e": preload("res://icons/ab_war_e.svg"),
		"war_r": preload("res://icons/ab_war_r.svg"),
		"arc_q": preload("res://icons/ab_arc_q.svg"),
		"arc_w": preload("res://icons/ab_arc_w.svg"),
		"arc_e": preload("res://icons/ab_arc_e.svg"),
		"arc_r": preload("res://icons/ab_arc_r.svg"),
		"mag_q": preload("res://icons/ab_mag_q.svg"),
		"mag_w": preload("res://icons/ab_mag_w.svg"),
		"mag_e": preload("res://icons/ab_mag_e.svg"),
		"mag_r": preload("res://icons/ab_mag_r.svg"),
	}
	var game
	var slot := 0
	var hovered := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if game != null and game.state == "playing" and not game.paused and not game.hero.is_empty():
				game.cast_ability(slot)

	func _draw() -> void:
		if game == null or game.hero.is_empty():
			return
		var h: Dictionary = game.hero
		var id: String = h.def.abilities[slot]
		var meta: Dictionary = D.ABILITIES[id]
		var lv: int = h.ability_levels[slot]
		var unlearned: bool = lv <= 0
		var no_mana: bool = lv > 0 and h.mp < meta.cost
		var buff_on: bool = lv > 0 and ((h.def.id == "warrior" and slot == 1 and h.buffs.warcry > 0.0) or (h.def.id == "warrior" and slot == 3 and h.buffs.fury > 0.0) or (h.def.id == "archer" and slot == 2 and h.buffs.arc_speed > 0.0))
		var sb := StyleBoxFlat.new()
		var bg: Color = Color("#2a2016") if not unlearned else Color("#1f1a14")
		if meta.get("ult", false) and not unlearned:
			bg = Color("#36230f")
		if hovered:
			bg = bg.lightened(0.14)
		sb.bg_color = bg
		var border: Color = Color("#8a7044")
		if unlearned:
			border = Color("#4f4433")
		if no_mana:
			border = Color("#40506a")
		if buff_on:
			border = Color("#7fe08a")
		if hovered:
			border = Color("#e6c070")
		sb.border_color = border
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(9)
		draw_style_box(sb, Rect2(0, 0, 68, 68))
		# иконка способности
		var tex: Texture2D = TEX.get(id, null)
		if tex != null:
			var mod := Color.WHITE
			if unlearned:
				mod = Color(0.55, 0.5, 0.45, 0.5)
			elif no_mana:
				mod = Color(0.72, 0.78, 0.95, 0.9)
			draw_texture_rect(tex, Rect2(17, 15, 36, 36), false, mod)
		var font: Font = ThemeDB.fallback_font
		# клавиша
		draw_string(font, Vector2(6, 16), "QWER"[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd86b"))
		# стоимость маны (справа снизу)
		var cost_txt: String = str(int(meta.cost))
		var cw: float = font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, Vector2(62.0 - cw, 63), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ff8b7a") if no_mana else Color("#8fc0ff"))
		# ранг или замок (слева снизу)
		if lv > 0:
			draw_string(font, Vector2(6, 63), "р.%d" % lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ffe08a"))
		else:
			var need: int = D.ability_rank_req(meta, 1)
			var txt: String = ("%d ур." % need) if h.level < need else "не из."
			draw_string(font, Vector2(6, 63), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#c0b499"))
