extends Node3D

const SLOTS := {
	"castle": Vector3(0, 0, 0),
	"walls": Vector3(0, 0, 8.5),
	"barracks": Vector3(-9, 0, 5),
	"training_grounds": Vector3(-9, 0, 1),
	"hero_hall": Vector3(9, 0, 5),
	"academy": Vector3(9, 0, 1),
	"farm": Vector3(-13, 0, -5),
	"lumber": Vector3(-8, 0, -8),
	"quarry": Vector3(8, 0, -8),
	"iron_mine": Vector3(13, 0, -5),
	"gold_mine": Vector3(0, 0, -10),
	"warehouse": Vector3(-4, 0, 5),
	"hospital": Vector3(4, 0, 5),
	"workshop": Vector3(13, 0, 4),
	"watchtower": Vector3(-13, 0, 4),
	"alliance": Vector3(0, 0, 12),
}

var camera: IsoCamera
var world: Node3D
var visuals: Dictionary = {}
var rng := RandomNumberGenerator.new()
var hud: CanvasLayer
var modal: Control
var resource_bar: ResourceBar
var nav: NavBar
var wanderers: Array = []


func _ready() -> void:
	rng.randomize()
	MeshFactory.set_quality(GameState.quality())
	world = Node3D.new()
	add_child(world)
	EnvironmentBuilder.build(world, "kingdom", Vector2(32, 28), GameState.quality(), rng)
	_build_city_frame()
	_place_buildings()
	_spawn_wanderers()
	camera = IsoCamera.new()
	camera.distance = 28.0
	camera.height_ratio = 0.9
	camera.bounds = Rect2(-20, -18, 40, 36)
	camera.focus = Vector3(0, 0, 2)
	add_child(camera)
	camera.world_tapped.connect(_on_tap)
	_build_hud()
	GameState.buildings_changed.connect(_rebuild_buildings)
	GameState.army_changed.connect(_spawn_wanderers)
	if App.last_result.size() > 0:
		_toast("%s  ★%d" % [Loc.t("victory") if bool(App.last_result.get("win", false)) else Loc.t("defeat"), int(App.last_result.get("stars", 0))])
		App.last_result = {}


func _build_city_frame() -> void:
	var wall_lv := maxi(1, GameState.building_level("walls"))
	var h := 1.8 + 0.12 * float(wall_lv)
	var half := 16.5
	var segs := [
		[Vector3(0, 0, half), 0.0],
		[Vector3(0, 0, -half), 180.0],
		[Vector3(half, 0, 0), 90.0],
		[Vector3(-half, 0, 0), -90.0],
	]
	for s in segs:
		var w := MeshFactory.make_wall_segment(h, 33.0)
		w.position = s[0]
		w.rotation_degrees.y = s[1]
		world.add_child(w)
	var flag_l := MeshFactory.make_flag(MeshFactory.TEAL)
	flag_l.position = Vector3(-3.5, 0, half)
	world.add_child(flag_l)
	var flag_r := MeshFactory.make_flag(MeshFactory.GOLD)
	flag_r.position = Vector3(3.5, 0, half)
	world.add_child(flag_r)
	# paths from plaza to buildings
	for id in SLOTS.keys():
		if id == "castle":
			continue
		var dest: Vector3 = SLOTS[id]
		var mid := dest * 0.5
		var road := MeshFactory.make_road(dest.length() + 0.5, 1.15)
		road.position = Vector3(mid.x, 0.025, mid.z)
		var yaw := atan2(dest.x, dest.z)
		road.rotation.y = yaw
		world.add_child(road)


func _place_buildings() -> void:
	for id in SLOTS.keys():
		_spawn_building(id)


func _spawn_building(id: String) -> void:
	if visuals.has(id) and is_instance_valid(visuals[id]):
		visuals[id].queue_free()
	var lv := GameState.building_level(id)
	var busy := GameState.building_busy(id)
	var vis := BuildingNode.new()
	vis.configure(id, lv, busy)
	vis.position = SLOTS[id]
	world.add_child(vis)
	visuals[id] = vis


func _rebuild_buildings() -> void:
	for id in SLOTS.keys():
		_spawn_building(id)


