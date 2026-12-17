extends SceneTree

var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LIVING_LIVE_FAILED: " + message)


func capture_worker(scene: Node, worker: Node3D, phase: String) -> void:
	var camera: IsoCamera = scene.get("camera")
	camera.focus = worker.global_position
	camera.distance = 12.0
	camera._apply()
	scene.call("_process", 0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	check(root.get_texture().get_image().save_png("res://build/living-worker-%s.png" % phase) == OK, "capture actual worker " + phase)


func _run() -> void:
	var state = root.get_node("GameState")
	var saver = root.get_node("SaveSystem")
	saver.set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	state.districts_unlocked = 4
	state.settings["sfx"] = false
	state.buildings["lumber"] = {"level": 1, "busy_until": 0.0}
	state.buildings["farm"] = {"level": 1, "busy_until": 0.0}
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest["id"])] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for daily in ProgressRules.DAILY:
		state.daily_claimed[str(daily["id"])] = true
	var scene: Node = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var actor: Dictionary = {}
	for worker in scene.get("wanderers"):
		if worker.get("kind", "") == "resource_worker" and worker.get("site", "") == "lumber":
			actor = worker
	check(not actor.is_empty(), "built lumber owns an autonomous worker")
	state.worker_stock = {"wood": 8}
	var before := int(state.resources["wood"])
	check(scene.call("_assign_field_job", actor), "worker chooses a reachable wood node")
	var id := str(actor.get("field_node", ""))
	var nodes: ResourceNodes = scene.get("resource_nodes")
	check(not nodes.claim(id, "king"), "king cannot steal a walking worker's reservation")
	var delivered := false
	var walked := 0.0
	var captured: Dictionary = {}
	for step in 900:
		var worker_node: Node3D = actor["n"]
		var old := worker_node.position
		scene.call("_tick_resource_worker", actor, 0.1, state.storage_caps())
		scene.call("_move_wanderer", actor, 0.1)
		walked += worker_node.position.distance_to(old)
		var phase := str(actor.get("phase", ""))
		if phase in ["to_node", "field_work", "to_store"] and not captured.has(phase):
			captured[phase] = true
			await capture_worker(scene, worker_node, phase)
		if int(state.resources["wood"]) == before + 8:
			delivered = true
			await capture_worker(scene, worker_node, "delivered")
			break
	check(delivered and walked > 5.0, "worker walks, works, carries existing income and delivers")
	check(not nodes.can_harvest(id) and state.worker_cargo.get("wood", 0) == 0, "delivery leaves depleted node and consumed cargo")
	var disk: Dictionary = saver._read_json(saver.PATH)
	check(disk.get("kingdom_nodes_state", {}).has(id), "depletion and delivered resources reach the same save")
	var paid := int(state.resources["wood"])
	state.deliver_worker_stock("wood")
	check(int(state.resources["wood"]) == paid, "duplicate completion cannot pay twice")
	state.worker_stock = {"wood": 9}
	check(scene.call("_assign_field_job", actor), "worker chooses a new job after depletion")
	var second := str(actor.get("field_node", ""))
	scene.call("_park_auto_worker", actor)
	check(nodes.available(second, "king") and not actor.has("field_node"), "disabling workers releases unfinished jobs")
	state.settings["auto_workers"] = false
	scene.call("_process", 0.01)
	check(state.worker_stock.is_empty() and state.worker_cargo.is_empty(), "disabled automation settles earned stock")
	check(not scene.call("_layout_allowed", "lumber", Vector3.ZERO), "placement rejects keep overlap")
	check(not scene.call("_layout_allowed", "lumber", Vector3(12.8, 0, -8.6)), "placement rejects water")
	check(not scene.call("_layout_allowed", "lumber", Vector3(0, 0, 15)), "placement preserves public road")
	var valid := Vector3.ZERO
	for x in range(-21, -5):
		for z in range(-14, 15):
			var point := Vector3(x, 0, z)
			if scene.call("_layout_allowed", "lumber", point):
				valid = point
				break
		if valid != Vector3.ZERO:
			break
	check(valid != Vector3.ZERO, "expanded land has a connected placeable plot")
	if valid != Vector3.ZERO:
		state.set_building_layout("lumber", valid)
		scene.call("_rebuild_after_layout", "lumber")
		scene.call("_rotate_building", "lumber")
		check(float(state.building_layout["lumber"].get("yaw", 0)) == 90, "rotate action stores quarter turn")
		var visible_building: Node3D = scene.get("visuals")["lumber"]
		check(is_equal_approx(visible_building.rotation_degrees.y, 90), "rendered building matches saved rotation")
		disk = saver._read_json(saver.PATH)
		check(float(disk["building_layout"]["lumber"].get("yaw", 0)) == 90, "rotation is saved immediately")
		nodes.nodes.append({"pos": valid, "id": "rotation_clearance_probe"})
		scene.call("_rotate_building", "lumber")
		check(float(state.building_layout["lumber"].get("yaw", 0)) == 90, "rotation rejects occupied resource clearance without changing saved orientation")
		nodes.nodes.pop_back()
	var task: Dictionary = scene.call("_task_choice")
	check(task.has("kind") and not str(task.get("text", "")).is_empty(), "quick action resolves localized next task")
	var farm_at: Vector3 = scene.call("slot_pos", "farm")
	var planner: KingdomPathPlanner = scene.get("_worker_paths")
	var farm_route := planner.route(Vector3(0, 0, 8), farm_at + Vector3(0, 0, 2.4))
	check(not farm_route.is_empty() and farm_route.back().distance_to(farm_at) <= 2.8, "farm gate allows the king into manual working range")
	check(not planner.route(Vector3(0, 0, 8), Vector3(0, 0, 2)).is_empty(), "castle south gate connects plaza to its hollow courtyard")
	var farmer: Dictionary = {}
	for worker in scene.get("wanderers"):
		if worker.get("kind", "") == "resource_worker" and worker.get("site", "") == "farm":
			farmer = worker
	state.farm_state = {"phase": "ready", "planted_at": state.now() - 30.0, "grow_seconds": 20.0}
	var food_before := int(state.resources["food"])
	check(scene.call("_assign_crop_job", farmer), "farmer chooses the player's ripe crop")
	var crop_delivered := false
	for tick in 900:
		scene.call("_tick_resource_worker", farmer, 0.1, state.storage_caps())
		scene.call("_move_wanderer", farmer, 0.1)
		if int(state.resources["food"]) > food_before:
			crop_delivered = true
			break
	check(crop_delivered and scene.call("_farm_phase") == "empty", "farmer walks to crop, harvests and delivers the existing reward")
	var food_paid := int(state.resources["food"])
	check(int(scene.call("_claim_crop_reward")) == 0 and int(state.resources["food"]) == food_paid, "king cannot repay an automatically harvested crop")
	state.farm_state = {"phase": "ready", "planted_at": state.now() - 30.0, "grow_seconds": 20.0}
	check(scene.call("_assign_crop_job", farmer), "farmer accepts a second ripe crop")
	var stamp := float(state.farm_state["planted_at"])
	scene.call("_claim_crop_reward")
	state.farm_state = {"phase": "ready", "planted_at": stamp + 1.0, "grow_seconds": 20.0}
	scene.call("_tick_crop_job", farmer, 0.1)
	check(not farmer.has("crop_stamp") and scene.call("_farm_phase") == "ready", "a stale worker order cannot consume a replacement crop one second later")
	# Actual saved crop phases in the rendered game, with the same camera.
	var camera: Camera3D = scene.get("camera")
	camera.set("focus", farm_at)
	camera.set("distance", 11.0)
	camera.call("_apply")
	var output := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(output)
	for phase in ["empty", "growing", "ready"]:
		state.farm_state = {"phase": phase, "planted_at": state.now() - (10 if phase == "growing" else 30), "grow_seconds": 20.0}
		for tick in 40:
			scene.call("_refresh_crop_patch")
		await process_frame
		await RenderingServer.frame_post_draw
		check(get_root().get_texture().get_image().save_png(output.path_join("living-farm-%s.png" % phase)) == OK, "capture real farm " + phase)
	scene.call("_refresh_kingdom_cues")
	await process_frame
	await RenderingServer.frame_post_draw
	check(get_root().get_texture().get_image().save_png(output.path_join("living-kingdom-hud.png")) == OK, "capture actual Arabic kingdom HUD")
	scene.queue_free()
	await process_frame
	await process_frame
	check(not state.kingdom_sim_active and state.worker_cargo.is_empty(), "leaving kingdom settles logistics")
	print("LIVING_LIVE_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("LIVING_LIVE_PASSED")
	quit(0 if failures == 0 else 1)
