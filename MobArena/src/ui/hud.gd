extends Control
## In-battle HUD: health bars, army counter, boss bar, champion / ultimate
## buttons, pause button and the first-level hint.

signal pause_requested

const UIKit := preload("res://src/ui/ui_kit.gd")
const TouchButton := preload("res://src/ui/touch_button.gd")
const BattleSim := preload("res://src/gameplay/battle_sim.gd")

var battle
var _army: Label
var _title: Label
var _enemy_bar: ProgressBar
var _enemy_text: Label
var _base_bar: ProgressBar
var _base_text: Label
var _boss_box: Control
var _boss_bar: ProgressBar
var _boss_label: Label
var _boss_shown := -1
var _hold_shown := -1
var _champion: TouchButton
var _ultimate: TouchButton
var _hint: Label
var _flash: ColorRect
var _sand: ColorRect
var _fever_bar: ProgressBar
var _banner: Label
var _banner_t := 0.0
var _enemy_max := 1.0
var _last_army := -1
var _last_hp := -1.0
var _danger: TextureRect
var _danger_a := 0.0

func setup(p_battle) -> void:
	battle = p_battle
	var sim = battle.sim
	UIKit.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sand = _overlay(Color(0.95, 0.7, 0.35, 0.0))
	_flash = _overlay(Color(1.0, 0.15, 0.1, 0.0))
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.55, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.05, 0.02, 0.0), Color(1.0, 0.05, 0.02, 0.65)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.02, 0.86)
	_danger = TextureRect.new()
	_danger.texture = tex
	_danger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger.modulate.a = 0.0
	UIKit.full(_danger)
	add_child(_danger)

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
	var endless: bool = sim.mode == "endless"
	_title = UIKit.label(Loc.t("endless") if endless else (Loc.t("raid_of") % battle.level["rival"]
		if battle.level.has("raid") else Loc.tf("level", int(battle.level["id"]))), 30)
	mid.add_child(_title)
	var stage_key := "stage_ar" if Loc.lang == "ar" else "stage_en"
	if battle.level.has(stage_key):
		_title.text = "%s  •  %s" % [_title.text, battle.level[stage_key]]
	if sim.mode == "ladder":
		_title.add_theme_font_size_override("font_size", 26)
	_enemy_bar = UIKit.progress(1, 1, UIKit.RED, 26)
	mid.add_child(_enemy_bar)
	_enemy_text = UIKit.label("", 24)
	mid.add_child(_enemy_text)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(84, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_boss_box = UIKit.vbox(2)
	_boss_box.custom_minimum_size = Vector2(420, 0)
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_label = UIKit.label(Loc.t("boss"), 32, UIKit.GOLD)
	_boss_label.add_theme_constant_override("outline_size", 12)
	_boss_box.add_child(_boss_label)
	_boss_bar = UIKit.progress(1, 1, UIKit.RED, 28)
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = sim.boss_index >= 0 or sim.mode == "ladder"
	top.add_child(_boss_box)
	for t in sim.towers:
		_enemy_max += t["max_hp"]
	_enemy_max = maxf(1.0, _enemy_max - 1.0)
	_enemy_bar.max_value = _enemy_max

	var bottom := UIKit.vbox(2)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 190
	bottom.offset_right = -190
	bottom.offset_top = -240
	bottom.offset_bottom = -30
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_army = UIKit.label("0", 34, Color(0.6, 0.9, 1.0))
	bottom.add_child(_army)
	_fever_bar = UIKit.progress(0, BattleSim.FEVER_COST, Color(1.0, 0.6, 0.1), 14)
	bottom.add_child(_fever_bar)
	_base_text = UIKit.label("", 26)
	bottom.add_child(_base_text)
	_base_bar = UIKit.progress(sim.player_hp, sim.player_max_hp, UIKit.BLUE, 30)
	bottom.add_child(_base_bar)

	_champion = _skill(Control.PRESET_BOTTOM_RIGHT, UIKit.BLUE, Loc.t(str(sim.loadout["champion"])), Loc.t("champion"))
	_champion.tapped.connect(func(): battle.release_champion())
	_ultimate = _skill(Control.PRESET_BOTTOM_LEFT, UIKit.PURPLE, Loc.t("ult_" + str(sim.loadout["ultimate"])), Loc.t("ultimate"))
	_ultimate.tapped.connect(func(): battle.use_ultimate())

	_banner = UIKit.label("", 60, UIKit.GOLD)
	_banner.add_theme_constant_override("outline_size", 16)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_top = 344 # clear of the boss health bar
	_banner.offset_bottom = 428
	_banner.modulate.a = 0.0
	add_child(_banner)
	battle.announce.connect(show_banner)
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
	if battle.sim.mode == "ladder":
		# Up by the far end, clear of the block, the gate and the squad.
		_hint.offset_top = -460
		_hint.offset_bottom = -320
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

func show_banner(text: String, color: Color) -> void:
	_banner.text = text
	# Long warnings shrink to stay inside the screen.
	_banner.add_theme_font_size_override("font_size", 52 if text.length() < 16 else 40)
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * 1.5
	_banner.create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner.add_theme_color_override("font_color", color)
	_banner_t = 1.5

func flash_damage() -> void:
	_flash.color.a = 0.28

func _process(delta: float) -> void:
	if battle == null:
		return
	var sim = battle.sim
	var ladder: bool = sim.mode == "ladder"
	var army: int = sim.squad if ladder else sim.store.logical[0]
	if army != _last_army:
		_last_army = army
		_army.text = "%s %d" % [Loc.t("squad" if ladder else "army"), army]
	var enemy := 0.0
	for t in sim.towers:
		enemy += t["hp"]
	_enemy_bar.value = enemy
	if ladder:
		_enemy_bar.max_value = sim.boss_max
		_enemy_bar.value = sim.boss_hp
		_enemy_bar.visible = false
		_enemy_text.visible = false
		_boss_bar.max_value = 1.0
		_boss_bar.value = clampf(sim.boss_hp / sim.boss_max, 0.0, 1.0)
		var tyrant := int(ceil(maxf(0.0, sim.boss_hp)))
		if tyrant != _boss_shown:
			_boss_shown = tyrant
			_boss_label.text = "%s  •  %d" % [Loc.t("name_" + sim.boss_name), tyrant]
		enemy = sim.boss_hp
		_fever_bar.visible = false
		# Red edges while the tide or the colossus is at the gates.
		var danger: bool = sim.horde_front() < 3.4 or (sim.boss_alive() and sim.boss_z < 6.5)
		_danger_a = move_toward(_danger_a, 1.0 if danger and sim.result == "" else 0.0, delta * 3.0)
		_danger.modulate.a = _danger_a * (0.75 + 0.25 * sin(sim.time * 9.0))
	var fever: bool = sim.fever_active()
	_fever_bar.value = (sim.fever_until - sim.time) / BattleSim.FEVER_TIME * BattleSim.FEVER_COST if fever else float(sim.fever_meter)
	if battle.level.has("survive"):
		var hold := int(ceil(battle.sim.survive_left()))
		if hold != _hold_shown:
			_hold_shown = hold
			_title.text = Loc.t("survive") % hold
			_title.add_theme_color_override("font_color", UIKit.GOLD)
	_banner_t = maxf(0.0, _banner_t - delta)
	_banner.modulate.a = minf(1.0, _banner_t * 2.0)
	if sim.mode == "endless":
		_enemy_text.text = "%s  •  %s" % [Loc.tf("wave", sim.endless_wave), Loc.tf("kills", sim.stats["kills"])]
		_enemy_bar.visible = false
	elif sim.mode == "bonus":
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
		_boss_box.visible = sim.boss_alive()
		var left := int(ceil(sim.store.hp[sim.boss_index])) if sim.boss_alive() else 0
		_boss_bar.modulate = Color(1.6, 1.4, 0.5) if sim.time < sim.boss_exposed_until else Color.WHITE
		if sim.boss_alive() and sim.boss_shielded():
			left = -left
		if left != _boss_shown: # text is only rebuilt when the number changes
			_boss_shown = left
			_boss_label.text = Loc.t("shielded") if left < 0 else "%s %d/3  •  %d" % [Loc.t("boss"), sim.boss_phase, left]
	_champion.set_charge(float(sim.champion_charge) / sim.champion_cost())
	_ultimate.set_charge(float(sim.ult_charge) / sim.ult_cost())
	_flash.color.a = maxf(0.0, _flash.color.a - delta)
	_sand.color.a = move_toward(_sand.color.a, 0.22 if sim.time < sim.stun_until else 0.0, delta)
	if sim.stats["fired"] > 8 and (not ladder or sim.time > 7.0):
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, delta * 1.5)
