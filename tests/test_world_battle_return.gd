extends SceneTree

# State integration for world-battle outcomes and the real return journey.
# No damage is simulated here: actual combat is covered by live battle tests.
var state
var checks := 0
var failures := 0
var observed_atomic_signal := false
var blocked_signal_save := false


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("WORLD_BATTLE_RETURN_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.get("id", ""))] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for quest in ProgressRules.DAILY:
		state.daily_claimed[str(quest.get("id", ""))] = true
	state.quest_claimed.erase("q_world_gather")
	state.daily_claimed.erase("d_world_gather")
	state.unlocked_stage = "c2s1"
	state.army["swordsman"] = 10
	var before_resources: Dictionary = state.resources.duplicate(true)
	var mid: String = state.start_march("village_a", {"swordsman": 4}, ["malik"])
	check(mid != "", "battle march starts")
	state.march_by_id(mid)["status"] = "arrived"
	check(not state.begin_march_battle(mid).is_empty(), "arrived combat march enters battle")
	state.last_tick_unix = 12345.0
	state.marches_changed.connect(_on_outcome_signal)
	var reward: Dictionary = state.apply_march_battle_outcome(true, {"swordsman": 1}, "c2s1", 2, mid)
	state.marches_changed.disconnect(_on_outcome_signal)
	check(observed_atomic_signal and blocked_signal_save and not state._offline_processing, "return callbacks cannot save a half-settled world battle")
	check(not reward.is_empty() and state.resources == before_resources, "battle rewards are carried instead of granted at the front")
	check(state.army_count("swordsman") == 6 and int(state.army_away.get("swordsman", 0)) == 3, "only losses leave the away army at battle end")
	var returning: Dictionary = state.march_by_id(mid)
	check(str(returning.get("status", "")) == "returning" and state.hero_is_away("malik"), "survivors and hero remain away during return")
	check(bool(state.occupied.get("village_a", false)), "winning a world battle occupies that destination")
	check(state.apply_march_battle_outcome(true, {}, "c2s1", 2, mid).is_empty(), "returning battle cannot be settled twice")
	var saved: Dictionary = state.to_save().duplicate(true)
	state.apply_save(saved)
	returning = state.march_by_id(mid)
	state._tick_marches(float(returning.get("return_arrive", 0.0)))
	check(state.army_count("swordsman") == 9 and int(state.army_away.get("swordsman", 0)) == 0 and not state.hero_is_away("malik"), "reload preserves the exact returning army and hero")
	check(int(state.resources["food"]) == int(before_resources["food"]) + int(reward.get("food", 0)) and int(state.resources["wood"]) == int(before_resources["wood"]) + int(reward.get("wood", 0)), "carried rewards arrive once with the army")
	check(not bool(state.quest_claimed.get("q_world_gather", false)), "battle spoils cannot claim a gathering quest")
	var after_delivery: Dictionary = state.resources.duplicate(true)
	state._tick_marches(state.now() + 1000.0)
	check(state.resources == after_delivery and state.army_count("swordsman") == 9, "repeating return settlement grants nothing")
	state.occupied["village_a"] = false
	var repeat: String = state.start_march("village_a", {"swordsman": 1}, [])
	state.march_by_id(repeat)["status"] = "arrived"
	state.begin_march_battle(repeat)
	check(state.apply_march_battle_outcome(true, {}, "c2s1", 1, repeat).is_empty(), "repeated stage gives no first-clear reward")
	check(bool(state.occupied.get("village_a", false)), "repeat world victory still occupies its destination")
	state._tick_marches(float(state.march_by_id(repeat).get("return_arrive", 0.0)))
	var defeat: String = state.start_march("village_a", {"swordsman": 1}, [])
	state.march_by_id(defeat)["status"] = "arrived"
	state.begin_march_battle(defeat)
	state.apply_march_battle_outcome(false, {"swordsman": 1}, "c2s1", 0, defeat)
	check(state.march_by_id(defeat).is_empty() and bool(state.occupied.get("village_a", false)), "destroyed force is cleared without erasing prior ownership")
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 6
	state.last_tick_unix = 12345.0
	observed_atomic_signal = false
	blocked_signal_save = false
	state.resources_changed.connect(_on_outcome_signal)
	state.apply_campaign_battle_outcome(true, {}, "c1s1", 1)
	state.resources_changed.disconnect(_on_outcome_signal)
	check(observed_atomic_signal and blocked_signal_save and str(state.unlocked_stage) == "c1s2", "campaign reward callbacks cannot save before the next stage unlocks")
	state._offline_processing = true
	state.last_tick_unix = 12345.0
	state.apply_campaign_battle_outcome(false, {}, "c1s1", 0)
	check(state._offline_processing and state.last_tick_unix == 12345.0, "nested outcome preserves the existing offline save barrier")
	state._offline_processing = false
	print("WORLD_BATTLE_RETURN_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_BATTLE_RETURN_PASSED")
	quit(0 if failures == 0 else 1)


func _on_outcome_signal() -> void:
	observed_atomic_signal = bool(state._offline_processing)
	var timestamp: float = state.last_tick_unix
	root.get_node("SaveSystem").save_game()
	blocked_signal_save = state.last_tick_unix == timestamp
