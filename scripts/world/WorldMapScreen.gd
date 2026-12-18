extends Node3D

const _RaidRules := preload("res://scripts/world/WorldRaidRules.gd")

var camera: IsoCamera
var hud: CanvasLayer
var modal: Control
var rng := RandomNumberGenerator.new()
var status_lbl: Label
var raid_btn: Button
var _map_controls: Array[Control] = []
var world_root: Node3D
var march_vis: Node3D
var raid_vis: Node3D
var pick_comp: Dictionary = {}
var pick_node: String = ""
var resource_bar: ResourceBar


func _ready() -> void:
	rng.seed = GameState.runtime_seed("world_map")
	MeshFactory.set_quality(GameState.quality())
	world_root = Node3D.new()
	add_child(world_root)
	EnvironmentBuilder.build(world_root, "meadow", Vector2(48, 40), GameState.quality(), rng)
	var home_pal := MeshFactory.make_palisade_ring(6.5, 5.8, 24 if GameState.quality() != "low" else 16, 1.4)
	home_pal.position = _grounded(Vector3.ZERO)
	world_root.add_child(home_pal)
	for node in Catalog.world_nodes:
		var pos: Vector2 = node["pos"]
		var kind := str(node.get("kind", "village"))
		var vis: Node3D
		match kind:
			"castle":
				vis = MeshFactory.make_building("castle", GameState.building_level("castle"))
			"fort":
				vis = MeshFactory.make_building("walls", 4)
			"monster", "boss":
				vis = MeshFactory.make_unit(str(node.get("visual", "dragon" if kind == "boss" else "wolf")), 1, false)
			"resource":
				vis = MeshFactory.make_building(str(node.get("visual", "iron_mine")), 2)
			_:
				vis = MeshFactory.make_building("farm", 2)
		vis.position = Vector3(pos.x, ground_height(pos.x, pos.y), pos.y)
		vis.set_meta("node_id", str(node["id"]))
		world_root.add_child(vis)
		var occ := bool(GameState.occupied.get(node["id"], false))
		var neutral_resource := kind == "resource" and str(node.get("stage", "")) == ""
		var flag := MeshFactory.make_flag(Color(0.76, 0.68, 0.42) if neutral_resource else (MeshFactory.PLAYER if occ else MeshFactory.ENEMY))
		flag.position = vis.position + Vector3(1.2, 0, 0)
		flag.position.y = ground_height(flag.position.x, flag.position.z)
		world_root.add_child(flag)
		if str(node["id"]) != "home" and not neutral_resource:
			var stg := str(node.get("stage", ""))
			var enemy_n := 12
			if bool(node.get("encounter", false)):
				enemy_n = 0
				for k in (node.get("enemy", {}) as Dictionary):
					enemy_n += int(node["enemy"][k])
			elif stg != "" and Catalog.stages.has(stg):
				var en: Dictionary = Catalog.stages[stg].get("enemy", {})
				enemy_n = 0
				for k in en.keys():
					enemy_n += int(en[k])
			var blob := MeshFactory.make_troop_blob(maxi(enemy_n, 6), 0 if occ else 1, "bandit" if not occ else "swordsman")
			blob.position = vis.position + Vector3(-2.4, 0, 1.6)
			blob.position.y = ground_height(blob.position.x, blob.position.z)
			world_root.add_child(blob)
		elif str(node["id"]) == "home":
			var home_n := GameState.total_army()
			if home_n > 0:
				var hb := MeshFactory.make_troop_blob(home_n, 0, "swordsman")
				hb.position = Vector3(2.8, ground_height(2.8, 2.2), 2.2)
				world_root.add_child(hb)
	camera = IsoCamera.new()
	camera.distance = 44.0
	camera.height_ratio = 1.08
	camera.yaw = 40.0
	camera.fov = 40.0
	camera.bounds = Rect2(-44, -36, 88, 72)
	camera.set_home(Vector3.ZERO, camera.distance)
	camera.double_tap_recenter = true
	camera.terrain_biome = "meadow"
	add_child(camera)
	camera.world_tapped.connect(_on_tap)
	var sky_weather := SkyWeather.new()
	sky_weather.name = "SkyWeather"
	add_child(sky_weather)
	_hud()
	GameState.marches_changed.connect(_refresh_status)


