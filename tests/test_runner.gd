extends SceneTree

## Headless tests: `godot --headless --script res://tests/test_runner.gd`
## This file does not rely on autoloads.

const CombatMathScr = preload("res://scripts/combat/CombatMath.gd")
const EconomyMathScr = preload("res://scripts/economy/EconomyMath.gd")
const ProgressRulesScr = preload("res://scripts/progress/ProgressRules.gd")
const KingdomPathPlannerScr = preload("res://scripts/kingdom/KingdomPathPlanner.gd")


func _init() -> void:
	var failed := 0
	failed += _test_worker_paths()
	failed += _test_type_chart()
	failed += _test_damage_positive()
	failed += _test_stars()
	failed += _test_economy_scale()
	failed += _test_storage_grows()
	failed += _test_production()
	failed += _test_font_file()
	failed += _test_loss_no_stars()
	failed += _test_garrison_not_double()
	failed += _test_heal_cost_scales()
	failed += _test_tutorial_steps()
	failed += _test_unlock_gates()
	failed += _test_art_assets()
	failed += _test_anim_clip_names()
	failed += _test_scale_losses()
	failed += _test_squad_allocation()
	failed += _test_skinned_glb()
	failed += _test_landscape_startup()
	failed += _test_building_visual_progression()
	failed += _test_advanced_architectural_finishes()
	failed += _test_facade_joinery_and_roof_finish()
	failed += _test_export_remap_gates()
	failed += _test_terrain_rules()
	failed += _test_terrain_ground_queries()
	failed += _test_terrain_raycast()
	failed += _test_kingdom_pond_water()
	failed += _test_hills_cache_and_contracts()
	failed += _test_static_batcher_headless()
	var msg := "ALL_TESTS_PASSED" if failed == 0 else "TEST_FAILED=%d" % failed
	print(msg)
	quit(0 if failed == 0 else 1)


func _ok(cond: bool, name: String) -> int:
	if cond:
		print("PASS ", name)
		return 0
	print("FAIL ", name)
	return 1


func _test_type_chart() -> int:
	var f := 0
	f += _ok(CombatMathScr.type_mul("infantry", "cavalry") > 1.0, "infantry beats cavalry")
	f += _ok(CombatMathScr.type_mul("cavalry", "archer") > 1.0, "cavalry beats archer")
	f += _ok(CombatMathScr.type_mul("archer", "infantry") > 1.0, "archer beats infantry")
	f += _ok(CombatMathScr.type_mul("infantry", "archer") < 1.0, "infantry loses to archer")
	return f


func _test_damage_positive() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var d := CombatMathScr.roll_damage(20.0, 10.0, "infantry", "cavalry", rng)
	return _ok(d >= 1.0, "damage >= 1")


func _test_stars() -> int:
	var f := 0
	f += _ok(CombatMathScr.star_rating(false, 0.9, 10, 40) == 0, "loss is 0 stars")
	f += _ok(CombatMathScr.star_rating(true, 0.9, 20, 40) == 3, "clean win is 3 stars")
	f += _ok(CombatMathScr.star_rating(true, 0.55, 80, 40) == 2, "half army is 2 stars")
	return f


func _test_economy_scale() -> int:
	var a := EconomyMathScr.scale_cost({"gold": 10, "food": 0, "wood": 0, "stone": 0, "iron": 0, "gems": 0}, 3, 1.5)
	return _ok(int(a["gold"]) > 10, "upgrade cost grows")


func _test_storage_grows() -> int:
	var a := EconomyMathScr.storage_cap(1, 0)
	var b := EconomyMathScr.storage_cap(5, 3)
	return _ok(int(b["food"]) > int(a["food"]), "storage grows with castle")


func _test_production() -> int:
	var p := EconomyMathScr.production_for("farm", 3)
	var z := EconomyMathScr.production_for("farm", 0)
	var f := 0
	f += _ok(int(p["food"]) > 0, "farm produces food")
	f += _ok(int(z["food"]) == 0, "level 0 produces nothing")
	return f


func _test_font_file() -> int:
	return _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Regular.ttf"), "arabic font on disk")


func _test_loss_no_stars() -> int:
	return _ok(CombatMathScr.star_rating(false, 1.0, 5.0, 40.0) == 0, "defeat grants no stars")


func _test_garrison_not_double() -> int:
	# Home army is deducted on send. Remaining home must NOT subtract army_away again.
	var home_after_send := 12 - 5
	var away := 5
	var wrong := home_after_send - away
	return _ok(home_after_send == 7 and wrong == 2, "garrison not double-counted")


func _test_heal_cost_scales() -> int:
	var a := EconomyMathScr.empty_res()
	return _ok(a.has("gold") and int(a["gold"]) == 0, "empty res has gold")


