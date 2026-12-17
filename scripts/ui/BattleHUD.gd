class_name BattleHUD
extends CanvasLayer

var ctrl: BattleController
var top: Label
var pause_btn: Button
var spd_btn: Button
var skill_row: HBoxContainer
var result_root: Control
var skill_btns: Dictionary = {}
var flash_label: Label


func setup(c: BattleController) -> void:
	ctrl = c
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	add_child(root)
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 12
	bar.offset_right = -12
	bar.offset_top = 10
	bar.offset_bottom = 78
	root.add_child(bar)
	var hb := UIKit.hbox(10)
	bar.add_child(hb)
	pause_btn = UIKit.gold_button("II", 56)
	pause_btn.pressed.connect(ctrl.toggle_pause)
	hb.add_child(pause_btn)
	spd_btn = UIKit.gold_button("×1", 64)
	spd_btn.pressed.connect(_cycle_speed)
	hb.add_child(spd_btn)
	var back := UIKit.gold_button(Loc.t("back"), 90)
	back.pressed.connect(func() -> void:
		if ctrl:
			ctrl.retreat()
		else:
			App.go_kingdom()
	)
	hb.add_child(back)
	var rec := UIKit.gold_button("⌂", 56)
	rec.pressed.connect(func() -> void:
		AudioManager.play_click()
		if ctrl and ctrl.camera:
			ctrl.camera.recenter()
	)
	hb.add_child(rec)
	top = UIKit.label("", 16)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(top)
	skill_row = UIKit.hbox(8)
	skill_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	skill_row.offset_left = 16
	skill_row.offset_right = -16
	skill_row.offset_top = -140
	skill_row.offset_bottom = -70
	skill_row.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(skill_row)
	var hero_list: Array = ctrl.deploy_heroes
	for hid_v in hero_list:
		var hid := str(hid_v)
		if not GameState.is_active_hero(hid):
			continue
		if not bool(GameState.heroes_state.get(hid, {}).get("unlocked", false)):
			continue
		var h: Dictionary = Catalog.heroes.get(hid, {})
		var sk: Dictionary = h.get("skill", {})
		var nm := str(sk.get("name_ar", hid))
		var b := UIKit.gold_button(nm, 150)
		b.pressed.connect(_cast.bind(hid))
		skill_row.add_child(b)
		skill_btns[hid] = {"btn": b, "name": nm}
	var help := UIKit.label(Loc.t("tap_move"), 14, UIKit.GOLD)
	help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -58
	help.offset_bottom = -28
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(help)
	result_root = Control.new()
	result_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_root.visible = false
	root.add_child(result_root)
	flash_label = UIKit.title("")
	flash_label.set_anchors_preset(Control.PRESET_CENTER)
	flash_label.offset_left = -200
	flash_label.offset_right = 200
	flash_label.offset_top = -40
	flash_label.offset_bottom = 40
	flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flash_label.modulate.a = 0.0
	flash_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_label)
	_refresh_top()


func _process(_d: float) -> void:
	if ctrl and not ctrl.ended:
		_refresh_top()
		_refresh_skills()


func _refresh_top() -> void:
	if top == null or ctrl == null:
		return
	var st: Dictionary = Catalog.stage(ctrl.stage_id)
	var nm := str(st.get("name_ar", ctrl.stage_id))
	top.text = "%s    %d  —  %d" % [nm, ctrl._alive_count(ctrl.player_units), ctrl._alive_count(ctrl.enemy_units)]


func _cast(hid: String) -> void:
	AudioManager.play_click()
	ctrl.player_cast(hid)


func _cycle_speed() -> void:
	AudioManager.play_click()
	if ctrl.speed < 1.5:
		ctrl.set_speed(2.0)
	elif ctrl.speed < 2.5:
		ctrl.set_speed(3.0)
	else:
		ctrl.set_speed(1.0)


func refresh_speed(s: float) -> void:
	spd_btn.text = "×%d" % int(s)


func refresh_pause(running: bool) -> void:
	pause_btn.text = "II" if running else ">"


func _refresh_skills() -> void:
	if ctrl == null:
		return
	for hid in skill_btns.keys():
		var info: Dictionary = skill_btns[hid]
		var b: Button = info.get("btn")
		if b == null:
			continue
		var nm := str(info.get("name", hid))
		var u: UnitActor = null
		for unit in ctrl.player_units:
			if is_instance_valid(unit) and unit.def_id == str(hid):
				u = unit
				break
		if u == null or not u.alive:
			b.disabled = true
			b.text = nm
			continue
		if u.skill_cd > 0.05:
			b.disabled = true
			b.text = "%s  %.0f" % [nm, u.skill_cd]
		else:
			b.disabled = false
			b.text = nm


