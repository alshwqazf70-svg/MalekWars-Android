extends SceneTree

# Real viewport input dispatch, including camera/UI ownership and cancelled jobs.
var checks := 0
var failures := 0
var scene: Node
var state

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("KINGDOM_TOUCH_FAILED: " + message)

func touch(index: int, at: Vector2, pressed: bool, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	event.canceled = cancelled
	root.push_input(event, true)

func drag(index: int, at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = relative
	root.push_input(event, true)

func capture(file: String) -> void:
	scene.call("_update_king_foliage")
	scene.call("_refresh_crop_patch")
	scene.call("_update_action_row")
	# Allow material/shader changes to reach the GLES3 render queue.
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://build/" + file + ".png") == OK, "capture " + file)

func contact_sheet() -> void:
	var names := ["touch-joystick-moving", "touch-tree-chopping", "touch-stone-mining", "touch-farm-empty", "touch-farm-planting", "touch-farm-growing", "touch-farm-ripe", "touch-farm-harvesting"]
	var sheet := Image.create(1280, 360, false, Image.FORMAT_RGB8)
	for i in names.size():
		var image := Image.load_from_file(ProjectSettings.globalize_path("res://build/" + names[i] + ".png"))
		if image == null or image.is_empty():
			check(false, "contact-sheet source " + names[i])
			continue
		image.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		image.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i((i % 4) * 320, (i / 4) * 180))
	check(sheet.save_png(ProjectSettings.globalize_path("res://build/transformation-touch-contact-sheet.png")) == OK, "save touch contact sheet")

func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	state.districts_unlocked = 4
	state.settings["sfx"] = false
	state.settings["auto_workers"] = false
	state.buildings["castle"] = {"level": 1, "busy_until": 0.0}
	state.buildings["farm"] = {"level": 1, "busy_until": 0.0}
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest["id"])] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for daily in ProgressRules.DAILY:
		state.daily_claimed[str(daily["id"])] = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	scene = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.call("_update_action_row")
	var pad: KingdomJoystick = scene.get("_joystick")
	var camera: IsoCamera = scene.get("camera")
	var actor: Dictionary = scene.call("_hero_actor", "malik")
	var king: Node3D = actor["n"]
	var center := pad.get_global_rect().get_center()
	check(center.x < root.get_visible_rect().size.x * 0.3, "Arabic RTL keeps the joystick physically left")
	check(KingdomJoystick.remap_stick(Vector2(8, 0), 70) == Vector2.ZERO, "dead zone absorbs small thumb motion")
	check(is_equal_approx(KingdomJoystick.remap_stick(Vector2(200, 200), 70).length(), 1.0), "diagonal input stays bounded")
	king.position = Vector3(0, 0, 8)
	scene.call("_stop_king_motion")
	camera.focus = king.position
	camera.distance = 14.0
	camera._apply()
	touch(3, center, true)
	check(pad.pointer == 3 and bool(scene.get("_stick_held")), "first finger owns steering through viewport dispatch")
	check(camera._touches.is_empty(), "joystick press cannot start camera gesture")
	touch(4, center + Vector2(12, 0), true)
	drag(4, center + Vector2(70, 0), Vector2(58, 0))
	check(pad.pointer == 3 and pad.direction == Vector2.ZERO, "second finger cannot steal joystick")
	touch(4, center, false)
	drag(3, center + Vector2(65, 0), Vector2(65, 0))
	var before := king.position
	for tick in 25:
		scene.call("_process", 0.033)
	check(king.position.distance_to(before) > 0.7, "stick moves king with acceleration")
	check(camera.unproject_position(king.position).x > camera.unproject_position(before).x, "right thumb input moves screen right")
	await capture("touch-joystick-moving")
	var camera_point := Vector2(root.get_visible_rect().size.x * 0.65, 280)
	touch(5, camera_point, true)
	drag(5, camera_point + Vector2(50, 0), Vector2(50, 0))
	check(camera._touches.has(5) and not camera._touches.has(3), "camera owns only the independent world finger")
	touch(5, camera_point + Vector2(50, 0), false)
	check(pad.pointer == 3, "camera finger release preserves steering")
	touch(3, center + Vector2(300, 0), false)
	before = king.position
	for tick in 10:
		scene.call("_process", 0.033)
	check(king.position.distance_to(before) < 0.001 and scene.get("_steer_velocity") == Vector3.ZERO, "release outside pad stops immediately without drift")
	touch(11, camera_point, true)
	touch(12, center, true)
	check(camera._touches.has(11) and pad.pointer == 12, "camera-first gesture survives a later joystick press")
	touch(11, camera_point, false, true)
	touch(12, center, false)
	check(camera._touches.is_empty(), "cancelled camera touch leaves no stuck gesture")
	touch(7, center + Vector2(60, 0), true)
	touch(7, center, false, true)
	check(pad.pointer == -1 and not bool(scene.get("_stick_held")), "Android cancellation releases movement")
	touch(8, center + Vector2(60, 0), true)
	scene.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(pad.pointer == -1 and scene.get("_stick") == Vector2.ZERO, "focus loss stops king and releases pointer")
	touch(9, center + Vector2(60, 0), true)
	var modal: Control = scene.get("modal")
	modal.show()
	scene.call("_update_action_row")
	check(not pad.visible and pad.pointer == -1, "modal cancels and hides joystick")
	modal.hide()
	scene.call("_update_action_row")
	# The same fixed-cost steering solver must refuse buildings, water and bounds.
	var planner := KingdomPathPlanner.new()
	planner.configure([{"position": Vector3.ZERO, "radius": 2.0}])
	var at := Vector3(0, 0, 4)
	for tick in 100:
		at = planner.slide_motion(at, Vector3(0, 0, -0.16))
	check(at.z > 2.5 and planner.is_walkable(at), "continuous input cannot enter a building")
	var edge := Vector3(37, 0, 8)
	var moved := planner.slide_motion(edge, Vector3(200, 0, 0))
	check(moved.distance_to(edge) <= 0.401, "frame hitch cannot tunnel across terrain")
	var river := Vector3(22, 0, 0)
	for tick in 160:
		river = planner.slide_motion(river, Vector3(0.16, 0, 0))
	check(river.x < TerrainFactory.kingdom_river_x(0), "direct movement stops at river bank")
	# Approach without tapping a node, run its real transaction, then cancel it.
	var nodes: ResourceNodes = scene.get("resource_nodes")
	var target := ""
	for node in nodes.nodes:
		if node["kind"] == "tree" and nodes.available(node["id"], "king"):
			target = node["id"]
			break
	check(target != "", "live scene supplies a harvestable tree")
	if target != "":
		var node: Dictionary = nodes.node_by_id(target)
		king.position = Vector3(node["pos"]) + Vector3(0, 0, 1.7)
		king.position.y = TerrainFactory.visual_height_at(king.position.x, king.position.z, "kingdom")
		scene.call("_cancel_king_order")
		scene.set("_gather_cooldown", 0.0)
		scene.call("_update_action_row")
		check(scene.get("_near_node") == target, "proximity exposes an untapped tree action")
		var wood := int(state.resources["wood"])
		scene.call("_on_action")
		var job: NodeHarvestJob = scene.get("_node_job")
		check(job.is_running(), "context button starts actual chopping job")
		job.finish_at = state.now() + job.work * 0.55
		var animator: HarvestAnimator = actor.get("harvest_anim")
		check(animator != null and animator.is_active() and animator._tools.has(HarvestAnimator.KIND_CHOP), "chopping uses a reusable hand-attached axe")
		camera.focus = king.position + Vector3(0, 0.5, 0)
		camera.distance = 12.0
		camera.yaw = 28.0
		camera._apply()
		scene.call("_update_action_row")
		await capture("touch-tree-chopping")
		scene.call("_cancel_king_order")
		scene.call("_finish_node_harvest")
		check(int(state.resources["wood"]) == wood and nodes.available(target, "king"), "cancelled job pays nothing and releases reservation")
		scene.set("_gather_cooldown", 0.0)
		scene.call("_update_action_row")
		scene.call("_on_action")
		job.finish_at = state.now() - 0.01
		scene.call("_finish_node_harvest")
		var paid := int(state.resources["wood"])
		scene.call("_finish_node_harvest")
		check(paid > wood and int(state.resources["wood"]) == paid, "completed proximity harvest pays exactly once")
	for node in nodes.nodes:
		if node["kind"] != "rock" or not nodes.available(node["id"], "king"):
			continue
		king.position = Vector3(node["pos"]) + Vector3(0, 0, 1.7)
		king.position.y = TerrainFactory.visual_height_at(king.position.x, king.position.z, "kingdom")
		scene.call("_cancel_king_order")
		scene.set("_gather_cooldown", 0.0)
		scene.call("_update_action_row")
		scene.call("_on_action")
		var job: NodeHarvestJob = scene.get("_node_job")
		check(job.is_running() and job.resource == "stone", "nearby rock exposes mining transaction")
		job.finish_at = state.now() + job.work * 0.55
		camera.focus = king.position
		camera.distance = 12
		camera._apply()
		scene.call("_update_action_row")
		await capture("touch-stone-mining")
		var stone := int(state.resources["stone"])
		touch(10, center + Vector2(60, 0), true)
		check(not job.is_running(), "starting movement cancels an active mine job")
		scene.call("_finish_node_harvest")
		check(int(state.resources["stone"]) == stone, "late mine completion cannot pay after steering")
		touch(10, center, false)
		break
	# Real farm actions and phase captures with Arabic HUD visible.
	king.position = scene.call("slot_pos", "farm") + Vector3(0, 0, 2.0)
	scene.call("_cancel_king_order")
	camera.focus = king.position + Vector3(0, 0, -1.6)
	camera.distance = 13
	camera.yaw = 28.0
	camera._apply()
	scene.set("_gather_cooldown", 0.0)
	scene.call("_update_action_row")
	await capture("touch-farm-empty")
	scene.call("_on_action")
	check(scene.call("_farm_phase") == "growing", "contextual farm action plants the saved crop")
	scene.call("_refresh_crop_patch")
	await capture("touch-farm-planting")
	state.farm_state["planted_at"] = state.now() - 12.0
	scene.call("_refresh_crop_patch")
	scene.call("_update_action_row")
	await capture("touch-farm-growing")
	state.farm_state["planted_at"] = state.now() - 25.0
	scene.call("_refresh_crop_patch")
	scene.set("_gather_cooldown", 0.0)
	scene.call("_update_action_row")
	await capture("touch-farm-ripe")
	var food := int(state.resources["food"])
	scene.call("_on_action")
	check(scene.call("_farm_phase") == "empty" and int(state.resources["food"]) > food, "contextual harvest consumes crop and credits food")
	await capture("touch-farm-harvesting")
	await contact_sheet()
	camera.focus = Vector3(-29, 0, 0)
	camera.distance = 30
	camera._apply()
	await capture("touch-expanded-western-land")
	scene.queue_free()
	await process_frame
	await process_frame
	print("KINGDOM_TOUCH_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("KINGDOM_TOUCH_PASSED")
	quit(0 if failures == 0 else 1)