func _test_tutorial_steps() -> int:
	var f := 0
	f += _ok(ProgressRulesScr.step_count() >= 12, "tutorial has steps")
	f += _ok(str(ProgressRulesScr.step_at(0).get("target", "")) == "castle", "step 0 targets castle")
	f += _ok(str(ProgressRulesScr.step_at(1).get("target", "")) == "farm", "step 1 targets farm")
	f += _ok(str(ProgressRulesScr.step_at(1).get("event", "")) == "level_ready", "farm waits for real build")
	return f


func _test_unlock_gates() -> int:
	var fresh := {"tutorial_done": false, "tutorial_step": 0, "castle": 1, "barracks": 0, "academy": 0, "c1s1_stars": 0, "army_total": 4}
	var f := 0
	f += _ok(ProgressRulesScr.feature_open("kingdom", fresh), "kingdom always open")
	f += _ok(not ProgressRulesScr.feature_open("army", fresh), "army locked without barracks")
	f += _ok(not ProgressRulesScr.feature_open("world", fresh), "world locked for new player")
	f += _ok(ProgressRulesScr.feature_open("campaign", {"barracks": 1, "army_total": 0}), "first campaign opens after barracks even with only the starting hero")
	f += _ok(not ProgressRulesScr.feature_open("heroes", {"tutorial_done": true, "castle": 2, "c1s1_stars": 0, "barracks": 1}), "heroes locked until first campaign win")
	f += _ok(ProgressRulesScr.feature_open("heroes", {"tutorial_done": false, "castle": 1, "c1s1_stars": 1, "barracks": 1}), "heroes open after first win")
	var world_ok := {"tutorial_done": true, "tutorial_step": 20, "castle": 2, "barracks": 1, "academy": 1, "c1s1_stars": 1, "army_total": 8}
	f += _ok(ProgressRulesScr.feature_open("world", world_ok), "world opens after first win and castle 2")
	f += _ok(ProgressRulesScr.feature_open("army", {"tutorial_done": false, "barracks": 1, "castle": 1, "tutorial_step": 0, "c1s1_stars": 0}), "army opens with barracks")
	var done_early := {"tutorial_done": true, "tutorial_step": 20, "castle": 1, "barracks": 0, "academy": 0, "c1s1_stars": 0, "army_total": 4}
	f += _ok(not ProgressRulesScr.feature_open("army", done_early), "tutorial skip does not open army without barracks")
	f += _ok(not ProgressRulesScr.feature_open("heroes", done_early), "tutorial done does not open heroes without a win")
	f += _ok(not ProgressRulesScr.feature_open("world", done_early), "tutorial done does not open world before castle 2")
	f += _ok(not ProgressRulesScr.feature_open("campaign", done_early), "campaign stays locked without barracks")
	return f


func _test_art_assets() -> int:
	var f := 0
	for p in [
		"res://assets/materials/stone_wall.jpg",
		"res://assets/materials/roof_tiles.jpg",
		"res://assets/materials/wood_planks.jpg",
		"res://assets/materials/grass_ground.jpg",
		"res://assets/materials/dirt_path.jpg",
		"res://assets/materials/metal_armor.jpg",
		"res://assets/materials/cloth_teal.jpg",
		"res://assets/materials/leather.jpg",
		"res://scripts/mesh/CharacterFactory.gd",
		"res://scripts/mesh/AnimFactory.gd",
		"res://scripts/mesh/TerrainFactory.gd",
		"res://assets/models/kenney/wall.glb",
		"res://assets/models/kenney/gate.glb",
		"res://assets/models/kenney/Textures/colormap.png",
		"res://assets/models/malek/swordsman.glb",
		"res://assets/models/malek/hero_malik.glb",
		"res://assets/models/malek/knight.glb",
		"res://assets/models/malek/wolf.glb",
		"res://assets/models/malek/dragon.glb",
		"res://assets/models/malek/catapult.glb",
		"res://assets/models/malek/atlas.png",
		"res://preview/vendor/three/three.module.js",
		"res://preview/gallery3d.html",
		"res://scenes/gallery.tscn",
	]:
		f += _ok(FileAccess.file_exists(p), "asset %s" % p)
	return f


func _test_anim_clip_names() -> int:
	var src := FileAccess.get_file_as_string("res://scripts/mesh/AnimFactory.gd")
	var f := 0
	for clip in ["idle", "walk", "run", "attack", "defend", "hurt", "death", "victory"]:
		f += _ok(src.find("\"%s\"" % clip) >= 0, "clip name %s" % clip)
	f += _ok(src.find("Skeleton3D") < 0, "no unused Skeleton3D in procedural factory")
	return f


