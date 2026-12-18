extends SceneTree

var checks := 0
var failures := 0

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CITY_RESIDENT_FAILED: " + message)

func _run() -> void:
	var state := root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	state.reset_new_game()
	state.tutorial_done = true
	state.tutorial_step = ProgressRules.step_count()
	state.districts_unlocked = 4
	state.settings.quality = "med"
	state.settings.sfx = false
	for id in load("res://scripts/kingdom/KingdomController.gd").SLOTS:
		state.buildings[id] = {"level": 10, "busy_until": 0.0, "pending_level": 0}
	var scene = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	await process_frame
	var residents: Array = scene.wanderers.filter(func(actor: Dictionary) -> bool: return str(actor.get("kind", "")) == "resident")
	check(residents.size() == 2, "developed city has exactly two residents")
	var resources: Dictionary = state.resources.duplicate(true)
	for actor in residents:
		var start: Vector3 = actor.n.position
		var distance := 0.0
		for tick in 600:
			scene._tick_resident(actor, 0.04)
			scene._move_wanderer(actor, 0.04)
			distance = maxf(distance, start.distance_to(actor.n.position))
			if tick % 20 == 0:
				check(scene._worker_paths.is_walkable(actor.n.position), "resident follows open ground")
		check(distance > 2.0, "resident actually walks between inhabited streets")
		check(not actor.get("route", []).is_empty(), "resident uses a real navigation route")
	check(state.resources == resources, "resident activity does not mint or spend resources")
	scene.queue_free()
	await process_frame
	print("CITY_RESIDENT_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("CITY_RESIDENT_PASSED")
	quit(0 if failures == 0 else 1)
