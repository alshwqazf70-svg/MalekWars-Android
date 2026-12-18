extends SceneTree

var checks := 0
var failures := 0
var scene
var state
var out := "res://build/gameplay"

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BRIDGE_LIVE_FAILED: " + message)

func capture(file: String) -> void:
	for frame in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(file + ".png")) == OK, "capture " + file)

func travel(actor: Dictionary, target: Vector3, hero := false, image := "") -> void:
	var node: Node3D = actor.n
	actor.still = false
	ModelLibrary.play_locomotion(node, true)
	if hero:
		scene._command_hero(target)
	else:
		scene._send_worker(actor, target)
	check(not actor.get("route", []).is_empty(), "real actor route exists " + image)
	var crossed := false
	for tick in 2200:
		if hero:
			scene._tick_commanded_hero(actor, 0.04)
		else:
			scene._advance_worker_route(actor, 0.04)
		scene._move_wanderer(actor, 0.04)
		check(scene._worker_paths.is_walkable(node.position), "actor stays on valid ground " + image) if tick % 100 == 0 else null
		if not crossed and scene._worker_paths._on_bridge(node.position) and absf(BridgeRules.local_point(state.bridges.values()[0], node.position).x) < 1.0:
			crossed = true
			if image != "":
				await capture(image)
		if scene._flat_distance(node.position, target) < 0.65:
			break
	check(crossed, "actor actually traverses deck " + image)
	print("BRIDGE_ACTOR=", image, " POSITION=", node.position, " TARGET=", target, " INDEX=", actor.get("route_index"), " ROUTE=", actor.get("route", []).size())
	check(scene._flat_distance(node.position, target) < 0.8, "actor reaches opposite bank " + image)

func _run() -> void:
	state = root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	state.districts_unlocked = 4
	state.settings.sfx = false
	for id in ["farm", "barracks", "lumber", "warehouse", "quarry"]:
		state.buildings[id] = {"level": 1, "busy_until": 0.0}
	for quest in ProgressRules.QUESTS:
		state.quest_claimed[str(quest.id)] = true
	state.daily_day = root.get_node("QuestManager").snapshot_day()
	for daily in ProgressRules.DAILY:
		state.daily_claimed[str(daily.id)] = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	scene = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.bridge_system.set_process(false)
	var actor: Dictionary = scene._hero_actor("malik")
	var king: Node3D = actor.n
	var bridges = scene.bridge_system
	var planner: KingdomPathPlanner = scene._worker_paths
	var candidate := {}
	for z in range(-35, 36):
		var proposal := BridgeRules.propose(float(z), 0.0, planner)
		if BridgeRules.validate(proposal, planner, scene.resource_nodes.nodes) == "" and not planner.route(king.position, BridgeRules.endpoint(proposal, -1), 1.0).is_empty():
			candidate = proposal
			break
	check(not candidate.is_empty(), "a buildable bank is reachable from the kingdom")
	if candidate.is_empty():
		scene.queue_free()
		await process_frame
		quit(1)
		return
	print("BRIDGE_LIVE_SITE=", JSON.stringify(candidate))
	var a := BridgeRules.endpoint(candidate, -1)
	var b := BridgeRules.endpoint(candidate, 1)
	# Walk from the actual spawn to the bank; never teleport across water.
	scene._command_hero(a)
	for tick in 3200:
		scene._tick_commanded_hero(actor, 0.04)
		scene._move_wanderer(actor, 0.04)
		if scene._flat_distance(king.position, a) < 0.8:
			break
	check(scene._flat_distance(king.position, a) < 1.0, "king reaches construction bank from spawn")
	print("BRIDGE_APPROACH_POSITION=", king.position, " TARGET=", a, " COMMANDED=", actor.get("commanded"), " INDEX=", actor.get("route_index"), " ROUTE=", actor.get("route", []).size())
	scene.camera.focus = Vector3(float(candidate.x), float(candidate.deck_y), float(candidate.z))
	scene.camera.distance = 24.0
	scene.camera._apply()
	bridges.begin()
	bridges.select(a.lerp(b, 0.5))
	await capture("bridge-placement-preview")
	var before: int = state.resources.wood
	bridges.stop()
	check(state.resources.wood == before and state.bridges.is_empty(), "cancel preview costs nothing")
	bridges.begin()
	bridges.select(a.lerp(b, 0.5))
	bridges.confirm()
	bridges.confirm()
	check(state.bridges.size() == 1, "confirmation creates one site")
	if state.bridges.is_empty():
		scene.queue_free()
		await process_frame
		quit(1)
		return
	check(state.resources.wood == before - BridgeRules.cost(float(candidate.length)), "UI confirmation debits once")
	for tick in 30:
		bridges._process(0.05)
	await capture("bridge-construction")
	bridges.stop()
	var work: float = state.bridges.values()[0].work
	root.get_node("SaveSystem").save_game()
	check(work > 0.0 and state.bridges.values()[0].state == "building", "pause retains unfinished work")
	bridges.begin()
	for tick in 600:
		bridges._process(0.05)
	check(state.bridges.values()[0].state == "complete", "resumed construction completes")
	check(not planner.route(a, b, 1.0).is_empty(), "completion refreshes live planner")
	await capture("bridge-completed")
	await travel(actor, b, true, "bridge-king-crossing")
	var soldier: Dictionary = {}
	var worker: Dictionary = {}
	for person in scene.wanderers:
		if str(person.get("kind", "")) == "soldier" and soldier.is_empty():
			soldier = person
		if str(person.get("kind", "")) == "resource_worker" and worker.is_empty():
			worker = person
	check(not worker.is_empty() and not soldier.is_empty(), "actual worker and barracks soldier exist")
	if not worker.is_empty():
		await travel(worker, planner.nearest_open(b + Vector3(1, 0, 2)), false, "bridge-worker-crossing")
	if not soldier.is_empty():
		await travel(soldier, planner.nearest_open(b + Vector3(1, 0, 4)), false, "bridge-soldier-crossing")
	var bridge_balance: int = state.resources.wood
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.apply_save(JSON.parse_string(JSON.stringify(snapshot)))
	check(state.resources.wood == bridge_balance and state.bridges.size() == 1, "completed save reconstruction preserves cost")
	for dimensions in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(720, 1280)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var bar = scene.resource_bar
		check(bar.get_global_rect().end.x <= root.get_visible_rect().size.x, "resource bar fits " + str(dimensions))
		for label in bar._labels.values():
			check(label.is_visible_in_tree() and label.size.x > 10, "all resource entries visible " + str(dimensions))
		await capture("arabic-ui-%dx%d" % [dimensions.x, dimensions.y])
	root.size = Vector2i(1280, 720)
	scene.camera.focus = Vector3.ZERO
	scene.camera.distance = 42.0
	scene.camera._apply()
	await capture("kingdom-complete")
	scene.queue_free()
	await process_frame
	await process_frame
	print("BRIDGE_LIVE_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("BRIDGE_LIVE_PASSED")
	quit(0 if failures == 0 else 1)