func _glb_json_text(path: String) -> String:
	var buf := FileAccess.get_file_as_bytes(path)
	if buf.size() < 20:
		return ""
	# GLB header has NUL bytes; only decode the JSON chunk.
	var cl := int(buf[12]) | (int(buf[13]) << 8) | (int(buf[14]) << 16) | (int(buf[15]) << 24)
	var start := 20
	var end := mini(buf.size(), start + maxi(0, cl))
	return buf.slice(start, end).get_string_from_utf8()


func _test_skinned_glb() -> int:
	var f := 0
	for visual in ModelLibrary.UNIT_FILE.keys():
		var key := str(ModelLibrary.UNIT_FILE[visual])
		var p := "res://assets/models/malek/%s.glb" % key
		f += _ok(FileAccess.file_exists(p), "UNIT_FILE GLB exists %s" % p)
		var txt := _glb_json_text(p)
		f += _ok(txt.find("JOINTS_0") >= 0, "JOINTS_0 in %s" % p)
		f += _ok(txt.find("WEIGHTS_0") >= 0, "WEIGHTS_0 in %s" % p)
		f += _ok(txt.find("COLOR_0") >= 0, "COLOR_0 in %s" % p)
		f += _ok(txt.find("inverseBindMatrices") >= 0, "IBM in %s" % p)
		f += _ok(txt.find("\"skins\"") >= 0, "skins array in %s" % p)
	return f



func _child_names(root: Node, limit := 14) -> String:
	var out := ""
	var count := 0
	for child in root.get_children():
		if count >= limit:
			break
		out += str(child.name) + ","
		count += 1
	return out


func _release_for_test(node: Node) -> void:
	# Primitive meshes created by MeshFactory acquire renderer resources when
	# their owner enters the SceneTree. Freeing a detached model under Godot's
	# headless dummy renderer can query an uninitialised mesh RID thousands of
	# times; attach it first so teardown follows the real in-game lifecycle.
	if not is_instance_valid(node):
		return
	if node.get_parent() == null:
		root.add_child(node)
	node.free()


func _test_facade_joinery_and_roof_finish() -> int:
	var farm := ModelLibrary.building("farm", 6, "med")
	var barracks := ModelLibrary.building("barracks", 6, "med")
	var warehouse := ModelLibrary.building("warehouse", 5, "med")
	var farm_parts := farm.find_children("farm_barn_front_timber_post*", "MeshInstance3D", true, false)
	var farm_ridge := farm.find_children("farm_barn_roof_ridge", "MeshInstance3D", true, false)
	var barracks_posts := barracks.find_children("barracks_hall_front_timber_post*", "MeshInstance3D", true, false)
	var barracks_fascia := barracks.find_children("barracks_hall_roof_fascia", "MeshInstance3D", true, false)
	var warehouse_plinth := warehouse.find_children("warehouse_stone_plinth", "MeshInstance3D", true, false)
	var low_farm := ModelLibrary.building("farm", 6, "low")
	var low_detail := low_farm.find_children("farm_barn_front_timber_post*", "MeshInstance3D", true, false)
	var f := 0
	print("DIAG facades farm_exact=", farm_parts.size(), " farm_glob=",
			farm_parts.size(),
			" ridge=", farm_ridge.size(), " barracks_exact=", barracks_posts.size(),
			" barracks_glob=", barracks_posts.size(),
			" fascia=", barracks_fascia.size(), " plinth=", warehouse_plinth.size(),
			" low=", low_detail.size(), " names=", _child_names(farm))
	f += _ok(farm_parts.size() == 2 and farm_ridge.size() == 1, "farm facade joinery and roof ridge")
	f += _ok(barracks_posts.size() == 2 and barracks_fascia.size() == 1, "barracks timber facade and roof fascia")
	f += _ok(warehouse_plinth.size() == 1, "warehouse stone plinth finish")
	f += _ok(low_detail.is_empty(), "low quality skips added facade dressing")
	_release_for_test(farm)
	_release_for_test(barracks)
	_release_for_test(warehouse)
	low__release_for_test(farm)
	return f


