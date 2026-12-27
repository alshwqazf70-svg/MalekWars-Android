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
var _boss_phase: HBoxContainer
var _boss_pips: Array = []
var _boss_phase_shown := -1
var _boss_shown := -1
## Golden chip under the army counter while the loot window is open.
var _loot: Label
var _hold_shown := -1
var _champion: TouchButton
var _ultimate: TouchButton
var _hint: Label
var _flash: ColorRect
var _sand: ColorRect
var _fever_bar: ProgressBar
var _banner: Label
var _fork: Label
var _banner_t := 0.0
var _queue: Array = []
var _band_y := -1.0
var _boss_name_shown := ""
var _top: Control
var _enemy_max := 1.0
var _last_army := -1
var _last_hp := -1.0
var _perf: Label
var _frame_ms: Array = []
var _perf_t := 0.0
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

	_top = UIKit.vbox(8)
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top.offset_left = 24
	_top.offset_right = -24
	_top.offset_top = 36
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	# The base's health is always in the same place: a full-width bar on the
	# very top edge, so the eye never hunts for it.
	var hp_row := UIKit.hbox(10)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base_text = UIKit.label("", 20)
	_base_text.custom_minimum_size = Vector2(190, 0)
	hp_row.add_child(_base_text)
	_base_bar = UIKit.progress(sim.player_hp, sim.player_max_hp, UIKit.BLUE, 22)
	_base_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(_base_bar)
	_top.add_child(hp_row)
	# The boss plate, directly under the base bar: the creature's name and
	# phase pips share a line of their own, its health bar sits below with
	# a gap, so name, bar and warnings never collide.
	_boss_box = UIKit.vbox(6)
	_boss_box.custom_minimum_size = Vector2(440, 0)
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_row := UIKit.hbox(10)
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_label = UIKit.label(Loc.t("boss"), 22, UIKit.GOLD)
	_boss_label.add_theme_constant_override("outline_size", 12)
	name_row.add_child(_boss_label)
	_boss_phase = UIKit.hbox(6)
	_boss_phase.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 3:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(46, 8)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.color = UIKit.GREY
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_phase.add_child(pip)
		_boss_pips.append(pip)
	name_row.add_child(_boss_phase)
	_boss_box.add_child(name_row)
	_boss_bar = UIKit.progress(1, 1, UIKit.RED, 24)
	_boss_box.add_child(_boss_bar)
	_boss_box.visible = sim.boss_index >= 0 or sim.mode == "ladder"
	_top.add_child(_boss_box)
	var row := UIKit.hbox()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(row)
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
		if battle.level.has("raid") else Loc.tf("level", int(battle.level["id"]))), 21)
	mid.add_child(_title)
	var stage_key := "stage_ar" if Loc.lang == "ar" else "stage_en"
	if battle.level.has(stage_key):
		_title.text = "%s  •  %s" % [_title.text, battle.level[stage_key]]
	if sim.mode == "ladder":
		_title.add_theme_font_size_override("font_size", 26)
	_enemy_bar = UIKit.progress(1, 1, UIKit.RED, 20)
	mid.add_child(_enemy_bar)
	_enemy_text = UIKit.label("", 17)
	mid.add_child(_enemy_text)
	_loot = UIKit.label("", 24, UIKit.GOLD)
	_loot.add_theme_constant_override("outline_size", 12)
	_loot.visible = false
	mid.add_child(_loot)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(84, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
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

	_champion = _skill(Control.PRESET_BOTTOM_RIGHT, UIKit.BLUE, Loc.t(str(sim.loadout["champion"])), Loc.t("champion"))
	_champion.tapped.connect(func(): battle.release_champion())
	_ultimate = _skill(Control.PRESET_BOTTOM_LEFT, UIKit.PURPLE, Loc.t("ult_" + str(sim.loadout["ultimate"])), Loc.t("ultimate"))
	_ultimate.tapped.connect(func(): battle.use_ultimate())

	# Frame-time straight to the screen: the phone is the only honest judge.
	_perf = UIKit.label("", 24, Color(0.75, 1.0, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	_perf.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_perf.offset_left = 24
	_perf.offset_top = 208
	_perf.offset_right = 560
	_perf.offset_bottom = 300
	_perf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf.visible = false
	add_child(_perf)
	# The warning strip: ONE queued message at a time, parked under the
	# top stack by _relayout_bands. Boss trouble never shouts over the
	# boss plate, and messages take turns instead of overwriting.
	_banner = UIKit.label("", 25, UIKit.GOLD)
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.offset_left = 32
	_banner.offset_right = -32
	_banner.offset_top = 240
	_banner.offset_bottom = 284
	_banner.modulate.a = 0.0
	add_child(_banner)
	# The fork chip: both roads and their prices, while there is still
	# time to steer. It never pauses the fight.
	_fork = UIKit.label("", 18, UIKit.GOLD)
	_fork.add_theme_constant_override("outline_size", 5)
	_fork.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fork.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_fork.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fork.offset_left = 48
	_fork.offset_right = -48
	_fork.offset_top = 300
	_fork.offset_bottom = 358
	_fork.visible = false
	add_child(_fork)
	battle.announce.connect(show_banner)
	var hint_key := "hint_ar" if Loc.lang == "ar" else "hint_en"
	_hint = UIKit.label(str(battle.level.get(hint_key, "")), 20, UIKit.GOLD)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.offset_left = 60
	_hint.offset_right = -60
	_hint.offset_top = 352
	_hint.offset_bottom = 414
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The hint shares the band under the warning strip on every mode, so
	# it never sits over the fight.
	add_child(_hint)
	get_viewport().size_changed.connect(_relayout_bands)
	call_deferred("_relayout_bands")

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

## Average and p99 frame time, memory and the live army size.
func _update_perf(sim) -> void:
	if _frame_ms.is_empty():
		return
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var total := 0.0
	for v: float in sorted:
		total += v
	var avg := total / sorted.size()
	var p99: float = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.99))]
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	_perf.text = "%d fps  %.1f / %.1f ms\n%s %d  •  %d MB" % [int(round(1000.0 / maxf(0.01, avg))), avg, p99,
		Loc.t("army"), sim.store.logical[0], int(round(mem))]

