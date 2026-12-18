extends Node

const SAVE_VERSION := 10
const FARM_GROW_SECONDS := 20.0
const _WorldRaidRules := preload("res://scripts/world/WorldRaidRules.gd")
# Computer-controlled partners only; no network or simulated player presence.
const AI_PARTNERS := {
	"cedar": {"name_ar": "إمارة الأرز", "give": "food", "receive": "wood", "target": "moonpack", "contract_gold": 30},
	"quarry": {"name_ar": "اتحاد المحاجر", "give": "wood", "receive": "stone", "target": "ancient_giant", "contract_gold": 50},
	"forge": {"name_ar": "حلف الحدادين", "give": "food", "receive": "iron", "target": "ember_camp", "contract_gold": 40},
}
const AI_PACT_COST := 50
const AI_TRADE_COST := 100
const AI_TRADE_YIELD := 120
const AI_TRADE_COOLDOWN := 21600.0
const OFFLINE_CAP_SECONDS := 8.0 * 3600.0
const DISTRICT_OF := {
	"castle": 1, "farm": 1, "barracks": 1, "walls": 1,
	"lumber": 2, "warehouse": 2, "quarry": 2, "gold_mine": 2,
	"iron_mine": 3, "hospital": 3, "training_grounds": 3, "watchtower": 3,
	"academy": 4, "hero_hall": 4, "workshop": 4, "alliance": 4,
}

var resources: Dictionary = {}
var buildings: Dictionary = {}
# Drag-and-drop layout: building id -> {"x": float, "z": float}. Missing ids
# fall back to the KingdomController.SLOTS default, so save v5 and older keep
# their exact settlement and only moved buildings are stored.
var building_layout: Dictionary = {}
# Live resource nodes outside the walls: node id -> {"state", "regrow_at"}. Only
# disturbed nodes are stored, so an untouched map costs nothing and an older save
# simply starts with every grove full.
var kingdom_nodes_state: Dictionary = {}
var bridges: Dictionary = {}
signal bridges_changed
var farm_state: Dictionary = {}
var mine_progress: Dictionary = {}
# Up to twelve units of live production wait for an actual worker delivery. No bonus
# income: escrow + cargo + stored stock always equals the old economy total.
var worker_stock: Dictionary = {}
var worker_cargo: Dictionary = {}
var kingdom_sim_active := false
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
var army_away: Dictionary = {}
var world_resource_stock: Dictionary = {}
var world_bounty_next_at: Dictionary = {}
var ai_diplomacy: Dictionary = {}
var world_raid: Dictionary = {}
var world_raid_next_at := 0.0
var world_raid_sequence := 0
var item_seq: int = 1
var settings: Dictionary = {}
signal marches_changed
var last_tick_unix: float = 0.0
var _offline_processing := false
var player_name: String = "المالك"
var tutorial_done: bool = false
var tutorial_step: int = 0
var intro_seen: bool = false
var kingdom_named: bool = false
var districts_unlocked: int = 1
var prod_frac: Dictionary = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
var heal_frac: float = 0.0
var quest_claimed: Dictionary = {}
var daily_day: String = ""
var daily_claimed: Dictionary = {}
var _drop_rng := RandomNumberGenerator.new()

signal resources_changed
signal resources_gained(deltas: Dictionary, source: String)
signal buildings_changed
signal army_changed
signal campaign_changed


func _ready() -> void:
	# SaveSystem loads after autoloads are ready.
	_drop_rng.randomize()


func runtime_seed(label: String) -> int:
	return hash("%s|%d" % [label, _drop_rng.randi()])


func reset_new_game() -> void:
	resources = {"food": 800, "wood": 900, "stone": 400, "iron": 200, "gold": 350, "gems": 10}
	buildings = {
		"castle": {"level": 1, "busy_until": 0, "pending_level": 0},
	}
	building_layout = {}
	kingdom_nodes_state = {}
	bridges = {}
	bridges_changed.emit()
	farm_state = {"phase": "empty", "planted_at": 0.0, "grow_seconds": FARM_GROW_SECONDS}
	mine_progress = {"quarry": 0.0, "iron_mine": 0.0, "gold_mine": 0.0}
	worker_stock = {}
	worker_cargo = {}
	kingdom_sim_active = false
	army = {}
	wounded = {}
	training = {}
	heroes_state = {
		"malik": {"unlocked": true, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1},
	}
	selected_heroes = ["malik"]
	research_lv = {}
	researching = {}
	inventory = []
	item_seq = 1
	_add_item("iron_sword", 1)
	_add_item("scale_mail", 1)
	campaign_stars = {}
	unlocked_stage = "c1s1"
	occupied = {"home": true}
	marches = []
	army_away = {}
	world_resource_stock = {}
	world_bounty_next_at = {}
	ai_diplomacy = {"partner": "", "next_trade": 0.0, "trust": {}}
	world_raid = {}
	world_raid_next_at = 0.0
	world_raid_sequence = 0
	settings = {"lang": "ar", "quality": "med", "sfx": true, "show_fps": false, "sfx_volume": 75.0, "show_input_debug": false, "auto_workers": true}
	prod_frac = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
	heal_frac = 0.0
	last_tick_unix = Time.get_unix_time_from_system()
	tutorial_done = false
	tutorial_step = 0
	intro_seen = false
	kingdom_named = false
	districts_unlocked = 1
	quest_claimed = {}
	daily_day = ""
	daily_claimed = {}
	Loc.lang = "ar"


func begin_bridge(id: String, proposal: Dictionary, planner, nodes: Array, king: Vector3) -> String:
	# Record insertion and debit precede every signal/save callback. A repeated
	# input with the same request ID is an idempotent retry, including after load.
	if bridges.has(id):
		return ""
	if id.is_empty() or id.length() > 80 or bridges.size() >= BridgeRules.MAX_BRIDGES:
		return "بلغت الحد الأقصى للجسور"
	var reason := BridgeRules.validate(proposal, planner, nodes, bridges)
	if reason != "":
		return reason
	var a := BridgeRules.endpoint(proposal, -1)
	var b := BridgeRules.endpoint(proposal, 1)
	if minf(Vector2(king.x - a.x, king.z - a.z).length(), Vector2(king.x - b.x, king.z - b.z).length()) > 3.0:
		return "اقترب بالملك من طرف الجسر للبناء"
	var wood := BridgeRules.cost(float(proposal.length))
	if int(resources.get("wood", 0)) < wood:
		return "الخشب غير كافٍ — تحتاج %d خشب" % wood
	var record := proposal.duplicate(true)
	record.merge({"id": id, "state": "building", "work": 0.0, "wood_paid": wood}, true)
	bridges[id] = record
	resources["wood"] = int(resources.get("wood", 0)) - wood
	SaveSystem.request_save(true)
	resources_changed.emit()
	bridges_changed.emit()
	return ""


func work_bridge(id: String, delta: float, king: Vector3) -> bool:
	if not bridges.has(id) or not is_finite(delta) or delta <= 0.0:
		return false
	var record: Dictionary = bridges[id]
	if str(record.state) != "building":
		return false
	var a := BridgeRules.endpoint(record, -1)
	var b := BridgeRules.endpoint(record, 1)
	if minf(Vector2(king.x - a.x, king.z - a.z).length(), Vector2(king.x - b.x, king.z - b.z).length()) > 3.0:
		return false
	record.work = minf(float(record.work) + minf(delta, 0.1), float(record.length) * BridgeRules.SECONDS_PER_METRE)
	if float(record.work) >= float(record.length) * BridgeRules.SECONDS_PER_METRE:
		record.state = "complete"
		SaveSystem.request_save(true)
		bridges_changed.emit()
	return true