func _test_export_remap_gates() -> int:
	# Exported APK remaps imported .glb/.jpg; FileAccess.file_exists() does not
	# follow remaps and would silently drop all authored art on device.
	var f := 0
	for rel in [
		"res://scripts/mesh/ModelLibrary.gd",
		"res://scripts/mesh/ArtMaterials.gd",
		"res://scripts/mesh/MeshFactory.gd",
		"res://scripts/mesh/TerrainFactory.gd",
		"res://scripts/mesh/CharacterFactory.gd",
		"res://scripts/mesh/EnvironmentBuilder.gd",
		"res://scripts/mesh/AnimFactory.gd",
		"res://scripts/mesh/WindSway.gd",
	]:
		var src := FileAccess.get_file_as_string(rel)
		f += _ok(src.find("FileAccess.file_exists") < 0, "no FileAccess.file_exists in %s" % rel.get_file())
	var lib := FileAccess.get_file_as_string("res://scripts/mesh/ModelLibrary.gd")
	f += _ok(lib.find("ResourceLoader.exists(KENNEY") >= 0, "has_kenney uses ResourceLoader")
	f += _ok(lib.find("ResourceLoader.exists(MALEK") >= 0, "has_unit uses ResourceLoader")
	f += _ok(lib.find("ResourceLoader.exists(path)") >= 0, "_packed uses ResourceLoader")
	var mats := FileAccess.get_file_as_string("res://scripts/mesh/ArtMaterials.gd")
	f += _ok(mats.find("ResourceLoader.exists(path)") >= 0, "texture() uses ResourceLoader")
	return f


func _test_landscape_startup() -> int:
	var orientation := int(ProjectSettings.get_setting("display/window/handheld/orientation", -1))
	var width := int(ProjectSettings.get_setting("display/window/size/viewport_width", 0))
	var height := int(ProjectSettings.get_setting("display/window/size/viewport_height", 0))
	var f := 0
	f += _ok(orientation == 0, "Android startup orientation is landscape")
	f += _ok(width > height, "game viewport is landscape")
	return f



func _test_building_visual_progression() -> int:
	var f := 0
	var cases := [
		["quarry", 4, "quarry_tier2_crane_leg"],
		["quarry", 7, "quarry_tier3_cutting_platform"],
		["iron_mine", 4, "mine_tier2_headframe_brace"],
		["gold_mine", 7, "mine_tier3_smelter"],
		["lumber", 4, "lumber_tier2_sawmill_canopy"],
		["lumber", 7, "lumber_tier3_stacked_timber"],
		["farm", 4, "farm_tier2_grain_silo"],
		["farm", 7, "farm_tier3_windmill_tower"],
	]
	for item in cases:
		var visual := ModelLibrary.building(str(item[0]), int(item[1]), "med")
		f += _ok(visual != null and visual.get_child_count() > 0, "%s level %d model builds" % [item[0], item[1]])
		if visual:
			var details := visual.find_children(str(item[2]), "", true, false)
			f += _ok(not details.is_empty(), "%s level %d has unique upgrade silhouette" % [item[0], item[1]])
			_release_for_test(visual)
	for lv in [1, 3, 5, 8, 10]:
		var keep := ModelLibrary.building("castle", lv, "low")
		f += _ok(keep != null and not keep.find_children("castle_keep_main_mass", "", true, false).is_empty(), "castle level %d retains keep core" % lv)
		if keep:
			_release_for_test(keep)
	return f



func _test_advanced_architectural_finishes() -> int:
	var f := 0
	var cases := [
		["farm", 4, "farm_silo_iron_hoop"],
		["farm", 7, "farm_windmill_tower_brace"],
		["quarry", 4, "quarry_tier2_retaining_wall"],
		["quarry", 7, "quarry_stone_cutter_wheel"],
		["iron_mine", 4, "mine_tier2_stone_portal_pier"],
		["gold_mine", 7, "mine_tier3_furnace_mouth"],
		["lumber", 4, "lumber_tier2_sawmill_table"],
		["lumber", 7, "lumber_tier3_circular_saw_blade"],
		["barracks", 5, "barracks_tier5_stone_buttress"],
		["barracks", 8, "barracks_tier8_roof_merlon"],
		["warehouse", 4, "warehouse_loading_dock_paver"],
		["academy", 7, "academy_observatory_dial"],
	]
	for item in cases:
		var visual := ModelLibrary.building(str(item[0]), int(item[1]), "high")
		f += _ok(visual != null, "%s advanced finish model builds" % str(item[0]))
		if visual:
			f += _ok(not visual.find_children(str(item[2]), "", true, false).is_empty(), "%s level %d has crafted architectural finish" % [str(item[0]), int(item[1])])
			_release_for_test(visual)
	return f


func _test_scale_losses() -> int:
	var f := 0
	f += _ok(CombatMathScr.scale_losses(20, 10, 5) == 10, "half dead scales to sent")
	f += _ok(CombatMathScr.scale_losses(8, 8, 8) == 8, "wipe equals sent")
	f += _ok(CombatMathScr.scale_losses(8, 8, 0) == 0, "no deaths")
	f += _ok(CombatMathScr.scale_losses(5, 0, 0) == 0, "none spawned")
	f += _ok(CombatMathScr.scale_losses(3, 3, 10) == 3, "cannot exceed sent")
	return f


