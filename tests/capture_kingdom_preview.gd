extends Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	call_deferred("_capture")


func _capture() -> void:
	App.setup()
	Fonts.ensure()
	GameState.reset_new_game()
	GameState.settings["quality"] = "med"
	var output_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(output_dir)

	# Capture the actual first-run and title UI, and assert every visible button
	# is connected before the 3D title background starts building.
	var name_screen: Control = load("res://scenes/name_kingdom.tscn").instantiate() as Control
	add_child(name_screen)
	name_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_screen.size = get_viewport_rect().size
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var name_buttons: Array[Button] = []
	_collect_buttons(name_screen, name_buttons)
	if name_buttons.is_empty() or not _all_buttons_connected(name_buttons):
		push_error("First-run kingdom naming screen has missing or unwired buttons")
		get_tree().quit(1)
		return
	var name_image := get_viewport().get_texture().get_image()
	var name_error := name_image.save_png(output_dir.path_join("startup-name-screen.png"))
	if name_error != OK:
		push_error("Failed to save first-run screen preview: %s" % name_error)
		get_tree().quit(1)
		return
	name_screen.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	var title_screen: Node3D = load("res://scenes/title.tscn").instantiate() as Node3D
	add_child(title_screen)
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var title_camera := get_viewport().get_camera_3d()
	if title_camera == null or not title_camera.is_current():
		push_error("Title screen did not activate its 3D camera")
		get_tree().quit(1)
		return
	var title_buttons: Array[Button] = []
	_collect_buttons(title_screen, title_buttons)
	if title_buttons.size() < 3 or not _all_buttons_connected(title_buttons):
		push_error("Title screen has missing or unwired primary/quality buttons")
		get_tree().quit(1)
		return
	var title_image := get_viewport().get_texture().get_image()
	var title_error := title_image.save_png(output_dir.path_join("startup-title-screen.png"))
	if title_error != OK:
		push_error("Failed to save title screen preview: %s" % title_error)
		get_tree().quit(1)
		return
	title_screen.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	var kingdom: Node3D = load("res://scenes/kingdom.tscn").instantiate() as Node3D
	if kingdom == null:
		push_error("Could not instantiate kingdom.tscn")
		get_tree().quit(1)
		return
	add_child(kingdom)
	for child in kingdom.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var kingdom_camera := get_viewport().get_camera_3d()
	if kingdom_camera == null or kingdom_camera != kingdom.get("camera") or not kingdom_camera.is_current():
		push_error("Kingdom camera is not the active camera for the root viewport")
		get_tree().quit(1)
		return
	if not kingdom_camera.is_position_in_frustum(Vector3(0.0, 1.0, 0.0)):
		push_error("Starter keep origin is outside the active kingdom camera frustum")
		get_tree().quit(1)
		return
	var image := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(image):
		push_error("Kingdom capture appears blank: rendered pixel diversity/coverage is below threshold")
		get_tree().quit(1)
		return
	var err := image.save_png(output_dir.path_join("kingdom-scene-preview.png"))
	if err != OK:
		push_error("Failed to save kingdom preview: %s" % err)
		get_tree().quit(1)
		return

	# A second, wider real-game capture is essential for reviewing terrain,
	# woodland distribution and the relationship between the settlement and hills.
	kingdom_camera.focus = Vector3(0.0, 0.0, 0.0)
	kingdom_camera.distance = 48.0
	kingdom_camera.height_ratio = 0.92
	kingdom_camera._apply()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var overview := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(overview):
		push_error("Kingdom terrain overview appears blank")
		get_tree().quit(1)
		return
	var overview_error := overview.save_png(output_dir.path_join("kingdom-terrain-overview.png"))
	if overview_error != OK:
		push_error("Failed to save kingdom terrain overview: %s" % overview_error)
		get_tree().quit(1)
		return
	kingdom.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# Review the real developed scene as well as the starter camp. This is
	# deliberately constructed from game state, not a separate art-only scene.
	GameState.tutorial_done = true
	GameState.tutorial_step = ProgressRules.step_count()
	GameState.districts_unlocked = 4
	for id in ["farm", "barracks", "lumber", "warehouse"]:
		GameState.buildings[id] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var developed := load("res://scenes/kingdom.tscn").instantiate() as Node3D
	add_child(developed)
	for child in developed.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	# Guard the kingdom's material response: bright limestone and grass must retain
	# midtone detail on the Android GLES3 renderer instead of washing out.
	var environment_nodes := developed.find_children("*", "WorldEnvironment", true, false)
	var kingdom_environment := environment_nodes[0] as WorldEnvironment if not environment_nodes.is_empty() else null
	if kingdom_environment == null or kingdom_environment.environment == null:
		push_error("Developed kingdom is missing its world environment")
		get_tree().quit(1)
		return
	if kingdom_environment.environment.tonemap_exposure > 0.82 or kingdom_environment.environment.ambient_light_energy > 0.40:
		push_error("Kingdom lighting profile is too bright; material detail may clip")
		get_tree().quit(1)
		return
	if kingdom_environment.environment.fog_density > 0.0032 or kingdom_environment.environment.fog_height_density > 0.03:
		push_error("Kingdom atmospheric haze is too dense for the playable terrain")
		get_tree().quit(1)
		return
	var sun_nodes := developed.find_children("*", "DirectionalLight3D", true, false)
	var kingdom_sun := sun_nodes[0] as DirectionalLight3D if not sun_nodes.is_empty() else null
	if kingdom_sun == null or kingdom_sun.light_energy > 0.74:
		push_error("Kingdom directional light exceeds the calibrated mobile profile")
		get_tree().quit(1)
		return
	var kingdom_hills := developed.find_child("hills", true, false) as MeshInstance3D
	var terrain_material := kingdom_hills.material_override as ShaderMaterial if kingdom_hills != null else null
	if terrain_material == null or terrain_material.get_shader_parameter("grass_tint").x < 0.54 or terrain_material.get_shader_parameter("grass_tint").x > 0.60:
		push_error("Kingdom terrain grass tint is outside the calibrated bright stylized palette")
		get_tree().quit(1)
		return
	var kingdom_pond := developed.find_child("kingdom_pond", true, false) as MeshInstance3D
	var pond_mesh := kingdom_pond.mesh as PlaneMesh if kingdom_pond != null else null
	if pond_mesh == null or pond_mesh.subdivide_width < 30 or pond_mesh.subdivide_depth < 28:
		push_error("Kingdom pond shoreline mesh is too coarse for a natural curved bank")
		get_tree().quit(1)
		return
	var grass_probe := TerrainFactory._grass_clump_mesh()
	if grass_probe == null or grass_probe.get_aabb().size.y > 0.37 or grass_probe.get_aabb().size.y < 0.30:
		push_error("Kingdom grass clump silhouette is too tall or missing its blade mesh")
		get_tree().quit(1)
		return
	var road_height := TerrainFactory.height_at(0.0, 18.0, "kingdom")
	var road_weights := TerrainFactory.splat_weights_at(0.0, 18.0, "kingdom", road_height, 0.0, 0.0)
	var verge_height := TerrainFactory.height_at(8.0, 18.0, "kingdom")
	var verge_weights := TerrainFactory.splat_weights_at(8.0, 18.0, "kingdom", verge_height, 0.0, 0.0)
	if road_weights.x < 0.68 or verge_weights.y < verge_weights.x:
		push_error("Kingdom road must retain packed earth and a grass-dominant natural verge")
		get_tree().quit(1)
		return
	var developed_camera := get_viewport().get_camera_3d()
	if developed_camera == null or not developed_camera.is_current():
		push_error("Developed kingdom capture is missing its active camera")
		get_tree().quit(1)
		return
	# Every instanced grass clump must sit on the same triangulated surface
	# rendered by the hills mesh. Comparing against the continuous noise field
	# would miss the between-vertex floating/sinking defect.
	var grass_instances := developed.find_children("instanced_grass", "MultiMeshInstance3D", true, false)
	var terrain_node := developed.find_child("hills", true, false) as MeshInstance3D
	if grass_instances.is_empty() or terrain_node == null or terrain_node.mesh == null:
		push_error("Developed kingdom is missing its instanced grass or terrain mesh")
		get_tree().quit(1)
		return
	var terrain_bounds := terrain_node.mesh.get_aabb().size
	var rendered_terrain_size := Vector2(terrain_bounds.x, terrain_bounds.z)
	for grass_node in grass_instances:
		var grass_mm := (grass_node as MultiMeshInstance3D).multimesh
		if grass_mm == null:
			push_error("Kingdom grass MultiMesh has no mesh data")
			get_tree().quit(1)
			return
		for grass_index in grass_mm.visible_instance_count:
			var grass_transform := grass_mm.get_instance_transform(grass_index)
			var expected_grass_y := TerrainFactory.rendered_mesh_height_at(grass_transform.origin.x, grass_transform.origin.z, rendered_terrain_size, "med", "kingdom") + 0.02
			if absf(grass_transform.origin.y - expected_grass_y) > 0.005:
				push_error("Grass instance %d is not aligned with the rendered terrain triangles" % grass_index)
				get_tree().quit(1)
				return
	var developed_grove_tree := developed.find_child("kingdom_grove_tree_*", true, false)
	if developed_grove_tree == null:
		push_error("Developed kingdom capture is missing the expected woodland tree nodes")
		get_tree().quit(1)
		return
	var palisade_rails := developed.find_children("palisade_rail_*", "MeshInstance3D", true, false)
	if palisade_rails.size() < 20:
		push_error("Kingdom palisade must have connected timber rails; found %d" % palisade_rails.size())
		get_tree().quit(1)
		return
	var developed_arrow_slit := developed.find_child("castle_wall_arrow_slit", true, false)
	if developed_arrow_slit == null:
		push_error("Developed kingdom capture is missing castle_wall_arrow_slit; check StaticBatcher protected building names")
		get_tree().quit(1)
		return
	# Castle ground integration must stay rounded; square floating aprons regress the
	# silhouette and are especially obvious from the strategic overview camera.
	# Search by node name first, then validate concrete mesh types. This avoids
	# silently filtering a correctly named apron if an engine class query changes.
	var castle_aprons := developed.find_children("castle_earth_apron*", "", true, false)
	if castle_aprons.size() != 3:
		push_error("Castle must have three terrain-integration apron courses; found %d" % castle_aprons.size())
		get_tree().quit(1)
		return
	for apron in castle_aprons:
		if not apron is MeshInstance3D or not (apron as MeshInstance3D).mesh is CylinderMesh:
			push_error("Castle terrain apron must use a circular cylinder mesh")
			get_tree().quit(1)
			return
	var developed_image := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(developed_image) or developed_image.save_png(output_dir.path_join("kingdom-developed-preview.png")) != OK:
		push_error("Could not capture developed kingdom")
		get_tree().quit(1)
		return
	# A matching wide shot of the developed settlement lets us inspect the whole
	# town, its river corridor and terrain transitions rather than only the starter camp.
	developed_camera.focus = Vector3.ZERO
	developed_camera.distance = 48.0
	developed_camera.height_ratio = 0.92
	developed_camera._apply()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var developed_overview := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(developed_overview) or developed_overview.save_png(output_dir.path_join("kingdom-developed-terrain-overview.png")) != OK:
		push_error("Could not capture developed kingdom terrain overview")
		get_tree().quit(1)
		return

	# Dedicated close view of the actual river ribbon and both terrain banks.
	# This is intentionally captured from the developed live scene, not an art mockup.
	developed_camera.focus = Vector3(27.0, 0.0, 0.0)
	developed_camera.distance = 17.0
	developed_camera.height_ratio = 0.72
	developed_camera.yaw = 0.0
	developed_camera._apply()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var river_image := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(river_image) or river_image.save_png(output_dir.path_join("kingdom-river-preview.png")) != OK:
		push_error("Could not capture the developed kingdom river and banks")
		get_tree().quit(1)
		return
	developed_camera.yaw = 28.0
	# Capture the actual animated farm worker and its visual delivery loop.
	var worker := developed.find_child("KingdomResourceWorker_farm", true, false) as Node3D
	if worker == null:
		push_error("Developed kingdom has no farm worker")
		get_tree().quit(1)
		return
	var farm_pen := developed.find_child("farm_pen", true, false) as Node3D
	if farm_pen != null:
		var worker_clearance := Vector2(worker.global_position.x - farm_pen.global_position.x, worker.global_position.z - farm_pen.global_position.z).length()
		if worker_clearance < 3.1:
			push_error("Farm worker spawn overlaps the palisade clearance zone")
			get_tree().quit(1)
			return
	await get_tree().create_timer(1.5).timeout
	developed_camera.focus = worker.global_position + Vector3(0, 0, 0.4)
	developed_camera.distance = 8.5
	developed_camera.height_ratio = 0.65
	developed_camera._apply()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var worker_image := get_viewport().get_texture().get_image()
	if not _has_rendered_3d_content(worker_image) or worker_image.save_png(output_dir.path_join("kingdom-worker-preview.png")) != OK:
		push_error("Could not capture kingdom worker")
		get_tree().quit(1)
		return
	developed.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# Isolated Godot turntable captures make facade/roof progression judgeable
	# without relying on the strategic camera's small building footprint.
	var turntable := Node3D.new()
	turntable.name = "building_progression_turntable"
	add_child(turntable)
	var floor := MeshFactory.make_ground(Vector2(34, 34), Color(0.30, 0.39, 0.24))
	turntable.add_child(floor)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	turntable.add_child(sun)
	var preview_camera := Camera3D.new()
	preview_camera.current = true
	preview_camera.fov = 42.0
	turntable.add_child(preview_camera)
	for building_id in ["castle", "barracks", "farm", "warehouse"]:
		for building_level in [1, 3, 6, 10]:
			var visual := ModelLibrary.building(building_id, building_level, "high")
			visual.position = Vector3(0, 0.04, 0)
			turntable.add_child(visual)
			var distance := 16.0 if building_id == "castle" else (11.5 if building_id == "barracks" else 9.5)
			if building_level >= 8 and building_id == "castle":
				distance = 20.0
			preview_camera.position = Vector3(distance * 0.72, distance * 0.62, distance)
			preview_camera.look_at(Vector3(0, 1.0, 0), Vector3.UP)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var building_image := get_viewport().get_texture().get_image()
			var image_path := output_dir.path_join("building-%s-level-%02d.png" % [building_id, building_level])
			if not _has_rendered_3d_content(building_image) or building_image.save_png(image_path) != OK:
				push_error("Could not capture building progression: %s level %d" % [building_id, building_level])
				get_tree().quit(1)
				return
			visual.queue_free()
			await get_tree().process_frame
	turntable.queue_free()
	await get_tree().process_frame
	var progression_names: Array[String] = []
	for building_id in ["castle", "barracks", "farm", "warehouse"]:
		for building_level in [1, 3, 6, 10]:
			progression_names.append("building-%s-level-%02d" % [building_id, building_level])
	if not _save_contact_sheet(progression_names, "transformation-building-contact-sheet", output_dir):
		get_tree().quit(1)
		return
	var world_names: Array[String] = ["kingdom-scene-preview", "kingdom-developed-preview", "kingdom-terrain-overview", "kingdom-developed-terrain-overview", "kingdom-river-preview", "kingdom-worker-preview"]
	if not _save_contact_sheet(world_names, "transformation-world-contact-sheet", output_dir):
		get_tree().quit(1)
		return
	print("BUILDING_PROGRESSION_TURNtables_CAPTURED")
	print("KINGDOM_VISUAL_PREVIEW_CAPTURED")
	ModelLibrary._cache.clear()
	ModelLibrary._surface_mat_cache.clear()
	ModelLibrary._dyed_cache.clear()
	ModelLibrary._grime_cache.clear()
	ModelLibrary._prestige_cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	get_tree().quit(0)