func _spawn_wanderers() -> void:
	for w in wanderers:
		if w.has("n") and is_instance_valid(w["n"]):
			w["n"].queue_free()
	wanderers.clear()
	var kinds: Array = []
	for uid in GameState.army.keys():
		var c := GameState.army_count(uid)
		var vis := str(Catalog.units.get(uid, {}).get("visual", uid))
		var reps := mini(4, maxi(0, int(round(float(c) / 8.0))))
		for _i in reps:
			kinds.append(vis)
	if kinds.is_empty():
		kinds = ["swordsman", "archer", "spearman"]
	var n := kinds.size()
	if GameState.quality() == "low":
		n = mini(n, 6)
	else:
		n = mini(n, 16)
	for i in n:
		var vis_id: String = str(kinds[i % kinds.size()])
		var u := MeshFactory.make_unit(vis_id, 0, false)
		u.position = Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-5, 5))
		world.add_child(u)
		wanderers.append({"n": u, "t": Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-7, 7)), "bob": rng.randf() * TAU})


func _process(delta: float) -> void:
	for w in wanderers:
		var n: Node3D = w["n"]
		if not is_instance_valid(n):
			continue
		var dest: Vector3 = w["t"]
		n.position = n.position.move_toward(dest, 1.55 * delta)
		w["bob"] = float(w.get("bob", 0.0)) + delta * 9.0
		var leg_l: Node = n.find_child("leg_l", true, false)
		var leg_r: Node = n.find_child("leg_r", true, false)
		if leg_l is Node3D:
			(leg_l as Node3D).rotation_degrees.x = sin(float(w["bob"])) * 28.0
		if leg_r is Node3D:
			(leg_r as Node3D).rotation_degrees.x = -sin(float(w["bob"])) * 28.0
		if n.position.distance_to(dest) < 0.2:
			w["t"] = Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-7, 7))
		elif n.position.distance_to(dest) > 0.15:
			var p := Vector3(dest.x, n.position.y, dest.z)
			if n.position.distance_to(p) > 0.1:
				n.look_at(p, Vector3.UP)


func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.apply(root)
	hud.add_child(root)
	resource_bar = ResourceBar.new()
	root.add_child(resource_bar)
	nav = NavBar.new()
	nav.tab_selected.connect(_on_tab)
	root.add_child(nav)
	var gear := UIKit.gold_button("⚙", 52)
	gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	gear.offset_left = -70
	gear.offset_top = 64
	gear.offset_right = -12
	gear.offset_bottom = 112
	gear.pressed.connect(_open_settings)
	root.add_child(gear)
	var rot := UIKit.gold_button("⟳", 52)
	rot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	rot.offset_left = -70
	rot.offset_top = 118
	rot.offset_right = -12
	rot.offset_bottom = 166
	rot.pressed.connect(func(): camera.rotate_by(25))
	root.add_child(rot)
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)


func _on_tab(id: String) -> void:
	match id:
		"kingdom":
			pass
		"world":
			App.go_world()
		"campaign":
			App.go_campaign()
		"army":
			_open_army()
		"heroes":
			_open_heroes()
		"research":
			_open_research()


func _on_tap(point: Vector3) -> void:
	if modal.visible:
		return
	var best_id := ""
	var best := 2.6
	for id in SLOTS.keys():
		var p: Vector3 = SLOTS[id]
		var d := Vector2(p.x, p.z).distance_to(Vector2(point.x, point.z))
		if d < best:
			best = d
			best_id = id
	if best_id != "":
		AudioManager.play_click()
		_open_building(best_id)


func _clear_modal() -> void:
	for c in modal.get_children():
		c.queue_free()
	modal.visible = false
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _open_shell(title: String) -> VBoxContainer:
	_clear_modal()
	modal.visible = true
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := UIKit.dimmer()
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_clear_modal()
	)
	modal.add_child(dim)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -340
	panel.offset_bottom = 300
	modal.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	var head := UIKit.hbox()
	head.add_child(UIKit.title(title))
	var close := UIKit.gold_button(Loc.t("close"), 90)
	close.pressed.connect(_clear_modal)
	head.add_child(close)
	v.add_child(head)
	return v


