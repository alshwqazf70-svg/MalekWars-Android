extends SceneTree

# Uses an isolated save directory; clocks are advanced explicitly, not by
# granting resources or troops. Covers persistence and offline processing.
var state
var checks := 0
var failures := 0
var delivery_signal_seen := false
var delivery_save_blocked := true


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("WORLD_GATHER_TEST_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	state.army["swordsman"] = 10
	state.resources["gold"] = int(state.storage_caps()["gold"]) - 5
	var gold_before: int = int(state.resources["gold"])
	var mid: String = state.start_march("oasis", {"swordsman": 4}, ["malik"])
	check(mid != "" and state.army_count("swordsman") == 6 and state.hero_is_away("malik"), "march reserves real soldiers and hero")
	var march: Dictionary = state.march_by_id(mid)
	state._tick_marches(float(march.get("arrive", 0.0)))
	check(str(state.march_by_id(mid).get("status", "")) == "arrived", "outbound journey must arrive first")
	check(state.begin_march_battle(mid).is_empty(), "resource node cannot initiate battle")
	var cargo: Dictionary = state.gather_arrived(mid)
	check(int(cargo.get("gold", 0)) == 80 and int(state.resources["gold"]) == gold_before, "four troops collect capacity-limited cargo without instant grant")
	check(int(state.resource_node_stock("oasis").get("gold", -1)) == 0, "resource node is depleted by the reservation")
	check(state.gather_arrived(mid).is_empty() and state.start_march("oasis", {"swordsman": 1}, []).is_empty(), "active collection cannot be duplicated or bypassed")
	march = state.march_by_id(mid)
	var saved: Dictionary = state.to_save().duplicate(true)
	check(int(saved.get("version", 0)) == 10, "new resource mission uses the bridge-compatible save")
	var malformed := saved.duplicate(true)
	malformed["marches"][0]["cargo"] = "broken"
	check(not root.get_node("SaveSystem")._is_loadable_data(malformed), "invalid cargo is rejected before overwriting a sound backup")
	state.apply_save(saved)
	check(str(state.march_by_id(mid).get("status", "")) == "gathering" and int(state.resource_node_stock("oasis").get("gold", -1)) == 0, "collection and depletion survive reload")
	# Simulate the app being closed through collection and the return trip.
	march = state.march_by_id(mid)
	var current: float = state.now()
	march["gather_finish"] = current - 20.0
	march["return_depart"] = current - 20.0
	march["return_arrive"] = current - 10.0
	state.last_tick_unix = current - 40.0
	state.apply_offline_progress()
	check(state.march_by_id(mid).is_empty() and not state.hero_is_away("malik"), "offline completion returns the march and hero")
	check(state.army_count("swordsman") == 10 and int(state.army_away.get("swordsman", 0)) == 0, "offline completion returns the army once")
	check(int(state.resources["gold"]) == gold_before + 5, "delivery respects available storage capacity")
	state.apply_offline_progress()
	check(state.army_count("swordsman") == 10 and int(state.resources["gold"]) == gold_before + 5, "repeating offline processing does not duplicate cargo or troops")
	check(int(state.resource_node_stock("oasis").get("gold", -1)) == 0, "exhausted node does not regenerate immediately")
	var empty_mid: String = state.start_march("oasis", {"swordsman": 1}, [])
	state.march_by_id(empty_mid)["status"] = "arrived"
	check(state.gather_arrived(empty_mid).is_empty() and state.recall_march(empty_mid), "Army can be recalled from an exhausted node")
	state._tick_marches(float(state.march_by_id(empty_mid)["return_arrive"]))
	check(state.army_count("swordsman") == 10 and int(state.resource_node_stock("oasis").get("gold", -1)) == 0, "Empty-node recall returns soldiers without creating stock")
	state.world_resource_stock["oasis"]["refresh_at"] = state.now() - 1.0
	check(int(state.resource_node_stock("oasis").get("gold", -1)) == 80, "exhausted node regenerates after its cooldown")
	var cancel_mid: String = state.start_march("oasis", {"swordsman": 2}, [])
	state.march_by_id(cancel_mid)["status"] = "arrived"
	check(int(state.gather_arrived(cancel_mid).get("gold", 0)) == 40, "second team reserves its own cargo")
	check(state.recall_march(cancel_mid) and int(state.resource_node_stock("oasis").get("gold", -1)) == 80, "cancelling collection restores reserved stock")
	state._tick_marches(float(state.march_by_id(cancel_mid)["return_arrive"]))
	check(state.army_count("swordsman") == 10 and int(state.resources["gold"]) == gold_before + 5, "cancelled gathering returns no cargo and no duplicate troops")
	var old_save: Dictionary = state.to_save().duplicate(true)
	old_save["version"] = 4
	old_save.erase("world_resource_stock")
	state.apply_save(old_save)
	check(int(state.resource_node_stock("oasis").get("gold", -1)) == 80, "version-four saves migrate without inventing or losing army")
	# Each resource node reserves and delivers the correct resource, not a
	# cosmetic flag or an unrelated fixed gold reward.
	var sites := {"wild_fields": "food", "cedar_grove": "wood", "stone_ridge": "stone", "iron_outcrop": "iron"}
	for site in sites:
		var resource := str(sites[site])
		state.resources[resource] = 0
		var site_mid: String = state.start_march(str(site), {"swordsman": 1}, [])
		check(site_mid != "", "resource site accepts real troops: " + str(site))
		if site_mid == "":
			continue
		state.march_by_id(site_mid)["status"] = "arrived"
		var site_cargo: Dictionary = state.gather_arrived(site_mid)
		check(int(site_cargo.get(resource, 0)) == 20 and int(state.resources[resource]) == 0, "resource is reserved, not granted instantly: " + str(site))
		state._tick_marches(float(state.march_by_id(site_mid)["return_arrive"]))
		check(int(state.resources[resource]) == 20 and state.army_count("swordsman") == 10, "resource and soldier return exactly once: " + str(site))
	# World quests are awarded for a real positive delivery only; dispatching
	# and reserving cargo are not sufficient, and rewards cannot repeat.
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 1
	var mission_gold: int = int(state.resources["gold"])
	var quest_mid: String = state.start_march("wild_fields", {"swordsman": 1}, [])
	state.march_by_id(quest_mid)["status"] = "arrived"
	state.gather_arrived(quest_mid)
	check(not bool(state.quest_claimed.get("q_world_gather", false)), "gather quest is not completed at reservation")
	state.last_tick_unix = 12345.0
	state.resources_changed.connect(_on_delivery_signal)
	state._tick_marches(float(state.march_by_id(quest_mid)["return_arrive"]))
	state.resources_changed.disconnect(_on_delivery_signal)
	check(delivery_signal_seen and delivery_save_blocked and not state._offline_processing, "direct delivery cannot save before quest rewards are applied")
	check(bool(state.quest_claimed.get("q_world_gather", false)) and bool(state.daily_claimed.get("d_world_gather", false)), "actual delivery completes the one-time and daily world quests")
	check(int(state.resources["gold"]) == mission_gold + 30, "world quest grants its disclosed reward")
	state._tick_marches(state.now() + 10000.0)
	check(int(state.resources["gold"]) == mission_gold + 30, "quest reward cannot be claimed twice on repeated ticks")
	# Full storage and recalls must never trigger either quest.
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 1
	state.resources["food"] = int(state.storage_caps()["food"])
	var full_mid: String = state.start_march("wild_fields", {"swordsman": 1}, [])
	state.march_by_id(full_mid)["status"] = "arrived"
	state.gather_arrived(full_mid)
	state._tick_marches(float(state.march_by_id(full_mid)["return_arrive"]))
	check(not state.quest_claimed.has("q_world_gather") and not state.daily_claimed.has("d_world_gather"), "full storage does not complete delivery quests")
	var recall_mid: String = state.start_march("cedar_grove", {"swordsman": 1}, [])
	state.march_by_id(recall_mid)["status"] = "arrived"
	state.gather_arrived(recall_mid)
	state.recall_march(recall_mid)
	state._tick_marches(float(state.march_by_id(recall_mid)["return_arrive"]))
	check(not state.quest_claimed.has("q_world_gather") and not state.daily_claimed.has("d_world_gather"), "cancelled cargo does not complete delivery quests")
	# A pre-feature version-five collection lacks the reason tag. It must
	# still complete its delivery and daily quest after a reload and absence.
	var legacy_mid: String = state.start_march("iron_outcrop", {"swordsman": 1}, [])
	state.march_by_id(legacy_mid)["status"] = "arrived"
	state.gather_arrived(legacy_mid)
	state.march_by_id(legacy_mid).erase("return_reason")
	var legacy: Dictionary = state.to_save().duplicate(true)
	legacy["daily_day"] = "2000-01-01"
	state.apply_save(legacy)
	var legacy_march: Dictionary = state.march_by_id(legacy_mid)
	legacy_march["gather_finish"] = state.now() - 20.0
	legacy_march["return_arrive"] = state.now() - 10.0
	state.last_tick_unix = state.now() - 40.0
	state.apply_offline_progress()
	check(bool(state.quest_claimed.get("q_world_gather", false)) and bool(state.daily_claimed.get("d_world_gather", false)), "legacy collection completes both quests offline after the daily rollover")
	check(state.daily_day == root.get_node("QuestManager").snapshot_day(), "offline delivery uses the current daily quest date")
	print("WORLD_GATHER_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_GATHER_TESTS_PASSED")
	quit(0 if failures == 0 else 1)


func _on_delivery_signal() -> void:
	delivery_signal_seen = true
	var timestamp: float = state.last_tick_unix
	root.get_node("SaveSystem").save_game()
	delivery_save_blocked = delivery_save_blocked and state._offline_processing and state.last_tick_unix == timestamp
