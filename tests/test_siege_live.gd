extends SceneTree

# End-to-end fortress combat with real actors, AI, projectiles and outcomes.
# The fixture intentionally uses a much larger army than the visual cap; no
# damage, gate breach or enemy death is injected by this test.
var battle
var state
var outcome: Dictionary = {}
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("SIEGE_LIVE_TEST_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("App").pending_battle = {}
	state.reset_new_game()
	state.settings["quality"] = "low"
	state.tutorial_done = true
	state.unlocked_stage = "c4s1"
	var army := {"knight": 80, "shieldguard": 80, "archer": 80, "ram": 80}
	state.army = army.duplicate()
	check(state.can_launch_campaign("c4s1"), "fortress stage accepts a qualifying real army")
	battle = load("res://scenes/battle.tscn").instantiate()
	battle.configure({"stage_id": "c4s1", "player": army})
	root.add_child(battle)
	battle.rng.seed = 2027
	battle.battle_over.connect(_on_battle_over)
	battle.speed = 3.0
	check(battle.siege_enabled, "fortress stage uses siege defenses")
	var represented := 0
	for actor in battle.player_units:
		if not actor.is_hero:
			represented += actor.squad_size
	check(represented == 320 and battle.player_units.size() <= 15, "large army is fully represented under the low-quality cap")
	var deadline := Time.get_ticks_msec() + 110000
	while outcome.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not outcome.is_empty(), "real siege AI finishes within 110 seconds")
	if not outcome.is_empty():
		check(bool(outcome.get("win", false)), "overwhelming trained force can capture the fortress")
		check(battle.gate_breached, "real attacks breach the gate")
		check(int(state.campaign_stars.get("c4s1", 0)) > 0, "actual victory advances campaign progress")
		for id in army:
			var lost := int((outcome.get("losses", {}) as Dictionary).get(id, 0))
			check(lost >= 0 and lost <= int(army[id]), "siege losses stay within deployed army: " + str(id))
		print("SIEGE_LIVE_RESULT=", JSON.stringify(outcome))
	battle.queue_free()
	await process_frame
	if failures == 0:
		print("SIEGE_LIVE_PASSED")
	quit(0 if failures == 0 else 1)


func _on_battle_over(result: Dictionary) -> void:
	outcome = result
