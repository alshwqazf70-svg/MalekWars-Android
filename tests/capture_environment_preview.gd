extends SceneTree

# Photographs the actual kingdom scene, with identical framing for each revision.
# Run with --rendering-method gl_compatibility under a real/virtual display.
var failures := 0


func _init() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var app := root.get_node("App")
	var state := root.get_node("GameState")
	app.setup()
	state.reset_new_game()
	state.tutorial_done = true
	state.tutorial_step = ProgressRules.step_count()
	state.districts_unlocked = 4
	for id in ["farm", "barracks", "lumber", "warehouse"]:
		state.buildings[id] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var directory := OS.get_environment("MALEK_ENV_CAPTURE_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(directory)
	var manifest := {"renderer": RenderingServer.get_video_adapter_name(), "views": [], "quality": [], "comparisons": []}
	for quality in ["med", "low", "high", "med"]:
		state.settings["quality"] = quality
		app._apply_quality()
		var kingdom := load("res://scenes/kingdom.tscn").instantiate() as Node3D
		root.add_child(kingdom)
		for child in kingdom.get_children():
			if child is CanvasLayer:
				child.visible = false
		for frame in 8:
			await process_frame
			await RenderingServer.frame_post_draw
		var camera: Camera3D = kingdom.get("camera")
		var river := kingdom.find_child("kingdom_river", true, false)
		var pond := kingdom.find_child("kingdom_pond", true, false)
		var hills := kingdom.find_child("hills", true, false)
		if camera == null or river == null or pond == null or hills == null:
			push_error("ENVIRONMENT_CAPTURE_FAILED: missing camera, river, pond or terrain on " + quality)
			failures += 1
			kingdom.queue_free()
			await process_frame
			continue
		manifest["quality"].append({"preset": quality, "nodes": kingdom.find_children("*", "", true, false).size()})
		# Catch a shoreline fit that floods the nearby building sites. Validate the
		# actual generated mesh at each preset, including after switching back.
		var river_arrays: Array = river.mesh.surface_get_arrays(0)
		for vertex in river_arrays[Mesh.ARRAY_VERTEX]:
			if not vertex.is_finite() or absf(vertex.x - TerrainFactory.kingdom_river_x(vertex.z)) > 1.80:
				push_error("ENVIRONMENT_CAPTURE_FAILED: river leaves its reserved corridor on " + quality)
				failures += 1
				break
		var shots := [
			["wide", Vector3.ZERO, 48.0, 0.92, 28.0],
			["hills", Vector3(-24, 2.0, 19), 23.0, 0.72, 28.0],
			["forest", Vector3(-23, 1.2, -15), 17.0, 0.72, 28.0],
			["river", Vector3(27, 0, 0), 17.0, 0.72, 0.0],
			["roads", Vector3(0, 0, 15), 17.0, 0.82, 28.0],
			["pond", Vector3(12.8, 0, -8.6), 14.0, 0.85, 28.0],
		]
		if not manifest["views"].is_empty() or quality != "med":
			shots = [["quality-" + quality, Vector3.ZERO, 48.0, 0.92, 28.0]]
		for shot in shots:
			camera.focus = shot[1]
			camera.distance = shot[2]
			camera.height_ratio = shot[3]
			camera.yaw = shot[4]
			camera._apply()
			for frame in 3:
				await process_frame
				await RenderingServer.frame_post_draw
			var filename := "environment-%s.png" % shot[0]
			var image := root.get_texture().get_image()
			if image.is_empty() or image.save_png(directory.path_join(filename)) != OK:
				push_error("ENVIRONMENT_CAPTURE_FAILED: " + filename)
				failures += 1
			var baseline_path := "res://docs/evidence/city-growth/%s.jpg" % filename.get_basename()
			if FileAccess.file_exists(baseline_path):
				var baseline := Image.load_from_file(baseline_path)
				baseline.resize(image.get_width(), image.get_height(), Image.INTERPOLATE_LANCZOS)
				baseline.convert(Image.FORMAT_RGB8)
				var current := image.duplicate() as Image
				current.convert(Image.FORMAT_RGB8)
				var comparison := Image.create(image.get_width() * 2, image.get_height(), false, Image.FORMAT_RGB8)
				comparison.blit_rect(baseline, Rect2i(Vector2i.ZERO, baseline.get_size()), Vector2i.ZERO)
				comparison.blit_rect(current, Rect2i(Vector2i.ZERO, current.get_size()), Vector2i(current.get_width(), 0))
				var comparison_name := filename.get_basename() + "-before-after.png"
				if comparison.save_png(directory.path_join(comparison_name)) != OK:
					push_error("ENVIRONMENT_CAPTURE_FAILED: " + comparison_name)
					failures += 1
				manifest.comparisons.append({"file": comparison_name, "left": "08d000e / workflow 50342362215", "right": "current source"})
			manifest["views"].append({
				"file": filename, "quality": quality, "focus": str(shot[1]),
				"distance": shot[2], "height_ratio": shot[3], "yaw": shot[4],
				"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				"video_memory": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			})
		kingdom.queue_free()
		await process_frame
		await process_frame
	var output := FileAccess.open(directory.path_join("environment-capture.json"), FileAccess.WRITE)
	output.store_string(JSON.stringify(manifest, "\t"))
	output.close()
	if failures == 0:
		print("ENVIRONMENT_VISUAL_PREVIEWS_CAPTURED")
	quit(0 if failures == 0 else 1)