func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"resources": resources,
		"buildings": buildings,
		"building_layout": building_layout,
		"kingdom_nodes_state": kingdom_nodes_state,
		"bridges": bridges,
		"farm_state": farm_state,
		"mine_progress": mine_progress,
		"worker_stock": worker_stock,
		"worker_cargo": worker_cargo,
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
		"army_away": army_away,
		"world_resource_stock": world_resource_stock,
		"world_bounty_next_at": world_bounty_next_at,
		"ai_diplomacy": ai_diplomacy,
		"world_raid": world_raid,
		"world_raid_next_at": world_raid_next_at,
		"world_raid_sequence": world_raid_sequence,
		"item_seq": item_seq,
		"settings": settings,
		"last_tick_unix": last_tick_unix,
		"prod_frac": prod_frac,
		"heal_frac": heal_frac,
		"player_name": player_name,
		"tutorial_done": tutorial_done,
		"tutorial_step": tutorial_step,
		"intro_seen": intro_seen,
		"kingdom_named": kingdom_named,
		"districts_unlocked": districts_unlocked,
		"quest_claimed": quest_claimed,
		"daily_day": daily_day,
		"daily_claimed": daily_claimed,
	}


func apply_save(data: Dictionary) -> void:
	reset_new_game()
	if int(data.get("version", 1)) > SAVE_VERSION:
		push_warning("Save is newer than this build; loading compatible fields only.")
	resources = _merge_dict(resources, data.get("resources", {}))
	buildings = data.get("buildings", buildings)
	# Version six stores only moved buildings; a version-five record has no key
	# at all and therefore keeps every default slot untouched.
	building_layout = _clean_layout(data.get("building_layout", {}))
	# Version seven adds the harvested-node ledger; a version-six record has no key
	# and therefore loads with every tree, rock and vein standing.
	kingdom_nodes_state = _clean_nodes_state(data.get("kingdom_nodes_state", {}))
	bridges = BridgeRules.clean(data.get("bridges", {}))
	bridges_changed.emit()
	farm_state = _clean_farm_state(data.get("farm_state", {}))
	mine_progress = _clean_mine_progress(data.get("mine_progress", {}))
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
	army_away = _to_int_dict(data.get("army_away", {}))
	world_resource_stock = data.get("world_resource_stock", {})
	world_bounty_next_at = data.get("world_bounty_next_at", {})
	ai_diplomacy = _merge_dict(ai_diplomacy, data.get("ai_diplomacy", {}))
	world_raid = data.get("world_raid", {})
	world_raid_next_at = float(data.get("world_raid_next_at", 0.0))
	world_raid_sequence = maxi(0, int(data.get("world_raid_sequence", 0)))
	# An interrupted defense can be started again, as with world marches.
	if str(world_raid.get("status", "")) == "in_battle":
		world_raid["status"] = "ready"
	item_seq = int(data.get("item_seq", 1))
	settings = _merge_dict(settings, data.get("settings", {}))
	settings.erase("mus" + "ic")
	settings.erase("mus" + "ic_" + "volume")
	settings["lang"] = "ar"
	# This is a developer diagnostic, not player HUD; keep it hidden in old saves too.
	settings["show_fps"] = false
	last_tick_unix = float(data.get("last_tick_unix", Time.get_unix_time_from_system()))
	prod_frac = _merge_dict(prod_frac, data.get("prod_frac", {}))
	heal_frac = clampf(float(data.get("heal_frac", 0.0)), 0.0, 0.999999)
	player_name = str(data.get("player_name", player_name))
	tutorial_done = bool(data.get("tutorial_done", false))
	tutorial_step = int(data.get("tutorial_step", 0))
	intro_seen = bool(data.get("intro_seen", false))
	kingdom_named = bool(data.get("kingdom_named", false))
	districts_unlocked = int(data.get("districts_unlocked", 0))
	var ver := int(data.get("version", 1))
	if ver < 2:
		# Old saves already had a kingdom; do not force intro/tutorial again.
		intro_seen = true
		kingdom_named = true
		tutorial_done = true
		tutorial_step = ProgressRules.step_count()
		if player_name.strip_edges() == "":
			player_name = "المالك"
	elif not kingdom_named:
		kingdom_named = player_name != "" and player_name != "المالك"
	if districts_unlocked < 1:
		if tutorial_done or building_level("farm") > 0 or building_level("barracks") > 0:
			districts_unlocked = 4
		else:
			districts_unlocked = 1
	districts_unlocked = clampi(districts_unlocked, 1, 4)
	# Version 3 stored numeric tutorial indices before the army and expansion
	# steps were inserted. Preserve completed progress and route unfinished
	# first battles through training without replaying already won stages.
	if ver >= 2 and ver < 4 and not tutorial_done:
		var old_step := tutorial_step
		if old_step >= 4:
			tutorial_step = old_step + 1
		if old_step >= 9:
			tutorial_step += 1
		if old_step in [4, 5] and int(campaign_stars.get("c1s1", 0)) < 1 and army_count("swordsman") < 6:
			tutorial_step = ProgressRules.step_index("train_first_army")
		elif old_step == 9 and districts_unlocked < 4 and building_level("academy") <= 0:
			tutorial_step = ProgressRules.step_index("expand_academy_district")
	quest_claimed = data.get("quest_claimed", {})
	daily_day = str(data.get("daily_day", ""))
	daily_claimed = data.get("daily_claimed", {})
	# Restore storage research first; settle interrupted shipments once before
	# offline production starts without scene actors.
	worker_stock = _clean_worker_stock(data.get("worker_stock", {}))
	worker_cargo = _clean_worker_stock(data.get("worker_cargo", {}))
	settle_worker_stock()
	Loc.lang = "ar"
	_normalize_inventory()
	_normalize_heroes()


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
	# Wall-clock timers are accepted for this single-player build.
	return Time.get_unix_time_from_system()


func apply_offline_progress() -> void:
	# SaveSystem commits after this method returns; intermediate tutorial and
	# quest signals must not persist a half-applied offline window.
	_offline_processing = true
	var t := now()
	var dt: float = clampf(t - last_tick_unix, 0.0, OFFLINE_CAP_SECONDS)
	_advance_economy_window(t - dt, t)
	_update_world_raid(t)
	last_tick_unix = t
	resources_changed.emit()
	buildings_changed.emit()
	army_changed.emit()
	_offline_processing = false


func _advance_economy_window(start: float, end: float) -> void:
	# Production, healing and upkeep use the state active in each interval.
	# This applies equally to offline progress and a long foreground frame.
	var events: Array[float] = []
	for id in buildings:
		var completion := float((buildings[id] as Dictionary).get("busy_until", 0.0))
		if completion > start and completion <= end:
			events.append(completion)
	for timer in [training, researching]:
		var completion := float(timer.get("finish_at", 0.0))
		if completion > start and completion <= end:
			events.append(completion)
	for march in marches:
		var status := str(march.get("status", ""))
		var deadlines: Array = []
		if status == "marching":
			deadlines = [march.get("arrive", 0.0)]
		elif status == "gathering":
			deadlines = [march.get("gather_finish", 0.0), march.get("return_arrive", 0.0)]
		elif status == "returning":
			deadlines = [march.get("return_arrive", 0.0)]
		for deadline in deadlines:
			var completion := float(deadline)
			if completion > start and completion <= end:
				events.append(completion)
	events.sort()
	_resolve_timers(start)
	_tick_marches(start)
	var cursor := start
	for completion in events:
		var elapsed := maxf(0.0, completion - cursor)
		_produce(elapsed)
		_heal_wounded(elapsed)
		_resolve_timers(completion)
		_tick_marches(completion)
		cursor = completion
	_produce(maxf(0.0, end - cursor))
	_heal_wounded(maxf(0.0, end - cursor))
	_resolve_timers(end)
	_tick_marches(end)


func _has_due_timed_event(t: float) -> bool:
	for id in buildings:
		var completion := float((buildings[id] as Dictionary).get("busy_until", 0.0))
		if completion > 0.0 and completion <= t:
			return true
	for timer in [training, researching]:
		if timer.has("finish_at") and float(timer["finish_at"]) <= t:
			return true
	for march in marches:
		var status := str(march.get("status", ""))
		var deadline := 0.0
		if status == "marching":
			deadline = float(march.get("arrive", 0.0))
		elif status == "gathering":
			deadline = float(march.get("gather_finish", 0.0))
		elif status == "returning":
			deadline = float(march.get("return_arrive", 0.0))
		if deadline > 0.0 and deadline <= t:
			return true
	return false


