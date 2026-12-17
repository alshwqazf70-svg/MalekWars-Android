extends SceneTree

# Run with real GLES3 (xvfb in CI) and a dedicated XDG_DATA_HOME.
var failures := 0
var checks := 0
var state
var saver


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("MANUAL_PRODUCTION_FAILED: " + message)


func _kingdom() -> Node:
	var scene: Node = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	return scene


func _run() -> void:
	state = root.get_node("GameState")
	saver = root.get_node("SaveSystem")
	saver.set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	state.districts_unlocked = 4
	state.settings["sfx"] = false
	state.buildings["farm"] = {"level": 1, "busy_until": 0.0}
	state.buildings["quarry"] = {"level": 1, "busy_until": 0.0}
	# Keep unrelated quest rewards out of the delivered-amount assertions.
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest["id"])] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for daily in ProgressRules.DAILY:
		state.daily_claimed[str(daily["id"])] = true
	var scene := _kingdom()
	var king: Node3D = scene.call("_hero_actor", "malik").get("n")
	king.position = scene.call("slot_pos", "farm") + Vector3(0, 0, 2.0)
	var food := int(state.resources["food"])
	var on_spend := func() -> void:
		check(state.farm_state.get("phase") == "growing", "spend signal already sees planted field")
		scene.call("_on_plant")
	state.resources_changed.connect(on_spend, CONNECT_ONE_SHOT)
	scene.call("_on_plant")
	check(int(state.resources["food"]) == food - 5, "re-entrant planting spends exactly one seed")
	var disk: Dictionary = saver._read_json(saver.PATH)
	check(disk.get("farm_state", {}).get("phase") == "growing" and int(disk.get("resources", {}).get("food", 0)) == food - 5, "seed and crop are saved immediately together")
	scene.set("_gather_cooldown", 0.0)
	scene.call("_on_plant")
	check(int(state.resources["food"]) == food - 5, "repeated planting cannot spend a second seed")
	scene.queue_free()
	await process_frame
	await process_frame
	# Offline growth is represented by the saved wall-clock planting timestamp.
	disk["farm_state"]["planted_at"] = state.now() - 25.0
	state.apply_save(disk)
	scene = _kingdom()
	king = scene.call("_hero_actor", "malik").get("n")
	check(scene.call("_farm_phase") == "ready", "crop ripens while kingdom is closed")
	king.position = scene.call("slot_pos", "farm") + Vector3(0, 0, 2.0)
	var cap := int(state.storage_caps()["food"])
	state.resources["food"] = cap
	scene.call("_on_harvest")
	check(scene.call("_farm_phase") == "ready", "full storage leaves the ripe crop intact")
	state.resources["food"] = cap - 7
	state.worker_cargo["food"] = 7
	var energy := float(scene.get("hero_energy"))
	scene.call("_on_harvest")
	check(scene.call("_farm_phase") == "ready" and float(scene.get("hero_energy")) == energy, "in-transit food reserves capacity without consuming crop or king energy")
	state.worker_cargo.clear()
	state.resources["food"] = cap - 7
	scene.call("_on_harvest")
	check(int(state.resources["food"]) == cap and scene.call("_farm_phase") == "empty", "harvest credits only storage space and consumes crop")
	scene.set("_gather_cooldown", 0.0)
	scene.call("_on_harvest")
	check(int(state.resources["food"]) == cap, "repeated harvest never duplicates reward")
	disk = saver._read_json(saver.PATH)
	state.apply_save(disk)
	check(scene.call("_farm_phase") == "empty" and int(state.resources["food"]) == cap, "reload retains harvest reward and consumed field together")
	# Stale HUD context must not let a departed king plant from across the map.
	king.position = Vector3(0, 0, 8)
	scene.set("_near_site", "farm")
	scene.call("_on_plant")
	check(scene.call("_farm_phase") == "empty" and int(state.resources["food"]) == cap, "distant planting is refused without spending")
	king.position = scene.call("slot_pos", "quarry") + Vector3(0, 0, 2.0)
	state.resources["stone"] = 0
	scene.call("_on_mine_swing", "quarry")
	disk = saver._read_json(saver.PATH)
	check(is_equal_approx(float(disk.get("mine_progress", {}).get("quarry", 0.0)), 0.2), "partial mine swing is saved immediately")
	scene.queue_free()
	await process_frame
	await process_frame
	state.apply_save(disk)
	scene = _kingdom()
	king = scene.call("_hero_actor", "malik").get("n")
	king.position = scene.call("slot_pos", "quarry") + Vector3(0, 0, 2.0)
	for swing in 4:
		scene.set("_gather_cooldown", 0.0)
		scene.call("_on_mine_swing", "quarry")
	check(int(state.resources["stone"]) > 0 and is_zero_approx(float(state.mine_progress["quarry"])), "four more swings complete the saved fifth-swing extraction")
	disk = saver._read_json(saver.PATH)
	var stone := int(state.resources["stone"])
	state.apply_save(disk)
	check(int(state.resources["stone"]) == stone and is_zero_approx(float(state.mine_progress["quarry"])), "reload cannot repay a completed mine cycle")
	scene.queue_free()
	await process_frame
	await process_frame
	# Resolve after autoload startup: SceneTree --script is compiled before
	# singleton names used by BuildingNode are registered by Godot 4.3.
	var building_script = load("res://scripts/buildings/BuildingNode.gd")
	building_script._template_cache.clear()
	building_script._scorch_cache.clear()
	building_script._white_tex = null
	building_script._window_material = null
	ModelLibrary._cache.clear()
	ModelLibrary._surface_mat_cache.clear()
	ModelLibrary._dyed_cache.clear()
	ModelLibrary._grime_cache.clear()
	ModelLibrary._prestige_cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	MeshFactory._box_meshes.clear()
	TerrainFactory._hills_cache.clear()
	TerrainFactory._grass_clump_cache = null
	await RenderingServer.frame_post_draw
	await process_frame
	print("MANUAL_PRODUCTION_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("MANUAL_PRODUCTION_PASSED")
	quit(0 if failures == 0 else 1)
