extends Node

signal step_changed

var hud: CanvasLayer
var arrow: Control
var panel: PanelContainer
var text_lbl: Label
var kingdom: Node
var hand: Node3D


func _ready() -> void:
	if GameState:
		if not GameState.buildings_changed.is_connected(_on_buildings):
			GameState.buildings_changed.connect(_on_buildings)
		if not GameState.army_changed.is_connected(_on_army):
			GameState.army_changed.connect(_on_army)
		if not GameState.campaign_changed.is_connected(_on_campaign):
			GameState.campaign_changed.connect(_on_campaign)


func is_active() -> bool:
	return not GameState.tutorial_done and GameState.tutorial_step < ProgressRules.step_count()


func current() -> Dictionary:
	return ProgressRules.step_at(GameState.tutorial_step)


func attach_kingdom(k: Node, host: CanvasLayer) -> void:
	kingdom = k
	_ensure_hud(host)
	_sync_satisfied()
	_refresh()


func allow_building(id: String) -> bool:
	if not is_active():
		return true
	var st := current()
	if str(st.get("id", "")) in ["upgrade_castle", "expand_academy_district"] and id in ["castle", "farm", "lumber", "quarry", "iron_mine", "gold_mine"]:
		return true
	var target := str(st.get("target", ""))
	if target == "":
		return true
	return id == target


func allow_free_move() -> bool:
	# Walking the king around never blocks a tutorial step. Only the opening
	# "tap the castle" beat keeps him in place, because the arrow points at it.
	if not is_active():
		return true
	return str(current().get("id", "")) != "tap_castle"


func allow_tab(id: String) -> bool:
	if not is_active():
		return true
	if id == "kingdom":
		return true
	var st := current()
	# The player may return from a defeat (or leave the campaign screen)
	# before this step completes. Allow rebuilding and retrying the army.
	if str(st.get("id", "")) == "win_first" and id in ["army", "campaign"]:
		return true
	var tab := str(st.get("tab", ""))
	if tab == "":
		return false
	return id == tab


func notify_opened(building_id: String) -> void:
	_try_event("open_building", {"target": building_id})


func notify_tab(tab_id: String) -> void:
	_try_event("tab", {"tab": tab_id})


func notify_trained(unit_id: String) -> void:
	_try_event("train", {"unit": unit_id})
	if QuestManager:
		QuestManager.notify_train(unit_id)


func notify_research() -> void:
	_try_event("research", {})
	if QuestManager:
		QuestManager.notify_research()


func notify_equip() -> void:
	_try_event("equip", {})


func notify_battle(win: bool, stage_id: String) -> void:
	if win:
		_try_event("battle_win", {"stage": stage_id})
	if QuestManager:
		QuestManager.notify_battle(win, stage_id)


func skip() -> void:
	AudioManager.play_click()
	# Grant one production farm and minimum supplies, not a garrison or other buildings.
	GameState.tutorial_done = true
	GameState.tutorial_step = ProgressRules.step_count()
	if GameState.building_level("farm") <= 0:
		GameState.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var minimums := {"food": 500, "wood": 500, "stone": 300, "gold": 200}
	for resource in minimums:
		GameState.resources[resource] = maxi(int(GameState.resources.get(resource, 0)), int(minimums[resource]))
	GameState.buildings_changed.emit()
	GameState.army_changed.emit()
	GameState.resources_changed.emit()
	SaveSystem.request_save(true)
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _on_buildings() -> void:
	_sync_satisfied()
	if QuestManager:
		QuestManager.notify_buildings()


func _on_army() -> void:
	_sync_satisfied()


func _on_campaign() -> void:
	_sync_satisfied()


func _sync_satisfied() -> void:
	_ensure_tutorial_equipment()
	var guard := 0
	while is_active() and _satisfied(current()) and guard < 20:
		guard += 1
		_advance()