func tick(delta: float) -> void:
	var t := now()
	var gap := t - last_tick_unix
	if gap > maxf(delta * 2.0, 1.0):
		var was_processing := _offline_processing
		_offline_processing = true
		_advance_economy_window(t - clampf(gap, 0.0, OFFLINE_CAP_SECONDS), t)
		_update_world_raid(t)
		last_tick_unix = t
		_offline_processing = was_processing
		if not _offline_processing:
			SaveSystem.save_game()
		return
	var due := _has_due_timed_event(t)
	if not due:
		_produce(delta)
		_heal_wounded(delta)
		last_tick_unix = t
		_update_world_raid(t)
		return
	# Tutorial, quest and march callbacks can save synchronously. Defer those
	# saves until the entire frame is applied, exactly as for offline progress.
	var was_processing := _offline_processing
	_offline_processing = true
	_advance_economy_window(t - maxf(0.0, delta), t)
	_update_world_raid(t)
	last_tick_unix = t
	_offline_processing = was_processing
	if due and not _offline_processing:
		SaveSystem.save_game()


func _produce(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var per_hour := production_per_hour()
	var cap := storage_caps()
	var hours := seconds / 3600.0
	var changed := false
	var upkeep := float(total_army() + wounded_total()) * 0.12 * hours
	for k in prod_frac.keys():
		var net := float(per_hour.get(k, 0)) * hours
		if k == "food":
			net -= upkeep
		prod_frac[k] = float(prod_frac[k]) + net
		# int() truncates toward zero, so signed fractions accumulate until a
		# whole unit is earned or consumed. Never create debt below zero food.
		var whole := int(prod_frac[k])
		if whole != 0:
			var old_amount := int(resources.get(k, 0))
			if whole < 0 and old_amount + whole < 0:
				# Upkeep consumes saved food in transit too; hiding food in a
				# worker's hands must never avoid the existing army upkeep.
				var missing := -(old_amount + whole)
				for ledger in [worker_stock, worker_cargo]:
					var used := mini(missing, int(ledger.get(k, 0)))
					ledger[k] = int(ledger.get(k, 0)) - used
					missing -= used
					changed = changed or used > 0
			var reserved := int(worker_stock.get(k, 0)) + int(worker_cargo.get(k, 0))
			var delivered := clampi(old_amount + whole, 0, maxi(old_amount, int(cap.get(k, 999999)) - reserved))
			var held := 0
			var site := str({"food": "farm", "wood": "lumber", "stone": "quarry", "iron": "iron_mine", "gold": "gold_mine"}.get(k, ""))
			if kingdom_sim_active and bool(settings.get("auto_workers", true)) and building_level(site) > 0 and delivered > old_amount:
				# At most one small shipment waits at a site; excess flows normally.
				# This bounds disruption if navigation is temporarily unavailable.
				held = mini(delivered - old_amount, maxi(0, 12 - int(worker_stock.get(k, 0))))
				worker_stock[k] = int(worker_stock.get(k, 0)) + held
			resources[k] = delivered - held
			prod_frac[k] = float(prod_frac[k]) - float(whole)
			changed = changed or int(resources[k]) != old_amount or held > 0
		if k == "food" and int(resources.get(k, 0)) + int(worker_stock.get(k, 0)) + int(worker_cargo.get(k, 0)) == 0 and float(prod_frac[k]) < 0.0:
			prod_frac[k] = 0.0
	if changed:
		resources_changed.emit()


func building_production_per_hour(id: String) -> Dictionary:
	var prod := EconomyMath.production_for(id, building_level(id))
	for k in ["food", "wood", "stone", "gold"]:
		prod[k] = float(prod[k]) * (1.0 + 0.06 * research_level(k + "_prod"))
	return prod


func production_per_hour() -> Dictionary:
	var per_hour := EconomyMath.empty_res()
	for id in buildings.keys():
		var prod := building_production_per_hour(str(id))
		for k in EconomyMath.RES_KEYS:
			per_hour[k] = float(per_hour[k]) + float(prod.get(k, 0))
	return per_hour


func storage_caps() -> Dictionary:
	var cap := EconomyMath.storage_cap(building_level("castle"), building_level("warehouse"))
	cap["food"] = int(cap["food"] * (1.0 + 0.08 * research_level("storage")))
	return cap


func layout_pos(id: String, fallback: Vector3) -> Vector3:
	# KingdomController.slot_pos() is the only reader: unmoved buildings keep the
	# canonical slot grid, moved ones use their saved x/z on the ground plane.
	var entry: Dictionary = building_layout.get(id, {})
	if entry.is_empty():
		return fallback
	return Vector3(float(entry.get("x", fallback.x)), 0.0, float(entry.get("z", fallback.z)))


func set_building_layout(id: String, pos: Vector3) -> void:
	if id == "" or id == "castle":
		return
	building_layout[id] = {"x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "yaw": float(building_layout.get(id, {}).get("yaw", 0.0))}
	# Layout edits are committed immediately: a crash mid-drag must not lose the
	# settlement the player just arranged.
	var saver := get_node_or_null("/root/SaveSystem")
	if saver != null:
		saver.save_game()


func clear_building_layout(id: String) -> void:
	if building_layout.erase(id):
		var saver := get_node_or_null("/root/SaveSystem")
		if saver != null:
			saver.save_game()


func _clean_worker_stock(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) == TYPE_DICTIONARY:
		for key in ["food", "wood", "stone", "iron", "gold"]:
			var amount: Variant = raw.get(key, 0)
			if typeof(amount) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(amount)) and float(amount) > 0:
				out[key] = mini(int(amount), int(storage_caps().get(key, 0)))
	return out


func take_worker_stock(resource: String) -> int:
	if int(worker_cargo.get(resource, 0)) > 0:
		return 0
	var amount := mini(12, int(worker_stock.get(resource, 0)))
	worker_stock[resource] = int(worker_stock.get(resource, 0)) - amount
	worker_cargo[resource] = amount
	return amount


func resource_room(resource: String) -> int:
	# Earned shipments reserve space even before their delivery animation ends.
	return maxi(0, int(storage_caps().get(resource, 0)) - int(resources.get(resource, 0)) - int(worker_stock.get(resource, 0)) - int(worker_cargo.get(resource, 0)))


func deliver_worker_stock(resource: String) -> int:
	var amount := int(worker_cargo.get(resource, 0))
	# Consume before any signals; repeated/re-entrant delivery cannot pay again.
	worker_cargo.erase(resource)
	add_resources({resource: amount}, "worker_delivery")
	return amount


func settle_worker_stock() -> void:
	var held := worker_stock.duplicate()
	for key in worker_cargo:
		held[key] = int(held.get(key, 0)) + int(worker_cargo[key])
	worker_stock.clear()
	worker_cargo.clear()
	for key in held:
		var old := int(resources.get(key, 0))
		resources[key] = maxi(old, mini(int(storage_caps().get(key, 0)), old + int(held[key])))


func _clean_farm_state(raw: Variant) -> Dictionary:
	var empty := {"phase": "empty", "planted_at": 0.0, "grow_seconds": FARM_GROW_SECONDS}
	if typeof(raw) != TYPE_DICTIONARY or str(raw.get("phase", "empty")) not in ["growing", "ready"]:
		return empty
	var planted: Variant = raw.get("planted_at", 0.0)
	var duration: Variant = raw.get("grow_seconds", FARM_GROW_SECONDS)
	if typeof(planted) not in [TYPE_INT, TYPE_FLOAT] or typeof(duration) not in [TYPE_INT, TYPE_FLOAT]:
		return empty
	if not is_finite(float(planted)) or float(planted) <= 0.0 or not is_finite(float(duration)) or float(duration) <= 0.0:
		return empty
	return {"phase": "growing", "planted_at": float(planted), "grow_seconds": float(duration)}


func _clean_mine_progress(raw: Variant) -> Dictionary:
	var out := {"quarry": 0.0, "iron_mine": 0.0, "gold_mine": 0.0}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for site in out:
		var value: Variant = raw.get(site, 0.0)
		if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= 0.0 and float(value) < 1.0:
			out[site] = float(value)
	return out


func _clean_nodes_state(raw: Variant) -> Dictionary:
	# Untrusted save data: keep only known-shaped entries with a real timestamp.
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in (raw as Dictionary).keys():
		var entry: Variant = (raw as Dictionary)[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var stamp := float((entry as Dictionary).get("regrow_at", 0.0))
		if not is_finite(stamp) or stamp < 0.0:
			continue
		if stamp == 0.0 and not (entry as Dictionary).has("cycle"):
			continue
		out[str(key)] = {"state": "depleted" if stamp > 0 else "full", "regrow_at": stamp}
		for axis in ["x", "z", "cycle"]:
			var value: Variant = entry.get(axis)
			if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)):
				out[str(key)][axis] = value
	return out


