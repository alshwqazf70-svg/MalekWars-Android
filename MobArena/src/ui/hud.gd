extends Control
## In-battle HUD: health bars, army counter, boss bar, champion / ultimate
## buttons, pause button and the first-level hint.

signal pause_requested

const UIKit := preload("res://src/ui/ui_kit.gd")
const TouchButton := preload("res://src/ui/touch_button.gd")

var battle
var _army: Label
var _title: Label
var _enemy_bar: ProgressBar
var _enemy_text: Label
var _base_bar: ProgressBar
var _base_text: Label
var _boss_box: Control
var _boss_bar: ProgressBar
var _champion: TouchButton
var _ultimate: TouchButton
var _hint: Label
var _flash: ColorRect
var _sand: ColorRect
var _enemy_max := 1.0
var _last_army := -1
var _last_hp := -1.0

func setup(p_battle) -> void:
	battle = p_battle
	var sim = battle.sim
	UIKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sand = _overlay(Color(0.95, 0.7, 0.35, 0.0))
	_flash = _overlay(Color(1.0, 0.15, 0.1, 0.0))

	var top := UIKit.vbox(8)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 36
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var row := UIKit.hbox()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(row)
	var pause := TouchButton.new()
	pause.custom_minimum_size = Vector2(84, 84)
	pause.color = UIKit.CARD
	pause.charge = 0.0
	pause.glyph = "II"
	pause.tapped.connect(func(): pause_requested.emit())
	row.add_child(pause)
	var mid := UIKit.vbox(4)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mid)
	_title = UIKit.label(Loc.tf("level", int(battle.level["id"])), 30)
	mid.add_child(_title)
	_enemy_bar = UIKit.progress(1, 1, UIKit.RED, 26)
	mid.add_child(_enemy_bar)
	_enemy_text = UIKit.label("", 24)
	mid.add_child(_enemy_text)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(84, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_boss_box = UIKit.vbox(2)
	_boss_box.add_child(UIKit.label(Loc.t("boss"), 28, UIKit.GOLD))
	_boss_bar = UIKit.progress(1, 1, UIKit.PURPLE, 24)
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = sim.boss_index >= 0
	top.add_child(_boss_box)
	_army = UIKit.label("0", 44, Color(0.6, 0.9, 1.0))
	top.add_child(_army)
	for t in sim.towers:
		_enemy_max += t["max_hp"]
	_enemy_max = maxf(1.0, _enemy_max - 1.0)
	_enemy_bar.max_value = _enemy_max

	var bottom := UIKit.vbox(2)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 190
	bottom.offset_right = -190
	bottom.offset_top = -110
	bottom.offset_bottom = -30
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_base_text = UIKit.label("", 26)
	bottom.add_child(_base_text)
	_base_bar = UIKit.progress(sim.player_hp, sim.player_max_hp, UIKit.BLUE, 30)
	bottom.add_child(_base_bar)

	_champion = _skill(Control.PRESET_BOTTOM_RIGHT, UIKit.BLUE, Loc.t(str(sim.loadout["champion"])), Loc.t("champion"))
	_champion.tapped.connect(func(): battle.release_champion())
	_ultimate = _skill(Control.PRESET_BOTTOM_LEFT, UIKit.PURPLE, Loc.t("ult_" + str(sim.loadout["ultimate"])), Loc.t("ultimate"))
	_ultimate.tapped.connect(func(): battle.use_ultimate())

	var hint_key := "hint_ar" if Loc.lang == "ar" else "hint_en"
	_hint = UIKit.label(str(battle.level.get(hint_key, "")), 34, UIKit.GOLD)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.offset_left = -320
	_hint.offset_right = 320
	_hint.offset_top = 150
	_hint.offset_bottom = 300
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)

func _overlay(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.full(r)
	add_child(r)
	return r

func _skill(preset: int, color: Color, glyph: String, caption: String) -> TouchButton:
	var b := TouchButton.new()
	b.color = color
	b.glyph = glyph
	b.caption = caption
	b.set_anchors_preset(preset)
	var right := preset == Control.PRESET_BOTTOM_RIGHT
	b.offset_left = -184 if right else 14
	b.offset_right = -14 if right else 184
	b.offset_top = -200
	b.offset_bottom = -30
	add_child(b)
	return b

func flash_damage() -> void:
	_flash.color.a = 0.28

func _process(delta: float) -> void:
	if battle == null:
		return
	var sim = battle.sim
	var army: int = sim.store.logical[0]
	if army != _last_army:
		_last_army = army
		_army.text = "%s %d" % [Loc.t("army"), army]
	var enemy := 0.0
	for t in sim.towers:
		enemy += t["hp"]
	_enemy_bar.value = enemy
	if sim.mode == "bonus":
		var left := int(ceil(float(sim.level.get("duration", 30.0)) - sim.time))
		_enemy_text.text = "%s  •  %s" % [Loc.tf("time_left", maxi(0, left)), Loc.tf("score", sim.bonus_score)]
		_enemy_bar.visible = false
	else:
		_enemy_text.text = str(int(ceil(enemy)))
	if _last_hp >= 0.0 and sim.player_hp < _last_hp:
		flash_damage()
	_last_hp = sim.player_hp
	_base_bar.value = sim.player_hp
	_base_text.text = "%s %d" % [Loc.t("base"), int(ceil(sim.player_hp))]
	if sim.boss_index >= 0:
		_boss_bar.value = sim.store.hp[sim.boss_index] / battle.boss_max_hp if sim.boss_alive() else 0.0
		_boss_bar.max_value = 1.0
	_champion.set_charge(float(sim.champion_charge) / sim.champion_cost())
	_ultimate.set_charge(float(sim.ult_charge) / sim.ult_cost())
	_flash.color.a = maxf(0.0, _flash.color.a - delta)
	_sand.color.a = move_toward(_sand.color.a, 0.22 if sim.time < sim.stun_until else 0.0, delta)
	if sim.stats["fired"] > 8:
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, delta * 1.5)
