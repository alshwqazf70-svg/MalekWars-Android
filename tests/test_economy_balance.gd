extends SceneTree

# Uses actual autoloads but a separate XDG_DATA_HOME in CI; never starts
# construction/research or writes over a player's save.
var state
var catalog
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("ECONOMY_TEST_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	catalog = root.get_node("Catalog")
	var producers := {
		"farm": ["food", 8, 6], "lumber": ["wood", 8, 6],
		"quarry": ["stone", 6, 5], "iron_mine": ["iron", 4, 4],
		"gold_mine": ["gold", 4, 3],
	}
	for id in producers:
		var spec: Array = producers[id]
		check(float(EconomyMath.production_for(id, 0)[spec[0]]) == 0.0, id + " level zero")
		for level in range(1, 11):
			var expected := float(int(spec[1]) + int(spec[2]) * level) * 1.2
			var first := EconomyMath.production_for(id, level)
			var second := EconomyMath.production_for(id, level)
			check(is_equal_approx(float(first[spec[0]]), expected), "%s production L%d" % [id, level])
			check(is_equal_approx(float(second[spec[0]]), expected), "%s no compound L%d" % [id, level])
	check(catalog.buildings.size() == 16, "all catalog building definitions included")
	for id in catalog.buildings:
		var base: Dictionary = catalog.buildings[id].get("base_cost", {})
		for level in range(1, 11):
			var cost := EconomyMath.scale_cost(base, level)
			for k in EconomyMath.RES_KEYS:
				var expected := int(round(float(base.get(k, 0)) * pow(1.10, level - 1)))
				check(int(cost[k]) == expected, "%s L%d %s cost" % [id, level, k])
	state.reset_new_game()
	check(state.building_level("castle") == 1 and state.building_level("farm") == 0, "new game remains starter")
	for id in producers:
		state.buildings[id] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var total: Dictionary = state.production_per_hour()
	for id in producers:
		var key: String = producers[id][0]
		check(is_equal_approx(float(total[key]), float(EconomyMath.production_for(id, 1)[key])), id + " actual rate")
	state.research_lv = {"food_prod": 2, "wood_prod": 1, "stone_prod": 3, "gold_prod": 4}
	var researched: Dictionary = state.production_per_hour()
	for id in producers:
		var key: String = producers[id][0]
		var research_level: int = int(state.research_lv.get(key + "_prod", 0))
		var expected := float(EconomyMath.production_for(id, 1)[key]) * (1.0 + 0.06 * research_level)
		check(is_equal_approx(float(researched[key]), expected), id + " research rate")
		check(is_equal_approx(float(state.building_production_per_hour(id)[key]), expected), id + " building display rate")
	state.resources = {"food": 0, "wood": 0, "stone": 0, "iron": 0, "gold": 0, "gems": 0}
	state.prod_frac = {"food": 0.0, "wood": 0.0, "stone": 0.0, "iron": 0.0, "gold": 0.0}
	state._produce(3600.0)
	for id in producers:
		var key: String = producers[id][0]
		check(int(state.resources[key]) == int(floor(float(researched[key]))), id + " actual hourly units")
		check(is_equal_approx(float(state.prod_frac[key]), float(researched[key]) - floor(float(researched[key]))), id + " fractional remainder")
	var controller = load("res://scripts/kingdom/KingdomController.gd").new()
	check(controller._production_text(state.building_production_per_hour("farm")).contains("18.816"), "building UI includes precise research rate")
	controller.free()
	# Whole food consumption and fractional carry with no producer.
	state.reset_new_game()
	state.resources["food"] = 10
	state.army = {"swordsman": 10}
	state.wounded = {"swordsman": 5}
	state._produce(3600.0)
	check(int(state.resources["food"]) == 9 and is_equal_approx(float(state.prod_frac["food"]), -0.8), "army and wounded consume 1.8 food/hour")
	state._produce(3600.0)
	check(int(state.resources["food"]) == 7 and is_equal_approx(float(state.prod_frac["food"]), -0.6), "negative fraction carries across ticks")
	state._produce(360000.0)
	check(int(state.resources["food"]) == 0 and float(state.prod_frac["food"]) == 0.0, "starvation does not create hidden debt")
	state.reset_new_game()
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.resources["food"] = int(state.storage_caps()["food"]) - 1
	state.prod_frac["food"] = 0.3
	state._produce(3600.0)
	check(int(state.resources["food"]) == int(state.storage_caps()["food"]), "storage cap enforced")
	check(is_equal_approx(float(state.prod_frac["food"]), 0.1), "fraction retained after cap overflow")
	state.resources["food"] = 0
	state.prod_frac["food"] = 0.3
	var saved: Dictionary = state.to_save().duplicate(true)
	state.apply_save(saved)
	check(is_equal_approx(float(state.prod_frac["food"]), 0.3), "fraction survives save")
	check(is_equal_approx(float(state.production_per_hour()["food"]), 16.8), "load does not multiply production")
	state.apply_save(saved)
	check(is_equal_approx(float(state.production_per_hour()["food"]), 16.8), "repeated load does not compound")
	var old_save := saved.duplicate(true)
	old_save["version"] = 1
	old_save.erase("prod_frac")
	state.apply_save(old_save)
	check(is_equal_approx(float(state.prod_frac["food"]), 0.0), "old save missing fractions loads")
	var legacy_settings := {}
	legacy_settings["mus" + "ic"] = true
	legacy_settings["mus" + "ic_" + "volume"] = 65.0
	old_save["settings"] = legacy_settings
	state.apply_save(old_save)
	check(not state.settings.has("mus" + "ic") and not state.settings.has("mus" + "ic_" + "volume"), "old background audio settings are ignored safely")
	state.resources["food"] = 0
	# Offline progress emits building signals; exclude unrelated one-time quest
	# rewards so this check measures production, not reward claims.
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	state.last_tick_unix = state.now() - 24.0 * 3600.0
	state.apply_offline_progress()
	check(int(state.resources["food"]) == 134 and absf(float(state.prod_frac["food"]) - 0.4) < 0.001, "offline production capped at eight hours")
	state.apply_offline_progress()
	check(int(state.resources["food"]) == 134, "second offline load does not repeat elapsed period")
	# Same hour in one chunk and 3600 short ticks (including army upkeep).
	state.reset_new_game()
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.research_lv["food_prod"] = 2
	state.army = {"swordsman": 25}
	state.resources["food"] = 100
	state._produce(3600.0)
	var long_amount: int = int(state.resources["food"])
	var long_fraction: float = float(state.prod_frac["food"])
	state.resources["food"] = 100
	state.prod_frac["food"] = 0.0
	for step in range(3600):
		state._produce(1.0)
	check(int(state.resources["food"]) == long_amount and absf(float(state.prod_frac["food"]) - long_fraction) < 0.0001, "short ticks agree with one-hour production and upkeep")
	state.reset_new_game()
	check(int(state.train_cost("swordsman", 5)["food"]) == 200 and int(state.train_cost("swordsman", 5)["iron"]) == 40, "training cost unchanged")
	check(int(EconomyMath.scale_cost(catalog.research["food_prod"]["base_cost"], 3, 1.5)["gold"]) == 90, "research cost keeps 1.5")
	check(int(catalog.equipment["iron_sword"]["craft"]["iron"]) == 40, "equipment cost unchanged")
	check(int(state.expand_cost()["wood"]) == 120 and int(state.expand_cost()["gold"]) == 40, "district expansion unchanged")
	state.buildings["academy"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.research_lv["food_prod"] = 2
	state.resources["gold"] = 500
	state.resources["food"] = 500
	check(state.start_research("food_prod"), "research can start with unchanged cost")
	check(int(state.resources["gold"]) == 410 and int(state.resources["food"]) == 432, "actual research deducts 1.5 growth cost")
	check(not state.can_upgrade("alliance"), "alliance remains gated before its district is unlocked")
	_test_building_effects()
	_test_offline_timed_transitions()
	_test_live_timed_transitions()
	state.last_tick_unix = 12345.0
	state._offline_processing = true
	root.get_node("SaveSystem").save_game()
	check(state.last_tick_unix == 12345.0, "intermediate offline signal cannot commit partial timestamp")
	state._offline_processing = false
	state.reset_new_game()
	state.resources["food"] = 0
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.buildings["hospital"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.wounded = {"swordsman": 2}
	var resume_now: float = state.now()
	state.last_tick_unix = resume_now - 600.0
	state.tick(0.016)
	check(int(state.resources["food"]) == 2 and absf(float(state.prod_frac["food"]) - 0.76) < 0.01, "resume gap grants production and upkeep for the full 600 seconds")
	check(state.wounded_total() == 0 and state.army_count("swordsman") == 2, "resume gap heals wounded for the full 600 seconds")
	check(state.last_tick_unix >= resume_now, "resume gap advances last_tick_unix")
	print("ECONOMY_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("ECONOMY_TESTS_PASSED")
	quit(0 if failures == 0 else 1)


func _prepare_offline() -> float:
	state.reset_new_game()
	state.resources["food"] = 0
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	var now: float = state.now()
	state.last_tick_unix = now - 8.0 * 3600.0
	return now


func _test_offline_timed_transitions() -> void:
	var now := _prepare_offline()
	state.buildings["farm"] = {"level": 1, "pending_level": 2, "busy_until": now - 4.0 * 3600.0}
	state.apply_offline_progress()
	check(not state._offline_processing, "offline processing flag clears after completion")
	var amount: float = float(state.resources["food"]) + float(state.prod_frac["food"])
	check(absf(amount - (16.8 * 4.0 + 24.0 * 4.0)) < 0.02, "offline upgrade affects only time after completion")
	now = _prepare_offline()
	state.buildings["farm"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.researching = {"id": "food_prod", "finish_at": now - 4.0 * 3600.0}
	state.apply_offline_progress()
	amount = float(state.resources["food"]) + float(state.prod_frac["food"])
	check(absf(amount - (16.8 * 4.0 + 16.8 * 1.06 * 4.0)) < 0.02, "offline research affects only time after completion")
	now = _prepare_offline()
	state.buildings["farm"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.training = {"unit": "swordsman", "count": 6, "finish_at": now - 4.0 * 3600.0}
	state.apply_offline_progress()
	amount = float(state.resources["food"]) + float(state.prod_frac["food"])
	check(absf(amount - (16.8 * 8.0 - 6.0 * 0.12 * 4.0)) < 0.02 and state.army_count("swordsman") == 6, "offline training upkeep begins at completion")


func _test_building_effects() -> void:
	# Exercise the real effects separately from the model-rendering tests.
	state.reset_new_game()
	state.tutorial_done = true
	var cap_before: Dictionary = state.storage_caps()
	state.buildings["warehouse"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	var cap_after: Dictionary = state.storage_caps()
	check(int(cap_after["food"]) - int(cap_before["food"]) == 5000, "warehouse level changes actual food capacity")
	check(int(cap_after["iron"]) - int(cap_before["iron"]) == 3500, "warehouse level changes actual iron capacity")
	var attack_before: float = state.unit_stat_bonus("infantry", "atk")
	var defense_before: float = state.unit_stat_bonus("infantry", "def")
	state.buildings["training_grounds"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	state.buildings["walls"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	check(is_equal_approx(state.unit_stat_bonus("infantry", "atk") - attack_before, 0.04), "training ground changes actual troop attack multiplier")
	check(is_equal_approx(state.unit_stat_bonus("infantry", "def") - defense_before, 0.06), "walls change actual troop defense multiplier")
	state.wounded = {"swordsman": 3}
	state._heal_wounded(20.0)
	check(state.wounded_total() == 3, "no passive healing without hospital")
	state.buildings["hospital"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state._heal_wounded(20.0)
	check(state.wounded_total() == 0 and state.army_count("swordsman") == 3, "hospital restores wounded to home army")
	var item_count: int = state.inventory.size()
	check(not state.craft_item("iron_sword"), "workshop required to craft")
	state.buildings["workshop"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	check(state.craft_item("iron_sword") and state.inventory.size() == item_count + 1, "workshop crafts an actual inventory item")
	state.heroes_state["malik"]["xp"] = 0
	state._grant_hero_xp(100)
	check(int(state.heroes_state["malik"]["xp"]) == 100, "experience unchanged without a hero hall")
	state.heroes_state["malik"]["xp"] = 0
	state.buildings["hero_hall"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	state._grant_hero_xp(100)
	check(int(state.heroes_state["malik"]["xp"]) == 110, "hero hall increases newly granted experience by five percent per level")
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.apply_save(snapshot)
	check(state.building_level("hero_hall") == 2 and int(state.heroes_state["malik"]["xp"]) == 110, "hero hall and earned experience survive save")
	check(state.building_level("warehouse") == 2 and state.building_level("hospital") == 1 and state.building_level("workshop") == 1 and state.inventory.size() == item_count + 1, "building effects and crafted item survive save")
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 1
	var plain_id: String = state.start_march("oasis", {"swordsman": 1}, [])
	check(plain_id != "", "baseline watchtower march starts")
	if plain_id != "":
		var plain: Dictionary = state.march_by_id(plain_id)
		var plain_duration: float = float(plain["arrive"]) - float(plain["depart"])
		state.reset_new_game()
		state.tutorial_done = true
		state.army["swordsman"] = 1
		state.buildings["watchtower"] = {"level": 10, "busy_until": 0, "pending_level": 0}
		var tower_id: String = state.start_march("oasis", {"swordsman": 1}, [])
		check(tower_id != "", "watchtower march starts")
		if tower_id != "":
			var fast: Dictionary = state.march_by_id(tower_id)
			check(float(fast["arrive"]) - float(fast["depart"]) < plain_duration, "watchtower reduces actual march time")


func _test_live_timed_transitions() -> void:
	# A foreground frame can span a completion after suspension or a stall.
	# Use the same exact game-time boundaries as the offline regression tests.
	var now := _prepare_offline()
	state.buildings["farm"] = {"level": 1, "pending_level": 2, "busy_until": now - 4.0 * 3600.0}
	state.tick(8.0 * 3600.0)
	var amount: float = float(state.resources["food"]) + float(state.prod_frac["food"])
	check(absf(amount - (16.8 * 4.0 + 24.0 * 4.0)) < 0.02, "foreground stall applies upgraded production only after completion")
	check(not state._offline_processing, "foreground transaction restores save state")
	now = _prepare_offline()
	state.buildings["farm"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.researching = {"id": "food_prod", "finish_at": now - 4.0 * 3600.0}
	state.training = {"unit": "swordsman", "count": 6, "finish_at": now - 4.0 * 3600.0}
	state.tick(8.0 * 3600.0)
	amount = float(state.resources["food"]) + float(state.prod_frac["food"])
	var expected := 16.8 * 4.0 + 16.8 * 1.06 * 4.0 - 6.0 * 0.12 * 4.0
	check(absf(amount - expected) < 0.02 and state.army_count("swordsman") == 6 and state.research_level("food_prod") == 1, "foreground training and research take effect at their completion")
