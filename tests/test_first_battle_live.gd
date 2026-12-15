extends SceneTree

# A real BattleController, actors and AI under GL compatibility. The clock is
# accelerated, but no damage, outcome or enemy deaths are injected by the test.
var battle: BattleController
var state
var app
var result: Dictionary = {}
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FIRST_BATTLE_TEST_FAILED: " + message)


func _run() -> void:
	print("FIRST_BATTLE_LIVE_SETUP")
	state = root.get_node("GameState")
	app = root.get_node("App")
	app.pending_battle = {}
	state.reset_new_game()
	state.settings["quality"] = "low"
	state.buildings["farm"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.buildings["barracks"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.tutorial_step = ProgressRules.step_index("train_first_army")
	check(state.start_training("swordsman", 6), "six soldiers can start training")
	state._resolve_timers(state.now() + 120.0)
	check(state.can_launch_campaign("c1s1"), "completed training permits the first stage")
	state.tutorial_step = ProgressRules.step_index("win_first")
	battle = load("res://scenes/battle.tscn").instantiate() as BattleController
	battle.configure({"stage_id": "c1s1"})
	print("FIRST_BATTLE_LIVE_INSTANTIATING")
	root.add_child(battle)
	print("FIRST_BATTLE_LIVE_STARTED")
	battle.rng.seed = 2026
	battle.battle_over.connect(_on_battle_over)
	battle.speed = 3.0
	check(not battle.siege_enabled, "first stage is an open-field encounter")
	check(battle.player_units.size() == 7 and battle.enemy_units.size() == 4, "actual armies spawn without fortress structures")
	var deadline := Time.get_ticks_msec() + 90000
	while result.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not result.is_empty(), "real-time AI battle finishes within 90 seconds")
	if not result.is_empty():
		check(bool(result.get("win", false)), "starting force can win the first encounter")
		check(int(state.campaign_stars.get("c1s1", 0)) > 0, "real victory records first stage")
		check(state.tutorial_step == ProgressRules.step_index("open_heroes"), "real victory advances tutorial")
		print("FIRST_BATTLE_RESULT=", JSON.stringify(result))
	battle.queue_free()
	await process_frame
	if failures == 0:
		print("FIRST_BATTLE_LIVE_PASSED")
	quit(0 if failures == 0 else 1)


func _on_battle_over(outcome: Dictionary) -> void:
	result = outcome
