extends Control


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
	hb.add_child(lab)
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
	if GameState.total_army() <= 0 and GameState.selected_heroes.is_empty():
		_toast(Loc.t("no_army"))
		return
	App.go_battle({"stage_id": sid})


func _toast(msg: String) -> void:
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_top = 80
	add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
