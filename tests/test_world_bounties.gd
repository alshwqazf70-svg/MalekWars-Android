extends SceneTree

var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("WORLD_BOUNTIES_FAILED: " + message)


func fight(node_id: String, win: bool) -> Dictionary:
	var stage: String = str(state.world_node(node_id).get("stage", ""))
	var mid: String = state.start_march(node_id, {"swordsman": 1}, [])
	check(mid != "", "real soldiers can march to " + node_id)
	if mid == "":
		return {}
	state.march_by_id(mid)["status"] = "arrived"
	check(not state.begin_march_battle(mid).is_empty(), "battle can begin at " + node_id)
	var loot: Dictionary = state.apply_march_battle_outcome(win, {}, stage, 1, mid)
	var returning: Dictionary = state.march_by_id(mid)
	if not returning.is_empty():
		state._tick_marches(float(returning.get("return_arrive", 0.0)))
	return loot


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	state.unlocked_stage = "c5s1"
	state.army["swordsman"] = 10
	for node_id in ["camp_a", "woods", "drake"]:
		var node: Dictionary = state.world_node(node_id)
		var stage := str(node.get("stage", ""))
		var expected: Dictionary = node.get("bounty", {})
		state.campaign_stars[stage] = 1
		for resource in expected:
			state.resources[resource] = 0
		check(fight(node_id, false).is_empty() and not state.world_bounty_next_at.has(node_id), "defeat cannot claim or consume the bounty")
		var mid: String = state.start_march(node_id, {"swordsman": 1}, [])
		state.march_by_id(mid)["status"] = "arrived"
		state.begin_march_battle(mid)
		var loot: Dictionary = state.apply_march_battle_outcome(true, {}, stage, 1, mid)
		check(loot == expected, "victory earns the disclosed per-node bounty")
		for resource in expected:
			check(int(state.resources[resource]) == 0 and int(state.march_by_id(mid).get("cargo", {}).get(resource, 0)) == int(expected[resource]), "bounty is carried home rather than granted instantly")
		state.apply_save(state.to_save().duplicate(true))
		state._tick_marches(float(state.march_by_id(mid).get("return_arrive", 0.0)))
		for resource in expected:
			check(int(state.resources[resource]) == int(expected[resource]), "cargo is delivered once after reload")
		check(fight(node_id, true).is_empty(), "repeat victory before cooldown grants nothing")
		state.apply_save(state.to_save().duplicate(true))
		check(float(state.world_bounty_next_at.get(node_id, 0.0)) > state.now(), "node cooldown persists through reload")
		state.world_bounty_next_at[node_id] = state.now() - 1.0
		check(fight(node_id, true) == expected, "victory after cooldown grants one new bounty")
	# An uncleared campaign stage gives the authored first-clear reward, not
	# an additional bounty on top of it.
	state.campaign_stars.erase("c2s2")
	state.world_bounty_next_at.erase("camp_a")
	var original: Dictionary = root.get_node("Catalog").stage("c2s2").get("reward", {})
	check(fight("camp_a", true) == original, "first clear preserves its original campaign reward without a bonus bounty")
	check(float(state.world_bounty_next_at.get("camp_a", 0.0)) > state.now(), "first clear starts the bounty cooldown")
	var bad: Dictionary = state.to_save().duplicate(true)
	bad["world_bounty_next_at"] = {"camp_a": "broken"}
	check(not root.get_node("SaveSystem")._is_loadable_data(bad), "malformed bounty deadlines are rejected")
	print("WORLD_BOUNTIES_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_BOUNTIES_PASSED")
	quit(0 if failures == 0 else 1)
