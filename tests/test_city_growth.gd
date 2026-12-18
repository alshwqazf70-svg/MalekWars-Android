extends SceneTree

var checks := 0
var failures := 0
var evidence: Array = []

func _init() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CITY_GROWTH_FAILED: " + message)

func _run() -> void:
	var state := root.get_node("GameState")
	root.get_node("SaveSystem").set_process(false)
	var output := ProjectSettings.globalize_path("res://build/city")
	DirAccess.make_dir_recursive_absolute(output)
	var first := KingdomGrowth.plan(10, [], [])
	check(first.size() >= 10, "developed city has at least ten candidate homes")
	var at: Vector3 = first[0].position
	var occupied := KingdomGrowth.plan(10, [Rect2(Vector2(at.x - 2, at.z - 2), Vector2(4, 4))], [])
	check(occupied.size() < first.size(), "relocated building removes conflicting housing")
	check(KingdomGrowth.plan(10, [], [{"pos": at}]).size() < first.size(), "resources retain clearances")
	check(str(first) == str(KingdomGrowth.plan(10, [], [])), "layout deterministic across reload")
	for quality in ["low", "med", "high"]:
		for index in 144:
			var z := -36.0 + float(index) * 0.5
			var x := TerrainFactory.kingdom_river_x(z)
			var bed := TerrainFactory.rendered_mesh_height_at(x, z, Vector2(108.8, 95.2), quality, "kingdom")
			check(TerrainFactory.river_water_y(z) > bed, "continuous wet river centre %s %.1f" % [quality, z])
	for quality in ["low", "med", "high"]:
		var previous_count := -1
		for level in [1, 3, 6, 10]:
			state.reset_new_game()
			state.tutorial_done = true
			state.tutorial_step = ProgressRules.step_count()
			state.settings.quality = quality
			state.settings.sfx = false
			state.districts_unlocked = 4
			for id in load("res://scripts/kingdom/KingdomController.gd").SLOTS:
				state.buildings[id] = {"level": level, "busy_until": 0.0, "pending_level": 0}
			var scene = load("res://scenes/kingdom.tscn").instantiate()
			root.add_child(scene)
			scene.set_process(false)
			for child in scene.get_children():
				if child is CanvasLayer:
					child.visible = false
			for frame in 3:
				await process_frame
				await RenderingServer.frame_post_draw
			var homes: Array[Node] = scene.find_children("CivicHome_*", "Node3D", true, false)
			check(homes.size() == scene._civic_sites.size(), "every civic obstacle has visible geometry")
			check(homes.size() > previous_count, "city grows at %d %s (%d homes)" % [level, quality, homes.size()])
			previous_count = homes.size()
			for home in homes:
				var door: Vector3 = home.get_meta("door")
				check(not scene._worker_paths.route(Vector3(0, 0, 8), door, 0.4).is_empty(), "inhabited doorstep reachable")
				check(not scene._worker_paths.is_walkable(home.position), "house hull blocks navigation")
			for id in ["farm", "barracks", "warehouse", "lumber", "quarry"]:
				var door: Vector3 = scene._building_approach(id)
				check(scene._worker_paths.is_walkable(door) and not scene._worker_paths.route(Vector3(0, 0, 8), door, 0.8).is_empty(), "production approach reachable: %s %d %s" % [id, level, quality])
			var hall: Vector3 = scene.slot_pos("barracks") + Vector3(-0.45, 0, -0.35) * ModelLibrary.building_scale("barracks", level)
			check(not scene._worker_paths.is_walkable(hall), "barracks hall remains solid while its yard is accessible")
			scene.camera.focus = Vector3(-3, 0, -1)
			scene.camera.distance = 62.0
			scene.camera.height_ratio = 1.05
			scene.camera.yaw = 8.0
			scene.camera._apply()
			for frame in 3:
				await process_frame
				await RenderingServer.frame_post_draw
			var filename := "city-level-%02d-%s.png" % [level, quality]
			check(root.get_texture().get_image().save_png(output.path_join(filename)) == OK, "save " + filename)
			evidence.append({"level": level, "quality": quality, "homes": homes.size(), "file": filename,
				"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				"nodes": scene.find_children("*", "", true, false).size()})
			evidence.back()["city_meshes_merged"] = scene.city_frame_root.get_meta("meshes_merged", 0)
			if level == 1:
				var old_frame: Node3D = scene.city_frame_root
				state.buildings.castle.level = 3
				scene._build_city_frame()
				check(scene.city_frame_root != old_frame, "castle upgrade invalidates city geometry")
				check(scene._civic_sites.size() > 0, "upgrade populates housing immediately")
			scene.queue_free()
			await process_frame
			await process_frame
	var manifest := FileAccess.open(output.path_join("city-metrics.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify(evidence, "\t"))
	manifest.close()
	print("CITY_GROWTH_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("CITY_GROWTH_PASSED")
	quit(0 if failures == 0 else 1)