func _open_building(id: String) -> void:
	if id == "alliance":
		var v0 := _open_shell(Loc.building_name(id))
		v0.add_child(UIKit.label(Loc.t("coming"), 16))
		return
	var def: Dictionary = Catalog.buildings.get(id, {})
	var lv := GameState.building_level(id)
	var v := _open_shell("%s  %s %d" % [Loc.building_name(id), Loc.t("level"), lv])
	v.add_child(UIKit.label(str(def.get("desc_%s" % Loc.lang, "")), 15))
	if GameState.building_busy(id):
		var left := int(float(GameState.buildings[id]["busy_until"]) - GameState.now())
		v.add_child(UIKit.label("%s: %ds" % [Loc.t("in_progress"), maxi(0, left)], 16, UIKit.GOLD))
	var cost := GameState.upgrade_cost(id)
	v.add_child(UIKit.label(_cost_text(cost), 14))
	var up := UIKit.gold_button(Loc.t("build") if lv <= 0 else Loc.t("upgrade"))
	up.pressed.connect(func():
		AudioManager.play_click()
		if GameState.start_upgrade(id):
			_rebuild_buildings()
			resource_bar.refresh()
			_open_building(id)
		else:
			_toast(Loc.t("not_enough") if not EconomyMath.can_afford(GameState.resources, cost) else Loc.t("busy"))
	)
	v.add_child(up)
	match id:
		"barracks", "training_grounds":
			var tr := UIKit.gold_button(Loc.t("train"))
			tr.pressed.connect(_open_army)
			v.add_child(tr)
		"academy":
			var rs := UIKit.gold_button(Loc.t("research"))
			rs.pressed.connect(_open_research)
			v.add_child(rs)
		"hero_hall":
			var hh := UIKit.gold_button(Loc.t("heroes"))
			hh.pressed.connect(_open_heroes)
			v.add_child(hh)
		"hospital":
			v.add_child(UIKit.label("%s: %s" % [Loc.t("wounded"), str(GameState.wounded)], 14))
		"workshop":
			_fill_workshop(v)
		"farm", "lumber", "quarry", "iron_mine", "gold_mine":
			var prod := EconomyMath.production_for(id, lv)
			v.add_child(UIKit.label("+%s /h" % str(prod), 14))


func _fill_workshop(v: VBoxContainer) -> void:
	v.add_child(UIKit.label(Loc.t("inventory"), 16, UIKit.GOLD))
	for it in GameState.inventory:
		var def: Dictionary = Catalog.equipment.get(str(it.get("id", "")), {})
		var nm := str(def.get("name_%s" % Loc.lang, it.get("id", "")))
		v.add_child(UIKit.label("%s  x%d  (%s)" % [nm, int(it.get("count", 0)), str(def.get("rarity", ""))], 14))
	var craft := UIKit.gold_button(Loc.t("craft"))
	craft.pressed.connect(func():
		var cost := {"iron": 40, "gold": 30, "wood": 20}
		if EconomyMath.can_afford(GameState.resources, cost):
			EconomyMath.sub_res(GameState.resources, cost)
			GameState._add_item("iron_sword", 1)
			GameState.resources_changed.emit()
			SaveSystem.save_game()
			_open_building("workshop")
		else:
			_toast(Loc.t("not_enough"))
	)
	v.add_child(craft)


func _open_army() -> void:
	var v := _open_shell(Loc.t("army"))
	if not GameState.training.is_empty() and float(GameState.training.get("finish_at", 0)) > GameState.now():
		var left := int(float(GameState.training["finish_at"]) - GameState.now())
		v.add_child(UIKit.label("%s %s x%d — %ds" % [Loc.t("in_progress"), Loc.unit_name(str(GameState.training.get("unit", ""))), int(GameState.training.get("count", 0)), left], 15))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 420)
	v.add_child(scroll)
	var list := UIKit.vbox(6)
	scroll.add_child(list)
	for id in ["swordsman", "spearman", "shieldguard", "archer", "crossbow", "rider", "knight", "catapult", "mage"]:
		var def: Dictionary = Catalog.units[id]
		var row := UIKit.hbox(8)
		var info := UIKit.label("%s  x%d\nHP %s  ATK %s  %s" % [Loc.unit_name(id), GameState.army_count(id), str(def["hp"]), str(def["atk"]), def["role"]], 14)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var b5 := UIKit.gold_button("+5", 70)
		var captured := id
		b5.pressed.connect(func():
			AudioManager.play_click()
			if GameState.start_training(captured, 5):
				_open_army()
			else:
				_toast(Loc.t("not_enough") if not EconomyMath.can_afford(GameState.resources, GameState.train_cost(captured, 5)) else Loc.t("busy"))
		)
		row.add_child(b5)
		list.add_child(row)


