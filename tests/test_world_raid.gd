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
		push_error("WORLD_RAID_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	state.army["swordsman"] = 10
	state._update_world_raid(state.now())
	check(state.world_raid.is_empty(), "raids are locked for new players")
	state.buildings["castle"]["level"] = 2
	state.campaign_stars["c1s1"] = 1
	state._update_world_raid(state.now())
	check(str(state.world_raid.get("status", "")) == "warning" and not state.world_raid.get("enemy", {}).is_empty(), "raid has a warning and a real enemy composition")
	check(str(state.world_raid.get("kind", "")) == "bandits" and state.world_raid_sequence == 1, "first raid starts the authored rotation exactly once")
	check(state.begin_world_raid().is_empty(), "raid cannot start before warning expires")
	var before: Dictionary = state.resources.duplicate(true)
	state.world_raid["arrive"] = state.now() - 20.0
	state.last_tick_unix = state.now() - 40.0
	state.apply_offline_progress()
	check(str(state.world_raid.get("status", "")) == "ready" and state.army_count("swordsman") == 10, "offline arrival waits without harming the garrison")
	check(int(state.resources["gold"]) >= int(before["gold"]), "offline arrival does not steal resources")
	var saved: Dictionary = state.to_save().duplicate(true)
	state.apply_save(saved)
	check(str(state.world_raid.get("status", "")) == "ready" and state.world_raid_sequence == 1, "ready raid and rotation survive reload")
	var started: Dictionary = state.begin_world_raid()
	var raid_id := str(started.get("id", ""))
	check(raid_id != "" and state.begin_world_raid().is_empty(), "the same raid cannot start twice")
	state.apply_save(state.to_save().duplicate(true))
	check(str(state.world_raid.get("status", "")) == "ready", "interrupted raid can be resumed")
	state.begin_world_raid()
	check(state.resolve_world_raid("wrong-id", true, {}).is_empty(), "wrong raid id cannot claim rewards")
	var gold_before: int = int(state.resources["gold"])
	var reward: Dictionary = state.resolve_world_raid(raid_id, true, {"swordsman": 2})
	check(int(reward.get("gold", 0)) > 0 and int(state.resources["gold"]) == gold_before + int(reward.get("gold", 0)), "victory grants the actual disclosed reward")
	check(state.army_count("swordsman") == 8 and int(state.wounded.get("swordsman", 0)) == 0, "losses and hospital rounding apply to the home army")
	check(state.resolve_world_raid(raid_id, true, {}).is_empty(), "raid settlement cannot repeat")
	state._update_world_raid(state.now())
	check(state.world_raid.is_empty(), "cooldown prevents immediate regeneration")
	state.world_raid_next_at = state.now() - 1.0
	state._update_world_raid(state.now())
	check(str(state.world_raid.get("kind", "")) == "raiders" and state.world_raid_sequence == 2, "next raid advances to a different authored faction")
	state.world_raid["arrive"] = state.now() - 1.0
	state._update_world_raid(state.now())
	var loss_raid: Dictionary = state.begin_world_raid()
	var loss_resources: Dictionary = state.resources.duplicate(true)
	check(state.resolve_world_raid(str(loss_raid["id"]), false, {}).is_empty() and state.resources == loss_resources, "defeat gives no reward or resource theft")
	var bad: Dictionary = state.to_save().duplicate(true)
	bad["world_raid"] = {"enemy": "invalid"}
	check(not root.get_node("SaveSystem")._is_loadable_data(bad), "malformed enemy data is rejected")
	print("WORLD_RAID_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_RAID_PASSED")
	quit(0 if failures == 0 else 1)
