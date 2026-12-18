extends SceneTree

var checks := 0
var failures := 0
var state

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BRIDGE_FAILED: " + message)

func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.id)] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for daily in ProgressRules.DAILY:
		state.daily_claimed[str(daily.id)] = true
	var planner := KingdomPathPlanner.new()
	planner.configure([])
	var proposal := {}
	for z in range(-35, 36):
		var candidate := BridgeRules.propose(float(z), 0.0, planner)
		if BridgeRules.validate(candidate, planner) == "":
			proposal = candidate
			break
	check(not proposal.is_empty(), "real terrain supplies a valid crossing")
	if proposal.is_empty():
		quit(1)
		return
	print("BRIDGE_TEST_PROPOSAL=", JSON.stringify(proposal))
	var a := BridgeRules.endpoint(proposal, -1)
	var b := BridgeRules.endpoint(proposal, 1)
	check(planner.route(a, b, 0.8).is_empty(), "river cannot be crossed before building")
	check(BridgeRules.validate({}, planner) != "", "missing geometry rejected")
	var dry := proposal.duplicate(true)
	dry.x = 0.0
	check(BridgeRules.validate(dry, planner) != "", "dry land rejected")
	var short := proposal.duplicate(true)
	short.length = 2.0
	check(BridgeRules.validate(short, planner) != "", "short unsupported span rejected")
	var long := proposal.duplicate(true)
	long.length = 19.0
	check(BridgeRules.validate(long, planner) != "", "long unsupported span rejected")
	var disconnected := proposal.duplicate(true)
	disconnected.x = float(disconnected.x) + 3.0
	check(BridgeRules.validate(disconnected, planner) != "", "disconnected bank rejected")
	var obstructions := KingdomPathPlanner.new()
	obstructions.configure([{"position": a, "radius": 1.5}])
	check(BridgeRules.validate(proposal, obstructions) != "", "building collision rejected")
	check(BridgeRules.validate(proposal, planner, [{"pos": a}]) != "", "resource conflict rejected")
	check(BridgeRules.cost(7.0) < BridgeRules.cost(14.0), "cost increases with length")
	state.resources.wood = 0
	check(state.begin_bridge("poor", proposal, planner, [], a).contains("الخشب"), "insufficient wood has Arabic feedback")
	check(state.bridges.is_empty() and state.resources.wood == 0, "rejection neither inserts nor debits")
	state.resources.wood = 2000
	check(state.begin_bridge("far", proposal, planner, [], Vector3.ZERO) != "", "king must reach a bank")
	check(state.resources.wood == 2000, "unconfirmed preview and cancellation have no charge")
	check(state.begin_bridge("one", proposal, planner, [], a) == "", "valid construction starts")
	var balance: int = state.resources.wood
	check(balance == 2000 - BridgeRules.cost(float(proposal.length)), "exact configured debit")
	for press in 5:
		check(state.begin_bridge("one", proposal, planner, [], a) == "", "repeat confirmation is idempotent")
	check(state.resources.wood == balance and state.bridges.size() == 1, "one cost and one bridge despite repeated input")
	planner.configure([], [], state.bridges.values())
	check(planner.route(a, b, 0.8).is_empty(), "incomplete bridge remains impassable")
	check(not state.work_bridge("one", 0.1, Vector3.ZERO), "remote king cannot build")
	state.work_bridge("one", 0.1, a)
	var partial: Dictionary = state.to_save().duplicate(true)
	state.apply_save(JSON.parse_string(JSON.stringify(partial)))
	check(is_equal_approx(float(state.bridges.one.work), 0.1) and state.resources.wood == balance, "partial progress and paid timber survive JSON reload")
	for tick in 400:
		state.work_bridge("one", 0.1, a)
	check(state.bridges.one.state == "complete", "construction completes")
	check(state.resources.wood == balance, "completion has no second cost")
	planner.configure([], [], state.bridges.values())
	var path := planner.route(a, b, 0.8)
	check(not path.is_empty(), "completed crossing joins both banks")
	check(planner.validate_path(path, b, 0.8) == "", "every crossing segment is walkable")
	var mid := a.lerp(b, 0.5)
	check(is_equal_approx(planner.ground_height(mid), float(proposal.deck_y)), "crossing uses deck surface rather than riverbed")
	check(not planner.is_walkable(mid + Vector3(0, 0, 4)), "adjacent river remains blocked")
	var final_save: Dictionary = state.to_save().duplicate(true)
	root.get_node("SaveSystem").save_game()
	check(root.get_node("SaveSystem")._is_valid_save_file("user://malek_wars_save.json"), "SaveSystem validates bridge ledger")
	state.reset_new_game()
	root.get_node("SaveSystem").load_game()
	check(state.bridges.has("one") and state.bridges.one.state == "complete", "actual save file reconstructs completed bridge")
	print("BRIDGE_RELOAD_BALANCE=", state.resources.wood, " EXPECTED=", balance)
	check(state.resources.wood == balance, "file reload does not charge wood")
	check(state.begin_bridge("one", proposal, planner, [], a) == "" and state.resources.wood == balance, "retry after reload remains idempotent")
	final_save.erase("bridges")
	final_save.version = 9
	state.apply_save(final_save)
	check(state.bridges.is_empty(), "version nine migration retains world without bridges")
	check(state.resources.wood == balance, "legacy migration retains balance")
	var corrupt := partial.duplicate(true)
	corrupt.bridges.one.length = INF
	check(not root.get_node("SaveSystem")._is_loadable_data(corrupt), "nonfinite bridge save cannot replace backup")
	state.reset_new_game()
	print("BRIDGE_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("BRIDGE_TESTS_PASSED")
	quit(0 if failures == 0 else 1)
