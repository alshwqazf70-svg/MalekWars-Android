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
	var retry_hud = load("res://scripts/ui/BattleHUD.gd").new()
	check(not retry_hud._retry_needs_army_selection({"stage_id": "c1s1", "player": {"swordsman": 6}}), "valid army can retry directly")
	check(retry_hud._retry_needs_army_selection({"stage_id": "c1s1", "player": {"swordsman": 8}}), "losses in an extra detachment require reselection instead of a silent retry")
	check(retry_hud._retry_needs_army_selection({"stage_id": "c1s1", "player": {"swordsman": 5}}), "understrength army cannot retry")
	retry_hud.free()
	state.army["swordsman"] = 10
	state.army["archer"] = 3
	var picker = load("res://scripts/campaign/CampaignScreen.gd").new()
	root.add_child(picker)
	picker._open_deployment_picker("c1s1")
	check(int(picker._deployment_counts.get("swordsman", 0)) == 6 and int(picker._deployment_counts.get("archer", -1)) == 0, "campaign picker begins with required troops and keeps extras in reserve")
	check(picker._formation_picker.item_count == 3, "campaign picker offers three real deployment formations")
	picker._adjust_deployment("swordsman", -5)
	check(int(picker._deployment_counts["swordsman"]) == 6, "campaign picker cannot go below stage minimum")
	picker._adjust_deployment("swordsman", 5)
	picker._adjust_deployment("archer", 5)
	check(int(picker._deployment_counts["swordsman"]) == 10 and int(picker._deployment_counts["archer"]) == 3, "campaign picker can deploy extras without exceeding the home garrison")
	picker._adjust_deployment("archer", -1)
	check(int(picker._deployment_counts["archer"]) == 2 and state.army_count("archer") == 3, "adjusting formation preserves uncommitted reserves")
	picker._close_deployment_picker()
	picker.free()
	state.army["swordsman"] = 6
	state.army.erase("archer")
	var battle = load("res://scripts/combat/BattleController.gd").new()
	battle.configure({"stage_id": "c1s1"})
	check(not battle.siege_enabled, "first battle does not spawn fortress defenses")
	battle.configure({"stage_id": "c4s1", "formation": "guard"})
	check(battle.siege_enabled and battle.formation_style == "guard", "fortress stage keeps siege defenses and selected formation")
	battle.configure({"stage_id": "c1s1", "formation": "invalid"})
	check(battle.formation_style == "balanced", "invalid formation falls back safely")
	battle.free()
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
	_test_playable_tutorial_path()
	_test_first_defeat_recovery()
	_test_due_jobs_not_overwritten()
	_test_old_inventory_ids()
	print("FIRST_CAMPAIGN_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("FIRST_CAMPAIGN_TESTS_PASSED")
	quit(0 if failures == 0 else 1)


func _finish_jobs() -> void:
	state._resolve_timers(state.now() + 10000.0)


func _test_playable_tutorial_path() -> void:
	# Model-level playthrough: no resource injection and no forced building
	# levels. Combat outcome is simulated, not a real-time battle test.
	state.reset_new_game()
	tutorial.notify_opened("castle")
	check(state.start_upgrade("farm"), "playthrough starts farm")
	_finish_jobs()
	tutorial.notify_opened("farm")
	check(state.start_upgrade("barracks"), "playthrough starts barracks")
	_finish_jobs()
	check(state.start_training("swordsman", 5), "playthrough trains first batch")
	_finish_jobs()
	check(state.start_training("swordsman", 1), "playthrough trains sixth swordsman")
	_finish_jobs()
	tutorial.notify_tab("campaign")
	check(state.can_launch_campaign("c1s1"), "playthrough reaches a launchable first battle")
	check(tutorial.allow_tab("army") and tutorial.allow_tab("campaign"), "first-battle lesson permits retraining and retrying after defeat")
	state.apply_battle_outcome(true, {}, "c1s1", 1)
	tutorial.notify_battle(true, "c1s1")
	check(state.tutorial_step == ProgressRules.step_index("open_heroes"), "playthrough progresses after simulated victory")
	tutorial.notify_tab("heroes")
	var item: Dictionary = state.inventory[0]
	var definition: Dictionary = root.get_node("Catalog").equipment[str(item["def_id"])]
	check(state.equip_item("malik", str(item["uid"]), str(definition["slot"])), "playthrough equips an existing item")
	tutorial.notify_equip()
	check(tutorial.allow_building("quarry"), "castle lesson permits resource recovery")
	check(state.start_upgrade("castle"), "playthrough starts castle level two")
	_finish_jobs()
	check(state.expand_district(), "playthrough opens district two")
	check(state.start_upgrade("quarry"), "playthrough constructs quarry")
	_finish_jobs()
	check(state.start_upgrade("gold_mine"), "playthrough constructs gold mine")
	_finish_jobs()
	check(state.start_upgrade("lumber"), "playthrough constructs lumber mill")
	_finish_jobs()
	# Fast-forward gathering only; the rates and storage remain real game logic.
	state._produce(100.0 * 3600.0)
	check(state.expand_district(), "playthrough opens district three")
	check(state.start_upgrade("castle"), "playthrough starts castle level three")
	_finish_jobs()
	check(state.expand_district(), "playthrough opens academy district")
	check(state.start_upgrade("academy"), "playthrough builds academy")
	_finish_jobs()
	check(state.tutorial_step == ProgressRules.step_index("start_research"), "playthrough reaches research lesson")
	check(state.start_research("food_prod"), "playthrough starts research")
	tutorial.notify_research()
	check(state.tutorial_step == ProgressRules.step_index("open_world"), "research advances to world lesson")
	_finish_jobs()
	var persisted: Dictionary = state.to_save().duplicate(true)
	state.apply_save(persisted)
	check(state.building_level("academy") == 1 and state.research_level("food_prod") == 1 and state.districts_unlocked == 4, "playthrough buildings, research and districts survive save")


func _test_due_jobs_not_overwritten() -> void:
	state.reset_new_game()
	state.tutorial_done = true
	state.resources = {"food": 5000, "wood": 5000, "stone": 5000, "iron": 3000, "gold": 3000, "gems": 10}
	state.buildings["farm"] = {"level": 1, "pending_level": 2, "busy_until": state.now() - 1.0}
	state.buildings["castle"]["level"] = 3
	state.buildings["barracks"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.buildings["academy"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.training = {"unit": "swordsman", "count": 3, "finish_at": state.now() - 1.0}
	state.researching = {"id": "food_prod", "finish_at": state.now() - 1.0}
	check(state.start_training("swordsman", 1), "new training starts after resolving expired jobs")
	check(state.building_level("farm") == 2 and state.army_count("swordsman") == 3 and state.research_level("food_prod") == 1, "all simultaneous completed jobs are applied before replacement")
	check(int(state.training.get("count", 0)) == 1, "new queue retains the new batch")
	check(state.start_research("food_prod"), "new research starts at the completed level")
	check(state.start_upgrade("farm") and int(state.buildings["farm"]["pending_level"]) == 3, "new building upgrade follows completed level")


func _test_first_defeat_recovery() -> void:
	state.reset_new_game()
	state.buildings["farm"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.buildings["barracks"] = {"level": 1, "pending_level": 0, "busy_until": 0}
	state.army = {"swordsman": 6}
	state.tutorial_step = ProgressRules.step_index("win_first")
	state.apply_battle_outcome(false, {"swordsman": 6}, "c1s1", 0)
	tutorial.notify_battle(false, "c1s1")
	check(state.tutorial_step == ProgressRules.step_index("win_first"), "defeat does not advance victory lesson")
	check(tutorial.allow_tab("army") and tutorial.allow_tab("campaign") and tutorial.allow_building("barracks"), "defeat leaves recovery and retry accessible")
	check(not state.can_launch_campaign("c1s1"), "lost soldiers must be replaced before retry")
	check(state.start_training("swordsman", 5), "first replacement batch starts")
	_finish_jobs()
	check(state.start_training("swordsman", 1), "sixth replacement starts")
	_finish_jobs()
	check(state.can_launch_campaign("c1s1"), "retrained army can retry first battle")


func _test_old_inventory_ids() -> void:
	state.reset_new_game()
	var old: Dictionary = state.to_save().duplicate(true)
	old.erase("item_seq")
	old["inventory"] = [
		{"uid": "it87", "def_id": "iron_sword", "equipped_hero": "malik"},
		{"id": "scale_mail", "count": 2},
	]
	old["heroes_state"]["malik"]["gear"] = {"weapon": "it87"}
	state.apply_save(old)
	check(state.inventory.size() == 3, "legacy item stacks are expanded")
	check(str(state.heroes_state["malik"]["gear"].get("weapon", "")) == "it87" and str(state.find_item("it87").get("def_id", "")) == "iron_sword", "old equipped item keeps its identity")
	var ids := {}
	for item in state.inventory:
		ids[str(item.get("uid", ""))] = true
	check(ids.size() == 3 and ids.has("it88") and ids.has("it89"), "legacy expansion never collides with existing identifiers")
	state._add_item("oak_bow", 1)
	check(str(state.inventory.back().get("uid", "")) == "it90", "new item uses an unused identifier after migration")
	var saved: Dictionary = state.to_save().duplicate(true)
	state.apply_save(saved)
	state._add_item("iron_sword", 1)
	check(str(state.inventory.back().get("uid", "")) == "it91", "identifier sequence survives save and reload")