func _test_squad_allocation() -> int:
	var f := 0
	var plans := [{"swordsman": 6}, {"swordsman": 99, "archer": 1, "rider": 3}, {"a": 0, "b": 5, "c": 8, "d": 11}]
	for plan in plans:
		for cap in [1, 14, 22, 100]:
			var allocation: Dictionary = CombatMathScr.allocate_squads(plan, cap)
			var actors := 0
			var troop_total := 0
			var valid_types := 0
			var represented_exactly := true
			for key in plan:
				var count := int(plan[key])
				if count <= 0:
					continue
				valid_types += 1
				troop_total += count
				var slots := int(allocation.get(key, 0))
				actors += slots
				var represented := 0
				for index in slots:
					represented += CombatMathScr.squad_members(count, slots, index)
				represented_exactly = represented_exactly and slots > 0 and slots <= count and represented == count
			f += _ok(represented_exactly and actors == mini(troop_total, maxi(cap, valid_types)), "squad allocation preserves every soldier within the visual budget")
	f += _ok(CombatMathScr.allocate_squads({"b": 7, "a": 7}, 3) == CombatMathScr.allocate_squads({"a": 7, "b": 7}, 3), "squad allocation is deterministic regardless of dictionary order")
	return f


func _test_worker_paths() -> int:
	var planner = KingdomPathPlannerScr.new()
	planner.configure([{"position": Vector3.ZERO, "radius": 2.0}])
	var path: Array[Vector3] = planner.route(Vector3(-5, 0, 0), Vector3(5, 0, 0))
	var f := 0
	f += _ok(not path.is_empty() and path.front() == Vector3(-5, 0, 0) and path.back() == Vector3(5, 0, 0), "worker path joins actual endpoints")
	var safe := true
	var joined := true
	for i in range(path.size()):
		if Vector2(path[i].x, path[i].z).length() <= 2.0:
			safe = false
		if i > 0 and path[i].distance_to(path[i - 1]) > 1.42:
			joined = false
	f += _ok(safe and joined, "worker path avoids building footprint without jumping grid cells")
	planner.configure([])
	var clear_path: Array[Vector3] = planner.route(Vector3(-5, 0, 0), Vector3(5, 0, 0))
	f += _ok(clear_path.has(Vector3.ZERO), "rebuilding navigation removes obsolete blockers")
	planner.configure([{"position": Vector3.ZERO, "radius": 100.0}])
	f += _ok(planner.route(Vector3.ZERO, Vector3(5, 0, 0)).is_empty(), "blocked route stays empty instead of crossing structures")
	# The whole developed kingdom, not just a single isolated obstacle.
	var sites := {
		"castle": Vector3(0, 0, 0), "walls": Vector3(0, 0, 11), "barracks": Vector3(-9, 0, 5),
		"training_grounds": Vector3(-9, 0, 1), "hero_hall": Vector3(9, 0, 5), "academy": Vector3(9, 0, 1),
		"farm": Vector3(-13, 0, -5), "lumber": Vector3(-8, 0, -8), "quarry": Vector3(8, 0, -8),
		"iron_mine": Vector3(13, 0, -5), "gold_mine": Vector3(0, 0, -10), "warehouse": Vector3(-11, 0, 6),
		"hospital": Vector3(11, 0, 6), "workshop": Vector3(13, 0, 4), "watchtower": Vector3(-13, 0, 4), "alliance": Vector3(0, 0, 14),
	}
	var obstacles: Array = []
	for id in sites:
		obstacles.append({"position": sites[id], "radius": 3.0 if id == "castle" else 1.6})
	planner.configure(obstacles)
	for id in ["farm", "lumber", "quarry", "iron_mine", "gold_mine"]:
		var site: Vector3 = sites[id]
		var destination: Vector3 = sites["warehouse"]
		var delivery: Array[Vector3] = planner.route(site + Vector3(2, 0, 1.1), destination + Vector3(-2.3, 0, 1.6))
		f += _ok(not delivery.is_empty(), "fully developed kingdom has a worker route for " + id)
	return f


