extends Node

var failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("TEST FAILED: " + label)


func _run() -> void:
	App.setup()
	GameState.reset_new_game()
	_check(Fonts.regular != null and Fonts.bold != null and Fonts.title != null, "Arabic fonts load")
	_check(Loc.lang == "ar" and Loc.is_rtl(), "Arabic-only RTL locale")
	_check(Loc.t("app_title") == "مالك وورز", "Arabic title string")

	var scenes := [
		"res://scenes/boot.tscn",
		"res://scenes/title.tscn",
		"res://scenes/kingdom.tscn",
		"res://scenes/battle.tscn",
		"res://scenes/campaign.tscn",
		"res://scenes/world_map.tscn",
	]
	for path in scenes:
		var packed := load(path) as PackedScene
		_check(packed != null, "Scene resource loads: " + path)
		if packed == null or path == "res://scenes/boot.tscn":
			continue
		if path == "res://scenes/battle.tscn":
			App.pending_battle = {"stage_id": "c1s1", "player": {"swordsman": 2}, "enemy": {"bandit": 2}}
		var instance := packed.instantiate()
		_check(instance != null, "Scene instantiates: " + path)
		if instance == null:
			continue
		add_child(instance)
		await get_tree().process_frame
		instance.queue_free()
		await get_tree().process_frame
		if path == "res://scenes/battle.tscn":
			App.pending_battle = {}

	GameState.reset_new_game()
	var home_swords := GameState.army_count("swordsman")
	var blocked := GameState.start_march("village_a", {"swordsman": 1}, [])
	_check(blocked == "", "Locked chapter target rejects march")
	_check(GameState.army_count("swordsman") == home_swords, "Rejected march does not deduct troops")
	_check(GameState.start_march("not_a_real_node", {"swordsman": 1}, []) == "", "Unknown world node rejects march")
	_check(GameState.start_march("oasis", {"swordsman": -1}, []) == "", "Negative troop count rejects march")
	var resource_march := GameState.start_march("oasis", {"swordsman": 1}, [])
	_check(resource_march != "", "Unlocked resource node accepts a valid march")
	GameState.reset_new_game()

	GameState.buildings["hospital"] = {"level": 1, "busy_until": 0}
	GameState.army["swordsman"] = 0
	GameState.wounded = {"swordsman": 1}
	GameState._heal_wounded(1.0)
	_check(GameState.army_count("swordsman") == 0 and GameState.wounded_total() == 1, "Hospital keeps fractional healing progress")
	GameState._heal_wounded(6.0)
	_check(GameState.army_count("swordsman") == 1 and GameState.wounded_total() == 0, "Hospital heals after accumulated time")

	GameState.heal_frac = 0.42
	GameState.prod_frac["food"] = 0.37
	var snapshot := GameState.to_save()
	GameState.heal_frac = 0.0
	GameState.prod_frac = {}
	GameState.apply_save(snapshot)
	_check(absf(GameState.heal_frac - 0.42) < 0.001, "Healing fraction survives save and restore")
	_check(absf(float(GameState.prod_frac.get("food", 0.0)) - 0.37) < 0.001, "Production fraction survives save and restore")

	GameState.reset_new_game()
	var before := GameState.army_count("swordsman")
	var training_started := GameState.start_training("swordsman", 2)
	_check(training_started, "Training starts when affordable")
	_check(GameState.army_count("swordsman") == before, "Training does not add troops before completion")
	GameState._resolve_timers(GameState.now() + 3600.0)
	_check(GameState.army_count("swordsman") == before + 2, "Completed training adds the selected troop count")

	GameState.reset_new_game()
	var gold_before := int(GameState.resources.get("gold", 0))
	GameState.apply_battle_outcome(false, {}, "c1s1", 0)
	_check(int(GameState.resources.get("gold", 0)) == gold_before and not GameState.campaign_stars.has("c1s1"), "Defeat grants no campaign reward")
	GameState.apply_battle_outcome(true, {}, "c1s1", 3)
	_check(GameState.campaign_stars.get("c1s1", 0) == 3, "Victory records campaign stars")
	_check(GameState.unlocked_stage == "c1s2", "Victory unlocks the next campaign stage")
	_check(Catalog.next_stage("c1s5") == "c2s1", "Campaign stages follow numeric chapter order")

	if failures == 0:
		print("RUNTIME_SCENE_TESTS_PASSED")
	else:
		push_error("RUNTIME_SCENE_TESTS_FAILED=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