func flash_skill(caster: UnitActor) -> void:
	if caster == null:
		return
	var sk: Dictionary = caster.skill
	if sk.is_empty():
		sk = Catalog.heroes.get(caster.def_id, {}).get("skill", {})
	var nm := str(sk.get("name_ar", Loc.t("tap_skill")))
	if flash_label:
		flash_label.text = nm
		flash_label.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_property(flash_label, "modulate:a", 0.0, 0.85)
	var info: Dictionary = skill_btns.get(caster.def_id, {})
	var b: Button = info.get("btn")
	if b:
		var twb := create_tween()
		twb.tween_property(b, "scale", Vector2(1.12, 1.12), 0.08)
		twb.tween_property(b, "scale", Vector2.ONE, 0.16)


func show_result(result: Dictionary) -> void:
	result_root.visible = true
	result_root.mouse_filter = Control.MOUSE_FILTER_STOP
	for child in result_root.get_children():
		child.queue_free()
	var dim := UIKit.dimmer()
	result_root.add_child(dim)
	var viewport_size := result_root.get_viewport_rect().size
	var panel_width := minf(520.0, maxf(220.0, viewport_size.x - 24.0))
	var panel_height := minf(500.0, maxf(220.0, viewport_size.y - 24.0))
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	result_root.add_child(panel)
	var layout := UIKit.vbox(8)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var body := UIKit.vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var footer := UIKit.vbox(8)
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(footer)
	var win: bool = bool(result.get("win", false))
	body.add_child(UIKit.title(Loc.t("victory") if win else Loc.t("defeat")))
	var stars := int(result.get("stars", 0))
	var star_s := ""
	for i in 3:
		star_s += "★" if i < stars else "☆"
	body.add_child(UIKit.label(star_s, 28, UIKit.GOLD))
	var rw: Dictionary = result.get("rewards", {})
	var lines := Loc.t("rewards") + "\n"
	for k in rw.keys():
		lines += "%s: %s\n" % [Loc.t(str(k)) if str(k) != "hero" else Loc.hero_name(str(rw[k])), str(rw[k]) if str(k) != "hero" else Loc.t("heroes")]
	if App.pending_battle.has("march_id"):
		lines += "تعـود القوات والموارد المحمولة بعد رحلة العودة.\n"
	var losses: Dictionary = result.get("losses", {})
	lines += Loc.t("losses") + "\n"
	if losses.is_empty():
		lines += Loc.t("no_losses") + "\n"
	else:
		for k in losses.keys():
			lines += "%s: %s\n" % [Loc.unit_name(str(k)), str(losses[k])]
	var details := UIKit.label(lines, 16)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(details)
	var go := UIKit.gold_button(Loc.t("continue"))
	go.pressed.connect(func():
		AudioManager.play_click()
		App.go_kingdom()
	)
	footer.add_child(go)
	if not win:
		var retry := UIKit.gold_button(Loc.t("retry"))
		retry.pressed.connect(func():
			AudioManager.play_click()
			if App.pending_battle.has("raid_id"):
				App.go_world()
			elif App.pending_battle.has("march_id"):
				# The completed march has returned; the player must dispatch again.
				App.go_world()
			elif _retry_needs_army_selection(App.pending_battle):
				# Casualties may make the old deployment invalid. Return to the
				# campaign instead of silently rejecting the retry.
				App.go_campaign()
			else:
				App.go_battle(App.pending_battle)
		)
		footer.add_child(retry)


func _retry_needs_army_selection(cfg: Dictionary) -> bool:
	var stage_id := str(cfg.get("stage_id", ""))
	if not GameState.can_launch_campaign(stage_id):
		return true
	if not cfg.has("player"):
		return false
	var selected: Dictionary = cfg["player"]
	var minimum: Dictionary = (Catalog.stages.get(stage_id, {}) as Dictionary).get("player", {})
	for unit_id in minimum:
		if int(selected.get(unit_id, 0)) < int(minimum[unit_id]):
			return true
	for unit_id in selected:
		var count := int(selected[unit_id])
		if count < 0 or count > GameState.available_army(str(unit_id)):
			return true
	return false
