extends SceneTree

# Broad state/configuration audit, not a full real-time campaign playthrough.
# Run with an isolated XDG_DATA_HOME because GameState operations save.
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
		push_error("PHASE3_TEST_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	catalog = root.get_node("Catalog")
	state.reset_new_game()
	state.tutorial_done = true
	# Quest payouts clamp storage; isolate this training/research fixture.
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	state.resources = {"food": 1000000, "wood": 1000000, "stone": 1000000, "iron": 1000000, "gold": 1000000, "gems": 1000}
	state.buildings["castle"] = {"level": 3, "busy_until": 0, "pending_level": 0}
	state.buildings["barracks"] = {"level": 3, "busy_until": 0, "pending_level": 0}
	state.buildings["academy"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.buildings["workshop"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	state.districts_unlocked = 4
	var attack_before: float = state.unit_stat_bonus("infantry", "atk")
	var hp_before: float = state.unit_stat_bonus("siege", "hp")
	var storage_before: Dictionary = state.storage_caps().duplicate(true)
	var food_before: Dictionary = state.production_per_hour().duplicate(true)
	for id in catalog.research:
		var before_level: int = state.research_level(str(id))
		var before_resources: Dictionary = state.resources.duplicate(true)
		check(state.start_research(str(id)), "research starts: " + str(id))
		check(state.research_level(str(id)) == before_level and not state.researching.is_empty(), "research waits for its timer: " + str(id))
		check(int(state.resources["gold"]) < int(before_resources["gold"]) and int(state.resources["food"]) < int(before_resources["food"]), "research charges resources: " + str(id))
		state._resolve_timers(state.now() + 100000.0)
		check(state.research_level(str(id)) == before_level + 1 and state.researching.is_empty(), "research completes once: " + str(id))
		state._resolve_timers(state.now() + 100001.0)
		check(state.research_level(str(id)) == before_level + 1, "research is not duplicated: " + str(id))
	check(state.unit_stat_bonus("infantry", "atk") > attack_before, "infantry attack research affects combat")
	check(state.unit_stat_bonus("siege", "hp") > hp_before, "siege health research affects combat")
	check(int(state.storage_caps()["food"]) > int(storage_before["food"]), "storage research affects capacity")
	# Build a producer before comparing its output; empty kingdoms cannot produce.
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	food_before = state.production_per_hour().duplicate(true)
	state.research_lv["food_prod"] = 0
	check(float(food_before["food"]) > float(state.production_per_hour()["food"]), "food research improves a real farm")
	state.research_lv["food_prod"] = 1

	for id in catalog.units:
		var unit: Dictionary = catalog.units[id]
		if float(unit.get("train_time", 0.0)) <= 0.0:
			continue
		check(state.training_missing_requirements(str(id)).is_empty(), "max grade fixture permits " + str(id))
		var previous: int = state.army_count(str(id))
		check(state.start_training(str(id), 1), "actual training starts: " + str(id))
		check(state.army_count(str(id)) == previous, "pending training is not a soldier: " + str(id))
		state._resolve_timers(state.now() + 100000.0)
		check(state.army_count(str(id)) == previous + 1, "training adds precisely one soldier: " + str(id))
		state.army[id] = 100

	var stage_ids: Array = catalog.stage_ids_in_order()
	check(not stage_ids.is_empty(), "campaign contains stages")
	state.unlocked_stage = str(stage_ids.back())
	for id in stage_ids:
		var stage: Dictionary = catalog.stages[id]
		var valid_enemies := true
		for enemy_id in (stage.get("enemy", {}) as Dictionary):
			if not catalog.units.has(enemy_id) or int(stage["enemy"][enemy_id]) <= 0:
				valid_enemies = false
		for hero_id in (stage.get("enemy_heroes", []) as Array):
			if not catalog.heroes.has(hero_id):
				valid_enemies = false
		check(valid_enemies, "campaign enemies are defined: " + str(id))
		check(state.can_launch_campaign(str(id)), "max-grade roster satisfies stage prerequisites: " + str(id))
		var battle = load("res://scripts/combat/BattleController.gd").new()
		battle.configure({"stage_id": str(id)})
		check(battle.spawn_plan_player == stage.get("player", {}), "stage deploys its required troop types: " + str(id))
		check(battle.siege_enabled == (str(stage.get("biome", "")) == "fortress"), "stage uses the matching siege mode: " + str(id))
		battle.free()

	var saved: Dictionary = state.to_save().duplicate(true)
	var armies: Dictionary = state.army.duplicate(true)
	var technologies: Dictionary = state.research_lv.duplicate(true)
	state.reset_new_game()
	state.apply_save(saved)
	check(state.army == armies and state.research_lv == technologies, "trained army and completed research survive save/load")
	print("PHASE3_PROGRESS_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("PHASE3_PROGRESS_TESTS_PASSED")
	quit(0 if failures == 0 else 1)
