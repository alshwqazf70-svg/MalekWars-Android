extends SceneTree

# A real independent world battle with a deliberately strong test army.
# No enemy death, damage or outcome is injected; this is not a balance proof.
var state
var battle
var outcome: Dictionary = {}
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("WORLD_ENCOUNTER_LIVE_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("App").pending_battle = {}
	state.reset_new_game()
	state.tutorial_done = true
	state.settings["quality"] = "low"
	state.unlocked_stage = "c2s1"
	state.army["swordsman"] = 80
	var node: Dictionary = state.world_node("moonpack")
	var mid: String = state.start_march("moonpack", {"swordsman": 80}, [])
	state.march_by_id(mid)["status"] = "arrived"
	var march: Dictionary = state.begin_march_battle(mid)
	var stars_before: Dictionary = state.campaign_stars.duplicate(true)
	battle = load("res://scenes/battle.tscn").instantiate()
	battle.configure({"march_id": mid, "stage_id": "", "player": march.get("army", {}), "heroes": [], "enemy": node.get("enemy", {}), "biome": node.get("biome", "forest"), "siege": false})
	root.add_child(battle)
	battle.rng.seed = 2028
	battle.battle_over.connect(_on_battle_over)
	battle.speed = 3.0
	check(battle.stage_id == "" and battle.spawn_plan_enemy == node.get("enemy", {}), "actual independent monster composition is spawned")
	var deadline := Time.get_ticks_msec() + 90000
	while outcome.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not outcome.is_empty() and bool(outcome.get("win", false)), "real combat defeats the independent monster encounter")
	check(state.campaign_stars == stars_before and state.unlocked_stage == "c2s1", "independent encounter does not alter campaign progression")
	var returning: Dictionary = state.march_by_id(mid)
	check(str(returning.get("status", "")) == "returning" and returning.get("cargo", {}) == node.get("bounty", {}), "actual combat sends its bounty home with survivors")
	battle.queue_free()
	await process_frame
	if failures == 0:
		print("WORLD_ENCOUNTER_LIVE_PASSED")
	quit(0 if failures == 0 else 1)


func _on_battle_over(value: Dictionary) -> void:
	outcome = value