func ground_height(x: float, z: float) -> float:
	# World-map armies walk the same meadow height field as the terrain mesh.
	return TerrainFactory.height_at(x, z, "meadow")


func _grounded(p: Vector3) -> Vector3:
	return Vector3(p.x, ground_height(p.x, p.z), p.z)


func _hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 20
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	hud.add_child(root)
	resource_bar = ResourceBar.new()
	root.add_child(resource_bar)
	var back := UIKit.gold_button(Loc.t("back"), 110)
	back.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back.offset_left = 12
	back.offset_top = 70
	back.offset_right = 122
	back.offset_bottom = 126
	UIKit.bind_tap(back, _go_kingdom)
	root.add_child(back)
	var settings_btn := UIKit.gold_button(Loc.t("settings"), 112)
	settings_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	settings_btn.offset_left = -250
	settings_btn.offset_top = 70
	settings_btn.offset_right = -130
	settings_btn.offset_bottom = 126
	UIKit.bind_tap(settings_btn, func() -> void:
		AudioManager.play_click()
		App.go_settings()
	)
	root.add_child(settings_btn)
	_map_controls.append(settings_btn)
	var zoom_in := UIKit.gold_button("+", 56)
	zoom_in.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	zoom_in.offset_left = -76
	zoom_in.offset_top = 142
	zoom_in.offset_right = -16
	zoom_in.offset_bottom = 198
	UIKit.bind_tap(zoom_in, func() -> void:
		if camera:
			camera.distance = clampf(camera.distance - 3.0, camera.min_distance, camera.max_distance)
			camera._apply()
	)
	root.add_child(zoom_in)
	_map_controls.append(zoom_in)
	var zoom_out := UIKit.gold_button("−", 56)
	zoom_out.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	zoom_out.offset_left = -76
	zoom_out.offset_top = 204
	zoom_out.offset_right = -16
	zoom_out.offset_bottom = 260
	UIKit.bind_tap(zoom_out, func() -> void:
		if camera:
			camera.distance = clampf(camera.distance + 3.0, camera.min_distance, camera.max_distance)
			camera._apply()
	)
	root.add_child(zoom_out)
	_map_controls.append(zoom_out)
	var rec := UIKit.gold_button("⌂", 56)
	rec.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	rec.offset_left = -70
	rec.offset_top = 70
	rec.offset_right = -12
	rec.offset_bottom = 126
	UIKit.bind_tap(rec, func() -> void:
		AudioManager.play_click()
		if camera:
			camera.recenter()
	)
	root.add_child(rec)
	_map_controls.append(rec)
	var nav := NavBar.new()
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.tab_selected.connect(func(id: String) -> void:
		if not App.navigate(id):
			_toast(UnlockManager.reason(id) if UnlockManager else Loc.t("locked"))
	)
	root.add_child(nav)
	var title := UIKit.title(Loc.t("world"))
	title.position = Vector2(140, 72)
	root.add_child(title)
	status_lbl = UIKit.label("", 16, UIKit.GOLD)
	status_lbl.position = Vector2(20, 130)
	root.add_child(status_lbl)
	raid_btn = UIKit.gold_button("دفاع المملكة", 140)
	raid_btn.position = Vector2(20, 165)
	raid_btn.pressed.connect(_open_raid)
	root.add_child(raid_btn)
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)
	_refresh_status()


func _go_kingdom() -> void:
	AudioManager.play_click()
	App.go_kingdom()


