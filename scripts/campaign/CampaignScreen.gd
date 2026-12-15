extends Control

var _requirement_labels: Dictionary = {}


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
	App.go_battle({"stage_id": sid})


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
