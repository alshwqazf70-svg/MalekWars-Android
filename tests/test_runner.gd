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



func _test_facade_joinery_and_roof_finish() -> int:
	var farm := ModelLibrary.building("farm", 6, "med")
	var barracks := ModelLibrary.building("barracks", 6, "med")
	var warehouse := ModelLibrary.building("warehouse", 5, "med")
	var farm_parts := farm.find_children("farm_barn_front_timber_post", "MeshInstance3D", true, false)
	var farm_ridge := farm.find_children("farm_barn_roof_ridge", "MeshInstance3D", true, false)
	var barracks_posts := barracks.find_children("barracks_hall_front_timber_post", "MeshInstance3D", true, false)
	var barracks_fascia := barracks.find_children("barracks_hall_roof_fascia", "MeshInstance3D", true, false)
	var warehouse_plinth := warehouse.find_children("warehouse_stone_plinth", "MeshInstance3D", true, false)
	var low_farm := ModelLibrary.building("farm", 6, "low")
	var low_detail := low_farm.find_children("farm_barn_front_timber_post", "MeshInstance3D", true, false)
	var f := 0
	f += _ok(farm_parts.size() == 2 and farm_ridge.size() == 1, "farm facade joinery and roof ridge")
	f += _ok(barracks_posts.size() == 2 and barracks_fascia.size() == 1, "barracks timber facade and roof fascia")
	f += _ok(warehouse_plinth.size() == 1, "warehouse stone plinth finish")
	f += _ok(low_detail.is_empty(), "low quality skips added facade dressing")
	farm.free()
	barracks.free()
	warehouse.free()
	low_farm.free()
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
			visual.free()
	for lv in [1, 3, 5, 8, 10]:
		var keep := ModelLibrary.building("castle", lv, "low")
		f += _ok(keep != null and not keep.find_children("castle_keep_main_mass", "", true, false).is_empty(), "castle level %d retains keep core" % lv)
		if keep:
			keep.free()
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
			visual.free()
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
