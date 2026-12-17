extends SceneTree

# Real AI and attacks breach a home gate; no damage or outcome is injected.
# The oversized attacking force is a mechanics fixture, not a balance test.
var battle
var state
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("HOME_SIEGE_LIVE_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("App").pending_battle = {}
	state.reset_new_game()
	state.tutorial_done = true
	state.settings["quality"] = "low"
	state.buildings["castle"]["level"] = 2
	state.buildings["walls"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.campaign_stars["c1s1"] = 1
	state.army["swordsman"] = 1
	state._update_world_raid(state.now())
	state.world_raid["arrive"] = state.now() - 1.0
	state._update_world_raid(state.now())
	state.world_raid["enemy"] = {"bandit": 24, "ram": 20}
	var raid: Dictionary = state.begin_world_raid()
	battle = load("res://scenes/battle.tscn").instantiate()
	battle.configure({"raid_id": str(raid.get("id", "")), "stage_id": "c1s1", "player": {"swordsman": 1}, "heroes": [], "enemy": {"bandit": 24, "ram": 20}, "siege": false})
	root.add_child(battle)
	battle.rng.seed = 2027
	battle.speed = 3.0
	var gate = battle._home_gate()
	check(gate != null and gate.team == 0 and gate.max_hp > 0, "built walls spawn a damageable player gate")
	var deadline := Time.get_ticks_msec() + 90000
	var gate_attacked := false
	var crossed_early := false
	while not battle.gate_breached and Time.get_ticks_msec() < deadline and not battle.ended:
		await process_frame
		if is_instance_valid(gate) and gate.hp < gate.max_hp:
			gate_attacked = true
		if not battle.gate_breached:
			for enemy in battle.enemy_units:
				if is_instance_valid(enemy) and enemy.alive and enemy.global_position.x < -4.25:
					crossed_early = true
	# A heavily grouped ram attack may destroy the gate in a single frame.
	gate_attacked = gate_attacked or battle.gate_breached
	check(gate_attacked, "AI attackers deal real damage to the gate")
	check(not crossed_early, "attackers cannot cross intact fortifications")
	check(battle.gate_breached, "real AI attacks eventually breach the gate")
	check(state.building_level("walls") == 1, "battle damage does not erase the saved wall building")
	battle.queue_free()
	await process_frame
	if failures == 0:
		print("HOME_SIEGE_LIVE_PASSED")
	quit(0 if failures == 0 else 1)