func _refresh_status() -> void:
	if status_lbl == null:
		return
	if is_instance_valid(raid_btn):
		var raid_status := str(GameState.world_raid.get("status", ""))
		raid_btn.visible = not GameState.world_raid.is_empty()
		raid_btn.text = "هجوم جاهز للدفاع" if raid_status == "ready" else "تحذير هجوم على المملكة"
	if GameState.has_active_march():
		for m in GameState.marches:
			var st := str(m.get("status", ""))
			if st == "marching":
				var left := int(float(m.get("arrive", 0)) - GameState.now())
				status_lbl.text = "%s — %s %d%s" % [Loc.t("marching"), Loc.t("eta"), maxi(0, left), Loc.t("seconds")]
				return
			if st == "arrived":
				status_lbl.text = Loc.t("arrived")
				return
			if st == "in_battle":
				status_lbl.text = Loc.t("start_battle")
				return
			if st == "gathering":
				status_lbl.text = "جارٍ الجمع — %d ث" % maxi(0, ceili(float(m.get("gather_finish", 0)) - GameState.now()))
				return
			if st == "returning":
				status_lbl.text = "القوات عائدة — %d ث" % maxi(0, ceili(float(m.get("return_arrive", 0)) - GameState.now()))
				return
	status_lbl.text = Loc.t("idle")


func _process(delta: float) -> void:
	WindSway.advance(delta)
	_refresh_status()
	_sync_raid_visual()
	var march: Dictionary = {}
	for candidate in GameState.marches:
		if str(candidate.get("status", "")) in ["marching", "arrived", "gathering", "returning"]:
			march = candidate
			break
	if march.is_empty():
		if is_instance_valid(march_vis):
			march_vis.queue_free()
			march_vis = null
		return
	if not is_instance_valid(march_vis):
		_spawn_march_vis()
	if not is_instance_valid(march_vis):
		return
	var node := GameState.world_node(str(march.get("node_id", "")))
	var dest: Vector2 = node.get("pos", Vector2.ZERO)
	var status := str(march.get("status", ""))
	var progress := 1.0
	if status == "marching":
		var depart := float(march.get("depart", 0.0))
		var arrive := float(march.get("arrive", depart + 1.0))
		progress = clampf((GameState.now() - depart) / maxf(0.01, arrive - depart), 0.0, 1.0)
	elif status == "returning":
		var depart := float(march.get("return_depart", 0.0))
		var arrive := float(march.get("return_arrive", depart + 1.0))
		progress = float(march.get("return_from", 1.0)) * (1.0 - clampf((GameState.now() - depart) / maxf(0.01, arrive - depart), 0.0, 1.0))
	march_vis.position = Vector3(dest.x * progress, ground_height(dest.x * progress, dest.y * progress), dest.y * progress)


func _sync_raid_visual() -> void:
	var raid: Dictionary = GameState.world_raid
	var status := str(raid.get("status", ""))
	if status not in ["warning", "ready"] or world_root == null:
		if is_instance_valid(raid_vis):
			raid_vis.queue_free()
			raid_vis = null
		return
	var raid_id := str(raid.get("id", ""))
	if is_instance_valid(raid_vis) and str(raid_vis.get_meta("raid_id", "")) != raid_id:
		raid_vis.queue_free()
		raid_vis = null
	if not is_instance_valid(raid_vis):
		var count := 0
		for id in (raid.get("enemy", {}) as Dictionary):
			count += maxi(0, int(raid["enemy"][id]))
		var visual := "wolf" if str(raid.get("kind", "")) == "beasts" else "bandit"
		raid_vis = MeshFactory.make_troop_blob(maxi(1, count), 1, visual)
		raid_vis.name = "WorldRaidMarker"
		raid_vis.set_meta("raid_id", raid_id)
		var flag := MeshFactory.make_flag(MeshFactory.ENEMY)
		flag.position = Vector3(1.8, 0.0, -1.5)
		raid_vis.add_child(flag)
		world_root.add_child(raid_vis)
	var origin := _grounded(Vector3(-32.0, 0, -27.0)) if str(raid.get("kind", "")) == "beasts" else _grounded(Vector3(34.0, 0, 26.0))
	var destination := _grounded(Vector3(5.0, 0, -3.5))
	var progress := _RaidRules.travel_fraction(status, float(raid.get("arrive", 0.0)), GameState.now())
	raid_vis.position = origin.lerp(destination, progress)


