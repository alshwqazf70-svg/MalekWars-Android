extends SceneTree

# Contracts for the live resource nodes outside the walls: deterministic world,
# harvest ledger, wall-clock regrowth (including time spent with the game closed)
# and the save-v7 migration. Runs headless against the real autoloads.
var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("RESOURCE_NODES_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	_test_generation()
	_test_harvest_contract()
	_test_regrowth_clock()
	_test_save_ledger()
	_test_game_state_save()
	_test_economy_is_independent()
	_test_controller_wiring()
	state.reset_new_game()
	print("RESOURCE_NODES_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("RESOURCE_NODES_PASSED")
	quit(0 if failures == 0 else 1)


func _test_generation() -> void:
	var world := ResourceNodes.new()
	world.generate()
	var total := 0
	for kind in ResourceNodes.KINDS.keys():
		var spec: Dictionary = ResourceNodes.KINDS[kind]
		check(world.count_of(str(kind)) == int(spec["count"]), "%s count matches the balance table" % kind)
		total += int(spec["count"])
	check(world.nodes.size() == total and total == 50, "the world holds exactly fifty nodes")
	var ids := {}
	var river_violations := 0
	var keep_violations := 0
	var pond_violations := 0
	var gate_violations := 0
	var height_violations := 0
	for node in world.nodes:
		var id := str(node["id"])
		ids[id] = true
		var at: Vector3 = node["pos"]
		if absf(at.x - TerrainFactory.kingdom_river_x(at.z)) < ResourceNodes.RIVER_CLEAR:
			river_violations += 1
		if Vector2(at.x, at.z).length() < ResourceNodes.KEEP_CLEAR:
			keep_violations += 1
		var pond := Vector2(at.x - ResourceNodes.POND_CENTER.x, at.z - ResourceNodes.POND_CENTER.y)
		if pond.length() < ResourceNodes.POND_CLEAR:
			pond_violations += 1
		if absf(at.x) < ResourceNodes.GATE_CLEAR_X and at.z > 6.0:
			gate_violations += 1
		if not is_equal_approx(at.y, TerrainFactory.height_at(at.x, at.z, "kingdom")):
			height_violations += 1
	check(ids.size() == world.nodes.size(), "node ids are unique")
	check(river_violations == 0, "no node stands in the river")
	check(keep_violations == 0, "no node stands inside the settlement")
	check(pond_violations == 0, "no node stands in the pond")
	check(gate_violations == 0, "the gate road stays clear")
	check(height_violations == 0, "every node sits on the terrain height field")
	# Determinism: a reloaded game must show the same forest, not a new one.
	var second := ResourceNodes.new()
	second.generate()
	var drift := 0
	for i in world.nodes.size():
		var a: Dictionary = world.nodes[i]
		var b: Dictionary = second.nodes[i]
		var a_pos: Vector3 = a["pos"]
		var b_pos: Vector3 = b["pos"]
		if str(a["id"]) != str(b["id"]) or not a_pos.is_equal_approx(b_pos):
			drift += 1
	check(drift == 0, "the node layout is identical after a restart")
	var kinds_present := {}
	for node in world.nodes:
		kinds_present[str(node["kind"])] = true
	check(kinds_present.size() == ResourceNodes.KINDS.size(), "every node kind is placed")


func _test_harvest_contract() -> void:
	var world := ResourceNodes.new()
	world.generate()
	var node: Dictionary = world.nodes[0]
	var id := str(node["id"])
	var kind := str(node["kind"])
	var spec: Dictionary = ResourceNodes.KINDS[kind]
	check(world.can_harvest(id), "a fresh node can be harvested")
	var now := 1_000_000.0
	var paid := world.complete_harvest(id, now)
	check(str(paid.get("res", "")) == str(spec["res"]), "the payout carries the node's resource")
	check(int(paid.get("amount", 0)) == int(spec["yield"]), "the payout carries the balance yield")
	check(not world.can_harvest(id), "a harvested node cannot be harvested again")
	check(world.complete_harvest(id, now).is_empty(), "a second harvest pays nothing")
	check(world.node_by_id(id)["state"] == "depleted", "harvesting depletes the node")
	check(is_equal_approx(world.seconds_left(id, now), float(spec["regrow"])), "the regrow timer matches the table")
	check(world.node_by_id("resource_tree_999").is_empty(), "an unknown id is empty")
	check(not world.can_harvest("resource_tree_999"), "an unknown id can never be harvested")


func _test_regrowth_clock() -> void:
	var world := ResourceNodes.new()
	world.generate()
	var id := str(world.nodes[0]["id"])
	var spec: Dictionary = ResourceNodes.KINDS[str(world.nodes[0]["kind"])]
	var cut_at := 2_000_000.0
	world.complete_harvest(id, cut_at)
	check(not world.update_regrowth(cut_at + float(spec["regrow"]) - 1.0), "a node is not ready early")
	check(world.can_harvest(id) == false, "an early tick leaves the node depleted")
	check(world.update_regrowth(cut_at + float(spec["regrow"])), "the node regrows on time")
	check(world.can_harvest(id), "the regrown node can be harvested again")
	check(not world.update_regrowth(cut_at + float(spec["regrow"]) + 5.0), "regrowth is idempotent")
	# Time spent with the game closed is just a later `now`.
	world.complete_harvest(id, cut_at)
	check(world.update_regrowth(cut_at + 86400.0), "an offline night still finishes the regrow")
	check(world.last_regrown.has(id), "the regrown node is reported for the visual swap")


func _test_save_ledger() -> void:
	var world := ResourceNodes.new()
	world.generate()
	check(world.to_save().is_empty(), "an untouched world writes nothing")
	var cut := str(world.nodes[3]["id"])
	var spec: Dictionary = ResourceNodes.KINDS[str(world.nodes[3]["kind"])]
	var stamp := 3_000_000.0
	world.complete_harvest(cut, stamp)
	var ledger := world.to_save()
	check(ledger.size() == 1 and ledger.has(cut), "only the harvested node is written")
	check(is_equal_approx(float(ledger[cut]["regrow_at"]), stamp + float(spec["regrow"])), "the absolute regrow stamp is saved")
	var reloaded := ResourceNodes.new()
	reloaded.generate()
	reloaded.from_save(ledger)
	check(not reloaded.can_harvest(cut), "the reloaded world keeps the node depleted")
	check(reloaded.update_regrowth(stamp + float(spec["regrow"])), "the reloaded world regrows when the clock passes")
	# Unknown ids in a save must never fabricate nodes.
	var polluted := {cut: {"state": "depleted", "regrow_at": stamp}, "resource_tree_900": {"state": "depleted", "regrow_at": stamp}}
	var clean := ResourceNodes.new()
	clean.generate()
	clean.from_save(polluted)
	check(clean.nodes.size() == reloaded.nodes.size(), "unknown saved ids are ignored")
	clean.from_save("not a dictionary")
	check(clean.can_harvest(cut), "malformed ledger data resets to a full world")
	# Finished regrowth records are dead weight, in-progress harvests are not.
	var clocked := ResourceNodes.new()
	clocked.generate()
	var trim_id := str(clocked.nodes[5]["id"])
	var trim_spec: Dictionary = ResourceNodes.KINDS[str(clocked.nodes[5]["kind"])]
	clocked.complete_harvest(trim_id, 5000.0)
	check(clocked.to_save(5000.0 + 1.0).has(trim_id), "a harvest still growing is saved")
	check(clocked.to_save(5000.0 + float(trim_spec["regrow"]) + 1.0).is_empty(),
			"a harvest that has finished regrowing is not written back")
	var early := ResourceNodes.new()
	early.generate()
	early.from_save({trim_id: {"state": "depleted", "regrow_at": 9000.0}}, 9500.0)
	check(early.can_harvest(trim_id), "a stamp in the past loads as a standing grove")
	var pending := ResourceNodes.new()
	pending.generate()
	pending.from_save({trim_id: {"state": "depleted", "regrow_at": 9500.0}}, 9000.0)
	check(not pending.can_harvest(trim_id), "a stamp in the future loads as regrowing")
	check(is_equal_approx(pending.seconds_left(trim_id, 9000.0), 500.0),
			"the remaining time survives the reload exactly")
	# Reloading never moves or invents a node.
	var before_positions := {}
	for node in pending.nodes:
		before_positions[str(node["id"])] = node["pos"]
	var reloaded_again := ResourceNodes.new()
	reloaded_again.generate()
	reloaded_again.from_save(pending.to_save(9000.0), 9000.0)
	var moved := 0
	for node in reloaded_again.nodes:
		var id := str(node["id"])
		if not before_positions.has(id) or not (node["pos"] as Vector3).is_equal_approx(before_positions[id]):
			moved += 1
	check(reloaded_again.nodes.size() == pending.nodes.size(), "the reload adds no new nodes")
	check(moved == 0, "every node keeps its position across a save and a reload")


func _test_game_state_save() -> void:
	state.reset_new_game()
	check(int(state.SAVE_VERSION) == 10, "save version includes manual production relocation and bridges")
	check(state.kingdom_nodes_state.is_empty(), "a fresh game has an empty node ledger")
	check(state.to_save().has("kingdom_nodes_state"), "the ledger is part of the save record")
	state.buildings["castle"]["level"] = 4
	state.set_building_layout("farm", Vector3(-4.0, 0, 6.5))
	state.kingdom_nodes_state = {"resource_rock_001": {"state": "depleted", "regrow_at": 4_000_000.0}}
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.reset_new_game()
	state.apply_save(snapshot)
	check(int(state.building_level("castle")) == 4, "the kingdom level survives the reload")
	check(is_equal_approx(state.layout_pos("farm", Vector3.ZERO).x, -4.0), "the building layout survives the reload")
	check(state.kingdom_nodes_state.has("resource_rock_001"), "the node ledger survives the reload")
	# A version-six record has no ledger key at all.
	var legacy := snapshot.duplicate(true)
	legacy.erase("kingdom_nodes_state")
	legacy["version"] = 6
	state.apply_save(legacy)
	check(state.kingdom_nodes_state.is_empty(), "a version six save loads with a full world")
	check(int(state.building_level("castle")) == 4, "migrating the ledger keeps the kingdom")
	var broken := snapshot.duplicate(true)
	broken["kingdom_nodes_state"] = {"resource_rock_001": {"state": "depleted", "regrow_at": "soon"}}
	state.apply_save(broken)
	check(state.kingdom_nodes_state.is_empty(), "a corrupt stamp is dropped instead of crashing the load")
	_test_version_six_migration()


func _test_version_six_migration() -> void:
	# A complete version-six record predates the node ledger entirely. Loading it
	# must keep the whole kingdom and start with every grove standing.
	state.reset_new_game()
	state.resources["wood"] = 640
	state.resources["gold"] = 91
	state.buildings["castle"]["level"] = 5
	# A fresh save only contains the castle until the player constructs a farm.
	# Add the farm record explicitly before simulating its upgraded state.
	state.buildings["farm"] = {"level": 3, "busy_until": 0, "pending_level": 0}
	state.set_building_layout("quarry", Vector3(6.25, 0, -6.5))
	state.army["swordsman"] = 12
	state.settings["auto_workers"] = false
	state.campaign_stars["c1s1"] = 3
	state.unlocked_stage = "c1s2"
	state.heroes_state["malik"]["level"] = 4
	var snapshot: Dictionary = state.to_save().duplicate(true)
	var legacy := snapshot.duplicate(true)
	legacy.erase("kingdom_nodes_state")
	legacy["version"] = 6
	state.reset_new_game()
	state.apply_save(legacy)
	check(int(state.resources.get("wood", 0)) == 640, "version six keeps the stored wood")
	check(int(state.resources.get("gold", 0)) == 91, "version six keeps the stored gold")
	check(int(state.building_level("castle")) == 5, "version six keeps the kingdom level")
	check(int(state.building_level("farm")) == 3, "version six keeps the production buildings")
	var placed: Vector3 = state.layout_pos("quarry", Vector3.ZERO)
	check(is_equal_approx(placed.x, 6.25) and is_equal_approx(placed.z, -6.5),
			"version six keeps the arranged building layout")
	check(int(state.army.get("swordsman", 0)) == 12, "version six keeps the army")
	check(bool(state.settings.get("auto_workers", true)) == false, "version six keeps the automatic-worker choice")
	check(int(state.campaign_stars.get("c1s1", 0)) == 3, "version six keeps the campaign progress")
	check(str(state.unlocked_stage) == "c1s2", "version six keeps the unlocked stage")
	check(int(state.heroes_state.get("malik", {}).get("level", 0)) == 4, "version six keeps the hero levels")
	check(state.kingdom_nodes_state.is_empty(), "version six loads with every node standing")
	check(int(state.SAVE_VERSION) == 10, "the record is rewritten as version ten")
	var world := ResourceNodes.new()
	world.generate()
	world.from_save(state.kingdom_nodes_state, state.now())
	var standing := 0
	for node in world.nodes:
		if str(node["state"]) == "full":
			standing += 1
	check(standing == world.nodes.size(), "a migrated save has a full world to harvest")


func _test_economy_is_independent() -> void:
	state.reset_new_game()
	var before: Dictionary = EconomyMath.production_for("farm", 3).duplicate()
	var world := ResourceNodes.new()
	world.generate()
	for node in world.nodes:
		world.complete_harvest(str(node["id"]), 5_000_000.0)
	var after: Dictionary = EconomyMath.production_for("farm", 3)
	check(before == after, "harvesting the world never changes the hourly economy")
	check(bool(state.settings.get("auto_workers", false)), "automatic workers stay enabled by default")
	# Manual gains still route through the one entry point and obey the caps.
	state.resources["wood"] = int(state.storage_caps()["wood"]) - 4
	var caps: Dictionary = state.storage_caps()
	state.add_resources({"wood": 500}, "manual_gather")
	check(int(state.resources["wood"]) == int(caps["wood"]), "a manual gain is clamped by the storage cap")
	var wood_after_first := int(state.resources["wood"])
	state.add_resources({"wood": 40}, "manual_gather")
	check(int(state.resources["wood"]) == wood_after_first, "a gain over a full store adds nothing twice")


func _test_controller_wiring() -> void:
	var script: Script = load("res://scripts/kingdom/KingdomController.gd")
	var konst: Dictionary = script.get_script_constant_map()
	var names: Array = []
	for method in script.get_script_method_list():
		names.append(str(method["name"]))
	check(names.has("_command_hero_to_node"), "the controller exposes the node order")
	check(is_equal_approx(float(konst.get("NODE_ACTION_RANGE", 0.0)), 2.6), "the node verb appears within two point six metres")
	check(is_equal_approx(float(konst.get("NODE_LEVEL_BONUS", 0.0)), 0.10), "node yields scale ten percent per keep level")
	var verbs: Dictionary = konst.get("NODE_VERB", {})
	check(verbs.size() == 5, "each node kind has its own Arabic verb")
	var loc = root.get_node("Loc")
	for key in ["act_chop", "act_pick", "act_mine_stone", "act_mine_iron", "act_mine_gold",
			"node_regrowing", "node_unreachable", "node_harvest_done"]:
		check(str(loc.t(key)) != str(key), "Arabic string exists for %s" % str(key))
	check(str(loc.t("node_harvest_done")).contains("%d"), "the node toast keeps its amount placeholder")
	var planner = load("res://scripts/kingdom/KingdomPathPlanner.gd")
	var region: Rect2i = planner.get_script_constant_map().get("REGION", Rect2i())
	check(region.has_point(Vector2i(0, 30)) and region.has_point(Vector2i(-30, 0)), "navigation reaches the woodland ring")