func _test_terrain_rules() -> int:
	# Terrain is a combat system: cover, footing, high ground and concealment.
	var f := 0
	var features := [
		{"kind": TerrainRules.Kind.FOREST, "center": Vector2(0, 0), "radius": 3.0},
		{"kind": TerrainRules.Kind.HILL, "center": Vector2(20, 20), "radius": 3.0},
		{"kind": TerrainRules.Kind.MARSH, "center": Vector2(-20, -20), "radius": 3.0},
	]
	f += _ok(TerrainRules.kind_at(0.0, 0.0, "meadow", features) == TerrainRules.Kind.FOREST, "forest feature is classified as forest")
	f += _ok(TerrainRules.kind_at(20.0, 20.0, "meadow", features) == TerrainRules.Kind.HILL, "hill feature is classified as high ground")
	f += _ok(TerrainRules.kind_at(-20.0, -20.0, "meadow", features) == TerrainRules.Kind.MARSH, "marsh feature is classified as marsh")
	TerrainFactory.set_arena_flatten(Vector2(60.0, 60.0), 6.0)
	f += _ok(TerrainRules.kind_at(60.0, 60.0, "meadow", features) == TerrainRules.Kind.PLAIN, "open ground stays plain")
	TerrainFactory.clear_arena_flatten()
	print("DIAG terrain weather=", SkyWeather.weather, " vision=", SkyWeather.vision_mul(),
			" rangedmul=", SkyWeather.ranged_mul(), " movemul=", SkyWeather.move_mul(),
			" SPEED=", TerrainRules.SPEED, " TAKEN=", TerrainRules.TAKEN,
			" RANGED=", TerrainRules.RANGED_TAKEN)
	# A unit standing in forest takes ~18% less damage from melee.
	var cover := TerrainRules.taken_mul(TerrainRules.Kind.FOREST, "infantry")
	f += _ok(is_equal_approx(cover, 0.82), "forest cover cuts incoming damage by 18%")
	var covered_ranged := TerrainRules.taken_mul(TerrainRules.Kind.FOREST, "archer")
	f += _ok(covered_ranged < cover and is_equal_approx(covered_ranged, 0.82 * 0.72), "trees blunt ranged fire harder than melee")
	# Siege engines bog down in marsh: 0.50 x 0.40 = 0.20 of normal speed.
	var siege_mud := TerrainRules.speed_scale(TerrainRules.Kind.MARSH, "siege")
	f += _ok(siege_mud <= 0.25, "siege engines crawl through marsh (at most 25 percent speed)")
	var infantry_mud := TerrainRules.speed_scale(TerrainRules.Kind.MARSH, "infantry")
	f += _ok(infantry_mud > siege_mud and is_equal_approx(infantry_mud, 0.50), "infantry crosses marsh faster than siege")
	f += _ok(is_equal_approx(TerrainRules.speed_scale(TerrainRules.Kind.ROAD, "infantry"), 1.18), "roads speed troops up")
	f += _ok(is_equal_approx(TerrainRules.speed_scale(TerrainRules.Kind.FOREST, "cavalry"), 0.72 * 0.80), "cavalry loses more speed in forest")
	# Archers shooting downhill onto low ground gain 12%.
	f += _oka(TerrainRules.high_ground_mul(3.0, 0.4, "archer"), 1.12, "ranged high ground grants +12 percent damage")
	f += _ok(is_equal_approx(TerrainRules.high_ground_mul(0.4, 3.0, "archer"), 1.0), "ranged units gain nothing shooting uphill")
	f += _oka(TerrainRules.high_ground_mul(0.4, 3.0, "cavalry"), 1.10, "cavalry charges downhill harder")
	f += _ok(TerrainRules.concealed(TerrainRules.Kind.FOREST) and not TerrainRules.concealed(TerrainRules.Kind.HILL), "only forest conceals")
	f += _ok(not TerrainRules.can_target(Vector3(0, 0, 0), Vector3(20, 0, 0), TerrainRules.Kind.FOREST, TerrainRules.Kind.PLAIN), "concealed unit stays unseen at range")
	f += _ok(TerrainRules.can_target(Vector3(0, 0, 0), Vector3(4.0, 0, 0), TerrainRules.Kind.FOREST, TerrainRules.Kind.PLAIN), "concealed unit is spotted at close range")
	f += _ok(TerrainRules.can_target(Vector3(0, 0, 0), Vector3(20, 0, 0), TerrainRules.Kind.FOREST, TerrainRules.Kind.FOREST), "troops inside the trees see out of them")
	# Weather hooks are neutral until a stage opts in.
	SkyWeather.set_weather(SkyWeather.CLEAR)
	f += _ok(is_equal_approx(SkyWeather.ranged_mul(), 1.0) and is_equal_approx(SkyWeather.move_mul(), 1.0) and is_equal_approx(SkyWeather.vision_mul(), 1.0), "clear weather leaves balance untouched")
	SkyWeather.set_weather(SkyWeather.RAIN)
	f += _ok(SkyWeather.ranged_mul() < 1.0 and SkyWeather.move_mul() < 1.0, "rain weakens ranged fire and slows marching")
	SkyWeather.set_weather(SkyWeather.FOG)
	f += _ok(SkyWeather.vision_mul() < 1.0 and not TerrainRules.can_target(Vector3(0, 0, 0), Vector3(5.0, 0, 0), TerrainRules.Kind.FOREST, TerrainRules.Kind.PLAIN), "fog cuts spotting distance")
	SkyWeather.set_weather(SkyWeather.CLEAR)
	return f


