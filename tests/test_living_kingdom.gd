extends SceneTree

var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LIVING_KINGDOM_FAILED: " + message)


func _total(resource: String) -> int:
	return int(state.resources.get(resource, 0)) + int(state.worker_stock.get(resource, 0)) + int(state.worker_cargo.get(resource, 0))


func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	state.set_process(false)
	state.reset_new_game()
	state.buildings["lumber"] = {"level": 3, "busy_until": 0.0}
	state.resources["wood"] = 0
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state._produce(600.0)
	var expected := int(state.resources["wood"])
	state.apply_save(snapshot)
	state.kingdom_sim_active = true
	state._produce(600.0)
	check(_total("wood") == expected, "worker income conserves the existing production total")
	check(int(state.worker_stock.get("wood", 0)) == mini(12, expected), "site stock has a bounded shipment")
	var taken: int = state.take_worker_stock("wood")
	check(taken > 0 and state.take_worker_stock("wood") == 0, "only one cargo can own a resource shipment")
	var disk: Dictionary = state.to_save().duplicate(true)
	state.apply_save(disk)
	check(int(state.resources["wood"]) == expected and state.worker_cargo.is_empty() and state.worker_stock.is_empty(), "reload settles saved cargo and site stock once")
	state.deliver_worker_stock("wood")
	check(int(state.resources["wood"]) == expected, "late actor delivery after reload cannot duplicate saved income")
	state.worker_stock = {"wood": 7}
	state.worker_cargo = {"wood": 5}
	var cap := int(state.storage_caps()["wood"])
	state.resources["wood"] = cap - 12
	state.add_resources({"wood": 100}, "test")
	check(_total("wood") == cap, "manual income respects cargo and site capacity")
	state.deliver_worker_stock("wood")
	check(_total("wood") == cap and int(state.resources["wood"]) == cap - 7, "delivery transfers value without increasing the economy")
	state.deliver_worker_stock("wood")
	check(_total("wood") == cap, "repeated delivery cannot pay twice")
	state.resources["wood"] = cap + 10
	state._produce(60.0)
	check(int(state.resources["wood"]) >= cap + 10, "reserved capacity never destroys existing above-cap stock")
	state.reset_new_game()
	state.research_lv["storage"] = 5
	cap = int(state.storage_caps()["food"])
	state.resources["food"] = cap - 12
	state.worker_stock = {"food": 12}
	disk = state.to_save().duplicate(true)
	state.apply_save(disk)
	check(int(state.resources["food"]) == cap, "load applies storage research before settling saved shipments")
	state.reset_new_game()
	state.resources["food"] = 0
	state.worker_stock = {"food": 8}
	state.worker_cargo = {"food": 4}
	state.army = {"swordsman": 100}
	state._produce(3600.0)
	check(_total("food") == 0, "army upkeep consumes food held at sites and in transit")
	state.reset_new_game()
	state.building_layout["farm"] = {"x": -10.0, "z": -3.0, "yaw": 270.0}
	state.set_building_layout("farm", Vector3(-11, 0, -3))
	state.apply_save(state.to_save().duplicate(true))
	check(float(state.building_layout["farm"]["yaw"]) == 270.0, "move and save preserve quarter-turn rotation")
	var planner := KingdomPathPlanner.new()
	planner.configure([])
	var world := ResourceNodes.new()
	world.generate()
	var id := "resource_tree_001"
	check(world.claim(id, "king") and not world.claim(id, "worker:lumber"), "king and worker cannot reserve the same tree")
	check(world.complete_harvest(id, 1000, "worker:lumber").is_empty(), "a non-owner cannot deplete a reserved tree")
	world.release("king")
	check(world.claim(id, "worker:lumber"), "cancellation releases the reservation")
	world.complete_harvest(id, 1000, "worker:lumber")
	check(world.reservations.is_empty(), "successful work releases ownership")
	world.update_regrowth(2000)
	planner.configure([], world.nodes)
	var moved := world.relocate_regrown(id, [], [], planner)
	check(moved, "a regrown tree finds a reachable safe meadow candidate")
	var at: Vector3 = world.node_by_id(id)["pos"]
	var loaded := ResourceNodes.new()
	loaded.generate()
	loaded.from_save(world.to_save(2000), 2000)
	check((loaded.node_by_id(id)["pos"] as Vector3).is_equal_approx(at), "relocated full tree keeps its position after reload")
	var frozen: Vector3 = world.node_by_id(id)["pos"]
	check(not world.relocate_regrown(id, [{"position": Vector3.ZERO, "radius": 1000.0}], [], planner), "fully blocked relocation safely declines")
	check((world.node_by_id(id)["pos"] as Vector3).is_equal_approx(frozen), "failed relocation retains the old location")
	# Load a valid pair of swapped locations before testing their final spacing.
	var swap_world := ResourceNodes.new()
	swap_world.generate()
	var trees: Array = []
	for node in swap_world.nodes:
		var p: Vector3 = node["pos"]
		if node["kind"] == "tree" and TerrainFactory.slope_at(p.x, p.z, "kingdom") <= 0.48:
			trees.append(node)
	if trees.size() >= 2:
		var a: Vector3 = trees[0]["pos"]
		var b: Vector3 = trees[1]["pos"]
		var moves := {str(trees[0]["id"]): {"x": b.x, "z": b.z, "cycle": 2}, str(trees[1]["id"]): {"x": a.x, "z": a.z, "cycle": 3}}
		swap_world.from_save(moves, 2000)
		check((trees[0]["pos"] as Vector3).is_equal_approx(b) and (trees[1]["pos"] as Vector3).is_equal_approx(a), "simultaneous relocated positions survive reload in either ID order")
		swap_world.from_save({}, 2000)
		check((trees[0]["pos"] as Vector3).is_equal_approx(a) and not trees[0].has("cycle"), "loading an untouched world resets prior relocation state")
	for district in range(2, 5):
		var usable := 0
		for x in range(-23, 20):
			for z in range(-16, 17):
				var point := Vector3(x, 0, z)
				if KingdomLand.owns(point, district, 2.0) and not KingdomLand.owns(point, district - 1, 2.0) and KingdomLand.suitable(point, 2.0):
					usable += 1
		check(usable >= 4, "district %d adds usable level land (%d samples)" % [district, usable])
	check(not KingdomLand.suitable(Vector3(12.8, 0, -8.6), 2), "the pond cannot be used as a building plot")
	check(not KingdomLand.owns(Vector3(-23, 0, 0), 1, 2), "unopened western land stays locked")
	state.reset_new_game()
	print("LIVING_KINGDOM_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("LIVING_KINGDOM_PASSED")
	quit(0 if failures == 0 else 1)