func _save_contact_sheet(names: Array[String], filename: String, directory: String) -> bool:
	var sheet := Image.create(1280, ceili(names.size() / 4.0) * 180, false, Image.FORMAT_RGB8)
	for i in names.size():
		var source := Image.load_from_file(directory.path_join(names[i] + ".png"))
		if source == null or source.is_empty():
			push_error("Missing contact sheet source " + names[i])
			return false
		source.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		source.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(source, Rect2i(0, 0, 320, 180), Vector2i((i % 4) * 320, (i / 4) * 180))
	return sheet.save_png(directory.path_join(filename + ".png")) == OK


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_buttons(child, out)


func _all_buttons_connected(buttons: Array[Button]) -> bool:
	for button in buttons:
		if button.pressed.get_connections().is_empty():
			return false
	return true


func _has_rendered_3d_content(image: Image) -> bool:
	if image == null or image.is_empty():
		return false
	var clear_value: Variant = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color(0.07, 0.12, 0.14, 1.0))
	var clear_color: Color = clear_value if clear_value is Color else Color(0.07, 0.12, 0.14, 1.0)
	var distinct := {}
	var non_clear := 0
	var sampled := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var color := image.get_pixel(x, y)
			var key := "%d:%d:%d" % [int(color.r * 31.0), int(color.g * 31.0), int(color.b * 31.0)]
			distinct[key] = true
			sampled += 1
			if Vector3(color.r - clear_color.r, color.g - clear_color.g, color.b - clear_color.b).length_squared() > 0.012:
				non_clear += 1
	var coverage := float(non_clear) / maxf(1.0, float(sampled))
	print("KINGDOM_RENDER_DIAGNOSTIC: sampled=", sampled, " distinct_colors=", distinct.size(), " non_clear_coverage=", snappedf(coverage, 0.001))
	return distinct.size() >= 24 and coverage >= 0.05