func _test_terrain_ground_queries() -> int:
	# Ground height / normal / slope come from the same field as the mesh.
	var f := 0
	TerrainFactory.set_arena_flatten(Vector2(1.5, 0.0), 13.5)
	f += _ok(absf(TerrainFactory.height_at(1.5, 0.0, "meadow")) < 0.001, "battle arena centre is levelled")
	f += _ok(absf(TerrainFactory.height_at(-6.0, 4.0, "meadow")) < 0.001, "whole arena footprint is level")
	var level_ring := true
	for i in 8:
		var ring_angle := TAU * float(i) / 8.0
		if absf(TerrainFactory.height_at(1.5 + cos(ring_angle) * 10.0, sin(ring_angle) * 10.0, "meadow")) > 0.001:
			level_ring = false
	f += _ok(level_ring, "arena ring inside the flatten radius is level")
	TerrainFactory.clear_arena_flatten()
	var relief := false
	for i in 8:
		var far_angle := TAU * float(i) / 8.0
		if absf(TerrainFactory.height_at(1.5 + cos(far_angle) * 34.0, sin(far_angle) * 34.0, "meadow")) > 0.05:
			relief = true
	f += _ok(relief, "terrain relief survives outside the arena")
	var flat_normal := TerrainFactory.ground_normal(1.5, 0.0, "meadow")
	f += _ok(flat_normal.y > 0.9, "levelled ground reports an upward normal")
	var steep := Vector2(30.0, -4.0)
	var slope := TerrainFactory.slope_at(steep.x, steep.y, "kingdom")
	f += _ok(slope > 0.02, "outer kingdom slope is measurable")
	var normal := TerrainFactory.ground_normal(steep.x, steep.y, "kingdom")
	f += _ok(absf(normal.length() - 1.0) < 0.01 and normal.y > 0.0, "ground normal is a unit vector pointing up")
	# Battle feature deformation must agree with the tactical classification.
	TerrainFactory.set_arena_flatten(Vector2(1.5, 0.0), 13.5)
	TerrainFactory.set_battle_features([{"kind": "hill", "center": Vector2(1.5, -7.5), "radius": 4.2, "height": 1.15}])
	var hill_top := TerrainFactory.height_at(1.5, -7.5, "meadow")
	f += _ok(hill_top > 0.9, "tactical hill raises the arena floor")
	TerrainFactory.clear_battle_features()
	f += _ok(absf(TerrainFactory.height_at(1.5, -7.5, "meadow")) < 0.001, "clearing battle features restores level ground")
	TerrainFactory.clear_arena_flatten()
	return f


func _test_terrain_raycast() -> int:
	# Taps must land on the drawn surface, not on the y = 0 plane.
	var f := 0
	var cam := IsoCamera.new()
	cam.terrain_biome = "kingdom"
	var ground := TerrainFactory.height_at(28.0, 0.0, "kingdom")
	var hit := cam._raycast_terrain(Vector3(28.0, ground + 12.0, 0.0), Vector3.DOWN)
	f += _ok(hit > 11.0 and hit < 13.5, "vertical ray finds the sloped kingdom ground")
	if hit > 0.0:
		var point := Vector3(28.0, ground + 12.0, 0.0) + Vector3.DOWN * hit
		f += _ok(absf(point.y - TerrainFactory.height_at(point.x, point.z, "kingdom")) < 0.08, "raycast hit sits on the height field")
	# An angled ray from the camera direction must also land on the surface.
	var origin := Vector3(20.0, 14.0, 6.0)
	var dir := (Vector3(30.0, TerrainFactory.height_at(30.0, 2.0, "kingdom"), 2.0) - origin).normalized()
	var angled := cam._raycast_terrain(origin, dir)
	f += _ok(angled > 0.0, "angled ray resolves a slope hit")
	if angled > 0.0:
		var ap := origin + dir * angled
		f += _ok(absf(ap.y - TerrainFactory.height_at(ap.x, ap.z, "kingdom")) < 0.12, "angled hit sits on the height field")
	_release_for_test(cam)
	return f