## Park the warning strip, the fork chip and the hint under the top stack
## (base bar, boss plate, title row), whatever the screen shape. The fork
## band is always reserved, so the strip never jumps when a chip appears.
func _relayout_bands() -> void:
	if _top == null:
		return
	var y := _top.get_global_rect().end.y
	if y <= 0.0:
		return
	_band_y = y
	_banner.offset_top = y + 8.0
	_banner.offset_bottom = y + 52.0
	_fork.offset_top = y + 58.0
	_fork.offset_bottom = y + 116.0
	_hint.offset_top = y + 122.0
	_hint.offset_bottom = y + 190.0
	var w := get_viewport_rect().size.x
	_boss_box.custom_minimum_size.x = clampf(w * 0.56, 280.0, 460.0)

## Show the next queued warning, if the strip is free. A long warning
## wraps inside its band instead of bleeding over the fight.
func _next_banner() -> void:
	if _banner_t > 0.0 or _queue.is_empty():
		return
	var item: Dictionary = _queue.pop_front()
	_banner.text = str(item["text"])
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.clip_text = false
	_banner.add_theme_font_size_override("font_size", 24 if str(item["text"]).length() < 18 else 20)
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * 1.06
	_banner.create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner.add_theme_color_override("font_color", item["color"] as Color)
	_banner_t = 0.95

func show_banner(text: String, color: Color) -> void:
	# One voice at a time: warnings queue instead of overwriting each
	# other, a repeat of the line on stage (or already queued) is dropped,
	# and the queue stays short so old news never arrives late.
	if _banner.text == text and _banner_t > 0.0:
		return
	for item in _queue:
		if str(item["text"]) == text:
			return
	_queue.append({"text": text, "color": color})
	while _queue.size() > 3:
		_queue.pop_front()
	_next_banner()

func flash_damage() -> void:
	_flash.color.a = 0.28

