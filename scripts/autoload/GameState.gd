extends Node

const SAVE_VERSION := 1
const OFFLINE_CAP_SECONDS := 8.0 * 3600.0

var resources: Dictionary = {}
var buildings: Dictionary = {}
var army: Dictionary = {}
var wounded: Dictionary = {}
var training: Dictionary = {}
var heroes_state: Dictionary = {}
var selected_heroes: Array = []
var research_lv: Dictionary = {}
var researching: Dictionary = {}
var inventory: Array = []
var campaign_stars: Dictionary = {}
var unlocked_stage: String = "c1s1"
var occupied: Dictionary = {}
var marches: Array = []
var settings: Dictionary = {}
var last_tick_unix: float = 0.0
var player_name: String = "المالك"
var tutorial_done: bool = false
var prod_frac: Dictionary = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}

signal resources_changed
signal buildings_changed
signal army_changed
signal campaign_changed


func _ready() -> void:
	# SaveSystem loads after autoloads are ready.
	pass


func reset_new_game() -> void:
	resources = {"food": 2200, "wood": 2200, "stone": 1600, "iron": 900, "gold": 1200, "gems": 40}
	buildings = {
		"castle": {"level": 1, "busy_until": 0},
		"farm": {"level": 1, "busy_until": 0},
		"lumber": {"level": 1, "busy_until": 0},
		"barracks": {"level": 1, "busy_until": 0},
	}
	army = {"swordsman": 12, "archer": 6}
	wounded = {}
	training = {}
	heroes_state = {
		"malik": {"unlocked": true, "level": 1, "xp": 0, "gear": {}},
	}
	selected_heroes = ["malik"]
	research_lv = {}
	researching = {}
	inventory = [{"id": "iron_sword", "count": 1}, {"id": "scale_mail", "count": 1}]
	campaign_stars = {}
	unlocked_stage = "c1s1"
	occupied = {"home": true}
	marches = []
	settings = {"lang": "ar", "quality": "med", "music": true, "sfx": true}
	last_tick_unix = Time.get_unix_time_from_system()
	tutorial_done = false
	Loc.lang = "ar"


func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"resources": resources,
		"buildings": buildings,
		"army": army,
		"wounded": wounded,
		"training": training,
		"heroes_state": heroes_state,
		"selected_heroes": selected_heroes,
		"research_lv": research_lv,
		"researching": researching,
		"inventory": inventory,
		"campaign_stars": campaign_stars,
		"unlocked_stage": unlocked_stage,
		"occupied": occupied,
		"marches": marches,
		"settings": settings,
		"last_tick_unix": last_tick_unix,
		"player_name": player_name,
		"tutorial_done": tutorial_done,
	}


func apply_save(data: Dictionary) -> void:
	reset_new_game()
	if int(data.get("version", 1)) > SAVE_VERSION:
		push_warning("Save is newer than this build; loading compatible fields only.")
	resources = _merge_dict(resources, data.get("resources", {}))
	buildings = data.get("buildings", buildings)
	army = _to_int_dict(data.get("army", army))
	wounded = _to_int_dict(data.get("wounded", {}))
	training = data.get("training", {})
	heroes_state = data.get("heroes_state", heroes_state)
	selected_heroes = data.get("selected_heroes", selected_heroes)
	research_lv = _to_int_dict(data.get("research_lv", {}))
	researching = data.get("researching", {})
	inventory = data.get("inventory", inventory)
	campaign_stars = _to_int_dict(data.get("campaign_stars", {}))
	unlocked_stage = str(data.get("unlocked_stage", "c1s1"))
	occupied = data.get("occupied", occupied)
	marches = data.get("marches", [])
	settings = _merge_dict(settings, data.get("settings", {}))
	last_tick_unix = float(data.get("last_tick_unix", Time.get_unix_time_from_system()))
	player_name = str(data.get("player_name", player_name))
	tutorial_done = bool(data.get("tutorial_done", false))
	Loc.lang = str(settings.get("lang", "ar"))


