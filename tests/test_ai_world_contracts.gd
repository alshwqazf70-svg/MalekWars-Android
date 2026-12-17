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
		push_error("AI_WORLD_CONTRACT_FAILED: " + message)


func start_fight(node_id: String) -> String:
	var mid: String = state.start_march(node_id, {"swordsman": 1}, [])
	check(mid != "", "contract uses a real reserved army")
	if mid != "":
		state.march_by_id(mid)["status"] = "arrived"
		check(not state.begin_march_battle(mid).is_empty(), "contract starts only after arrival")
	return mid


func return_march(mid: String) -> void:
	var march: Dictionary = state.march_by_id(mid)
	if not march.is_empty():
		state._tick_marches(float(march.get("return_arrive", 0.0)))


func _run() -> void:
	state = root.get_node("GameState")
	for partner_id in ["cedar", "quarry", "forge"]:
		state.reset_new_game()
		state.tutorial_done = true
		state.unlocked_stage = "c5s1"
		state.army["swordsman"] = 5
		state.buildings["alliance"] = {"level": 1, "busy_until": 0, "pending_level": 0}
		for quest in ProgressRules.QUESTS:
			state.quest_claimed[str(quest.get("id", ""))] = true
		state.daily_day = root.get_node("QuestManager").snapshot_day()
		for quest in ProgressRules.DAILY:
			state.daily_claimed[str(quest.get("id", ""))] = true
		check(state.establish_ai_pact(partner_id), "partner pact is paid before a contract")
		var partner: Dictionary = state.AI_PARTNERS[partner_id]
		var node_id := str(partner.get("target", ""))
		var bounty: Dictionary = state.world_node(node_id).get("bounty", {})
		var gold_before: int = int(state.resources["gold"])
		var mid := start_fight(node_id)
		check(state.apply_march_battle_outcome(false, {}, "", 0, mid).is_empty() and state.ai_partner_trust(partner_id) == 0, "defeat does not award contract gold or trust")
		return_march(mid)
		mid = start_fight(node_id)
		var loot: Dictionary = state.apply_march_battle_outcome(true, {}, "", 1, mid)
		var expected_gold := int(bounty.get("gold", 0)) + int(partner.get("contract_gold", 0))
		check(int(loot.get("gold", 0)) == expected_gold and state.ai_partner_trust(partner_id) == 1, "eligible victory adds the faction bonus and one trust")
		check(int(state.resources["gold"]) == gold_before and int(state.march_by_id(mid).get("cargo", {}).get("gold", 0)) == expected_gold, "contract payment is physically carried rather than instantly credited")
		state.apply_save(state.to_save().duplicate(true))
		return_march(mid)
		check(int(state.resources["gold"]) == gold_before + expected_gold and state.ai_partner_trust(partner_id) == 1, "return after reload settles the reward and trust once")
		mid = start_fight(node_id)
		check(state.apply_march_battle_outcome(true, {}, "", 1, mid).is_empty() and state.ai_partner_trust(partner_id) == 1, "cooldown prevents repeated contract payment and trust")
		return_march(mid)
		var wrong := "moonpack" if node_id != "moonpack" else "ember_camp"
		mid = start_fight(wrong)
		var wrong_loot: Dictionary = state.apply_march_battle_outcome(true, {}, "", 1, mid)
		check(wrong_loot == state.world_node(wrong).get("bounty", {}) and state.ai_partner_trust(partner_id) == 1, "another node cannot trigger this partner's contract")
		return_march(mid)
	print("AI_WORLD_CONTRACT_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("AI_WORLD_CONTRACT_PASSED")
	quit(0 if failures == 0 else 1)