func _open_heroes() -> void:
	var v := _open_shell(Loc.t("heroes"))
	for hid in Catalog.heroes.keys():
		var hs: Dictionary = GameState.heroes_state.get(hid, {})
		var unlocked := bool(hs.get("unlocked", false))
		var h: Dictionary = Catalog.heroes[hid]
		var row := UIKit.hbox(8)
		var txt := "%s\n%s" % [Loc.hero_name(hid), str(h.get("lore_%s" % Loc.lang, ""))]
		if unlocked:
			txt = "%s  %s %d\n%s" % [Loc.hero_name(hid), Loc.t("level"), int(hs.get("level", 1)), str(h.get("lore_%s" % Loc.lang, ""))]
		else:
			txt += "\n%s" % Loc.t("locked")
		var lab := UIKit.label(txt, 14)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		if unlocked:
			var sel := hid in GameState.selected_heroes
			var b := UIKit.gold_button("●" if sel else "○", 56)
			var captured := str(hid)
			b.pressed.connect(func():
				AudioManager.play_click()
				if captured in GameState.selected_heroes:
					GameState.selected_heroes.erase(captured)
				else:
					if GameState.selected_heroes.size() >= 3:
						GameState.selected_heroes.pop_front()
					GameState.selected_heroes.append(captured)
				SaveSystem.save_game()
				_open_heroes()
			)
			row.add_child(b)
		v.add_child(row)


func _open_research() -> void:
	if GameState.building_level("academy") <= 0:
		var v0 := _open_shell(Loc.t("research"))
		v0.add_child(UIKit.label(Loc.t("locked"), 16))
		return
	var v := _open_shell(Loc.t("research"))
	if not GameState.researching.is_empty():
		var left := int(float(GameState.researching.get("finish_at", 0)) - GameState.now())
		v.add_child(UIKit.label("%s %s — %ds" % [Loc.t("in_progress"), GameState.researching.get("id", ""), maxi(0, left)], 15, UIKit.GOLD))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 430)
	v.add_child(scroll)
	var list := UIKit.vbox(6)
	scroll.add_child(list)
	for id in Catalog.research.keys():
		var def: Dictionary = Catalog.research[id]
		var lv := GameState.research_level(id)
		var row := UIKit.hbox(8)
		var lab := UIKit.label("%s  %s %d/%d" % [str(def.get("name_%s" % Loc.lang, id)), Loc.t("level"), lv, int(def.get("max_level", 10))], 14)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var b := UIKit.gold_button("+", 56)
		var captured := str(id)
		b.pressed.connect(func():
			AudioManager.play_click()
			if GameState.start_research(captured):
				_open_research()
			else:
				_toast(Loc.t("not_enough"))
		)
		row.add_child(b)
		list.add_child(row)


func _open_settings() -> void:
	AudioManager.play_click()
	var v := _open_shell(Loc.t("settings"))
	var lang := UIKit.gold_button("AR / EN")
	lang.pressed.connect(func():
		Loc.set_lang("en" if Loc.lang == "ar" else "ar")
		App.go_kingdom()
	)
	v.add_child(lang)
	var q := UIKit.gold_button("%s: %s" % [Loc.t("quality"), GameState.quality()])
	q.pressed.connect(func():
		var cur := GameState.quality()
		var nxt := "med"
		if cur == "low":
			nxt = "med"
		elif cur == "med":
			nxt = "high"
		else:
			nxt = "low"
		GameState.settings["quality"] = nxt
		SaveSystem.save_game()
		App._apply_quality()
		App.go_kingdom()
	)
	v.add_child(q)
	var sfx := UIKit.gold_button(Loc.t("sfx"))
	sfx.pressed.connect(func():
		GameState.settings["sfx"] = not bool(GameState.settings.get("sfx", true))
		SaveSystem.save_game()
	)
	v.add_child(sfx)


func _cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for k in cost.keys():
		if int(cost[k]) > 0:
			parts.append("%s %d" % [Loc.t(str(k)) if Loc._t.has(k) else k, int(cost[k])])
	var s := ""
	for i in parts.size():
		if i > 0:
			s += "  "
		s += str(parts[i])
	return s


func _toast(msg: String) -> void:
	var l := UIKit.label(msg, 16, UIKit.GOLD)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_top = 70
	hud.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)