func _on_tap(point: Vector3) -> void:
	var best := ""
	var best_d := 3.4
	for node in Catalog.world_nodes:
		var pos: Vector2 = node["pos"]
		var d := Vector2(pos.x, pos.y).distance_to(Vector2(point.x, point.z))
		if d < best_d:
			best_d = d
			best = str(node["id"])
	if best != "":
		AudioManager.play_click()
		_open_node(best)


func _responsive_modal_panel(max_width: float, max_height: float) -> PanelContainer:
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_width := minf(max_width, maxf(220.0, viewport_size.x - 24.0))
	var panel_height := minf(max_height, maxf(220.0, viewport_size.y - 24.0))
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	return panel


func _modal_scroll_layout(panel: PanelContainer) -> Dictionary:
	var layout := UIKit.vbox(8)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var body := UIKit.vbox(8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var footer := UIKit.vbox(8)
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(footer)
	return {"body": body, "footer": footer}


func _open_raid() -> void:
	for c in modal.get_children():
		c.queue_free()
	_begin_modal()
	var dim := UIKit.dimmer()
	dim.gui_input.connect(_on_dim)
	modal.add_child(dim)
	var panel := _responsive_modal_panel(560.0, 520.0)
	modal.add_child(panel)
	var layout := _modal_scroll_layout(panel)
	var body: VBoxContainer = layout["body"]
	var footer: VBoxContainer = layout["footer"]
	body.add_child(UIKit.title("الدفاع عن المملكة"))
	var raid: Dictionary = GameState.world_raid
	if raid.is_empty():
		body.add_child(UIKit.label("لا يوجد هجوم حالي. يظهر التحذير بعد ترقية القلعة والانتصار في المعركة الأولى.", 15, UIKit.CREAM, true))
	else:
		body.add_child(UIKit.label("جيش معادٍ تديره اللعبة. لن تُسلب مواردك أو تخسر قوات أثناء غيابك؛ الهجوم ينتظر قرارك.", 15, UIKit.CREAM, true))
		body.add_child(UIKit.label("المهاجمون: %s" % str(raid.get("name_ar", "قوات معادية")), 15, UIKit.GOLD))
		var enemies: Dictionary = raid.get("enemy", {})
		for id in enemies:
			body.add_child(UIKit.label("%s: %d" % [Loc.unit_name(str(id)), int(enemies[id])], 14))
		body.add_child(UIKit.label("الأسوار تمنح قوات الدفاع +5٪ دفاع لكل مستوى، حتى 50٪. يجب على المهاجمين تحطيم البوابة قبل اقتحام المملكة.", 14, UIKit.GOLD, true))
		if GameState.building_level("watchtower") > 0:
			body.add_child(UIKit.label("برج المراقبة يقاتل ويطلق السهام ويمكن تدميره في هذه المعركة فقط.", 14, UIKit.GOLD, true))
		if GameState.building_level("alliance") > 0 and GameState.AI_PARTNERS.has(str(GameState.ai_diplomacy.get("partner", ""))):
			body.add_child(UIKit.label("يرسل حليف الحاسوب %d جنود مؤقتين، ولا تُخصم خسائرهم من جيشك." % GameState.ai_support_size(str(GameState.ai_diplomacy.get("partner", ""))), 14, UIKit.GOLD, true))
		var reward: Dictionary = raid.get("reward", {})
		body.add_child(UIKit.label("مكافأة النصر: %d ذهب و%d خشب؛ يخضعان لسعة المخزن. الخسائر تُعالج كخسائر المعارك، ثم استراحة ساعة." % [int(reward.get("gold", 0)), int(reward.get("wood", 0))], 14, UIKit.CREAM, true))
		if str(raid.get("status", "")) == "warning":
			body.add_child(UIKit.label("وصول الهجوم بعد %d ث" % maxi(0, ceili(float(raid.get("arrive", 0.0)) - GameState.now())), 15, UIKit.GOLD))
		elif str(raid.get("status", "")) == "in_battle":
			var resume := UIKit.gold_button("استئناف الدفاع")
			resume.pressed.connect(func() -> void: App.go_battle({"raid_id": str(GameState.world_raid.get("id", ""))}))
			footer.add_child(resume)
		elif str(raid.get("status", "")) == "ready":
			var defend := UIKit.gold_button("ابدأ الدفاع")
			defend.disabled = GameState.total_army() <= 0
			defend.pressed.connect(_begin_raid)
			footer.add_child(defend)
			if GameState.total_army() <= 0:
				body.add_child(UIKit.label("يلزم جندي واحد على الأقل داخل المملكة للدفاع.", 14, UIKit.GOLD, true))
	var close := UIKit.gold_button(Loc.t("close"))
	close.pressed.connect(_close_modal)
	footer.add_child(close)


func _begin_raid() -> void:
	var raid := GameState.begin_world_raid()
	if not raid.is_empty():
		App.go_battle({"raid_id": str(raid.get("id", ""))})


func _open_node(id: String) -> void:
	if id == "home":
		_open_raid()
		return
	var node := {}
	for n in Catalog.world_nodes:
		if str(n["id"]) == id:
			node = n
			break
	if node.is_empty():
		return
	for c in modal.get_children():
		c.queue_free()
	_begin_modal()
	var dim := UIKit.dimmer()
	dim.gui_input.connect(_on_dim)
	modal.add_child(dim)
	var panel := _responsive_modal_panel(560.0, 520.0)
	modal.add_child(panel)
	var layout := _modal_scroll_layout(panel)
	var body: VBoxContainer = layout["body"]
	var footer: VBoxContainer = layout["footer"]
	body.add_child(UIKit.title(str(node.get("name_ar", id))))
	var occ := bool(GameState.occupied.get(id, false))
	body.add_child(UIKit.label(Loc.t("occupied") if occ else Loc.t("neutral"), 14))
	if node.has("bounty"):
		var bounty: Dictionary = node.get("bounty", {})
		var text := "غنيمة متجددة بعد الفوز: "
		for resource in bounty:
			text += "%s %d  " % [Loc.t(str(resource)), int(bounty[resource])]
		body.add_child(UIKit.label(text, 14, UIKit.GOLD, true))
		var left := maxi(0, ceili(float(GameState.world_bounty_next_at.get(id, 0.0)) - GameState.now()))
		var detail := "تجدد الغنيمة بعد %d ث؛ تعود مع الناجين وتخضع لسعة المخزن." % left
		if not bool(node.get("encounter", false)):
			detail += " الفوز الأول يمنح مكافأة الحملة فقط."
		body.add_child(UIKit.label(detail, 13, UIKit.CREAM, true))
	if node.has("reward") and str(node.get("stage", "")) == "":
		var stock := GameState.resource_node_stock(id)
		for resource in stock:
			body.add_child(UIKit.label("المخزون المتاح: %s %d" % [Loc.t(str(resource)), int(stock[resource])], 14, UIKit.GOLD))
		body.add_child(UIKit.label("حمولة الجندي 20؛ عند العودة يضيع ما يتجاوز سعة المخزن.", 13, UIKit.GOLD, true))
	if bool(node.get("encounter", false)):
		body.add_child(UIKit.label("مواجهة عالم مستقلة عن تقدم الحملة.", 14, UIKit.CREAM, true))
		var partner_id := str(GameState.ai_diplomacy.get("partner", ""))
		var partner: Dictionary = GameState.AI_PARTNERS.get(partner_id, {})
		if GameState.building_level("alliance") > 0 and str(partner.get("target", "")) == id:
			body.add_child(UIKit.label("عقد %s: +%d ذهب ونقطة ثقة عند غنيمة متاحة؛ يعود الذهب مع القوات." % [str(partner.get("name_ar", "")), int(partner.get("contract_gold", 0))], 14, UIKit.GOLD, true))
		for unit_id in (node.get("enemy", {}) as Dictionary):
			body.add_child(UIKit.label("%s: %d" % [Loc.unit_name(str(unit_id)), int(node["enemy"][unit_id])], 14))
	var m := GameState.active_march_for_node(id)
	if not m.is_empty():
		var st := str(m.get("status", ""))
		if st == "marching":
			var left := int(float(m.get("arrive", 0)) - GameState.now())
			body.add_child(UIKit.label("%s %d%s" % [Loc.t("eta"), maxi(0, left), Loc.t("seconds")], 15, UIKit.GOLD))
		elif st == "arrived":
			if node.has("reward") and str(node.get("stage", "")) == "":
				var gath := UIKit.gold_button(Loc.t("gather"))
				gath.pressed.connect(_gather_arrived.bind(str(m.get("id", ""))))
				footer.add_child(gath)
			else:
				var fight := UIKit.gold_button(Loc.t("start_battle"))
				fight.pressed.connect(_start_arrived.bind(str(m.get("id", ""))))
				footer.add_child(fight)
		elif st == "in_battle":
			var resume := UIKit.gold_button("استئناف المعركة")
			resume.pressed.connect(_resume_march_battle.bind(str(m.get("id", ""))))
			footer.add_child(resume)
		elif st == "gathering":
			body.add_child(UIKit.label("جارٍ الجمع: %d ث" % maxi(0, ceili(float(m.get("gather_finish", 0.0)) - GameState.now())), 15, UIKit.GOLD))
		elif st == "returning":
			body.add_child(UIKit.label("القوات عائدة: %d ث" % maxi(0, ceili(float(m.get("return_arrive", 0.0)) - GameState.now())), 15, UIKit.GOLD))
		if st in ["marching", "arrived", "gathering"]:
			var recall := UIKit.gold_button("استدعاء القوات")
			recall.pressed.connect(_recall_march.bind(str(m.get("id", ""))))
			footer.add_child(recall)
	else:
		var stage_id := str(node.get("stage", ""))
		var stage_valid := stage_id != "" and Catalog.stages.has(stage_id)
		var stage_unlocked := stage_valid and GameState.is_stage_unlocked(stage_id)
		var can_gather := node.has("reward")
		var encounter := bool(node.get("encounter", false))
		var encounter_unlocked := encounter and GameState.is_stage_unlocked(str(node.get("unlock_stage", "")))
		var can_send := can_gather or stage_unlocked or encounter_unlocked
		if (stage_valid and not stage_unlocked) or (encounter and not encounter_unlocked):
			body.add_child(UIKit.label(Loc.t("locked"), 15))
		if can_send:
			var send := UIKit.gold_button(Loc.t("send"))
			send.pressed.connect(_send_to.bind(id))
			footer.add_child(send)
		elif occ:
			body.add_child(UIKit.label(Loc.t("occupied"), 14))
	var close := UIKit.gold_button(Loc.t("close"))
	close.pressed.connect(_close_modal)
	footer.add_child(close)


func _on_dim(_ev: InputEvent) -> void:
	if _ev is InputEventMouseButton and _ev.pressed:
		_close_modal()
	elif _ev is InputEventScreenTouch and _ev.pressed:
		_close_modal()


func _begin_modal() -> void:
	modal.visible = true
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	if resource_bar:
		resource_bar.visible = false


func _close_modal() -> void:
	modal.visible = false
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if resource_bar:
		resource_bar.visible = true


func _send_to(node_id: String) -> void:
	AudioManager.play_click()
	var destination := GameState.world_node(node_id)
	if destination.is_empty() or node_id == "home":
		return
	var target_stage := str(destination.get("stage", ""))
	if target_stage != "" and (not Catalog.stages.has(target_stage) or not GameState.is_stage_unlocked(target_stage)):
		_toast(Loc.t("locked"))
		return
	if not destination.has("reward") and target_stage == "":
		return
	if GameState.has_active_march():
		_toast(Loc.t("no_march"))
		return
	if GameState.total_army() <= 0:
		_toast(Loc.t("no_army"))
		return
	pick_node = node_id
	pick_comp = {}
	for k in GameState.army.keys():
		var n := GameState.available_army(str(k))
		if n > 0:
			pick_comp[k] = n
	_open_march_picker()


func _open_march_picker() -> void:
	for c in modal.get_children():
		c.queue_free()
	_begin_modal()
	var dim := UIKit.dimmer()
	dim.gui_input.connect(_on_dim)
	modal.add_child(dim)
	var panel := _responsive_modal_panel(600.0, 560.0)
	modal.add_child(panel)
	var layout := _modal_scroll_layout(panel)
	var body: VBoxContainer = layout["body"]
	var footer: VBoxContainer = layout["footer"]
	body.add_child(UIKit.title(Loc.t("march")))
	body.add_child(UIKit.label(Loc.t("troops"), 15, UIKit.GOLD))
	for k in pick_comp.keys():
		var row := UIKit.hbox(8)
		var lab := UIKit.label("%s  %d" % [Loc.unit_name(str(k)), int(pick_comp[k])], 15)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		for delta in [-5, -1, 1, 5]:
			var button := UIKit.gold_button("+%d" % delta if delta > 0 else str(delta), 56)
			button.pressed.connect(_pick_delta.bind(str(k), delta, lab))
			row.add_child(button)
		body.add_child(row)
	var go := UIKit.gold_button(Loc.t("send"))
	go.pressed.connect(_confirm_march)
	footer.add_child(go)
	var close := UIKit.gold_button(Loc.t("close"))
	close.pressed.connect(_close_modal)
	footer.add_child(close)


func _pick_delta(uid: String, d: int, lab: Label) -> void:
	var maxn := GameState.available_army(uid)
	var n := clampi(int(pick_comp.get(uid, 0)) + d, 0, maxn)
	pick_comp[uid] = n
	lab.text = "%s  %d" % [Loc.unit_name(uid), n]


func _confirm_march() -> void:
	var comp := {}
	for k in pick_comp.keys():
		if int(pick_comp[k]) > 0:
			comp[k] = int(pick_comp[k])
	if comp.is_empty():
		_toast(Loc.t("no_army"))
		return
	var mid := GameState.start_march(pick_node, comp, GameState.active_selected_heroes())
	if mid == "":
		_toast(Loc.t("no_march"))
		return
	_close_modal()
	_toast(Loc.t("marching"))
	_spawn_march_vis()


func _spawn_march_vis() -> void:
	if march_vis and is_instance_valid(march_vis):
		march_vis.queue_free()
	var n := 0
	var composition: Dictionary = pick_comp
	for march in GameState.marches:
		if str(march.get("status", "")) in ["marching", "arrived", "gathering", "returning"]:
			composition = march.get("army", {})
			break
	for k in composition.keys():
		n += int(composition[k])
	march_vis = MeshFactory.make_troop_blob(maxi(n, 1), 0, "swordsman")
	march_vis.position = Vector3.ZERO
	if world_root:
		world_root.add_child(march_vis)


func _gather_arrived(mid: String) -> void:
	AudioManager.play_click()
	var gained := GameState.gather_arrived(mid)
	if gained.is_empty():
		_toast("لا يوجد مخزون متاح للجمع الآن.")
		return
	_close_modal()
	_toast("بدأ الجمع؛ تصل الموارد مع عودة القوات.")


func _recall_march(mid: String) -> void:
	if GameState.recall_march(mid):
		_close_modal()
		_toast("بدأت القوات رحلة العودة.")
	else:
		_toast("تعذر استدعاء هذه المسيرة.")


func _resume_march_battle(mid: String) -> void:
	var march := GameState.march_by_id(mid)
	if march.is_empty() or str(march.get("status", "")) != "in_battle":
		_toast(Loc.t("wait_arrive"))
		return
	App.go_battle({"march_id": mid})


func _start_arrived(mid: String) -> void:
	var m := GameState.begin_march_battle(mid)
	if m.is_empty():
		_toast(Loc.t("wait_arrive"))
		return
	App.go_battle({
		"stage_id": str(m.get("stage_id", "c1s1")),
		"player": m.get("army", {}),
		"heroes": m.get("heroes", []),
		"march_id": mid,
	})


func _toast(msg: String) -> void:
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.position = Vector2(24, 180)
	hud.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)
