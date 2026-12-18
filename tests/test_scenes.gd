extends SceneTree

## Loads scenes and the bundled Arabic font. Requires --path to the project.


func _initialize() -> void:
	var failed := 0
	# Keep imported GLB instances alive until all renderer audits finish. Freeing
	# them between frames makes GLES3 query already-released material RIDs.
	var deferred_character_cleanup: Array[Node] = []
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Regular.ttf"), "arabic regular font")
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Bold.ttf"), "arabic bold font")
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoNaskhArabic-Bold.ttf"), "arabic naskh font")
	var ff := FontFile.new()
	var err := ff.load_dynamic_font("res://assets/fonts/NotoSansArabic-Regular.ttf")
	if err != OK:
		ff.data = FileAccess.get_file_as_bytes("res://assets/fonts/NotoSansArabic-Regular.ttf")
	failed += _ok(err == OK or ff.data.size() > 1000, "arabic font loads")
	failed += _ok(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")), "Android touch is mapped to GUI mouse clicks")
	failed += _ok(FileAccess.file_exists("res://assets/materials/stone_wall.jpg"), "stone albedo")
	failed += _ok(FileAccess.file_exists("res://assets/materials/grass_ground.jpg"), "grass albedo")
	failed += _ok(FileAccess.file_exists("res://assets/materials/dirt_path.jpg"), "dirt albedo")
	failed += _ok(ArtMaterials.ground_splat("med") != null, "ground splat material")
	var shared_metal := ArtMaterials.metal(Color(0.42, 0.45, 0.48), "med")
	failed += _ok(shared_metal == ArtMaterials.metal(Color(0.42, 0.45, 0.48), "med"), "matching metal materials share a resource")
	failed += _ok(shared_metal != ArtMaterials.metal(Color(0.42, 0.45, 0.48), "low"), "metal materials preserve quality distinctions")
	var splat := ArtMaterials.ground_splat("med")
	failed += _ok(splat is ShaderMaterial, "ground splat is a shader material")
	if splat is ShaderMaterial:
		var splat_code := (splat as ShaderMaterial).shader.code if (splat as ShaderMaterial).shader else ""
		failed += _ok(splat_code.find("rock_tex") >= 0, "ground splat binds rock albedo")
	failed += _ok(TerrainFactory._kingdom_wheel_ruts(0.9, 18.0) < -0.03 and TerrainFactory._kingdom_wheel_ruts(-0.9, 18.0) < -0.03, "road height field contains parallel wheel ruts")
	failed += _ok(absf(TerrainFactory._kingdom_wheel_ruts(0.9, 3.0)) < 0.0001 and absf(TerrainFactory._kingdom_wheel_ruts(5.0, 18.0)) < 0.0001, "wheel ruts fade away from road and keep")
	var plaza_w := TerrainFactory.splat_weights_at(0.0, 0.0, "kingdom", TerrainFactory.height_at(0.0, 0.0, "kingdom"), 0.04, 0.0)
	failed += _ok(plaza_w.y > 0.55, "plaza splat weight is grass")
	var grass_parent := Node3D.new()
	root.add_child(grass_parent)
	var grass_rng := RandomNumberGenerator.new()
	grass_rng.seed = 42
	TerrainFactory.scatter_grass(grass_parent, Vector2(32, 28), "med", grass_rng, Color(0.2, 0.5, 0.2), [], "kingdom")
	var checked_grass := 0
	var grass_on_suitable_ground := true
	for child in grass_parent.get_children():
		if child is MultiMeshInstance3D:
			var grass_mm := (child as MultiMeshInstance3D).multimesh
			for index in grass_mm.visible_instance_count:
				var pos := grass_mm.get_instance_transform(index).origin
				var hh := TerrainFactory.height_at(pos.x, pos.z, "kingdom")
				var dx := TerrainFactory.height_at(pos.x + 0.9, pos.z, "kingdom") - TerrainFactory.height_at(pos.x - 0.9, pos.z, "kingdom")
				var dz := TerrainFactory.height_at(pos.x, pos.z + 0.9, "kingdom") - TerrainFactory.height_at(pos.x, pos.z - 0.9, "kingdom")
				var noise := TerrainFactory._detail_noise().get_noise_2d(pos.x, pos.z)
				var weights := TerrainFactory.splat_weights_at(pos.x, pos.z, "kingdom", hh, sqrt(dx * dx + dz * dz), noise)
				grass_on_suitable_ground = grass_on_suitable_ground and weights.y >= 0.49
				checked_grass += 1
	failed += _ok(checked_grass > 0 and grass_on_suitable_ground, "instanced grass respects terrain and paths")
	grass_parent.free()
	# The playable meadow/forest tree is procedural even when Kenney assets exist.
	# Roots and branches are merged into one mesh to bound mobile draw calls.
	var tree_rng := RandomNumberGenerator.new()
	tree_rng.seed = 73
	var forest_tree := MeshFactory.make_tree("forest", tree_rng)
	root.add_child(forest_tree)
	var tree_trunk := forest_tree.find_child("tree_trunk", false, false) as MeshInstance3D
	var tree_wood := forest_tree.find_child("tree_roots_and_branches", false, false) as MeshInstance3D
	var tree_crown := forest_tree.find_child("crown", false, false) as Node3D
	failed += _ok(tree_trunk != null and tree_wood != null and tree_crown != null, "forest tree has trunk, merged connected branches and crown")
	if tree_wood and tree_wood.mesh:
		var wood_bounds := tree_wood.mesh.get_aabb()
		failed += _ok(wood_bounds.position.y < 0.2 and wood_bounds.end.y > 1.0 and wood_bounds.size.x > 0.4 and wood_bounds.size.z > 0.4, "tree roots reach ground and branches extend into crown")
		failed += _ok(tree_wood.mesh.get_surface_count() == 1 and forest_tree.get_child_count() == 3, "tree geometry uses bounded draw calls")
	else:
		failed += _ok(false, "tree branch mesh exists")
	forest_tree.free()
	# A single isolated lobe exposes reversed winding even when overlapping
	# canopies happen to hide it. Inspect renderer normals and triangle faces.
	for preset in ["low", "med", "high"]:
		MeshFactory.set_quality(preset)
		var lobe := MeshFactory._merged_canopy_mesh([[Vector3.ZERO, 1.0, Color.WHITE]])
		var arrays := lobe.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		else:
			for vi in vertices.size():
				indices.append(vi)
		var outward := not vertices.is_empty()
		for vi in vertices.size():
			outward = outward and normals[vi].dot(vertices[vi]) > 0.0
		for ti in range(0, indices.size(), 3):
			var a := vertices[indices[ti]]
			var b := vertices[indices[ti + 1]]
			var c := vertices[indices[ti + 2]]
			var face := (c - a).cross(b - a)
			if face.length_squared() > 0.000001:
				outward = outward and face.dot((a + b + c) / 3.0) > 0.0
		failed += _ok(outward, preset + " canopy normals and clockwise faces point outward")
	MeshFactory.set_quality("med")
	var hill_rng := RandomNumberGenerator.new()
	hill_rng.seed = 11
	var hills_med := TerrainFactory.make_hills(Vector2(18, 18), "med", "kingdom", hill_rng)
	root.add_child(hills_med)
	_debug_character_materials(hills_med, "hills_med")
	failed += _ok(hills_med.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "med hills cast shadows")
	hills_med.free()
	var hills_low := TerrainFactory.make_hills(Vector2(18, 18), "low", "kingdom", hill_rng)
	root.add_child(hills_low)
	failed += _ok(hills_low.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "low hills skip shadows")
	hills_low.free()
	var plaza := MeshFactory.make_stone_ground(Vector2(11, 11), Color(0.82, 0.76, 0.64))
	root.add_child(plaza)
	_debug_character_materials(plaza, "plaza")
	var plaza_mat := plaza.material_override as StandardMaterial3D
	var plaza_tex: Texture2D = plaza_mat.albedo_texture if plaza_mat else null
	failed += _ok(plaza_tex != null and str(plaza_tex.resource_path).ends_with("stone_wall.jpg"), "stone plaza uses stone_wall.jpg")
	plaza.free()
	var well := MeshFactory.make_well()
	root.add_child(well)
	failed += _ok(well != null and well.name == "well" and well.get_child_count() > 0, "well prop")
	well.free()
	var cart := MeshFactory.make_cart()
	root.add_child(cart)
	failed += _ok(cart != null and cart.name == "cart", "cart prop")
	cart.free()
	var stall := MeshFactory.make_market_stall()
	root.add_child(stall)
	failed += _ok(stall != null and stall.name == "market_stall", "market stall prop")
	stall.free()
	var pond := TerrainFactory.make_water(Vector2(6.4, 4.6), "med")
	root.add_child(pond)
	pond.name = "kingdom_pond"
	failed += _ok(pond.name == "kingdom_pond" and pond.mesh != null, "kingdom pond mesh")
	pond.free()
	var wall_segment := MeshFactory.make_wall_segment(2.2, 4.0)
	root.add_child(wall_segment)
	var wall_piers := wall_segment.find_children("wall_core_pier_*", "MeshInstance3D", false, false)
	var wall_sill := wall_segment.find_child("wall_slit_sill", false, false) as MeshInstance3D
	var wall_header := wall_segment.find_child("wall_slit_header", false, false) as MeshInstance3D
	failed += _ok(wall_piers.size() == 2 and wall_sill != null and wall_header != null, "stone wall core is built around a genuine slit")
	if wall_piers.size() == 2 and wall_sill and wall_header:
		var left_pier := wall_piers[0] as MeshInstance3D
		var pier_box := left_pier.mesh as BoxMesh
		var sill_box := wall_sill.mesh as BoxMesh
		var header_box := wall_header.mesh as BoxMesh
		failed += _ok(absf(left_pier.position.x) - pier_box.size.x * 0.5 > 0.07 and wall_sill.position.y + sill_box.size.y * 0.5 < wall_header.position.y - header_box.size.y * 0.5, "slit has clearance between piers, sill and header")
	wall_segment.free()
	var scaffold := MeshFactory.make_scaffold()
	root.add_child(scaffold)
	failed += _ok(scaffold != null and scaffold.name == "scaffold" and scaffold.get_child_count() >= 8, "scaffold has posts, decks and braces")
	scaffold.free()
	var builder := MeshFactory.make_builder()
	root.add_child(builder)
	failed += _ok(builder != null and builder.name == "builder" and builder.get_child_count() > 0, "builder worker mesh")
	var builder_skeleton := ModelLibrary.find_skel(builder) if builder else null
	var builder_anim := ModelLibrary.find_anim(builder) if builder else null
	failed += _ok(builder != null and str(builder.get_meta("malek_source", "")) == "authored_worker_glb" and builder_skeleton != null and builder_skeleton.find_bone("head") >= 0 and builder_skeleton.find_bone("weapon") >= 0, "authored worker has a skinned humanoid head and mattock attachment")
	failed += _ok(builder_anim != null, "authored worker keeps its imported animation player")
	builder.free()
	# The tutorial begins with a modest timber headquarters, not a fortification.
	var starter_keep := ModelLibrary.starter_keep()
	root.add_child(starter_keep)
	_debug_character_materials(starter_keep, "starter_keep")
	for part_name in ["starter_keep_foundation", "starter_keep_body", "starter_keep_roof", "starter_keep_door", "starter_keep_step"]:
		failed += _ok(starter_keep.find_child(part_name, true, false) != null, "starter keep contains " + part_name)
	failed += _ok(starter_keep.get_child_count() >= 15, "starter keep includes handcrafted architectural detailing")
	var keep_shell := starter_keep.find_child("starter_keep_body", true, false) as Node3D
	failed += _ok(keep_shell != null and keep_shell.get_child_count() >= 8 and keep_shell.find_child("starter_keep_front_pier", false, false) != null and keep_shell.find_child("starter_keep_rear_wall", false, false) != null, "starter keep has separate thick walls and openings rather than a solid block")
	failed += _ok(starter_keep.find_child("starter_keep_timber_post", true, false) != null, "starter keep has timber framing")
	failed += _ok(starter_keep.find_child("starter_keep_warm_window", true, false) != null, "starter keep has warm windows")
	failed += _ok(starter_keep.find_child("starter_keep_roof_ridge", true, false) != null, "starter keep has roof ridge detailing")
	failed += _ok(starter_keep.find_child("starter_keep_lookout", true, false) != null, "starter keep has its original stone lookout")
	failed += _ok(starter_keep.find_child("starter_keep_banner", true, false) == null, "starter keep has no banner")
	starter_keep.free()
	var castle_l1 := ModelLibrary.building("castle", 1, "med")
	var castle_l7 := ModelLibrary.building("castle", 7, "med")
	root.add_child(castle_l1)
	root.add_child(castle_l7)
	_debug_character_materials(castle_l1, "castle_l1")
	_debug_character_materials(castle_l7, "castle_l7")
	failed += _ok(_mesh_count(castle_l1) > 0 and _mesh_count(castle_l7) > _mesh_count(castle_l1), "castle L7 has more architecture than L1")
	failed += _ok(castle_l1.find_child("castle_wall_merlon", true, false) != null, "developed castle curtain merlons")
	failed += _ok(castle_l1.find_child("castle_gate_banner", true, false) != null, "developed castle gate banner")
	failed += _ok(castle_l1.find_child("castle_earth_apron", true, false) != null, "developed castle earth apron")
	failed += _ok(castle_l1.find_child("castle_gate_chain", true, false) != null, "developed castle gate chains")
	if castle_l1:
		castle_l1.free()
	if castle_l7:
		castle_l7.free()
	var academy_dome := ModelLibrary.building("academy", 4, "med")
	root.add_child(academy_dome)
	_debug_character_materials(academy_dome, "academy_dome")
	failed += _ok(academy_dome.find_child("academy_observatory_dome", true, false) != null, "academy observatory dome")
	academy_dome.free()
	var farm_l1 := ModelLibrary.building("farm", 1, "med")
	var farm_l7 := ModelLibrary.building("farm", 7, "med")
	var barracks_l1 := ModelLibrary.building("barracks", 1, "med")
	root.add_child(farm_l1)
	root.add_child(farm_l7)
	root.add_child(barracks_l1)
	_debug_character_materials(farm_l1, "farm_l1")
	_debug_character_materials(farm_l7, "farm_l7")
	_debug_character_materials(barracks_l1, "barracks_l1")
	failed += _ok(_mesh_count(farm_l7) > _mesh_count(farm_l1), "farm L7 grows beyond L1 barn")
	failed += _ok(_mesh_count(farm_l1) != _mesh_count(barracks_l1), "farm and barracks silhouettes differ at L1")
	if farm_l1:
		farm_l1.free()
	if farm_l7:
		farm_l7.free()
	if barracks_l1:
		barracks_l1.free()
	var building_script := load("res://scripts/buildings/BuildingNode.gd")
	failed += _ok(building_script != null, "BuildingNode script compiles")
	if building_script:
		var busy_plot: Node3D = building_script.new() as Node3D
		root.add_child(busy_plot)
		busy_plot.configure("farm", 0, true)
		failed += _ok(_debug_character_materials(busy_plot, "busy_plot_builder") == 0, "busy plot builder and shadow have valid base and active materials")
		failed += _ok(busy_plot.find_child("scaffold", true, false) != null, "busy plot shows scaffold")
		failed += _ok(busy_plot.find_child("builder", true, false) != null, "busy plot shows a builder")
		busy_plot.free()
	failed += _ok(FileAccess.file_exists("res://preview/img/castle.jpg"), "preview castle still")
	# Audit every authored humanoid GLB, not just the hero and mounted knight.
	for character_id in ["worker", "swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit", "hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami"]:
		var character_model := ModelLibrary.instance_unit(character_id)
		failed += _ok(character_model != null, "%s authored character GLB loads" % character_id)
		if character_model:
			failed += _ok(_debug_character_materials(character_model, "%s_material_audit" % character_id) == 0, "%s has valid base and active materials on every surface" % character_id)
			deferred_character_cleanup.append(character_model)
	var mounted_knight := ModelLibrary.instance_unit("knight")
	failed += _ok(mounted_knight != null, "authored mounted knight GLB loads")
	failed += _ok(_debug_character_materials(mounted_knight, "knight_after_import") == 0, "mounted knight has valid base and active materials on every surface")
	if mounted_knight:
		var knight_skeleton := ModelLibrary.find_skel(mounted_knight)
		failed += _ok(knight_skeleton != null and knight_skeleton.find_bone("horse") >= 0, "knight has a horse skeleton")
		failed += _ok(knight_skeleton != null and knight_skeleton.find_bone("head") >= 0, "mounted knight has a rider skeleton")
		deferred_character_cleanup.append(mounted_knight)
	var faris_model := ModelLibrary.instance_unit("hero_faris")
	failed += _ok(_debug_character_materials(faris_model, "faris_after_import") == 0, "hero Faris has valid base and active materials on every surface")
	failed += _ok(faris_model != null, "mounted hero Faris GLB loads")
	if faris_model:
		var faris_skeleton := ModelLibrary.find_skel(faris_model)
		failed += _ok(faris_skeleton != null and faris_skeleton.find_bone("horse") >= 0, "hero Faris has a horse skeleton")
		deferred_character_cleanup.append(faris_model)
	var mounted_cavalry := MeshFactory.make_unit("rider", 0, false)
	failed += _ok(mounted_cavalry != null and str(mounted_cavalry.get_meta("malek_source", "")) == "glb", "cavalry uses authored Malek GLB as primary")
	if mounted_cavalry:
		var malek_skel := ModelLibrary.find_skel(mounted_cavalry)
		failed += _ok(malek_skel != null and malek_skel.find_bone("horse") >= 0, "authored rider GLB has a horse bone")
		mounted_cavalry.free()
	var fallback_mount := MeshFactory.make_mounted_cavalry("rider", Color(0.16, 0.44, 0.52), false)
	failed += _ok(fallback_mount != null, "CC0 warhorse remains available as cavalry fallback")
	if fallback_mount:
		var horse_skeleton := ModelLibrary.find_skel(fallback_mount)
		failed += _ok(horse_skeleton != null and horse_skeleton.find_bone("spine_4") >= 0, "warhorse spine mount bone exists")
		failed += _ok(fallback_mount.find_child("rider_mount", true, false) != null, "fallback rider is attached to animated horse skeleton")
		var rider_visual := fallback_mount.find_child("rider_visual", true, false)
		failed += _ok(rider_visual != null, "fallback mounted cavalry has a separate rider model")
		if rider_visual:
			var rider_skeleton := ModelLibrary.find_skel(rider_visual)
			failed += _ok(rider_skeleton == null or rider_skeleton.find_bone("horse") < 0, "mounted rider is not a nested horse model")
		var horse_anim := ModelLibrary.find_anim(fallback_mount)
		failed += _ok(horse_anim != null and horse_anim.get_animation_list().size() > 0, "warhorse animation library imports")
		fallback_mount.free()
	# Load gameplay scripts directly: PackedScene loading alone can hide dependency parse failures.
	for script_path in [
		"res://scripts/camera/IsoCamera.gd",
		"res://scripts/ui/PerformanceMeter.gd",
		"res://scripts/ui/TitleScreen.gd",
		"res://scripts/ui/ResourceBar.gd",
		"res://scripts/ui/BattleHUD.gd",
		"res://scripts/ui/NavBar.gd",
		"res://scripts/kingdom/KingdomController.gd",
		"res://scripts/world/WorldMapScreen.gd",
		"res://scripts/combat/BattleController.gd",
		"res://scripts/combat/Projectile.gd",
		"res://scripts/combat/CombatVfx.gd",
		"res://scripts/ai/UnitBrain.gd",
		"res://scripts/ai/BossBrain.gd",
		"res://scripts/units/UnitActor.gd",
		"res://scripts/combat/TerrainRules.gd",
		"res://scripts/mesh/TerrainFactory.gd",
		"res://scripts/mesh/EnvironmentBuilder.gd",
		"res://scripts/mesh/StaticBatcher.gd",
		"res://scripts/mesh/WindSway.gd",
		"res://scripts/world/SkyWeather.gd",
	]:
		var script_resource := load(script_path)
		failed += _ok(script_resource != null, "script compiles: %s" % script_path)
	# Biome-aware ground splat: snow and desert must not read as meadow green.
	var splat_desert := ArtMaterials.ground_splat("med", "desert")
	failed += _ok(splat_desert != null and splat_desert != splat, "desert ground gets its own splat material")
	if splat_desert is ShaderMaterial and (splat_desert as ShaderMaterial).shader != null:
		var sand: Variant = (splat_desert as ShaderMaterial).get_shader_parameter("grass_tint")
		failed += _ok(sand is Vector3 and (sand as Vector3).x > (sand as Vector3).y, "desert tint is sand, not grass green")
	var splat_snow := ArtMaterials.ground_splat("med", "snow")
	if splat_snow is ShaderMaterial and (splat_snow as ShaderMaterial).shader != null:
		var snow_tint: Variant = (splat_snow as ShaderMaterial).get_shader_parameter("grass_tint")
		var snow_col: Vector3 = snow_tint if snow_tint is Vector3 else Vector3.ZERO
		failed += _ok(snow_col.x > 0.6 and snow_col.y > 0.6 and snow_col.z > 0.6, "snow tint is pale")
	var splat_cave := ArtMaterials.ground_splat("med", "cave")
	if splat_cave is ShaderMaterial and (splat_cave as ShaderMaterial).shader != null:
		var cave_tint: Variant = (splat_cave as ShaderMaterial).get_shader_parameter("grass_tint")
		var cave_col: Vector3 = cave_tint if cave_tint is Vector3 else Vector3.ONE
		failed += _ok(cave_col.y < 0.5, "cave floor is bare rock")
	var splat_code_full := ""
	if splat is ShaderMaterial and (splat as ShaderMaterial).shader != null:
		splat_code_full = (splat as ShaderMaterial).shader.code
	failed += _ok(splat_code_full.find("AO_LIGHT_AFFECT") >= 0 and splat_code_full.find("COLOR.a") >= 0, "ground splat multiplies baked ambient occlusion")
	failed += _ok(splat_code_full.find("DEPTH_TEXTURE") < 0 and splat_code_full.find("SCREEN_TEXTURE") < 0 and splat_code_full.find("NORMAL_ROUGHNESS_TEXTURE") < 0, "ground splat avoids screen and depth textures on GLES3")
	# Grass clump shader must sway from per-instance data only.
	var clump := ArtMaterials.grass_clump_material(Color(0.32, 0.52, 0.26), "med")
	if clump.shader != null:
		failed += _ok(clump.shader.code.find("INSTANCE_CUSTOM") >= 0, "grass sway reads per-instance custom data")
		failed += _ok(clump.shader.code.find("TIME") >= 0, "grass sway animates over time")
	# Unified water shader: mode 0 pond, mode 1 river, shoreline mask in-shader.
	var pond_water := ArtMaterials.water_material(0, "med")
	var river_water := ArtMaterials.water_material(1, "med")
	failed += _ok(pond_water is ShaderMaterial and river_water is ShaderMaterial and pond_water != river_water, "pond and river get distinct water materials")
	if river_water is ShaderMaterial and (river_water as ShaderMaterial).shader != null:
		var water_code: String = (river_water as ShaderMaterial).shader.code
		failed += _ok(water_code.find("shore") >= 0 and water_code.find("foam") >= 0, "water shader masks the shoreline and floats foam")
		failed += _ok(water_code.find("DEPTH_TEXTURE") < 0 and water_code.find("SCREEN_TEXTURE") < 0, "water shader avoids screen textures on GLES3")
	failed += _ok(TerrainFactory.kingdom_pond_water_y() > TerrainFactory.height_at(12.8, -8.6, "kingdom"), "pond water line sits above its bed")
	# StaticBatcher must merge under a real renderer and stay a no-op without one.
	var batch_root := Node3D.new()
	root.add_child(batch_root)
	var batch_mat := ArtMaterials.stone(Color(0.44, 0.42, 0.38), "low")
	for batch_index in 8:
		var batch_mi := MeshInstance3D.new()
		var batch_box := BoxMesh.new()
		batch_box.size = Vector3(0.3, 0.18, 0.3)
		batch_mi.mesh = batch_box
		batch_mi.material_override = batch_mat
		batch_mi.position = Vector3(float(batch_index) * 0.5, 0.0, 0.0)
		batch_root.add_child(batch_mi)
	var merged := StaticBatcher.batch_static(batch_root)
	failed += _ok(merged >= 0, "static batcher completes on the GLES3 renderer")
	if merged > 0:
		var batched_mesh_node := batch_root.find_child("batched_*", true, false) as MeshInstance3D
		failed += _ok(batched_mesh_node != null and batched_mesh_node.mesh != null, "static batcher produces one merged mesh")
		if batched_mesh_node != null and batched_mesh_node.mesh != null and batched_mesh_node.mesh.get_surface_count() > 0:
			var merged_arrays := batched_mesh_node.mesh.surface_get_arrays(0)
			if merged_arrays != null:
				var merged_verts = merged_arrays[Mesh.ARRAY_VERTEX]
				failed += _ok(merged_verts != null and (merged_verts as PackedVector3Array).size() >= 8 * 24, "merged mesh keeps every vertex")
	batch_root.free()
	# Verify the display-only strip configures its root and generated children to ignore pointer input.
	var strip = load("res://scripts/ui/ResourceBar.gd").new()
	# _initialize runs before autoload _ready; exercise the real control after
	# attaching it and explicitly initialize its children for this scene audit.
	root.add_child(strip)
	if strip.get_child_count() == 0:
		strip._ready()
	var ignores_touch: bool = strip.mouse_filter == Control.MOUSE_FILTER_IGNORE
	for control in strip.find_children("*", "Control", true, false):
		ignores_touch = ignores_touch and control.mouse_filter == Control.MOUSE_FILTER_IGNORE
	failed += _ok(ignores_touch, "resource bar and children do not block world touch")
	strip.free()
	var title_source := FileAccess.get_file_as_string("res://scripts/ui/TitleScreen.gd")
	failed += _ok(title_source.find("ScrollContainer") >= 0, "title menu scrolls on short landscape screens")
	var name_screen_source := FileAccess.get_file_as_string("res://scripts/ui/NameKingdomScreen.gd")
	failed += _ok(name_screen_source.find("ScrollContainer") >= 0 and name_screen_source.find("get_visible_rect().size") >= 0, "kingdom naming form fits and scrolls on short screens")
	var performance_source := FileAccess.get_file_as_string("res://scripts/ui/PerformanceMeter.gd")
	failed += _ok(performance_source.find('get("show_fps", false)') >= 0, "performance overlay is hidden by default")
	var kingdom_source := FileAccess.get_file_as_string("res://scripts/kingdom/KingdomController.gd")
	failed += _ok(kingdom_source.find("body_scroll") >= 0, "kingdom dialogs scroll on short screens")
	var scenes := [
		"res://scenes/boot.tscn",
		"res://scenes/title.tscn",
		"res://scenes/kingdom.tscn",
		"res://scenes/battle.tscn",
		"res://scenes/campaign.tscn",
		"res://scenes/world_map.tscn",
		"res://scenes/intro.tscn",
		"res://scenes/name_kingdom.tscn",
		"res://scenes/gallery.tscn",
	]
	for p in scenes:
		var res = load(p)
		failed += _ok(res != null, "scene %s" % p)
	_debug_character_materials(root, "scene_test_root_before_exit")
	if failed == 0:
		print("SCENE_TESTS_PASSED")
	else:
		print("SCENE_TESTS_FAILED=%d" % failed)
	# Defer renderer-resource teardown until after the pass/fail marker. The CI
	# gate ignores only known GLES3 RID teardown diagnostics after this marker.
	for character_node in deferred_character_cleanup:
		if is_instance_valid(character_node):
			character_node.queue_free()
	await process_frame
	await RenderingServer.frame_post_draw
	quit(0 if failed == 0 else 1)


func _debug_character_materials(subject: Node, label: String) -> int:
	if subject == null:
		return 1
	var issues := 0
	var mesh_nodes: Array = []
	if subject is MeshInstance3D:
		mesh_nodes.append(subject)
	mesh_nodes.append_array(subject.find_children("*", "MeshInstance3D", true, false))
	for mesh_node in mesh_nodes:
		var mi := mesh_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surface_index in range(mi.mesh.get_surface_count()):
			var base_material := mi.mesh.surface_get_material(surface_index)
			var active_material := mi.get_active_material(surface_index)
			if base_material == null:
				issues += 1
				print("MATERIAL_AUDIT_BASE_NULL:", label, ":", mi.name, ":", mi.mesh.get_class(), ":", surface_index)
			if active_material == null:
				issues += 1
				print("MATERIAL_AUDIT_ACTIVE_NULL:", label, ":", mi.name, ":", mi.mesh.get_class(), ":", surface_index)
	for multi_node in subject.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := multi_node as MultiMeshInstance3D
		if multi != null and multi.multimesh != null and multi.multimesh.mesh != null:
			var base_material := multi.multimesh.mesh.surface_get_material(0) if multi.multimesh.mesh.get_surface_count() > 0 else null
			if base_material == null and multi.material_override == null:
				issues += 1
				print("MATERIAL_AUDIT_MULTIMESH_NULL:", label, ":", multi.name, ":", multi.multimesh.mesh.get_class())
	return issues


func _mesh_count(n: Node) -> int:
	if n == null:
		return 0
	var c := 0
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var part: Node = stack.pop_back()
		if part is MeshInstance3D and (part as MeshInstance3D).mesh != null:
			c += 1
		for nested in part.get_children():
			stack.append(nested)
	return c


func _ok(cond: bool, name: String) -> int:
	if cond:
		print("PASS ", name)
		return 0
	print("FAIL ", name)
	return 1
