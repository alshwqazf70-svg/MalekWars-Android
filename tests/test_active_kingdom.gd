extends SceneTree

# Contracts for the active-kingdom conversion: the manual-gather entry point in
# GameState, the save-v6 building layout and the tunables the controller exposes.
# Runs headless against the real autoloads with an isolated XDG_DATA_HOME.
var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("ACTIVE_KINGDOM_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	_test_save_version()
	_test_layout_round_trip()
	_test_layout_migration()
	_test_manual_production_round_trip()
	_test_manual_production_validation()
	_test_add_resources()
	_test_tunables()
	_test_active_quests()
	state.reset_new_game()
	print("ACTIVE_KINGDOM_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("ACTIVE_KINGDOM_PASSED")
	quit(0 if failures == 0 else 1)


func _test_save_version() -> void:
	state.reset_new_game()
	check(int(state.SAVE_VERSION) == 10, "save version includes worker shipments and bridges")
	check(state.building_layout.is_empty(), "a fresh game has no moved buildings")
	check(state.to_save().has("building_layout"), "layout is part of the save record")


func _test_layout_round_trip() -> void:
	state.reset_new_game()
	var fallback := Vector3(0, 0, -3.4)
	check(state.layout_pos("farm", fallback) == fallback, "an unmoved building keeps its default slot")
	state.set_building_layout("farm", Vector3(-4.2, 0, 7.28))
	var placed: Vector3 = state.layout_pos("farm", fallback)
	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building reports its saved spot")
	check(is_equal_approx(placed.y, 0.0), "layout keeps the settlement on the ground plane")
	state.set_building_layout("castle", Vector3(5, 0, 5))
	var castle_default := Vector3(0, 0, 0)
	check(state.layout_pos("castle", castle_default).is_equal_approx(castle_default), "the keep cannot be dragged")
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.building_layout = {}
	state.apply_save(snapshot)
	placed = state.layout_pos("farm", Vector3.ZERO)
	check(is_equal_approx(placed.x, -4.2) and is_equal_approx(placed.z, 7.28), "a moved building survives save and reload")


func _test_layout_migration() -> void:
	# Version five had no layout key at all: every building must land on its slot.
	state.reset_new_game()
	state.set_building_layout("lumber", Vector3(4.0, 0, -8.0))
	var snapshot: Dictionary = state.to_save().duplicate(true)
	var legacy := snapshot.duplicate(true)
	legacy.erase("building_layout")
	legacy["version"] = 5
	state.apply_save(legacy)
	var fallback := Vector3(-13.8, 0, -3.4)
	check(state.building_layout.is_empty(), "version five saves load with an empty layout")
	check(state.layout_pos("lumber", fallback).is_equal_approx(fallback), "version five keeps the default slot grid")
	# A damaged record must not move anything to an impossible place.
	var broken := snapshot.duplicate(true)
	broken["building_layout"] = {
		"farm": {"x": "left", "z": 3.0},
		"lumber": {"x": 999.0, "z": 0.0},
		"quarry": {"x": 2.5, "z": -3.5},
	}
	state.apply_save(broken)
	check(not state.building_layout.has("farm"), "a non-numeric placement is dropped")
	check(not state.building_layout.has("lumber"), "an out-of-bounds placement is dropped")
	check(state.building_layout.has("quarry"), "a valid placement in the same record survives")


func _test_manual_production_round_trip() -> void:
	state.reset_new_game()
	state.farm_state = {"phase": "growing", "planted_at": 12345.0, "grow_seconds": 20.0}
	state.mine_progress = {"quarry": 0.6, "iron_mine": 0.2, "gold_mine": 0.8}
	var snapshot: Dictionary = state.to_save().duplicate(true)
	check(snapshot.has("farm_state") and snapshot.has("mine_progress"), "manual crop and mine work are written to save")
	state.farm_state = {}
	state.mine_progress = {}
	state.apply_save(snapshot)
	check(state.farm_state.get("phase") == "growing", "planted crop survives leaving and reloading the kingdom")
	check(is_equal_approx(float(state.farm_state.get("planted_at", 0.0)), 12345.0), "crop retains its absolute growth timestamp")
	check(is_equal_approx(float(state.mine_progress.get("quarry", 0.0)), 0.6), "partial mine extraction survives reload")
	check(is_equal_approx(float(state.mine_progress.get("gold_mine", 0.0)), 0.8), "each mine has its own persisted meter")
	var legacy := snapshot.duplicate(true)
	legacy.erase("farm_state")
	legacy.erase("mine_progress")
	legacy["version"] = 7
	state.apply_save(legacy)
	check(state.farm_state.get("phase") == "empty", "version-seven saves migrate to an empty field")
	check(is_equal_approx(float(state.mine_progress.get("quarry", -1.0)), 0.0), "version-seven saves migrate to empty mine meters")


func _test_manual_production_validation() -> void:
	state.reset_new_game()
	var snapshot: Dictionary = state.to_save().duplicate(true)
	snapshot["farm_state"] = {"phase": "ready", "planted_at": "yesterday", "grow_seconds": 20.0}
	snapshot["mine_progress"] = {"quarry": 4.0, "iron_mine": -0.2, "gold_mine": 0.4}
	state.apply_save(snapshot)
	check(state.farm_state.get("phase") == "empty", "invalid crop timestamps cannot create a free ripe harvest")
	check(is_equal_approx(float(state.mine_progress.get("quarry", -1.0)), 0.0), "mine progress above one is discarded")
	check(is_equal_approx(float(state.mine_progress.get("iron_mine", -1.0)), 0.0), "negative mine progress is discarded")
	check(is_equal_approx(float(state.mine_progress.get("gold_mine", -1.0)), 0.4), "valid mine progress survives alongside invalid entries")


func _test_add_resources() -> void:
	state.reset_new_game()
	var seen: Array = []
	var handler := func(deltas: Dictionary, source: String) -> void:
		seen.append([deltas.duplicate(), source])
	state.resources_gained.connect(handler)
	state.resources["food"] = 0
	state.add_resources({"food": 42, "wood": 0}, "manual_gather")
	check(int(state.resources["food"]) == 42, "a manual gain is credited")
	check(seen.size() == 1, "a manual gain announces itself once")
	if seen.size() == 1:
		check(str(seen[0][1]) == "manual_gather", "the announcement keeps the manual_gather source")
		check(int(seen[0][0].get("food", 0)) == 42, "the announcement carries the delivered amount")
		check(not seen[0][0].has("wood") or int(seen[0][0]["wood"]) == 0, "empty deltas are not announced")
	var cap := int(state.storage_caps()["food"])
	state.resources["food"] = cap - 5
	seen.clear()
	state.add_resources({"food": 100}, "manual_gather")
	check(int(state.resources["food"]) == cap, "storage caps clamp manual gains")
	check(seen.size() == 1 and int(seen[0][0]["food"]) == 5, "only the delivered amount is announced")
	seen.clear()
	state.add_resources({"food": 10}, "manual_gather")
	check(seen.is_empty(), "a full store announces nothing")
	check(int(state.resources["food"]) == cap, "a full store cannot overflow")
	state.resources_gained.disconnect(handler)


func _test_active_quests() -> void:
	state.reset_new_game()
	var quests = root.get_node("QuestManager")
	state.daily_day = quests.snapshot_day()
	state.daily_claimed = {}
	state.quest_claimed = {}
	# Keep the one-time quests out of the way so only the new dailies can fire.
	for quest in ProgressRules.QUESTS:
		if str(quest.get("id", "")) != "q_manual_gather":
			state.quest_claimed[str(quest.get("id", ""))] = true
	quests.notify_manual_gather(10)
	check(quests.progress_of("manual_gather") == 10, "manual gathering accumulates a counter")
	check(not quests.is_daily_claimed("d_manual_gather"), "the daily is not claimed before its threshold")
	quests.notify_manual_gather(30)
	check(quests.progress_of("manual_gather") == 40, "manual gathering keeps counting past the threshold")
	check(quests.is_daily_claimed("d_manual_gather"), "forty units of hand gathering claim the daily")
	check(quests.is_claimed("q_manual_gather"), "thirty units also claim the one-time gather quest")
	quests.notify_harvest()
	quests.notify_harvest()
	check(not quests.is_daily_claimed("d_harvest"), "two harvests are not enough")
	quests.notify_harvest()
	check(quests.is_daily_claimed("d_harvest"), "three harvests claim the harvest daily")
	quests.notify_build_move()
	check(quests.is_daily_claimed("d_arrange"), "one arranged building claims the layout daily")
	# A world-map gathering delivery still belongs to its own quest line.
	check(not quests.is_daily_claimed("d_world_gather"), "kingdom gathering never claims the world gather daily")


func _test_tunables() -> void:
	var konst: Dictionary = load("res://scripts/kingdom/KingdomController.gd").get_script_constant_map()
	check(is_equal_approx(float(konst.get("GATHER_COST", 0.0)), 12.0), "gather costs twelve energy")
	check(is_equal_approx(float(konst.get("GATHER_COOLDOWN", 0.0)), 1.0), "gathering has a one second cooldown")
	check(is_equal_approx(float(konst.get("ENERGY_MAX", 0.0)), 100.0), "the king has one hundred energy")
	check(is_equal_approx(float(konst.get("ENERGY_REGEN", 0.0)), 4.0), "energy regenerates four per second")
	check(is_equal_approx(float(konst.get("GATHER_RANGE", 0.0)), 2.8), "gathering needs two point eight metres")
	check(is_equal_approx(float(konst.get("FARM_GROW_SECONDS", 0.0)), 20.0), "a farm crop grows in twenty seconds")
	check(int(konst.get("FARM_SEED_COST", 0)) == 5, "a seed costs five food")
	check(is_equal_approx(float(konst.get("MINE_STEP", 0.0)), 0.2), "one swing fills a fifth of the meter")
	check(is_equal_approx(float(konst.get("DRAG_HOLD", 0.0)), 0.4), "dragging needs a four hundred millisecond hold")
	check(is_equal_approx(float(konst.get("DRAG_SNAP", 0.0)), 1.0), "drops snap to a one metre grid")
	check(is_equal_approx(float(konst.get("DRAG_SPACING", 0.0)), 4.5), "buildings keep four point five metres apart")
	var base: Dictionary = konst.get("GATHER_BASE", {})
	check(int(base.get("farm", 0)) == 14 and int(base.get("lumber", 0)) == 12 and int(base.get("quarry", 0)) == 11, "gather bases match the design")
	check(int(base.get("iron_mine", 0)) == 9 and int(base.get("gold_mine", 0)) == 7, "mine gather bases match the design")
	var loc = root.get_node("Loc")
	for key in ["manual_gather_done", "manual_gather_far", "manual_gather_tired", "storage_full", "act_gather",
			"act_plant", "act_harvest", "act_growing", "act_extract", "plant_done", "plant_no_seed",
			"harvest_done", "mine_payout_done", "arrange_done", "arrange_blocked", "auto_workers", "hero_energy"]:
		check(str(loc.t(key)) != str(key), "Arabic string exists for %s" % str(key))
	check(str(loc.t("manual_gather_done")).contains("%d"), "the gather toast keeps its amount placeholder")