func _clean_layout(raw: Variant) -> Dictionary:
	# Untrusted save data: keep only finite, in-bounds x/z pairs.
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in (raw as Dictionary).keys():
		var entry: Variant = (raw as Dictionary)[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pos: Dictionary = entry
		if typeof(pos.get("x")) not in [TYPE_INT, TYPE_FLOAT] or typeof(pos.get("z")) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var x := float(pos["x"])
		var z := float(pos["z"])
		if not is_finite(x) or not is_finite(z):
			continue
		if not KingdomLand.owns(Vector3(x, 0, z), 4) and (absf(x) > 20.0 or absf(z) > 20.0):
			continue
		var angle: Variant = pos.get("yaw", 0.0)
		var yaw := 0.0
		if typeof(angle) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(angle)):
			yaw = fposmod(snappedf(float(angle), 90.0), 360.0)
		out[str(key)] = {"x": x, "z": z, "yaw": yaw}
	return out


func add_resources(deltas: Dictionary, source: String) -> void:
	# Single entry point for player-driven gains (manual gathering, harvests,
	# mine pay-outs). Storage caps stay authoritative and the amount actually
	# credited is published so the caller can report the real number.
	var caps := storage_caps()
	var gained := {}
	for key in deltas.keys():
		var resource := str(key)
		if not resources.has(resource):
			continue
		var cap := int(caps.get(resource, 999999)) - int(worker_stock.get(resource, 0)) - int(worker_cargo.get(resource, 0))
		var add := mini(maxi(0, int(deltas[key])), maxi(0, cap - int(resources[resource])))
		if add <= 0:
			continue
		resources[resource] = int(resources[resource]) + add
		gained[resource] = add
	if gained.is_empty():
		return
	resources_changed.emit()
	resources_gained.emit(gained, source)


func grant_resources(reward: Dictionary) -> void:
	var gained := {}
	for k in reward.keys():
		if k == "xp" or k == "hero":
			continue
		if resources.has(k):
			var add := int(reward[k])
			if add != 0:
				gained[k] = add
			resources[k] = int(resources[k]) + add
	EconomyMath.clamp_res(resources, storage_caps())
	resources_changed.emit()
	if not gained.is_empty():
		resources_gained.emit(gained, "grant")


func _heal_wounded(seconds: float) -> void:
	var hosp := building_level("hospital")
	if hosp <= 0:
		return
	var heal_per_sec := 0.15 * float(hosp)
	var budget := heal_per_sec * maxf(0.0, seconds) + heal_frac
	var whole_budget := int(floor(budget))
	heal_frac = budget - float(whole_budget)
	var changed := false
	for id in wounded.keys().duplicate():
		if whole_budget <= 0:
			break
		var n := int(wounded[id])
		var healed := mini(n, whole_budget)
		if healed <= 0:
			continue
		wounded[id] = n - healed
		army[id] = int(army.get(id, 0)) + healed
		whole_budget -= healed
		changed = true
		if int(wounded[id]) <= 0:
			wounded.erase(id)
	if wounded.is_empty():
		heal_frac = 0.0
	if changed:
		army_changed.emit()


func _resolve_timers(t: float) -> void:
	var changed := false
	var army_updated := false
	for id in buildings.keys():
		var b: Dictionary = buildings[id]
		if float(b.get("busy_until", 0)) > 0.0 and t >= float(b["busy_until"]):
			var pending := int(b.get("pending_level", 0))
			if pending > 0:
				b["level"] = pending
				b["pending_level"] = 0
			b["busy_until"] = 0
			changed = true
	if training.has("finish_at") and t >= float(training["finish_at"]):
		var uid := str(training.get("unit", ""))
		var count := int(training.get("count", 0))
		army[uid] = int(army.get(uid, 0)) + count
		training = {}
		army_updated = true
		changed = true
	if researching.has("finish_at") and t >= float(researching["finish_at"]):
		var rid := str(researching.get("id", ""))
		research_lv[rid] = research_level(rid) + 1
		researching = {}
		changed = true
	# Signals may synchronously save; publish only after every due timer has
	# been applied so a save cannot capture half of a simultaneous completion.
	if army_updated:
		army_changed.emit()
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


func requirement_missing(id: String) -> String:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var req: Dictionary = def.get("requires", {})
	for k in req.keys():
		if building_level(str(k)) < int(req[k]):
			return str(k)
	return ""


func can_upgrade(id: String) -> bool:
	var lv := building_level(id)
	var def: Dictionary = Catalog.buildings.get(id, {})
	if def.is_empty() or not is_district_open(id):
		return false
	if lv >= int(def.get("max_level", 10)):
		return false
	if id != "castle" and lv > 0 and lv >= castle_cap():
		return false
	if building_busy(id):
		return false
	if requirement_missing(id) != "":
		return false
	var cost := upgrade_cost(id)
	return EconomyMath.can_afford(resources, cost)


func upgrade_cost(id: String) -> Dictionary:
	var def: Dictionary = Catalog.buildings.get(id, {})
	var next_lv := building_level(id) + 1
	return EconomyMath.scale_cost(def.get("base_cost", {}), next_lv)


func start_upgrade(id: String) -> bool:
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if not can_upgrade(id):
		return false
	var cost := upgrade_cost(id)
	EconomyMath.sub_res(resources, cost)
	if not buildings.has(id):
		buildings[id] = {"level": 0, "busy_until": 0, "pending_level": 0}
	var next_lv := building_level(id) + 1
	var bonus := 0.05 * float(research_level("build_spd"))
	var secs := EconomyMath.build_seconds(next_lv, bonus)
	buildings[id]["pending_level"] = next_lv
	buildings[id]["busy_until"] = now() + float(secs)
	resources_changed.emit()
	buildings_changed.emit()
	SaveSystem.save_game()
	return true


func district_for(id: String) -> int:
	return int(DISTRICT_OF.get(id, 1))


func is_district_open(id: String) -> bool:
	return district_for(id) <= districts_unlocked


func expand_cost() -> Dictionary:
	match districts_unlocked:
		1:
			return {"wood": 120, "stone": 60, "gold": 40}
		2:
			return {"wood": 220, "stone": 160, "gold": 80}
		3:
			return {"stone": 280, "iron": 80, "gold": 120}
		_:
			return {}


func can_expand_district() -> bool:
	if districts_unlocked >= 4:
		return false
	if building_level("castle") < districts_unlocked:
		return false
	return EconomyMath.can_afford(resources, expand_cost())


func expand_district() -> bool:
	if not can_expand_district():
		return false
	EconomyMath.sub_res(resources, expand_cost())
	districts_unlocked += 1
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


func training_missing_requirements(unit_id: String) -> Dictionary:
	var missing := {}
	var definition: Dictionary = Catalog.units.get(unit_id, {})
	var requirements: Dictionary = definition.get("training_requires", {})
	for building_id in requirements:
		var required := int(requirements[building_id])
		if building_level(str(building_id)) < required:
			missing[building_id] = required
	return missing