func _process(delta: float) -> void:
	if battle == null:
		return
	var sim = battle.sim
	var ladder: bool = sim.mode == "ladder"
	# The loot window is short and worth a lot: keep it on screen while it runs.
	var loot: float = sim.loot_left()
	_loot.visible = loot > 0.0
	if _loot.visible:
		_loot.text = "%s  %ds" % [Loc.tf("loot_chip", sim.loot_mult), int(ceil(loot))]
	var army: int = sim.squad if ladder else sim.store.logical[0]
	# At peak density the counters step back a little: the fight in
	# the middle of the screen is the thing to read, not the totals.
	var density := float(sim.store.logical[0] + sim.store.logical[1])
	var counter_a := 1.0 - 0.4 * clampf((density - 5000.0) / 9000.0, 0.0, 1.0)
	_army.modulate.a = counter_a
	_enemy_text.modulate.a = counter_a
	# The stage name matters at the whistle, not mid-siege: once the
	# fight is live it steps back (survive mode keeps its timer title).
	if not battle.level.has("survive"):
		var title_a := counter_a if sim.stats["fired"] <= 4 else minf(counter_a, 0.45)
		_title.modulate.a = move_toward(_title.modulate.a, title_a, delta * 1.5)
	var fk: Dictionary = sim.fork_ahead()
	var show_fork: bool = not fk.is_empty() and float(fk["z"]) > sim._blue_front and float(fk["z"]) - sim._blue_front < 12.0
	if show_fork:
		_fork.visible = true
		var fk_kind := str(fk.get("kind", "road"))
		_fork.text = Loc.tf("fork_choice", [Loc.t("fork_" + fk_kind + "_left"), Loc.t("fork_" + fk_kind + "_right")])
	elif sim.mutator != "" and sim.time < 12.0:
		# The stage's own law, posted at the whistle.
		_fork.visible = true
		_fork.text = Loc.t("mutator_" + sim.mutator)
	else:
		_fork.visible = false
	if army != _last_army:
		_last_army = army
		_army.text = "%s %s" % [Loc.t("squad" if ladder else "army"), Loc.num(army)]
	# Music swells with the crowd and falls back when the road empties.
	Audio.set_intensity(minf(1.0, float(army) / 420.0))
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
		if str(sim.boss_name) != _boss_name_shown:
			_boss_name_shown = str(sim.boss_name)
			_boss_label.text = Loc.t("name_" + sim.boss_name)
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
	if Profile.perf_on():
		_perf.visible = true
		_perf_t -= delta
		_frame_ms.append(delta * 1000.0)
		if _frame_ms.size() > 180:
			_frame_ms.remove_at(0)
		if _perf_t <= 0.0:
			_perf_t = 0.25
			_update_perf(sim)
	else:
		_perf.visible = false
		_perf_t = 0.0
		_frame_ms.clear()
	_banner_t = maxf(0.0, _banner_t - delta)
	_banner.modulate.a = minf(1.0, _banner_t * 2.0)
	_next_banner()
	if _top != null:
		var now_y := _top.get_global_rect().end.y
		if absf(now_y - _band_y) > 0.5:
			_relayout_bands()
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
		if sim.boss_phase != _boss_phase_shown:
			_boss_phase_shown = sim.boss_phase
			for k in _boss_pips.size():
				(_boss_pips[k] as ColorRect).color = UIKit.GOLD if k < sim.boss_phase - 1 else UIKit.GREY
		var guarded: bool = sim.boss_kind == "guardian" and sim.time >= sim.boss_exposed_until
		var state_name := Loc.t("shielded") if left < 0 else (Loc.t("guarded") if guarded else Loc.t("bossname_" + sim.boss_kind))
		if state_name != _boss_name_shown: # text is only rebuilt when it changes
			_boss_name_shown = state_name
			_boss_label.text = state_name
	_champion.set_charge(float(sim.champion_charge) / sim.champion_cost())
	_ultimate.set_charge(float(sim.ult_charge) / sim.ult_cost())
	_flash.color.a = maxf(0.0, _flash.color.a - delta)
	_sand.color.a = move_toward(_sand.color.a, 0.22 if sim.time < sim.stun_until else 0.0, delta)
	if sim.stats["fired"] > 4 and (not ladder or sim.time > 7.0):
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, delta * 1.5)