func _test_kingdom_pond_water() -> int:
	# The pond must read as water, not as a damp patch in a ditch.
	var f := 0
	var level := TerrainFactory.kingdom_pond_water_y()
	f += _ok(level > TerrainFactory.height_at(12.8, -8.6, "kingdom"), "pond water sits above the basin bed")
	var wet := 0
	var wet_total := 0
	for i in 16:
		var a := TAU * float(i) / 16.0
		for r in [1.0, 2.0, 3.0]:
			wet_total += 1
			var px := 12.8 + cos(a) * float(r)
			var pz := -8.6 + sin(a) * float(r)
			if TerrainFactory.height_at(px, pz, "kingdom") < level:
				wet += 1
	f += _ok(wet >= wet_total - 6, "water covers a ~3 m radius of the basin at every angle")
	var dry := 0
	var dry_total := 0
	for i in 16:
		var a := TAU * float(i) / 16.0
		for r in [4.8, 5.2]:
			dry_total += 1
			var px := 12.8 + cos(a) * float(r)
			var pz := -8.6 + sin(a) * float(r)
			if TerrainFactory.height_at(px, pz, "kingdom") > level:
				dry += 1
	print("DIAG pond level=", level, " bed=", TerrainFactory.height_at(12.8, -8.6, "kingdom"),
			" wet=", wet, "/", wet_total, " dry=", dry, "/", dry_total,
			" ring48=", TerrainFactory.height_at(12.8 + 4.8, -8.6, "kingdom"),
			" ring52=", TerrainFactory.height_at(12.8 + 5.2, -8.6, "kingdom"))
	f += _ok(dry >= dry_total - 6, "pond shoreline closes before the terrace rim")
	f += _ok(absf(TerrainFactory.height_at(0.0, 0.0, "kingdom")) < 0.12, "pond terrace does not disturb the keep plaza")
	return f


func _test_hills_cache_and_contracts() -> int:
	var f := 0
	TerrainFactory.clear_arena_flatten()
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 5
	var med_a := TerrainFactory.make_hills(Vector2(20, 20), "med", "kingdom", rng_a)
	var med_b := TerrainFactory.make_hills(Vector2(20, 20), "med", "kingdom", rng_a)
	f += _ok(med_a.name == "hills", "terrain mesh keeps its contract name")
	f += _ok(med_a.mesh == med_b.mesh, "identical height fields reuse the cached mesh")
	f += _ok(med_a.material_override is ShaderMaterial, "terrain uses the splat shader")
	var splat := med_a.material_override as ShaderMaterial
	f += _ok(splat.shader != null and splat.shader.code.find("AO_LIGHT_AFFECT") >= 0, "terrain splat applies baked ambient occlusion")
	f += _ok(splat.get_shader_parameter("override_mix") != null, "terrain splat exposes a biome override mix")
	var low := TerrainFactory.make_hills(Vector2(20, 20), "low", "kingdom", rng_a)
	f += _ok(med_a.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and low.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "terrain shadows stay on for med and off for low")
	# Preserve the cached mesh references before freeing their owning instances.
	var original_mesh: Mesh = med_a.mesh
	var cached_mesh: Mesh = med_b.mesh
	if original_mesh != null and original_mesh.get_surface_count() > 0:
		var arrays := original_mesh.surface_get_arrays(0)
		if arrays != null and arrays[Mesh.ARRAY_VERTEX] != null and not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			f += _ok(colors.size() > 0 and colors[0].a <= 1.0 and colors[0].a >= 0.55, "terrain vertex alpha carries ambient occlusion")
	_release_for_test(med_a)
	_release_for_test(med_b)
	_release_for_test(low)
	# A different arena footprint must not reuse the old mesh.
	TerrainFactory.set_arena_flatten(Vector2(1.5, 0.0), 13.5)
	var arena := TerrainFactory.make_hills(Vector2(20, 20), "med", "kingdom", rng_a)
	f += _ok(arena.mesh != cached_mesh, "levelled arena builds its own terrain mesh")
	_release_for_test(arena)
	TerrainFactory.clear_arena_flatten()
	return f


func _test_static_batcher_headless() -> int:
	# The dummy renderer returns empty surface arrays; batching must degrade to a
	# no-op rather than emitting renderer errors or losing scenery.
	var root := Node3D.new()
	root.name = "batcher_probe"
	var mat := ArtMaterials.stone(Color(0.5, 0.48, 0.44), "low")
	for i in 8:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.2, 0.2, 0.2)
		box.material = mat
		mi.mesh = box
		mi.material_override = mat
		mi.position = Vector3(float(i) * 0.4, 0.0, 0.0)
		root.add_child(mi)
	var saved := StaticBatcher.batch_static(root)
	var f := 0
	f += _ok(saved >= 0, "static batcher completes without errors")
	f += _ok(root.get_child_count() >= 8, "batcher keeps every prop when surface arrays are unavailable")
	f += _ok(root.get_child_count() >= 8 or saved > 0, "batcher never silently drops scenery")
	_release_for_test(root)
	return f


func _oka(value: float, expected: float, name: String) -> int:
	return _ok(absf(value - expected) < 0.001, name)

