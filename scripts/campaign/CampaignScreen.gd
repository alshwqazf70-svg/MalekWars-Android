extends Control

var _requirement_labels: Dictionary = {}
var _deployment: Control
var _deployment_stage := ""
var _deployment_counts: Dictionary = {}
var _deployment_labels: Dictionary = {}
var _formation_picker: OptionButton


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.apply(self)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.1, 0.11, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := UIKit.vbox(10)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 18
	v.offset_right = -18
	v.offset_top = 18
	v.offset_bottom = -90
	add_child(v)
	var head := UIKit.hbox()
	var back := UIKit.gold_button(Loc.t("back"), 110)
	UIKit.bind_tap(back, func() -> void:
		AudioManager.play_click()
		App.go_kingdom()
	)
	head.add_child(back)
	head.add_child(UIKit.title(Loc.t("campaign")))
	v.add_child(head)
	var nav := NavBar.new()
	nav.tab_selected.connect(func(id: String) -> void:
		if not App.navigate(id):
			_toast(UnlockManager.reason(id) if UnlockManager else Loc.t("locked"))
	)
	add_child(nav)
	if GameState.total_army() <= 0 and GameState.selected_heroes.is_empty():
		v.add_child(UIKit.label(Loc.t("no_army"), 16, UIKit.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var list := UIKit.vbox(12)
	scroll.add_child(list)
	for ch in Catalog.chapters:
		list.add_child(UIKit.label("%s %d — %s" % [Loc.t("chapter"), int(ch["id"]), str(ch.get("name_ar", ""))], 20, UIKit.GOLD))
		for sid in Catalog.stage_ids_in_order():
			var st: Dictionary = Catalog.stages[sid]
			if int(st["chapter"]) != int(ch["id"]):
				continue
			list.add_child(_stage_row(sid, st))
	if not GameState.army_changed.is_connected(_refresh_requirements):
		GameState.army_changed.connect(_refresh_requirements)


func _stage_row(sid: String, st: Dictionary) -> PanelContainer:
	var p := UIKit.panel()
	var hb := UIKit.hbox(10)
	p.add_child(hb)
	var unlocked := GameState.is_stage_unlocked(sid)
	var stars := int(GameState.campaign_stars.get(sid, 0))
	var star_s := ""
	for i in 3:
		star_s += "★" if i < stars else "☆"
	var lab := UIKit.label("%s\n%s\n%s" % [str(st.get("name_ar", sid)), str(st.get("objective_ar", "")), star_s], 15)
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(lab)
	var requirement_label := UIKit.label(_troop_requirement_text(sid), 13, UIKit.GOLD, true)
	details.add_child(requirement_label)
	_requirement_labels[sid] = requirement_label
	hb.add_child(details)
	var b := UIKit.gold_button(Loc.t("start_battle") if unlocked else Loc.t("locked"), 160)
	b.disabled = not unlocked
	b.pressed.connect(_start_stage.bind(sid, unlocked))
	hb.add_child(b)
	return p


func _start_stage(sid: String, unlocked: bool) -> void:
	AudioManager.play_click()
	if not unlocked:
		_toast(Loc.t("locked"))
		return
	if not GameState.can_launch_campaign(sid):
		_toast(_troop_requirement_text(sid))
		return
	_open_deployment_picker(sid)


func _open_deployment_picker(sid: String) -> void:
	_close_deployment_picker()
	_deployment_stage = sid
	_deployment_counts = {}
	_deployment_labels = {}
	var required: Dictionary = (Catalog.stages.get(sid, {}) as Dictionary).get("player", {})
	_deployment = Control.new()
	_deployment.name = "CampaignDeployment"
	_deployment.set_anchors_preset(Control.PRESET_FULL_RECT)
	_deployment.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_deployment)
	_deployment.add_child(UIKit.dimmer())
	var viewport_size := get_viewport().get_visible_rect().size
	var width := minf(720.0, maxf(220.0, viewport_size.x - 24.0))
	var height := minf(560.0, maxf(220.0, viewport_size.y - 24.0))
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -width * 0.5
	panel.offset_right = width * 0.5
	panel.offset_top = -height * 0.5
	panel.offset_bottom = height * 0.5
	_deployment.add_child(panel)
	var layout := UIKit.vbox(8)
	panel.add_child(layout)
	layout.add_child(UIKit.title("اختيار قوات المعركة"))
	layout.add_child(UIKit.label("اختر القوات من الحامية؛ الحد الأدنى مطلوب لبدء المرحلة.", 14, UIKit.GOLD, true))
	var hero_names: Array[String] = []
	for hero_id in GameState.available_selected_heroes():
		hero_names.append(Loc.hero_name(str(hero_id)))
	layout.add_child(UIKit.label("الأبطال المشاركون: " + ("، ".join(hero_names) if not hero_names.is_empty() else "لا يوجد بطل متاح"), 14, UIKit.GOLD, true))
	var formation_row := UIKit.hbox(8)
	formation_row.add_child(UIKit.label("التشكيل:", 14, UIKit.GOLD))
	_formation_picker = OptionButton.new()
	_formation_picker.name = "FormationStyle"
	_formation_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formation_picker.add_item("متوازن")
	_formation_picker.add_item("دفاعي — حماية الرماة")
	_formation_picker.add_item("هجومي — تقدم المقدمة")
	formation_row.add_child(_formation_picker)
	layout.add_child(formation_row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var body := UIKit.vbox(6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	for unit_id in Catalog.units:
		var available := GameState.available_army(str(unit_id))
		if available <= 0:
			continue
		var minimum := int(required.get(unit_id, 0))
		_deployment_counts[unit_id] = minimum
		var row := UIKit.hbox(4)
		var label := UIKit.label("", 14, UIKit.GOLD, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_deployment_labels[unit_id] = label
		for amount in [-5, -1, 1, 5]:
			var button := UIKit.gold_button("+%d" % amount if amount > 0 else str(amount), 56)
			button.pressed.connect(_adjust_deployment.bind(str(unit_id), amount))
			row.add_child(button)
		body.add_child(row)
		_refresh_deployment_label(str(unit_id))
	var actions := UIKit.hbox(8)
	layout.add_child(actions)
	var cancel := UIKit.gold_button(Loc.t("close"), 120)
	cancel.pressed.connect(_close_deployment_picker)
	actions.add_child(cancel)
	var launch := UIKit.gold_button(Loc.t("start_battle"), 160)
	launch.name = "LaunchSelectedArmy"
	launch.pressed.connect(_launch_selected_army)
	actions.add_child(launch)


func _adjust_deployment(unit_id: String, delta: int) -> void:
	if not _deployment_counts.has(unit_id):
		return
	var required: Dictionary = (Catalog.stages.get(_deployment_stage, {}) as Dictionary).get("player", {})
	var available := GameState.available_army(unit_id)
	var minimum := mini(available, int(required.get(unit_id, 0)))
	_deployment_counts[unit_id] = clampi(int(_deployment_counts[unit_id]) + delta, minimum, available)
	_refresh_deployment_label(unit_id)


func _refresh_deployment_label(unit_id: String) -> void:
	var label: Label = _deployment_labels.get(unit_id)
	if not is_instance_valid(label):
		return
	var required: Dictionary = (Catalog.stages.get(_deployment_stage, {}) as Dictionary).get("player", {})
	label.text = "%s: %d / %d — الأدنى %d" % [Loc.unit_name(unit_id), int(_deployment_counts.get(unit_id, 0)), GameState.available_army(unit_id), int(required.get(unit_id, 0))]


func _launch_selected_army() -> void:
	if not GameState.can_launch_campaign(_deployment_stage):
		_toast(_troop_requirement_text(_deployment_stage))
		_close_deployment_picker()
		return
	var selected := {}
	for unit_id in _deployment_counts:
		var count := int(_deployment_counts[unit_id])
		if count > GameState.available_army(str(unit_id)):
			_toast("تغيّرت قوات الحامية؛ أعد اختيار التشكيل.")
			_close_deployment_picker()
			return
		if count > 0:
			selected[unit_id] = count
	var sid := _deployment_stage
	var styles := ["balanced", "guard", "assault"]
	var style: String = styles[clampi(_formation_picker.selected, 0, styles.size() - 1)] if is_instance_valid(_formation_picker) else "balanced"
	_close_deployment_picker()
	App.go_battle({"stage_id": sid, "player": selected, "formation": style})


func _close_deployment_picker() -> void:
	if is_instance_valid(_deployment):
		remove_child(_deployment)
		_deployment.queue_free()
	_deployment = null
	_formation_picker = null


func _refresh_requirements() -> void:
	for sid in _requirement_labels:
		var label: Label = _requirement_labels[sid]
		if is_instance_valid(label):
			label.text = _troop_requirement_text(str(sid))


func _troop_requirement_text(sid: String) -> String:
	var required: Dictionary = (Catalog.stages.get(sid, {}) as Dictionary).get("player", {})
	var missing := GameState.campaign_missing_troops(sid)
	var parts: Array[String] = []
	for id in required:
		parts.append("%s %d/%d" % [Loc.unit_name(str(id)), GameState.available_army(str(id)), int(required[id])])
	if missing.is_empty():
		return "القوات المطلوبة: " + "، ".join(parts)
	var shortages: Array[String] = []
	for id in missing:
		shortages.append("%s %d" % [Loc.unit_name(str(id)), int(missing[id])])
	return "القوات المطلوبة: %s — ينقصك: %s. درّبها في الثكنات." % ["، ".join(parts), "، ".join(shortages)]


func _toast(msg: String) -> void:
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_top = 80
	add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
