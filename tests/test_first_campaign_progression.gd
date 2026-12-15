extends SceneTree

var state
var tutorial
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FIRST_CAMPAIGN_TEST_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	tutorial = root.get_node("TutorialDirector")
	state.reset_new_game()
	check(ProgressRules.step_at(state.tutorial_step).get("id", "") == "tap_castle", "new player starts at castle tutorial")
	tutorial.notify_opened("castle")
	check(ProgressRules.step_at(state.tutorial_step).get("id", "") == "build_farm", "opening castle introduces farm")
	check(state.start_upgrade("farm"), "new player can afford and start the farm")
	state._resolve_timers(state.now() + 100.0)
	check(ProgressRules.step_at(state.tutorial_step).get("id", "") == "open_farm", "completed farm opens production lesson")
	tutorial.notify_opened("farm")
	check(state.start_upgrade("barracks"), "new player can start barracks after farm")
	state._resolve_timers(state.now() + 100.0)
	check(ProgressRules.step_at(state.tutorial_step).get("id", "") == "train_first_army", "completed barracks leads to army training")
	state.reset_new_game()
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	state.tutorial_step = ProgressRules.step_index("train_first_army")
	var train_step: int = state.tutorial_step
	check(state.campaign_missing_troops("c1s1").get("swordsman", 0) == 6, "six swordsmen required from a new army")
	check(not state.can_launch_campaign("c1s1"), "Malik alone cannot launch the first battle")
	var screen = load("res://scripts/campaign/CampaignScreen.gd").new()
	check(screen._troop_requirement_text("c1s1").contains("6"), "campaign explains the missing quantity")
	screen.free()
	var app = root.get_node("App")
	app.pending_battle = {"sentinel": true}
	app.go_battle({"stage_id": "c1s1"})
	check(app.pending_battle.has("sentinel"), "App blocks a direct insufficient campaign launch")
	check(state.start_training("swordsman", 5), "first batch of five can start")
	check(state.tutorial_step == train_step, "tutorial waits for completion, not training start")
	state._resolve_timers(state.now() + 100.0)
	check(state.army_count("swordsman") == 5 and state.tutorial_step == train_step, "five completed swordsmen remain insufficient")
	check(state.campaign_missing_troops("c1s1").get("swordsman", 0) == 1, "exactly one swordsman missing")
	check(state.start_training("swordsman", 1), "single additional swordsman can be trained")
	check(state.tutorial_step == train_step, "pending sixth soldier is not counted")
	state._resolve_timers(state.now() + 100.0)
	check(state.army_count("swordsman") == 6, "six swordsmen completed")
	check(state.tutorial_step == ProgressRules.step_index("open_campaign"), "tutorial opens campaign after six completed soldiers")
	check(state.can_launch_campaign("c1s1"), "first campaign can launch with actual required army")
	state.unlocked_stage = "c1s2"
	check(not state.can_launch_campaign("c1s2") and int(state.campaign_missing_troops("c1s2").get("swordsman", 0)) == 2, "later stage troop requirements also enforced")
	app.pending_battle = {"sentinel": true}
	app.go_battle({"stage_id": "c1s1", "player": {"swordsman": 1}})
	check(app.pending_battle.has("sentinel"), "understrength custom campaign composition cannot bypass guard")
	state.reset_new_game()
	check(not state.inventory.is_empty(), "new player starts with equipment")
	state.inventory.clear() # Simulate an older save without any equipment.
	state.campaign_stars["c1s1"] = 1
	state.tutorial_step = ProgressRules.step_index("open_heroes")
	tutorial.notify_tab("heroes")
	check(tutorial.allow_tab("heroes"), "heroes tab remains available during equipment lesson")
	check(state.inventory.size() == 1 and state.inventory[0].get("def_id", "") == "iron_sword", "one-star victory receives tutorial equipment")
	tutorial._sync_satisfied()
	check(state.inventory.size() == 1, "tutorial equipment is not duplicated")
	check(state.equip_item("malik", str(state.inventory[0].get("uid", "")), "weapon"), "tutorial item can be equipped")
	tutorial.notify_equip()
	check(state.tutorial_step == ProgressRules.step_index("upgrade_castle"), "equipping advances tutorial")
	state.tutorial_step = ProgressRules.step_index("start_research")
	check(tutorial.allow_tab("research") and tutorial.allow_building("academy"), "research lesson can be reopened via tab or academy")
	check(not state.start_research("unknown_research"), "unknown research cannot start")
	state.reset_new_game()
	state.resources = {"food": 10000, "wood": 10000, "stone": 10000, "iron": 10000, "gold": 10000, "gems": 0}
	check(not state.can_upgrade("unknown_building"), "unknown building cannot be constructed")
	check(not state.can_upgrade("academy") and not state.start_upgrade("academy"), "academy cannot bypass locked district")
	state.buildings["castle"]["level"] = 3
	state.tutorial_step = ProgressRules.step_index("expand_academy_district")
	check(tutorial.allow_building("quarry") and tutorial.allow_building("gold_mine"), "economic producers available during expansion step")
	check(state.expand_district() and state.expand_district() and state.expand_district(), "castle level 3 permits all three expansions")
	check(state.districts_unlocked == 4 and state.tutorial_step == ProgressRules.step_index("build_academy"), "expansion step completes before academy")
	check(state.can_upgrade("academy"), "academy opens in district four with castle requirement")
	var old: Dictionary = state.to_save().duplicate(true)
	old["version"] = 3
	old["tutorial_done"] = false
	old["tutorial_step"] = 4
	old["army"] = {}
	old["campaign_stars"] = {}
	state.apply_save(old)
	check(state.tutorial_step == ProgressRules.step_index("train_first_army"), "old unfinished campaign tutorial migrates to training")
	old["tutorial_step"] = 6
	old["campaign_stars"] = {"c1s1": 1}
	state.apply_save(old)
	check(state.tutorial_step == ProgressRules.step_index("open_heroes"), "old post-battle tutorial preserves progress")
	old["tutorial_step"] = 9
	old["districts_unlocked"] = 2
	old["buildings"].erase("academy")
	state.apply_save(old)
	check(state.tutorial_step == ProgressRules.step_index("expand_academy_district"), "old academy tutorial guides locked districts")
	var saved: Dictionary = state.to_save().duplicate(true)
	state.apply_save(saved)
	check(state.tutorial_step == ProgressRules.step_index("expand_academy_district"), "new save is not migrated twice")
	print("FIRST_CAMPAIGN_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("FIRST_CAMPAIGN_TESTS_PASSED")
	quit(0 if failures == 0 else 1)