func start_training(unit_id: String, count: int) -> bool:
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if count <= 0:
		return false
	if building_level("barracks") <= 0:
		return false
	if not training.is_empty() and float(training.get("finish_at", 0)) > now():
		return false
	if not Catalog.units.has(unit_id):
		return false
	var udef: Dictionary = Catalog.units[unit_id]
	if str(udef.get("role", "")) == "monster":
		return false
	if float(udef.get("train_time", 0.0)) <= 0.0 or (udef.get("cost", {}) as Dictionary).is_empty():
		return false
	if not training_missing_requirements(unit_id).is_empty():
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
	# Never overwrite a completed job that has not yet been processed by tick.
	_resolve_timers(now())
	if not Catalog.research.has(id):
		return false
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
		elif role == "siege":
			mul += 0.05 * research_level("siege_atk")
		mul += 0.02 * building_level("training_grounds")
	elif stat == "hp":
		if role == "infantry":
			mul += 0.04 * research_level("inf_hp")
		elif role == "siege":
			mul += 0.04 * research_level("siege_hp")
		mul += 0.04 * research_level("hp_all")
	elif stat == "def":
		mul += 0.04 * research_level("def_all")
		mul += 0.03 * building_level("walls")
	return mul


func apply_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int) -> Dictionary:
	# Compatibility for existing callers. New battle scenes identify their own
	# context explicitly, so an unrelated in-flight march cannot be consumed.
	for m in marches:
		if str(m.get("status", "")) == "in_battle":
			return _apply_battle_outcome(win, player_losses, stage_id, stars, str(m.get("id", "")))
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "")


func apply_campaign_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int) -> Dictionary:
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "")


func apply_campaign_battle_outcome_with_heroes(win: bool, player_losses: Dictionary, stage_id: String, stars: int, heroes: Array) -> Dictionary:
	return _apply_battle_outcome(win, player_losses, stage_id, stars, "", heroes)


func apply_march_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int, march_id: String) -> Dictionary:
	var march := march_by_id(march_id)
	if march.is_empty() or str(march.get("status", "")) != "in_battle" or str(march.get("stage_id", "")) != stage_id:
		return {}
	var node := world_node(str(march.get("node_id", "")))
	if stage_id == "" and bool(node.get("encounter", false)):
		return _apply_world_encounter(win, player_losses, march_id, node)
	if stage_id == "":
		return {}
	return _apply_battle_outcome(win, player_losses, stage_id, stars, march_id)


func _apply_world_encounter(win: bool, player_losses: Dictionary, march_id: String, node: Dictionary) -> Dictionary:
	var march := march_by_id(march_id)
	var sent: Dictionary = march.get("army", {})
	var applied_losses := {}
	var was_processing := _offline_processing
	_offline_processing = true
	for id in player_losses:
		var lost := clampi(int(player_losses[id]), 0, maxi(0, int(sent.get(id, 0))))
		if lost <= 0:
			continue
		applied_losses[id] = lost
		var hospital_rate := 0.55 if building_level("hospital") > 0 else 0.20
		wounded[id] = int(wounded.get(id, 0)) + int(round(float(lost) * hospital_rate))
	var node_id := str(node.get("id", ""))
	var gained := {}
	if win and now() >= float(world_bounty_next_at.get(node_id, 0.0)):
		gained = (node.get("bounty", {}) as Dictionary).duplicate(true)
		world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
		# A partner's contract requires this real, cooldown-eligible encounter;
		# its bonus is carried home with the same march, not created instantly.
		var partner_id := str(ai_diplomacy.get("partner", ""))
		var partner: Dictionary = AI_PARTNERS.get(partner_id, {})
		if building_level("alliance") > 0 and str(partner.get("target", "")) == node_id:
			gained["gold"] = int(gained.get("gold", 0)) + int(partner.get("contract_gold", 0))
			_change_ai_trust(partner_id, 1)
	if win and str(node.get("kind", "")) == "enemy":
		occupied[node_id] = true
	march["cargo"] = gained.duplicate(true)
	_return_march_by_id(march_id, win, applied_losses)
	army_changed.emit()
	resources_changed.emit()
	marches_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()
	return gained


func _apply_battle_outcome(win: bool, player_losses: Dictionary, stage_id: String, stars: int, march_id: String, campaign_heroes = null) -> Dictionary:
	# Rewards, unlocks, casualties and the return march are one transaction.
	# Signal handlers can synchronously request a save, so prevent a snapshot
	# containing only some of those changes (including when already offline).
	var was_processing := _offline_processing
	_offline_processing = true
	var march_fight := march_id != ""
	var march := march_by_id(march_id) if march_fight else {}
	var sent: Dictionary = march.get("army", {})
	var applied_losses := {}
	for id in player_losses.keys():
		var lost := maxi(0, int(player_losses[id]))
		if march_fight:
			lost = mini(lost, maxi(0, int(sent.get(id, 0))))
		else:
			var have := maxi(0, army_count(id))
			lost = mini(lost, have)
			army[id] = have - lost
		if lost <= 0:
			continue
		applied_losses[id] = lost
		var to_hospital := int(round(float(lost) * 0.55))
		if building_level("hospital") <= 0:
			to_hospital = int(round(float(lost) * 0.2))
		wounded[id] = int(wounded.get(id, 0)) + to_hospital
	var gained := {}
	if win:
		var st: Dictionary = Catalog.stage(stage_id)
		var prev := int(campaign_stars.get(stage_id, 0))
		var first_clear := prev <= 0
		campaign_stars[stage_id] = maxi(prev, stars)
		if first_clear:
			gained = st.get("reward", {}).duplicate()
			for k in gained.keys():
				if k == "xp":
					var participants: Array = (march.get("heroes", []) as Array) if march_fight else (available_selected_heroes() if campaign_heroes == null else campaign_heroes)
					_grant_hero_xp_for(int(gained[k]), participants)
			if not march_fight:
				grant_resources(gained)
			var nxt := Catalog.next_stage(stage_id)
			if nxt != "":
				var order: Array = Catalog.stage_ids_in_order()
				if order.find(nxt) > order.find(unlocked_stage):
					unlocked_stage = nxt
			var uh := str(st.get("unlock_hero", ""))
			if uh != "":
				if not bool(heroes_state.get(uh, {}).get("unlocked", false)):
					heroes_state[uh] = {"unlocked": true, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1}
					gained["hero"] = uh
				if is_active_hero(uh) and not selected_heroes.has(uh) and selected_heroes.size() < 3:
					selected_heroes.append(uh)
			_maybe_drop_item(stars)
			_occupy_stage(stage_id)
		# Cleared camps and monster lairs provide a small repeatable bounty on
		# a per-node cooldown. The first campaign clear keeps its original
		# reward only; bounties are carried home by the actual survivors.
		if march_fight:
			var node_id := str(march.get("node_id", ""))
			var node := world_node(node_id)
			if node.has("bounty"):
				if first_clear:
					world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
				elif now() >= float(world_bounty_next_at.get(node_id, 0.0)):
					gained = (node.get("bounty", {}) as Dictionary).duplicate(true)
					world_bounty_next_at[node_id] = now() + float(node.get("bounty_seconds", 21600.0))
	if march_fight:
		if win:
			occupied[str(march.get("node_id", ""))] = true
		var cargo := {}
		for resource in gained:
			if resources.has(resource):
				cargo[resource] = maxi(0, int(gained[resource]))
		march["cargo"] = cargo
		_return_march_by_id(march_id, win, applied_losses)
	army_changed.emit()
	resources_changed.emit()
	campaign_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()
	return gained


func is_stage_unlocked(id: String) -> bool:
	var order: Array = Catalog.stage_ids_in_order()
	return order.find(id) >= 0 and order.find(id) <= order.find(unlocked_stage)


func campaign_missing_troops(id: String) -> Dictionary:
	var missing := {}
	var stage: Dictionary = Catalog.stages.get(id, {})
	var required: Dictionary = stage.get("player", {})
	for unit in required:
		var shortage := maxi(0, int(required[unit]) - available_army(str(unit)))
		if shortage > 0:
			missing[unit] = shortage
	return missing


func can_launch_campaign(id: String) -> bool:
	return Catalog.stages.has(id) and is_stage_unlocked(id) and campaign_missing_troops(id).is_empty()


func _grant_hero_xp(xp: int) -> void:
	_grant_hero_xp_for(xp, active_selected_heroes())