func _satisfied(st: Dictionary) -> bool:
	if st.is_empty():
		return false
	var ev := str(st.get("event", ""))
	match ev:
		"army_ready":
			return GameState.army_count(str(st.get("unit", ""))) >= int(st.get("min_count", 1))
		"district_ready":
			return GameState.districts_unlocked >= int(st.get("min_district", 1))
		"level_ready":
			return GameState.building_level(str(st.get("target", ""))) >= int(st.get("min_level", 1))
		"battle_win":
			return int(GameState.campaign_stars.get(str(st.get("stage", "")), 0)) >= 1
		"equip":
			for hid in GameState.heroes_state.keys():
				var gear: Dictionary = GameState.heroes_state[hid].get("gear", {})
				if not gear.is_empty():
					return true
			return false
		"train":
			return GameState.army_count("swordsman") > 4 or (not GameState.training.is_empty())
		"research":
			return GameState.research_level("food_prod") > 0 or not GameState.researching.is_empty()
		_:
			return false


func _try_event(ev: String, payload: Dictionary) -> void:
	if not is_active():
		return
	var st := current()
	if str(st.get("event", "")) != ev:
		return
	if ev == "open_building" and str(st.get("target", "")) != str(payload.get("target", "")):
		return
	if ev == "tab" and str(st.get("tab", "")) != str(payload.get("tab", "")):
		return
	if ev == "train":
		var need := str(st.get("unit", ""))
		if need != "" and need != str(payload.get("unit", "")):
			return
	if ev == "battle_win":
		var need_s := str(st.get("stage", ""))
		if need_s != "" and need_s != str(payload.get("stage", "")):
			return
	_advance()


func _ensure_tutorial_equipment() -> void:
	# A one-star first victory has no random drop. Also repair older saves that
	# reached this lesson without equipment; never duplicate an existing item.
	if is_active() and str(current().get("id", "")) == "equip_gear" and int(GameState.campaign_stars.get("c1s1", 0)) > 0 and GameState.inventory.is_empty() and not _satisfied(current()):
		GameState._add_item("iron_sword", 1)
		SaveSystem.request_save()


func _advance() -> void:
	GameState.tutorial_step = ProgressRules.clamp_step(GameState.tutorial_step + 1)
	_ensure_tutorial_equipment()
	if GameState.tutorial_step >= ProgressRules.step_count():
		GameState.tutorial_done = true
	SaveSystem.request_save()
	UnlockManager.refresh()
	_refresh()
	step_changed.emit()


func _ensure_hud(host: CanvasLayer) -> void:
	if hud != null and is_instance_valid(hud) and hud == host:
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
	var skip_b := UIKit.gold_button(Loc.t("skip_tutorial"), 160)
	skip_b.pressed.connect(skip)
	row.add_child(skip_b)
	v.add_child(row)
	arrow = UIKit.label("▼", 36, UIKit.GOLD)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(arrow)
	if not host.tree_exiting.is_connected(_on_host_exiting):
		host.tree_exiting.connect(_on_host_exiting)


func _on_host_exiting() -> void:
	hud = null
	panel = null
	text_lbl = null
	arrow = null
	kingdom = null
	if is_instance_valid(hand):
		hand.queue_free()
	hand = null


func _refresh() -> void:
	if panel == null or not is_instance_valid(panel):
		return
	if not is_active():
		panel.visible = false
		if arrow and is_instance_valid(arrow):
			arrow.visible = false
		_sync_point_hand()
		return
	panel.visible = true
	var st := current()
	if text_lbl and is_instance_valid(text_lbl):
		text_lbl.text = Loc.t(str(st.get("text_key", "")))
	if arrow and is_instance_valid(arrow):
		arrow.visible = false
	_sync_point_hand()


func _sync_point_hand() -> void:
	if kingdom == null or not is_instance_valid(kingdom):
		if is_instance_valid(hand):
			hand.visible = false
		return
	if hand == null or not is_instance_valid(hand):
		hand = MeshFactory.make_point_hand()
		kingdom.add_child(hand)
	if not is_active():
		hand.visible = false
		return
	var target := str(current().get("target", ""))
	if target == "" or not kingdom.has_method("slot_pos"):
		hand.visible = false
		return
	var pos: Vector3 = kingdom.slot_pos(target)
	if pos == Vector3.ZERO and target != "castle":
		hand.visible = false
		return
	hand.visible = true
	hand.position = pos + Vector3(0.0, 2.45, 0.6)
