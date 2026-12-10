extends Node

signal step_changed

var hud: CanvasLayer
var arrow: Control
var panel: PanelContainer
var text_lbl: Label
var kingdom: Node


func is_active() -> bool:
	return not GameState.tutorial_done and GameState.tutorial_step < ProgressRules.step_count()


func current() -> Dictionary:
	return ProgressRules.step_at(GameState.tutorial_step)


func attach_kingdom(k: Node, host: CanvasLayer) -> void:
	kingdom = k
	_ensure_hud(host)
	_refresh()


func allow_building(id: String) -> bool:
	if not is_active():
		return true
	var st := current()
	var target := str(st.get("target", ""))
	if target == "":
		return true
	return id == target


func notify_opened(building_id: String) -> void:
	if not is_active():
		return
	var st := current()
	if str(st.get("event", "")) == "open_building" and str(st.get("target", "")) == building_id:
		_advance()


func notify_built(building_id: String) -> void:
	if not is_active():
		return
	var st := current()
	if str(st.get("event", "")) == "built_%s" % building_id:
		_advance()


func ack() -> void:
	if not is_active():
		return
	var ev := str(current().get("event", ""))
	if ev == "ack" or ev == "complete":
		_advance()


func skip() -> void:
	GameState.tutorial_done = true
	GameState.tutorial_step = ProgressRules.step_count()
	if GameState.building_level("farm") <= 0:
		GameState.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	if GameState.building_level("barracks") <= 0:
		GameState.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	if GameState.building_level("lumber") <= 0:
		GameState.buildings["lumber"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.buildings_changed.emit()
	SaveSystem.save_game()
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _advance() -> void:
	GameState.tutorial_step = ProgressRules.clamp_step(GameState.tutorial_step + 1)
	if GameState.tutorial_step >= ProgressRules.step_count():
		GameState.tutorial_done = true
	SaveSystem.save_game()
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _ensure_hud(host: CanvasLayer) -> void:
	if hud != null and is_instance_valid(hud):
		return
	hud = host
	panel = UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 16
	panel.offset_right = -16
	panel.offset_top = -250
	panel.offset_bottom = -90
	host.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	text_lbl = UIKit.label("", 16, UIKit.CREAM)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(text_lbl)
	var row := UIKit.hbox(8)
	var next_b := UIKit.gold_button(Loc.t("continue"), 140)
	next_b.pressed.connect(ack)
	row.add_child(next_b)
	var skip_b := UIKit.gold_button(Loc.t("skip_tutorial"), 160)
	skip_b.pressed.connect(skip)
	row.add_child(skip_b)
	v.add_child(row)
	arrow = UIKit.label("▼", 36, UIKit.GOLD)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(arrow)


func _refresh() -> void:
	if panel == null:
		return
	if not is_active():
		panel.visible = false
		if arrow:
			arrow.visible = false
		return
	panel.visible = true
	var st := current()
	text_lbl.text = Loc.t(str(st.get("text_key", "")))
	var target := str(st.get("target", ""))
	if arrow:
		arrow.visible = target != ""