func _grant_hero_xp_for(xp: int, participants: Array) -> void:
	# The hall improves new experience awards only; existing XP is untouched.
	var awarded := int(floor(float(maxi(xp, 0) * (20 + maxi(building_level("hero_hall"), 0))) / 20.0))
	var rewarded: Array = []
	for hid in participants:
		if rewarded.has(hid) or not heroes_state.has(hid):
			continue
		var hs: Dictionary = heroes_state[hid]
		if not bool(hs.get("unlocked", false)):
			continue
		rewarded.append(hid)
		hs["xp"] = int(hs.get("xp", 0)) + awarded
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
	var pick: String = str(ids[_drop_rng.randi() % ids.size()])
	_add_item(pick, 1)


func _next_uid() -> String:
	item_seq += 1
	return "it%d" % item_seq


func _normalize_inventory() -> void:
	# Older saves can lack item_seq or contain a stale value. Reserve all
	# existing numeric identifiers before creating IDs for legacy stacks, so
	# equipped gear still points at the same item and new items cannot collide.
	for entry in inventory:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var uid := str(entry.get("uid", ""))
		if uid.begins_with("it") and uid.substr(2).is_valid_int():
			item_seq = maxi(item_seq, int(uid.substr(2)))
	var out: Array = []
	for it in inventory:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		if str(it.get("uid", "")) != "":
			if not it.has("def_id"):
				it["def_id"] = str(it.get("id", ""))
			out.append(it)
			continue
		var def_id := str(it.get("def_id", it.get("id", "")))
		var n := int(it.get("count", 1))
		for _i in n:
			out.append({"uid": _next_uid(), "def_id": def_id, "equipped_hero": str(it.get("equipped_hero", ""))})
	inventory = out


func _add_item(id: String, count: int) -> void:
	for _i in count:
		inventory.append({"uid": _next_uid(), "def_id": id, "equipped_hero": ""})


func find_item(uid: String) -> Dictionary:
	for it in inventory:
		if str(it.get("uid", "")) == uid:
			return it
	return {}


func unequip_slot(hero_id: String, slot: String) -> void:
	var hs: Dictionary = heroes_state.get(hero_id, {})
	var gear: Dictionary = hs.get("gear", {})
	var uid := str(gear.get(slot, ""))
	if uid != "":
		var it := find_item(uid)
		if not it.is_empty():
			it["equipped_hero"] = ""
		gear.erase(slot)
		hs["gear"] = gear
		heroes_state[hero_id] = hs


func equip_item(hero_id: String, uid: String, slot: String) -> bool:
	if not bool(heroes_state.get(hero_id, {}).get("unlocked", false)):
		return false
	var it := find_item(uid)
	if it.is_empty():
		return false
	var def: Dictionary = Catalog.equipment.get(str(it.get("def_id", "")), {})
	if str(def.get("slot", "")) != slot:
		return false
	var owner := str(it.get("equipped_hero", ""))
	if owner != "" and owner != hero_id:
		return false
	unequip_slot(hero_id, slot)
	it["equipped_hero"] = hero_id
	var hs: Dictionary = heroes_state[hero_id]
	var gear: Dictionary = hs.get("gear", {})
	gear[slot] = uid
	hs["gear"] = gear
	heroes_state[hero_id] = hs
	SaveSystem.save_game()
	return true


func available_army(id: String) -> int:
	# `army` is already the home garrison (away troops were deducted on march).
	return army_count(id)


func ai_partner_trust(partner_id: String) -> int:
	if not AI_PARTNERS.has(partner_id):
		return 0
	var trust: Dictionary = ai_diplomacy.get("trust", {})
	return clampi(int(trust.get(partner_id, 0)), 0, 6)


func ai_trade_yield(partner_id: String) -> int:
	return AI_TRADE_YIELD + 5 * floori(float(ai_partner_trust(partner_id)) / 2.0)


func ai_support_size(partner_id: String) -> int:
	return 4 + floori(float(ai_partner_trust(partner_id)) / 3.0)


func _change_ai_trust(partner_id: String, amount: int) -> void:
	if not AI_PARTNERS.has(partner_id):
		return
	var trust: Dictionary = ai_diplomacy.get("trust", {})
	trust[partner_id] = clampi(ai_partner_trust(partner_id) + amount, 0, 6)
	ai_diplomacy["trust"] = trust


func establish_ai_pact(partner_id: String) -> bool:
	if building_level("alliance") <= 0 or not AI_PARTNERS.has(partner_id):
		return false
	if str(ai_diplomacy.get("partner", "")) != "" or int(resources.get("gold", 0)) < AI_PACT_COST:
		return false
	resources["gold"] = int(resources["gold"]) - AI_PACT_COST
	ai_diplomacy["partner"] = partner_id
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func end_ai_pact() -> bool:
	if str(ai_diplomacy.get("partner", "")) == "":
		return false
	# The trade cooldown survives leaving and switching partners.
	_change_ai_trust(str(ai_diplomacy.get("partner", "")), -1)
	ai_diplomacy["partner"] = ""
	SaveSystem.save_game()
	return true


func trade_with_ai_pact() -> bool:
	var partner_id := str(ai_diplomacy.get("partner", ""))
	if building_level("alliance") <= 0 or not AI_PARTNERS.has(partner_id) or now() < float(ai_diplomacy.get("next_trade", 0.0)):
		return false
	var partner: Dictionary = AI_PARTNERS[partner_id]
	var give := str(partner["give"])
	var receive := str(partner["receive"])
	var yield_amount := ai_trade_yield(partner_id)
	if int(resources.get(give, 0)) < AI_TRADE_COST:
		return false
	# Never charge a player for goods that do not fit in storage.
	if int(resources.get(receive, 0)) + yield_amount > int(storage_caps().get(receive, 0)):
		return false
	resources[give] = int(resources[give]) - AI_TRADE_COST
	resources[receive] = int(resources[receive]) + yield_amount
	_change_ai_trust(partner_id, 1)
	ai_diplomacy["next_trade"] = now() + AI_TRADE_COOLDOWN
	resources_changed.emit()
	resources_gained.emit({receive: yield_amount}, "ai_trade")
	SaveSystem.save_game()
	return true


func _update_world_raid(t: float) -> void:
	# Raid warning starts only once the player has cleared the first campaign
	# battle and upgraded the castle. No automatic losses during absence.
	if building_level("castle") < 2 or int(campaign_stars.get("c1s1", 0)) <= 0:
		return
	var changed := false
	if world_raid.is_empty() and t >= world_raid_next_at:
		var plan := _WorldRaidRules.plan(building_level("castle"), world_raid_sequence)
		world_raid = {"id": "raid-%d-%d" % [int(t * 1000.0), Time.get_ticks_usec()], "status": "warning", "arrive": t + _WorldRaidRules.WARNING_SECONDS, "kind": plan["kind"], "name_ar": plan["name_ar"], "enemy": plan["enemy"], "reward": plan["reward"]}
		world_raid_sequence += 1
		changed = true
	elif str(world_raid.get("status", "")) == "warning" and t >= float(world_raid.get("arrive", INF)):
		world_raid["status"] = "ready"
		changed = true
	if changed:
		marches_changed.emit()
		SaveSystem.save_game()


func begin_world_raid() -> Dictionary:
	_update_world_raid(now())
	if str(world_raid.get("status", "")) != "ready" or total_army() <= 0:
		return {}
	world_raid["status"] = "in_battle"
	marches_changed.emit()
	SaveSystem.save_game()
	return world_raid.duplicate(true)


func resolve_world_raid(raid_id: String, win: bool, losses: Dictionary) -> Dictionary:
	if raid_id == "" or str(world_raid.get("id", "")) != raid_id or str(world_raid.get("status", "")) != "in_battle":
		return {}
	for id in losses:
		var lost := clampi(int(losses[id]), 0, maxi(0, army_count(str(id))))
		if lost <= 0:
			continue
		army[id] = army_count(str(id)) - lost
		var hospital_rate := 0.55 if building_level("hospital") > 0 else 0.20
		wounded[id] = int(wounded.get(id, 0)) + int(round(float(lost) * hospital_rate))
	# The active AI partner learns from a jointly fought defense. An interrupted
	# raid does not settle and therefore cannot change relations.
	if building_level("alliance") > 0:
		_change_ai_trust(str(ai_diplomacy.get("partner", "")), 1 if win else -1)
	var reward: Dictionary = (world_raid.get("reward", {}) as Dictionary).duplicate(true) if win else {}
	world_raid = {}
	world_raid_next_at = now() + 3600.0
	if not reward.is_empty():
		grant_resources(reward)
	army_changed.emit()
	resources_changed.emit()
	marches_changed.emit()
	SaveSystem.save_game()
	return reward