func _merge_dict(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over.keys():
		out[k] = over[k]
	return out


func _to_int_dict(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		out[str(k)] = int(d[k])
	return out


func now() -> float:
	return Time.get_unix_time_from_system()


func apply_offline_progress() -> void:
	var t := now()
	var dt: float = clampf(t - last_tick_unix, 0.0, OFFLINE_CAP_SECONDS)
	_resolve_timers(t)
	_produce(dt)
	_heal_wounded(dt)
	last_tick_unix = t
	resources_changed.emit()
	buildings_changed.emit()
	army_changed.emit()


func tick(delta: float) -> void:
	var t := now()
	_resolve_timers(t)
	_produce(delta)
	_heal_wounded(delta)
	last_tick_unix = t


func _produce(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var per_hour := EconomyMath.empty_res()
	for id in buildings.keys():
		var lv := building_level(id)
		var prod := EconomyMath.production_for(id, lv)
		EconomyMath.add_res(per_hour, prod)
	per_hour["food"] = int(per_hour["food"] * (1.0 + 0.06 * research_level("food_prod")))
	per_hour["wood"] = int(per_hour["wood"] * (1.0 + 0.06 * research_level("wood_prod")))
	per_hour["stone"] = int(per_hour["stone"] * (1.0 + 0.06 * research_level("stone_prod")))
	per_hour["gold"] = int(per_hour["gold"] * (1.0 + 0.06 * research_level("gold_prod")))
	var cap := EconomyMath.storage_cap(building_level("castle"), building_level("warehouse"))
	cap["food"] = int(cap["food"] * (1.0 + 0.08 * research_level("storage")))
	var hours := seconds / 3600.0
	var changed := false
	for k in prod_frac.keys():
		prod_frac[k] = float(prod_frac[k]) + float(per_hour.get(k, 0)) * hours
		var whole := int(prod_frac[k])
		if whole > 0:
			resources[k] = int(resources.get(k, 0)) + whole
			prod_frac[k] = float(prod_frac[k]) - float(whole)
			changed = true
	if changed:
		EconomyMath.clamp_res(resources, cap)
		resources_changed.emit()


func production_per_hour() -> Dictionary:
	var per_hour := EconomyMath.empty_res()
	for id in buildings.keys():
		EconomyMath.add_res(per_hour, EconomyMath.production_for(id, building_level(id)))
	per_hour["food"] = int(per_hour["food"] * (1.0 + 0.06 * research_level("food_prod")))
	per_hour["wood"] = int(per_hour["wood"] * (1.0 + 0.06 * research_level("wood_prod")))
	per_hour["stone"] = int(per_hour["stone"] * (1.0 + 0.06 * research_level("stone_prod")))
	per_hour["gold"] = int(per_hour["gold"] * (1.0 + 0.06 * research_level("gold_prod")))
	return per_hour


func _heal_wounded(seconds: float) -> void:
	var hosp := building_level("hospital")
	if hosp <= 0:
		return
	var heal_per_sec := 0.15 * float(hosp)
	var budget := heal_per_sec * seconds
	var changed := false
	for id in wounded.keys().duplicate():
		if budget <= 0.0:
			break
		var n := int(wounded[id])
		var healed := mini(n, int(floor(budget)))
		if healed <= 0:
			continue
		wounded[id] = n - healed
		army[id] = int(army.get(id, 0)) + healed
		budget -= float(healed)
		changed = true
		if int(wounded[id]) <= 0:
			wounded.erase(id)
	if changed:
		army_changed.emit()


func _resolve_timers(t: float) -> void:
	var changed := false
	for id in buildings.keys():
		var b: Dictionary = buildings[id]
		if float(b.get("busy_until", 0)) > 0.0 and t >= float(b["busy_until"]):
			b["busy_until"] = 0
			b["level"] = int(b.get("level", 0))
			changed = true
	if training.has("finish_at") and t >= float(training["finish_at"]):
		var uid := str(training.get("unit", ""))
		var count := int(training.get("count", 0))
		army[uid] = int(army.get(uid, 0)) + count
		training = {}
		army_changed.emit()
		changed = true
	if researching.has("finish_at") and t >= float(researching["finish_at"]):
		var rid := str(researching.get("id", ""))
		research_lv[rid] = research_level(rid) + 1
		researching = {}
		changed = true
	if changed:
		buildings_changed.emit()


func building_level(id: String) -> int:
	return int(buildings.get(id, {}).get("level", 0))


func building_busy(id: String) -> bool:
	return float(buildings.get(id, {}).get("busy_until", 0)) > now()


func research_level(id: String) -> int:
	return int(research_lv.get(id, 0))


func castle_cap() -> int:
	return building_level("castle")


func can_upgrade(id: String) -> bool:
	var lv := building_level(id)
	var def: Dictionary = Catalog.buildings.get(id, {})
	if lv >= int(def.get("max_level", 10)):
		return false
	if id != "castle" and lv >= castle_cap() and lv > 0:
		# other buildings cannot exceed castle level
		if lv >= castle_cap():
			return false
	if building_busy(id):
		return false
	if id == "alliance":
		return false
	var cost := upgrade_cost(id)
	return EconomyMath.can_afford(resources, cost)


func upgrade_cost(id: String) -> Dictionary:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var next_lv := building_level(id) + 1
	return EconomyMath.scale_cost(def.get("base_cost", {}), next_lv)


func start_upgrade(id: String) -> bool:
	if id == "alliance":
		return false
	if not can_upgrade(id):
		return false
	var cost := upgrade_cost(id)
	EconomyMath.sub_res(resources, cost)
	if not buildings.has(id):
		buildings[id] = {"level": 0, "busy_until": 0}
	var next_lv := building_level(id) + 1
	var bonus := 0.05 * float(research_level("build_spd"))
	var secs := EconomyMath.build_seconds(next_lv, bonus)
	buildings[id]["level"] = next_lv
	buildings[id]["busy_until"] = now() + float(secs)
	resources_changed.emit()
	buildings_changed.emit()
	SaveSystem.save_game()
	return true


func train_cost(unit_id: String, count: int) -> Dictionary:
	var def: Dictionary = Catalog.units.get(unit_id, {})
	var base: Dictionary = def.get("cost", {})
	var out := EconomyMath.empty_res()
	for k in base.keys():
		out[k] = int(base[k]) * count
	return out


func start_training(unit_id: String, count: int) -> bool:
	if count <= 0:
		return false
	if building_level("barracks") <= 0:
		return false
	if not training.is_empty() and float(training.get("finish_at", 0)) > now():
		return false
	if not Catalog.units.has(unit_id):
		return false
	var cost := train_cost(unit_id, count)
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	var bonus := 0.05 * float(research_level("train_spd"))
	var secs := EconomyMath.train_seconds(float(Catalog.units[unit_id]["train_time"]), count, bonus)
	training = {"unit": unit_id, "count": count, "finish_at": now() + float(secs)}
	resources_changed.emit()
	army_changed.emit()
	SaveSystem.save_game()
	return true


func start_research(id: String) -> bool:
	if building_level("academy") <= 0:
		return false
	if not researching.is_empty() and float(researching.get("finish_at", 0)) > now():
		return false
	var def: Dictionary = Catalog.research.get(id, {})
	var lv := research_level(id)
	if lv >= int(def.get("max_level", 10)):
		return false
	var cost := EconomyMath.scale_cost(def.get("base_cost", {}), lv + 1, 1.5)
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	var secs := EconomyMath.research_seconds(lv + 1, 0.04 * float(research_level("build_spd")))
	researching = {"id": id, "finish_at": now() + float(secs)}
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func army_count(id: String) -> int:
	return int(army.get(id, 0))


func total_army() -> int:
	var n := 0
	for k in army.keys():
		n += int(army[k])
	return n


func unit_stat_bonus(role: String, stat: String) -> float:
	var mul := 1.0
	if stat == "atk":
		if role == "infantry":
			mul += 0.05 * research_level("inf_atk")
		elif role == "archer":
			mul += 0.05 * research_level("arch_atk")
		elif role == "cavalry":
			mul += 0.05 * research_level("cav_atk")
		mul += 0.02 * building_level("training_grounds")
	elif stat == "hp":
		if role == "infantry":
			mul += 0.04 * research_level("inf_hp")
		mul += 0.04 * research_level("hp_all")
	elif stat == "def":
		mul += 0.04 * research_level("def_all")
		mul += 0.03 * building_level("walls")
	return mul


func apply_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int) -> Dictionary:
	for id in player_losses.keys():
		var lost := int(player_losses[id])
		var have := army_count(id)
		lost = mini(lost, have)
		army[id] = have - lost
		var to_hospital := int(round(float(lost) * 0.55))
		if building_level("hospital") <= 0:
			to_hospital = int(round(float(lost) * 0.2))
		wounded[id] = int(wounded.get(id, 0)) + to_hospital
	var gained := {}
	if win:
		var st: Dictionary = Catalog.stage(stage_id)
		gained = st.get("reward", {}).duplicate()
		for k in gained.keys():
			if k == "xp":
				_grant_hero_xp(int(gained[k]))
			elif resources.has(k):
				resources[k] = int(resources[k]) + int(gained[k])
		var prev := int(campaign_stars.get(stage_id, 0))
		campaign_stars[stage_id] = maxi(prev, stars)
		var nxt := Catalog.next_stage(stage_id)
		if nxt != "":
			var order: Array = Catalog.stage_ids_in_order()
			if order.find(nxt) > order.find(unlocked_stage):
				unlocked_stage = nxt
		var uh := str(st.get("unlock_hero", ""))
		if uh != "" and heroes_state.get(uh, {}).get("unlocked", false) == false:
			heroes_state[uh] = {"unlocked": true, "level": 1, "xp": 0, "gear": {}}
			gained["hero"] = uh
		_maybe_drop_item(stars)
	army_changed.emit()
	resources_changed.emit()
	campaign_changed.emit()
	SaveSystem.save_game()
	return gained


func is_stage_unlocked(id: String) -> bool:
	var order: Array = Catalog.stage_ids_in_order()
	return order.find(id) >= 0 and order.find(id) <= order.find(unlocked_stage)


func _grant_hero_xp(xp: int) -> void:
	for hid in selected_heroes:
		if not heroes_state.has(hid):
			continue
		var hs: Dictionary = heroes_state[hid]
		if not bool(hs.get("unlocked", false)):
			continue
		hs["xp"] = int(hs.get("xp", 0)) + xp
		while int(hs["xp"]) >= _xp_to_next(int(hs.get("level", 1))):
			hs["xp"] = int(hs["xp"]) - _xp_to_next(int(hs["level"]))
			hs["level"] = int(hs["level"]) + 1
		heroes_state[hid] = hs


func _xp_to_next(level: int) -> int:
	return 80 + level * 40


func _maybe_drop_item(stars: int) -> void:
	if stars < 2:
		return
	var ids := Catalog.equipment.keys()
	if ids.is_empty():
		return
	var pick: String = str(ids[randi() % ids.size()])
	_add_item(pick, 1)


func _add_item(id: String, count: int) -> void:
	for it in inventory:
		if str(it.get("id", "")) == id:
			it["count"] = int(it.get("count", 0)) + count
			return
	inventory.append({"id": id, "count": count})


func unlocked_hero_ids() -> Array:
	var out: Array = []
	for k in heroes_state.keys():
		if bool(heroes_state[k].get("unlocked", false)):
			out.append(k)
	return out


func hero_level(id: String) -> int:
	return int(heroes_state.get(id, {}).get("level", 1))


func quality() -> String:
	return str(settings.get("quality", "med"))
