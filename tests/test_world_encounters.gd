extends SceneTree

var state
var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("WORLD_ENCOUNTER_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 12
	check(state.start_march("moonpack", {"swordsman": 1}, []).is_empty(), "independent encounters cannot bypass campaign unlocks")
	state.unlocked_stage = "c5s1"
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	for id in ["moonpack", "ember_camp", "ancient_giant"]:
		var node: Dictionary = state.world_node(id)
		var stars_before: Dictionary = state.campaign_stars.duplicate(true)
		var unlocked_before: String = state.unlocked_stage
		var expected: Dictionary = node.get("bounty", {})
		for resource in expected:
			state.resources[resource] = 0
		var mid: String = state.start_march(id, {"swordsman": 2}, [])
		check(mid != "" and state.army_count("swordsman") == 10, "encounter reserves real soldiers: " + id)
		state.march_by_id(mid)["status"] = "arrived"
		check(not state.begin_march_battle(mid).is_empty(), "standalone world encounter starts: " + id)
		check(state.apply_march_battle_outcome(true, {}, "wrong_stage", 1, mid).is_empty(), "wrong battle context cannot claim loot")
		var loot: Dictionary = state.apply_march_battle_outcome(true, {"swordsman": 1}, "", 1, mid)
		check(loot == expected and state.campaign_stars == stars_before and state.unlocked_stage == unlocked_before, "victory grants encounter bounty without advancing campaign")
		check(state.apply_march_battle_outcome(true, {}, "", 1, mid).is_empty(), "encounter cannot settle twice")
		check(state.army_count("swordsman") == 10 and int(state.army_away.get("swordsman", 0)) == 1, "losses are deducted from the dispatched force")
		for resource in expected:
			check(int(state.resources[resource]) == 0, "bounty is not paid before return")
		state.apply_save(state.to_save().duplicate(true))
		state._tick_marches(float(state.march_by_id(mid).get("return_arrive", 0.0)))
		check(state.army_count("swordsman") == 11, "survivor returns after reload")
		for resource in expected:
			check(int(state.resources[resource]) == int(expected[resource]), "earned cargo arrives once")
		var again: String = state.start_march(id, {"swordsman": 1}, [])
		state.march_by_id(again)["status"] = "arrived"
		state.begin_march_battle(again)
		check(state.apply_march_battle_outcome(true, {}, "", 1, again).is_empty(), "repeat before cooldown grants no bounty")
		state._tick_marches(float(state.march_by_id(again).get("return_arrive", 0.0)))
		state.army["swordsman"] = 12
	check(not bool(state.occupied.get("moonpack", false)) and bool(state.occupied.get("ember_camp", false)), "a defeated monster den is not portrayed as an occupied settlement")
	print("WORLD_ENCOUNTER_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_ENCOUNTER_PASSED")
	quit(0 if failures == 0 else 1)