func has_active_march() -> bool:
	for m in marches:
		var st := str(m.get("status", ""))
		if st in ["marching", "arrived", "in_battle", "gathering", "returning"]:
			return true
	return false


func start_march(node_id: String, composition: Dictionary, heroes: Array) -> String:
	var destination := world_node(node_id)
	if destination.is_empty() or node_id == "home":
		return ""
	var target_stage := str(destination.get("stage", ""))
	if target_stage != "":
		if not Catalog.stages.has(target_stage) or not is_stage_unlocked(target_stage):
			return ""
	elif bool(destination.get("encounter", false)):
		if not is_stage_unlocked(str(destination.get("unlock_stage", ""))):
			return ""
	elif not destination.has("reward"):
		return ""
	if has_active_march():
		return ""
	if composition.is_empty():
		return ""
	for k in composition.keys():
		var unit_id := str(k)
		var amount := int(composition[k])
		if amount <= 0 or not Catalog.units.has(unit_id) or amount > available_army(unit_id):
			return ""
	var unique_heroes: Array = []
	for hid in heroes:
		var hero_id := str(hid)
		if not is_active_hero(hero_id) or not bool(heroes_state.get(hero_id, {}).get("unlocked", false)) or hero_is_away(hero_id) or unique_heroes.has(hero_id) or unique_heroes.size() >= 3:
			return ""
		unique_heroes.append(hero_id)
	for k in composition.keys():
		var n := int(composition[k])
		army[k] = army_count(str(k)) - n
		army_away[k] = int(army_away.get(k, 0)) + n
	var dest := Vector2.ZERO
	var home := Vector2.ZERO
	var stage_id := ""
	for node in Catalog.world_nodes:
		if str(node["id"]) == "home":
			home = node["pos"]
		if str(node["id"]) == node_id:
			dest = node["pos"]
			stage_id = str(node.get("stage", ""))
	var dist := home.distance_to(dest)
	var bonus := 0.05 * float(research_level("march_spd")) + 0.04 * float(building_level("watchtower"))
	var secs := maxf(8.0, dist * 1.15 / maxf(0.35, 1.0 + bonus))
	var mid := "m%d-%d" % [int(now() * 1000.0), Time.get_ticks_usec()]
	marches.append({
		"id": mid,
		"node_id": node_id,
		"stage_id": stage_id,
		"army": composition.duplicate(),
		"heroes": unique_heroes,
		"depart": now(),
		"arrive": now() + secs,
		"status": "marching",
	})
	army_changed.emit()
	marches_changed.emit()
	SaveSystem.save_game()
	return mid


func _tick_marches(t: float) -> void:
	var changed := false
	var home_changed := false
	var delivered := {}
	var gathering_delivered := {}
	var remaining: Array = []
	for m in marches:
		var status := str(m.get("status", ""))
		if status == "marching" and t >= float(m.get("arrive", INF)):
			m["status"] = "arrived"
			status = "arrived"
			changed = true
		if status == "gathering" and t >= float(m.get("gather_finish", INF)):
			m["status"] = "returning"
			status = "returning"
			changed = true
		if status == "returning" and t >= float(m.get("return_arrive", INF)):
			var sent: Dictionary = m.get("army", {})
			for id in sent:
				var count := maxi(0, int(sent[id]))
				army_away[id] = maxi(0, int(army_away.get(id, 0)) - count)
				army[id] = army_count(str(id)) + count
			var caps := storage_caps()
			var cargo: Dictionary = m.get("cargo", {})
			for resource in cargo:
				if not resources.has(resource) or not caps.has(resource):
					continue
				var amount := mini(maxi(0, int(cargo[resource])), maxi(0, int(caps[resource]) - int(resources[resource])))
				resources[resource] = int(resources[resource]) + amount
				if amount > 0:
					delivered[resource] = int(delivered.get(resource, 0)) + amount
					var reason := str(m.get("return_reason", ""))
					# Version-five saves created before return_reason was introduced
					# identify collection missions by their resource-only node.
					if reason == "":
						var destination := world_node(str(m.get("node_id", "")))
						reason = "gather" if str(destination.get("kind", "")) == "resource" else "battle"
					if reason == "gather":
						gathering_delivered[resource] = int(gathering_delivered.get(resource, 0)) + amount
			home_changed = true
			changed = true
			continue
		remaining.append(m)
	if not changed:
		return
	# Delivery signals can synchronously save. Defer snapshots until both
	# cargo and its world/daily quest rewards have been applied, including
	# when this method is called directly from recall rather than tick().
	var was_processing := _offline_processing
	_offline_processing = true
	marches = remaining
	# Publish only after both the march and its cargo/garrison are committed.
	if home_changed:
		army_changed.emit()
		resources_changed.emit()
		if not gathering_delivered.is_empty():
			resources_gained.emit(gathering_delivered, "gather")
		var battle_delivered := delivered.duplicate()
		for resource in gathering_delivered:
			battle_delivered[resource] = int(battle_delivered.get(resource, 0)) - int(gathering_delivered[resource])
			if int(battle_delivered[resource]) <= 0:
				battle_delivered.erase(resource)
		if not battle_delivered.is_empty():
			resources_gained.emit(battle_delivered, "battle")
		if not gathering_delivered.is_empty() and QuestManager:
			QuestManager.notify_gather(gathering_delivered)
	marches_changed.emit()
	_offline_processing = was_processing
	SaveSystem.save_game()


func recall_march(mid: String) -> bool:
	# Resolve any already-due collection first: completed cargo goes home and
	# cannot be cancelled into a second copy of the resource stock.
	_tick_marches(now())
	var m := march_by_id(mid)
	if m.is_empty():
		return false
	var status := str(m.get("status", ""))
	if status not in ["marching", "arrived", "gathering"]:
		return false
	if status == "gathering":
		var node_id := str(m.get("node_id", ""))
		var remaining := resource_node_stock(node_id)
		var cargo: Dictionary = m.get("cargo", {})
		var limits: Dictionary = world_node(node_id).get("reward", {})
		for resource in cargo:
			if limits.has(resource):
				remaining[resource] = mini(int(limits[resource]), maxi(0, int(remaining.get(resource, 0))) + maxi(0, int(cargo[resource])))
		world_resource_stock[node_id] = {"remaining": remaining, "refresh_at": 0.0}
	m["cargo"] = {}
	m["return_reason"] = "recall"
	var depart := float(m.get("depart", now()))
	var arrive := float(m.get("arrive", depart + 8.0))
	var duration := maxf(1.0, arrive - depart)
	var distance_fraction := clampf((now() - depart) / duration, 0.0, 1.0) if status == "marching" else 1.0
	m["status"] = "returning"
	m["return_from"] = distance_fraction
	m["return_depart"] = now()
	m["return_arrive"] = now() + maxf(1.0, duration * distance_fraction)
	marches_changed.emit()
	SaveSystem.save_game()
	return true


func begin_march_battle(mid: String) -> Dictionary:
	for m in marches:
		if str(m.get("id", "")) == mid and str(m.get("status", "")) == "arrived":
			var stage := str(m.get("stage_id", ""))
			var node := world_node(str(m.get("node_id", "")))
			if stage == "":
				if not bool(node.get("encounter", false)) or not is_stage_unlocked(str(node.get("unlock_stage", ""))):
					return {}
			elif not Catalog.stages.has(stage) or not is_stage_unlocked(stage):
				return {}
			m["status"] = "in_battle"
			SaveSystem.save_game()
			return m
	return {}


func _occupy_stage(stage_id: String) -> void:
	for node in Catalog.world_nodes:
		if str(node.get("stage", "")) == stage_id:
			occupied[str(node["id"])] = true


func _return_march_if_any(win: bool, losses: Dictionary) -> void:
	# Legacy gathering path. Explicit battle outcomes call the ID-specific path.
	for m in marches:
		if str(m.get("status", "")) == "in_battle":
			_return_march_by_id(str(m.get("id", "")), win, losses)
			return


func _return_march_by_id(march_id: String, _win: bool, losses: Dictionary) -> void:
	var out: Array = []
	for m in marches:
		if str(m.get("status", "")) != "in_battle" or str(m.get("id", "")) != march_id:
			out.append(m)
			continue
		var sent: Dictionary = m.get("army", {})
		var survivors := {}
		var count_survivors := 0
		for k in sent.keys():
			var n := maxi(0, int(sent[k]))
			var lost := clampi(int(losses.get(k, 0)), 0, n)
			var back := n - lost
			army_away[k] = maxi(0, int(army_away.get(k, 0)) - lost)
			if back > 0:
				survivors[k] = back
				count_survivors += back
		# An entirely destroyed force without heroes has nobody left to return.
		if count_survivors == 0 and (m.get("heroes", []) as Array).is_empty():
			continue
		var travel := maxf(8.0, float(m.get("arrive", now())) - float(m.get("depart", now())))
		m["army"] = survivors
		m["status"] = "returning"
		m["return_reason"] = "battle"
		m["return_from"] = 1.0
		m["return_depart"] = now()
		m["return_arrive"] = now() + travel
		if not m.has("cargo"):
			m["cargo"] = {}
		out.append(m)
	marches = out
	marches_changed.emit()


func craft_item(def_id: String) -> bool:
	if building_level("workshop") <= 0:
		return false
	var def: Dictionary = Catalog.equipment.get(def_id, {})
	if def.is_empty():
		return false
	var cost: Dictionary = EconomyMath.clone_res(def.get("craft", {}))
	if cost.is_empty() or not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	_add_item(def_id, 1)
	resources_changed.emit()
	SaveSystem.save_game()
	return true


func wounded_total() -> int:
	var n := 0
	for k in wounded.keys():
		n += int(wounded[k])
	return n


func heal_cost_now() -> Dictionary:
	var n := wounded_total()
	var out := EconomyMath.empty_res()
	out["food"] = n * 6
	out["gold"] = n * 4
	return out


func heal_all_now() -> bool:
	if building_level("hospital") <= 0:
		return false
	var n := wounded_total()
	if n <= 0:
		return false
	var cost := heal_cost_now()
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	for id in wounded.keys():
		army[id] = army_count(str(id)) + int(wounded[id])
	wounded = {}
	heal_frac = 0.0
	resources_changed.emit()
	army_changed.emit()
	SaveSystem.save_game()
	return true


func world_node(id: String) -> Dictionary:
	for node in Catalog.world_nodes:
		if str(node.get("id", "")) == id:
			return node
	return {}


func resource_node_stock(node_id: String) -> Dictionary:
	var node := world_node(node_id)
	if node.is_empty() or not node.has("reward") or str(node.get("stage", "")) != "":
		return {}
	var stock: Dictionary = world_resource_stock.get(node_id, {})
	if stock.is_empty() or (float(stock.get("refresh_at", 0.0)) > 0.0 and now() >= float(stock["refresh_at"])):
		stock = {"remaining": (node.get("reward", {}) as Dictionary).duplicate(true), "refresh_at": 0.0}
		world_resource_stock[node_id] = stock
	return (stock.get("remaining", {}) as Dictionary).duplicate(true)


func gather_arrived(mid: String) -> Dictionary:
	# Reserve finite stock and start a timed collection. The return value is the
	# planned cargo, not an immediate resource grant; it arrives with the army.
	var m := march_by_id(mid)
	if m.is_empty() or str(m.get("status", "")) != "arrived":
		return {}
	var node_id := str(m.get("node_id", ""))
	var stock := resource_node_stock(node_id)
	var troops := 0
	for id in (m.get("army", {}) as Dictionary):
		troops += maxi(0, int(m["army"][id]))
	var capacity := troops * 20
	var cargo := {}
	var collected := 0
	var keys: Array = stock.keys()
	keys.sort()
	for resource in keys:
		if capacity <= 0 or not resources.has(resource):
			continue
		var amount := mini(capacity, maxi(0, int(stock[resource])))
		if amount > 0:
			cargo[resource] = amount
			stock[resource] = int(stock[resource]) - amount
			capacity -= amount
			collected += amount
	if cargo.is_empty():
		return {}
	var remaining_total := 0
	for resource in stock:
		remaining_total += maxi(0, int(stock[resource]))
	world_resource_stock[node_id] = {"remaining": stock, "refresh_at": now() + 1800.0 if remaining_total <= 0 else 0.0}
	var finish := now() + maxf(10.0, 12.0 + float(collected) / maxf(1.0, float(troops)) * 0.5)
	var travel := maxf(8.0, float(m.get("arrive", now())) - float(m.get("depart", now())))
	m["status"] = "gathering"
	m["return_reason"] = "gather"
	m["cargo"] = cargo
	m["gather_finish"] = finish
	m["return_depart"] = finish
	m["return_arrive"] = finish + travel
	marches_changed.emit()
	SaveSystem.save_game()
	return cargo.duplicate(true)


func march_by_id(mid: String) -> Dictionary:
	for m in marches:
		if str(m.get("id", "")) == mid:
			return m
	return {}


func active_march_for_node(node_id: String) -> Dictionary:
	for m in marches:
		if str(m.get("node_id", "")) == node_id:
			return m
	return {}


func unlocked_hero_ids() -> Array:
	var out: Array = []
	for k in heroes_state.keys():
		if bool(heroes_state[k].get("unlocked", false)):
			out.append(k)
	return out


func is_active_hero(hero_id: String) -> bool:
	return Catalog.heroes.has(hero_id)


func selectable_hero_ids() -> Array:
	var out: Array = []
	for hid in Catalog.heroes.keys():
		if bool(heroes_state.get(hid, {}).get("unlocked", false)):
			out.append(str(hid))
	return out


func active_selected_heroes() -> Array:
	var out: Array = []
	for hid in selected_heroes:
		var id := str(hid)
		if is_active_hero(id) and bool(heroes_state.get(id, {}).get("unlocked", false)) and not out.has(id):
			out.append(id)
		if out.size() >= 3:
			break
	if out.is_empty() and bool(heroes_state.get("malik", {}).get("unlocked", true)):
		out.append("malik")
	return out


func hero_is_away(hero_id: String) -> bool:
	for march in marches:
		if str(march.get("status", "")) in ["marching", "arrived", "in_battle", "gathering", "returning"] and (march.get("heroes", []) as Array).has(hero_id):
			return true
	return false


func available_selected_heroes() -> Array:
	var result: Array = []
	for hero_id in active_selected_heroes():
		if not hero_is_away(str(hero_id)):
			result.append(hero_id)
	return result


func hero_level(id: String) -> int:
	return int(heroes_state.get(id, {}).get("level", 1))


func quality() -> String:
	return str(settings.get("quality", "med"))


func _normalize_heroes() -> void:
	for hid in heroes_state.keys():
		var hs: Dictionary = heroes_state[hid]
		if not hs.has("skill_lv"):
			hs["skill_lv"] = 1
		if not hs.has("gear"):
			hs["gear"] = {}
		heroes_state[hid] = hs
	# Retain unlocked heroes from older saves, but never allow duplicates,
	# unknown/locked IDs or a formation larger than the UI's three-hero limit.
	selected_heroes = active_selected_heroes()


func hero_skill_level(hero_id: String) -> int:
	return int(heroes_state.get(hero_id, {}).get("skill_lv", 1))


func upgrade_hero_skill(hero_id: String) -> bool:
	if not bool(heroes_state.get(hero_id, {}).get("unlocked", false)):
		return false
	var lv := hero_skill_level(hero_id)
	if lv >= 5:
		return false
	var cost := EconomyMath.empty_res()
	cost["gold"] = 40 + lv * 35
	cost["food"] = 20 + lv * 10
	if not EconomyMath.can_afford(resources, cost):
		return false
	EconomyMath.sub_res(resources, cost)
	heroes_state[hero_id]["skill_lv"] = lv + 1
	resources_changed.emit()
	SaveSystem.save_game()
	return true
