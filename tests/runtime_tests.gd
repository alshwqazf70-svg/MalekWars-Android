extends Node

var failures := 0


func _release_test_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	# Nodes that participated in a rendered scene must leave the tree through
	# deferred deletion so GLES3 can retire their mesh/material dependencies.
	# Detached test fixtures have never acquired renderer RIDs and can be freed
	# immediately to keep the regression matrix's memory footprint bounded.
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.call("free")


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("TEST FAILED: " + label)


func _count_child_name_prefix(root: Node, prefix: String, excluded_prefix := "") -> int:
	if root == null:
		return 0
	var count := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var node_name := str(node.name)
		if node_name.begins_with(prefix) and (excluded_prefix == "" or not node_name.begins_with(excluded_prefix)):
			count += 1
		for child in node.get_children():
			stack.append(child)
	return count


func _scan_kingdom_art(root: Node) -> Dictionary:
	var art := {
		"hills": false,
		"kingdom_pond": false,
		"kingdom_river": false,
		"kingdom_riverbank_stones": 0,
		"kingdom_river_reeds": 0,
		"kingdom_river_foam": 0,
		"kingdom_river_pebbles": 0,
		"kingdom_fallen_logs": 0,
		"kingdom_fern_clumps": 0,
		"plaza_stone": false,
		"well": 0,
		"cart": 0,
		"market_stall": 0,
		"barrel": 0,
		"crate": 0,
		"building_roads": 0,
		"gate_watchtowers": 0,
		"gate_guards": 0,
		"castle_corner_roofs": 0,
		"castle_arrow_slits": 0,
		"castle_tower_bands": 0,
		"kingdom_rock_outcrops": 0,
		"kingdom_scree_fans": 0,
		"kingdom_ridge_spurs": 0,
		"kingdom_ridge_trees": 0,
		"kingdom_far_peaks": 0,
		"distant_shrub_multimesh": false,
		"kingdom_path_cobbles": 0,
		"village_timber_posts": 0,
		"gate_torches": 0,
		"village_houses": 0,
		"village_fences": 0,
		"village_gardens": 0,
		"orchard_trees": 0,
		"flower_beds": 0,
		"frontier_camp_firepit": 0,
		"frontier_supply_wood": 0,
		"frontier_supply_food": 0,
		"frontier_field_tent": 0,
		"giant_road": false,
	}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var node_name := str(node.name)
		if node_name == "kingdom_river":
			art["kingdom_river"] = true
		if node_name.begins_with("kingdom_riverbank_stone"):
			art["kingdom_riverbank_stones"] = int(art["kingdom_riverbank_stones"]) + 1
		if node_name.begins_with("kingdom_river_reeds"):
			art["kingdom_river_reeds"] = int(art["kingdom_river_reeds"]) + 1
		if node_name.begins_with("kingdom_river_foam"):
			art["kingdom_river_foam"] = int(art["kingdom_river_foam"]) + 1
		if node_name.begins_with("kingdom_river_pebble"):
			art["kingdom_river_pebbles"] = int(art["kingdom_river_pebbles"]) + 1
		if node_name.begins_with("kingdom_fallen_log"):
			art["kingdom_fallen_logs"] = int(art["kingdom_fallen_logs"]) + 1
		if node_name.begins_with("kingdom_fern_clump"):
			art["kingdom_fern_clumps"] = int(art["kingdom_fern_clumps"]) + 1
		if node_name.begins_with("kingdom_scree_fan_"):
			art["kingdom_scree_fans"] = int(art["kingdom_scree_fans"]) + 1
		if node_name.begins_with("kingdom_ridge_spur"):
			art["kingdom_ridge_spurs"] = int(art["kingdom_ridge_spurs"]) + 1
		if node_name.begins_with("kingdom_ridge_tree"):
			art["kingdom_ridge_trees"] = int(art["kingdom_ridge_trees"]) + 1
		if node_name.begins_with("kingdom_far_peak_") and node_name != "kingdom_far_peak_rock":
			art["kingdom_far_peaks"] = int(art["kingdom_far_peaks"]) + 1
		if node_name.begins_with("castle_tower_roof_") and not node_name.begins_with("castle_tower_roof_tile_course"):
			art["castle_corner_roofs"] = int(art["castle_corner_roofs"]) + 1
		if node_name.begins_with("castle_arrow_slit"):
			art["castle_arrow_slits"] = int(art["castle_arrow_slits"]) + 1
		if node_name.begins_with("castle_tower_stone_band"):
			art["castle_tower_bands"] = int(art["castle_tower_bands"]) + 1
		if node_name.begins_with("kingdom_rock_outcrop_"):
			art["kingdom_rock_outcrops"] = int(art["kingdom_rock_outcrops"]) + 1
		if node_name.begins_with("kingdom_path_cobble"):
			art["kingdom_path_cobbles"] = int(art["kingdom_path_cobbles"]) + 1
		if node_name.begins_with("village_timber_post"):
			art["village_timber_posts"] = int(art["village_timber_posts"]) + 1
		if node_name.begins_with("KingdomGateTorch"):
			art["gate_torches"] = int(art["gate_torches"]) + 1
		if node_name.begins_with("village_house_"):
			art["village_houses"] = int(art["village_houses"]) + 1
		if node_name.begins_with("village_fence"):
			art["village_fences"] = int(art["village_fences"]) + 1
		if node_name == "village_garden":
			art["village_gardens"] = int(art["village_gardens"]) + 1
		if node_name == "kingdom_orchard_tree":
			art["orchard_trees"] = int(art["orchard_trees"]) + 1
		if node_name.begins_with("village_flower_bed"):
			art["flower_beds"] = int(art["flower_beds"]) + 1
		if node_name == "frontier_camp_firepit":
			art["frontier_camp_firepit"] = int(art["frontier_camp_firepit"]) + 1
		if node_name == "frontier_supply_wood":
			art["frontier_supply_wood"] = int(art["frontier_supply_wood"]) + 1
		if node_name == "frontier_supply_food":
			art["frontier_supply_food"] = int(art["frontier_supply_food"]) + 1
		if node_name == "frontier_field_tent":
			art["frontier_field_tent"] = int(art["frontier_field_tent"]) + 1
		if node_name.begins_with("GateWatchtower"):
			art["gate_watchtowers"] = int(art["gate_watchtowers"]) + 1
		elif node_name.begins_with("KingdomGateGuard"):
			art["gate_guards"] = int(art["gate_guards"]) + 1
		if node_name == "distant_shrub_multimesh":
			art["distant_shrub_multimesh"] = true
		if node_name == "hills":
			art["hills"] = true
		elif node_name == "kingdom_pond":
			art["kingdom_pond"] = true
		elif node_name in ["well", "starter_well"]:
			art["well"] = int(art["well"]) + 1
		elif node_name in ["cart", "starter_cart"]:
			art["cart"] = int(art["cart"]) + 1
		elif node_name == "market_stall":
			art["market_stall"] = int(art["market_stall"]) + 1
		elif node_name == "barrel":
			art["barrel"] = int(art["barrel"]) + 1
		elif node_name == "crate":
			art["crate"] = int(art["crate"]) + 1
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if node_name.begins_with("KingdomRoad_") and mesh_instance.mesh is ArrayMesh:
				art["building_roads"] = int(art["building_roads"]) + 1
			if node_name == "plaza" or node_name == "plaza_inner":
				var mat := mesh_instance.material_override
				if mat is StandardMaterial3D:
					var tex := (mat as StandardMaterial3D).albedo_texture
					if tex != null and str(tex.resource_path).ends_with("stone_wall.jpg"):
						art["plaza_stone"] = true
			if mesh_instance.mesh is PlaneMesh:
				var plane := mesh_instance.mesh as PlaneMesh
				if plane.size.y >= 50.0 and plane.size.x >= 4.0 and mesh_instance.position.y > -0.1:
					art["giant_road"] = true
				if plane.size.x <= 1.3 and plane.size.y >= 4.0:
					art["building_roads"] = int(art["building_roads"]) + 1
		for child in node.get_children():
			stack.append(child)
	return art


func _run() -> void:
	App.setup()
	GameState.reset_new_game()
	var save_probe_path := "user://malekwars_save_validation_probe.tmp"
	var save_probe := FileAccess.open(save_probe_path, FileAccess.WRITE)
	if save_probe:
		save_probe.store_string(JSON.stringify({"probe": true}))
		save_probe.close()
	_check(SaveSystem._is_valid_save_file(save_probe_path), "SaveSystem accepts a complete JSON dictionary")
	var invalid_save_probe := FileAccess.open(save_probe_path, FileAccess.WRITE)
	if invalid_save_probe:
		invalid_save_probe.store_string("{invalid")
		invalid_save_probe.close()
	_check(not SaveSystem._is_valid_save_file(save_probe_path), "SaveSystem rejects malformed JSON before backup or restore")
	if FileAccess.file_exists(save_probe_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_probe_path))
	_check(Fonts.regular != null and Fonts.bold != null and Fonts.title != null, "Arabic fonts load")
	_check(Loc.lang == "ar" and Loc.is_rtl(), "Arabic-only RTL locale")
	_check(Loc.t("app_title") == "مالك وورز", "Arabic title string")
	_check(Loc.t("losses") == "خسائر" and Loc.t("no_losses") == "لا خسائر", "Battle loss strings")
	_check(CombatMath.scale_losses(20, 10, 5) == 10, "Losses scale from spawned deaths")
	_check(is_equal_approx(CombatMath.positional_mul(Vector3(0, 0, 1), Vector3(0, 0, -1)), 1.25), "Rear attacks reward successful flanking")
	_check(is_equal_approx(CombatMath.positional_mul(Vector3(0, 0, 1), Vector3(1, 0, 0)), 1.10), "Side attacks gain a smaller positional advantage")
	_check(is_equal_approx(CombatMath.positional_mul(Vector3(0, 0, 1), Vector3(0, 0, 1)), 1.0), "Front attacks do not receive a flanking bonus")
	var formation_probe := BattleController.new()
	var cavalry_left := formation_probe._formation_position("cavalry", 0, Vector3(-8, 0, 0), 0, "knight")
	var cavalry_right := formation_probe._formation_position("cavalry", 0, Vector3(-8, 0, 0), 1, "knight")
	var archer_rear := formation_probe._formation_position("archer", 0, Vector3(-8, 0, 0), 0, "archer")
	var infantry_front := formation_probe._formation_position("infantry", 0, Vector3(-8, 0, 0), 0, "swordsman")
	_check(cavalry_left.z < -4.0 and cavalry_right.z > 4.0, "Cavalry deploys on separated battlefield wings")
	_check(archer_rear.x < infantry_front.x, "Archers deploy behind the infantry front")
	_release_test_node(formation_probe)
	var morale_probe := UnitActor.new()
	morale_probe.morale = 50.0
	_check(morale_probe.morale_multiplier() < 1.0 and morale_probe.morale_multiplier() > 0.72, "Battle morale affects combat output without disabling unit control")
	_release_test_node(morale_probe)
	var motion_probe := UnitActor.new()
	add_child(motion_probe)
	motion_probe.move_speed = 4.0
	var motion_first := motion_probe.move_towards_point(Vector3(50.0, 0.0, 0.0), 0.1)
	_check(motion_first and motion_probe.global_position.x > 0.0 and motion_probe.global_position.x < 0.4, "Unit movement accelerates instead of instantly reaching full speed")
	_check(motion_probe.move_velocity.length() < motion_probe.move_speed, "Unit acceleration respects its speed cap")
	for motion_step in 30:
		motion_probe.move_towards_point(Vector3(50.0, 0.0, 0.0), 0.05)
	var cruise_speed := motion_probe.move_velocity.length()
	motion_probe.move_towards_point(motion_probe.global_position, 0.1)
	_check(motion_probe.move_velocity.length() < cruise_speed, "Unit movement brakes smoothly when reaching its destination")
	motion_probe.move_speed = 5.0
	motion_probe.move_velocity = Vector3(2.0, 0.0, 0.0)
	_check(motion_probe._locomotion_clip() == "walk", "Fast cavalry keeps its walk gait while accelerating")
	motion_probe.move_velocity = Vector3(4.0, 0.0, 0.0)
	_check(motion_probe._locomotion_clip() == "run", "Fast cavalry switches to its run gait at cruising speed")
	motion_probe.move_velocity = Vector3(3.0, 0.0, 0.0)
	_check(motion_probe._locomotion_clip() == "run", "Run gait resists small speed fluctuations")
	motion_probe.move_velocity = Vector3(2.5, 0.0, 0.0)
	_check(motion_probe._locomotion_clip() == "walk", "Run gait returns to walking after sustained deceleration")
	var separation_ally := UnitActor.new()
	add_child(separation_ally)
	separation_ally.global_position = Vector3(0.45, 0.0, 0.0)
	motion_probe.global_position = Vector3.ZERO
	var separation_brain := UnitBrain.new(motion_probe, [motion_probe, separation_ally], [], null)
	var separation_push := separation_brain._separation_vector()
	_check(separation_push.x < -0.5 and separation_push.length() <= 1.001, "Nearby allies receive a bounded, stable separation steering vector")
	separation_ally.queue_free()
	_release_test_node(motion_probe)
	_check(FileAccess.file_exists("res://assets/models/kenney/wall.glb"), "Kenney wall GLB")
	_check(FileAccess.file_exists("res://assets/models/malek/swordsman.glb"), "Malek swordsman GLB")
	var farm_tex := ModelLibrary.building("farm", 1, "med")
	var farm_textured := 0
	if farm_tex:
		for farm_part in farm_tex.find_children("*", "MeshInstance3D", true, false):
			var farm_mi := farm_part as MeshInstance3D
			if farm_mi == null:
				continue
			var farm_mat := farm_mi.material_override as StandardMaterial3D
			if farm_mat != null and farm_mat.albedo_texture != null:
				farm_textured += 1
		_release_test_node(farm_tex)
	_check(farm_textured >= 2, "Farm barn uses authored wood or roof textures")
	var sword_unit := MeshFactory.make_unit("swordsman", 0, false)
	_check(sword_unit != null and sword_unit.find_child("blob_shadow", true, false) != null, "Soldiers cast a ground shadow")
	if sword_unit:
		_release_test_node(sword_unit)
	_check(FileAccess.file_exists("res://assets/models/malek/hero_malik.glb"), "Malek hero GLB")
	_check(ModelLibrary.has_kenney("gate") and ModelLibrary.has_unit("swordsman"), "ModelLibrary sees GLBs")
	_check(ModelLibrary.has_unit("wolf") and ModelLibrary.has_unit("dragon"), "Monster GLBs present")
	# Shared infantry skeleton and dedicated articulation for all eight spider legs.
	var base_infantry := ModelLibrary.instance_unit("swordsman")
	var mage_infantry := ModelLibrary.instance_unit("mage")
	var bandit_infantry := ModelLibrary.instance_unit("bandit")
	var base_skel := ModelLibrary.find_skel(base_infantry) if base_infantry else null
	var mage_skel := ModelLibrary.find_skel(mage_infantry) if mage_infantry else null
	var bandit_skel := ModelLibrary.find_skel(bandit_infantry) if bandit_infantry else null
	_check(base_skel != null and mage_skel != null and bandit_skel != null, "Shared infantry rigs import for swordsman, mage and bandit")
	if base_skel and mage_skel and bandit_skel:
		_check(base_skel.get_bone_count() == mage_skel.get_bone_count() and base_skel.get_bone_count() == bandit_skel.get_bone_count(), "Mage and bandit retain the infantry skeleton")
	for infantry_node in [base_infantry, mage_infantry, bandit_infantry]:
		if infantry_node:
			infantry_node.queue_free()
	var spider_probe := ModelLibrary.instance_unit("spider")
	var spider_skel := ModelLibrary.find_skel(spider_probe) if spider_probe else null
	var spider_leg_bones := ["leg_l", "leg_r", "arm_l", "arm_r", "leg_back_l", "leg_back_r", "leg_front_l", "leg_front_r"]
	var spider_has_eight_legs := spider_skel != null
	if spider_skel:
		for leg_bone in spider_leg_bones:
			spider_has_eight_legs = spider_has_eight_legs and spider_skel.find_bone(leg_bone) >= 0
	_check(spider_has_eight_legs, "Spider has eight named, independently rigged leg joints")
	if spider_probe:
		spider_probe.queue_free()
	# Visual regression smoke tests: ensure authored skinned GLBs and the building catalog instantiate.
	for visual in ["swordsman", "spearman", "archer", "shield", "mage", "hero_malik", "hero_layla", "hero_faris", "hero_zahra", "hero_wardun", "hero_rami", "crossbow"]:
		var visual_node := MeshFactory.make_unit(visual, 0, visual.begins_with("hero"))
		_check(visual_node != null and visual_node.get_child_count() > 0, "Visual rig builds: " + visual)
		var ap := ModelLibrary.find_anim(visual_node)
		_check(ap != null, "Animation player: " + visual)
		if ap:
			_check(ModelLibrary.idle_animation_name(ap) != "", "Animation idle: " + visual)
		var skel := ModelLibrary.find_skel(visual_node)
		_check(skel != null, "Skinned Skeleton3D: " + visual)
		if skel:
			_check(skel.get_bone_count() >= 6, "Bone count: " + visual)
		visual_node.queue_free()
	# UI regression checks: Arabic labels stay on one horizontal line and settings routes exist.
	var ui_source := FileAccess.get_file_as_string("res://scripts/ui/UIKit.gd")
	var settings_source := FileAccess.get_file_as_string("res://scripts/ui/SettingsScreen.gd")
	var app_source := FileAccess.get_file_as_string("res://scripts/autoload/App.gd")
	_check(ui_source.find("TextServer.AUTOWRAP_OFF") >= 0, "UI buttons disable vertical word wrapping")
	_check(ui_source.find("LAYOUT_DIRECTION_RTL") >= 0, "Arabic UI uses right-to-left layout")
	_check(settings_source.find("_toggle_sfx") >= 0 and settings_source.find("mus" + "ic") < 0, "settings expose effects controls without a background audio setting")
	var audio_source := FileAccess.get_file_as_string("res://scripts/autoload/AudioManager.gd")
	_check(audio_source.find("mus" + "ic") < 0 and audio_source.find("_dr" + "one") < 0, "audio manager has no background audio player")
	AudioManager.play_click()
	_check(AudioManager.sfx.playing, "sound effects still play")
	_check(settings_source.find("SaveSystem.save_game()") >= 0, "settings save action persists preferences")
	_check(app_source.find("func go_settings()") >= 0 and app_source.find("func go_settings_back()") >= 0, "settings navigation has forward and return routes")
	_check(ResourceLoader.exists("res://scenes/settings.tscn"), "settings scene is registered and loadable")
	# Every runtime visual must come from its matching authored Malek GLB.
	# This catches CI-only asset overrides that make the shipped game differ from the gallery.
	for runtime_visual_id in ModelLibrary.UNIT_FILE.keys():
		var runtime_visual := MeshFactory.make_unit(str(runtime_visual_id), 0, str(runtime_visual_id).begins_with("hero"))
		_check(runtime_visual != null and str(runtime_visual.get_meta("malek_source", "")) == "glb", "Runtime uses authored Malek GLB: " + str(runtime_visual_id))
		if runtime_visual:
			runtime_visual.queue_free()
	# Exercise the imported GLB catalog in Godot itself, not only the procedural preview rigs.
	for visual_id in ModelLibrary.UNIT_FILE.keys():
		var imported_unit := ModelLibrary.instance_unit(str(visual_id))
		var imported_meshes := 0
		if imported_unit:
			for child in [imported_unit]:
				var unit_stack: Array[Node] = [child]
				while not unit_stack.is_empty():
					var unit_part: Node = unit_stack.pop_back()
					if unit_part is MeshInstance3D and (unit_part as MeshInstance3D).mesh != null:
						imported_meshes += 1
					for nested in unit_part.get_children():
						unit_stack.append(nested)
		_check(imported_unit != null and imported_meshes > 0, "Imported GLB renders in Godot: " + str(visual_id))
		if imported_unit:
			var imported_anim := ModelLibrary.find_anim(imported_unit)
			_check(imported_anim != null and ModelLibrary.idle_animation_name(imported_anim) != "", "Imported GLB idle animation: " + str(visual_id))
			var surface_materials_valid := true
			var material_stack: Array[Node] = [imported_unit]
			while not material_stack.is_empty():
				var material_node: Node = material_stack.pop_back()
				if material_node is MeshInstance3D:
					var material_mesh := (material_node as MeshInstance3D).mesh
					if material_mesh != null:
						for surface_index in range(material_mesh.get_surface_count()):
							if material_mesh.surface_get_material(surface_index) == null or (material_node as MeshInstance3D).get_active_material(surface_index) == null:
								surface_materials_valid = false
				for nested_material_node in material_node.get_children():
					material_stack.append(nested_material_node)
			_check(surface_materials_valid, "Imported GLB has valid base and active material on every surface: " + str(visual_id))
			_release_test_node(imported_unit)
	# Flush deferred deletion and renderer dependencies before proceeding to the
	# next large fixture batch; no rendered test node is synchronously destroyed.
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	# Building regression matrix: every level tier and both density modes must produce visible geometry.
	for building_id in ["castle", "barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "academy", "hospital", "workshop", "hero_hall", "training_grounds", "walls", "watchtower", "alliance"]:
		for building_level in [1, 4, 7]:
			for quality_mode in ["low", "high"]:
				var model := ModelLibrary.building(building_id, building_level, quality_mode)
				var visible_meshes := 0
				if model:
					var building_stack: Array[Node] = [model]
					while not building_stack.is_empty():
						var building_part: Node = building_stack.pop_back()
						if building_part is MeshInstance3D and (building_part as MeshInstance3D).mesh != null:
							visible_meshes += 1
						for nested in building_part.get_children():
							building_stack.append(nested)
				_check(model != null and visible_meshes > 0, "Building geometry: %s L%d %s" % [building_id, building_level, quality_mode])
				if model and building_level == 4 and quality_mode == "high" and building_id in ["barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "academy", "hospital", "workshop", "hero_hall", "watchtower"]:
					_check(model.find_child("building_tier2_stone_quoin", true, false) != null, "Tier 2 gains visible stone cornerwork: " + building_id)
				if model and building_level == 7 and quality_mode == "high" and building_id in ["barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "academy", "hospital", "workshop", "hero_hall", "watchtower"]:
					_check(model.find_child("building_tier3_roof_finial", true, false) != null, "Tier 3 gains roofline finials: " + building_id)
				if model and building_level == 10 and quality_mode == "high" and building_id in ["barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "academy", "hospital", "workshop", "hero_hall", "watchtower"]:
					_check(model.find_child("building_tier4_heraldic_shield", true, false) != null, "Tier 4 gains heraldic identity: " + building_id)
					_check(model.find_child("building_tier7_upgrade_banner", true, false) != null, "Tier 7 gains upgrade banners: " + building_id)
				if model and building_level == 1 and quality_mode == "high" and building_id not in ["walls", "training_grounds", "castle"]:
					_check(model.find_child("building_foundation_course", true, false) != null, "Building has a raised stone foundation: " + building_id)
				if model and building_level == 1 and quality_mode == "high" and building_id in ["farm", "lumber", "warehouse", "workshop"]:
					_check(model.find_child("building_timber_brace", true, false) != null, "Timber building has diagonal structural braces: " + building_id)
				if model and building_level == 1 and quality_mode == "high":
					var signature_names := {
						"barracks": "barracks_weapon_rack", "farm": "farm_irrigation_channel",
						"lumber": "lumber_sawhorse_beam", "quarry": "quarry_cut_stone_block",
						"iron_mine": "mine_rail", "gold_mine": "mine_track_sleeper",
						"warehouse": "warehouse_loading_ramp", "academy": "academy_brass_telescope",
						"hospital": "hospital_entry_canopy", "workshop": "workshop_workbench",
						"hero_hall": "hero_hall_hero_pedestal"
					}
					if signature_names.has(building_id):
						_check(model.find_child(str(signature_names[building_id]), true, false) != null, "Distinct building identity: " + building_id)
				if model:
					_release_test_node(model)
	# New military/civic identity pass must be present in actual generated building trees.
	var barracks_art := ModelLibrary.building("barracks", 1, "high")
	_check(barracks_art.find_child("barracks_regiment_shield", true, false) != null and barracks_art.find_child("barracks_crossed_sword", true, false) != null, "Barracks displays regiment shields and crossed weapons")
	var hero_hall_art := ModelLibrary.building("hero_hall", 1, "high")
	_check(hero_hall_art.find_child("hero_hall_royal_crest", true, false) != null and hero_hall_art.find_child("hero_hall_royal_standard", true, false) != null, "Hero hall displays royal crest and standards")
	var academy_art := ModelLibrary.building("academy", 1, "high")
	_check(academy_art.find_child("academy_roof_orbital_ring", true, false) != null, "Academy observatory has roof orbital rings")
	var warehouse_art := ModelLibrary.building("warehouse", 1, "high")
	_check(warehouse_art.find_child("warehouse_hoist_beam", true, false) != null, "Warehouse has a visible loading hoist")
	for art_node in [barracks_art, hero_hall_art, academy_art, warehouse_art]:
		if art_node:
			_release_test_node(art_node)

	# Imported GLBs are merged into a skinned mesh; semantic part names are
	# validated from the authored GLB extras by tools/check_assets.py. Runtime
	# integration verifies that every unique hero scene imports with real geometry.
	for hero_id in ["hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami"]:
		var hero_model := ModelLibrary.instance_unit(hero_id)
		var hero_mesh_count := 0
		if hero_model:
			var hero_stack: Array[Node] = [hero_model]
			while not hero_stack.is_empty():
				var hero_part: Node = hero_stack.pop_back()
				if hero_part is MeshInstance3D and (hero_part as MeshInstance3D).mesh != null:
					hero_mesh_count += 1
				for hero_child in hero_part.get_children():
					hero_stack.append(hero_child)
		_check(hero_model != null and hero_mesh_count > 0, "Unique hero GLB imports with skinned geometry: " + hero_id)
		if hero_model:
			_release_test_node(hero_model)

	var castle_l1 := ModelLibrary.building("castle", 1, "med")
	var castle_l7 := ModelLibrary.building("castle", 7, "med")
	var castle_l1_meshes := 0
	var castle_l7_meshes := 0
	if castle_l1:
		var castle_stack: Array[Node] = [castle_l1]
		while not castle_stack.is_empty():
			var castle_part: Node = castle_stack.pop_back()
			if castle_part is MeshInstance3D and (castle_part as MeshInstance3D).mesh != null:
				castle_l1_meshes += 1
			for nested in castle_part.get_children():
				castle_stack.append(nested)
		_release_test_node(castle_l1)
	if castle_l7:
		var castle_stack_hi: Array[Node] = [castle_l7]
		while not castle_stack_hi.is_empty():
			var castle_part_hi: Node = castle_stack_hi.pop_back()
			if castle_part_hi is MeshInstance3D and (castle_part_hi as MeshInstance3D).mesh != null:
				castle_l7_meshes += 1
			for nested in castle_part_hi.get_children():
				castle_stack_hi.append(nested)
		_release_test_node(castle_l7)
	_check(castle_l7_meshes > castle_l1_meshes, "Castle L7 silhouette is denser than L1")
	var castle_detail := ModelLibrary.building("castle", 4, "high")
	_check(castle_detail.find_child("castle_wall_quoin", true, false) != null, "Castle curtain walls have raised masonry quoins")
	_check(castle_detail.find_child("castle_wall_buttress", true, false) != null, "Castle curtain walls have projecting buttresses")
	_check(castle_detail.find_child("castle_wall_arrow_slit", true, false) != null, "Castle curtain walls have defensive arrow slits on both faces")
	_check(castle_detail.find_child("castle_wall_fighting_walk", true, false) != null and castle_detail.find_child("castle_wall_walk_bracket", true, false) != null, "Castle curtain walls have supported inner fighting walks")
	_check(castle_detail.find_child("castle_gate_arch_stone", true, false) != null and castle_detail.find_child("castle_gate_keystone", true, false) != null, "Castle gate has a carved stone arch and keystone")
	_check(castle_detail.find_child("castle_tower_parapet", true, false) != null and castle_detail.find_child("castle_tower_merlon_cap", true, false) != null, "Castle towers have finished parapets and merlon caps")
	_check(castle_detail.find_child("castle_keep_quoin", true, false) != null and castle_detail.find_child("castle_keep_roof_seam", true, false) != null, "Keep facade and roof have fine architectural trim")
	_check(castle_detail.find_child("castle_keep_mortar_joint", true, false) != null, "Keep facade is divided into ashlar masonry blocks")
	_check(castle_detail.find_child("castle_keep_roof_tile", true, false) != null, "Keep roof has overlapping clay tile courses")
	_check(castle_detail.find_child("castle_gate_oak_plank", true, false) != null and castle_detail.find_child("castle_gate_forged_strap", true, false) != null, "Castle gate has oak planks and forged iron straps")
	_check(castle_detail.find_child("castle_tower_roof_tile_course", true, false) != null, "Tower roofs have layered tile courses")
	_check(castle_detail.find_child("castle_wall_merlon", true, false) != null, "Castle curtain walls have a crenellated parapet")
	_check(castle_detail.find_child("castle_gatehouse_walk", true, false) != null and castle_detail.find_child("castle_gate_banner", true, false) != null, "Gatehouse has a fighting walk and banner")
	_check(castle_detail.find_child("castle_courtyard", true, false) != null and castle_detail.find_child("castle_keep_chimney", true, false) != null, "Developed castle has a courtyard and keep chimney")
	_check(castle_detail.find_child("castle_earth_apron", true, false) != null and castle_detail.find_child("castle_gate_ramp", true, false) != null, "Castle sits on earthworks and a gate ramp into the hillside")
	_check(castle_detail.find_child("castle_gate_chain", true, false) != null and castle_detail.find_child("castle_inner_path", true, false) != null, "Castle gate has hanging chains and an inner processional path")
	_check(castle_detail.find_child("castle_tower_plinth", true, false) != null, "Corner towers rest on stone plinths")
	_check(castle_detail.find_child("castle_tower_merlon", true, false) != null, "Corner towers keep named merlons")
	_release_test_node(castle_detail)
	# True level-by-level progression checks: these verify architectural stages,
	# not only a larger node count or a cosmetic material swap.
	var castle_l1_stage := ModelLibrary.building("castle", 1, "high")
	var castle_l3_stage := ModelLibrary.building("castle", 3, "high")
	var castle_l4_stage := ModelLibrary.building("castle", 4, "high")
	var castle_l6_stage := ModelLibrary.building("castle", 6, "high")
	var castle_l7_stage := ModelLibrary.building("castle", 7, "high")
	var castle_l9_stage := ModelLibrary.building("castle", 9, "high")
	_check(castle_l1_stage.find_child("castle_keep_upper_storey", true, false) == null and _count_child_name_prefix(castle_l1_stage, "castle_tower_roof_", "castle_tower_roof_tile_course") == 2, "Castle L1 remains a compact frontier keep with two front towers")
	_check(_count_child_name_prefix(castle_l3_stage, "castle_tower_roof_", "castle_tower_roof_tile_course") >= 4, "Castle L3 unlocks the rear corner tower stage")
	_check(castle_l4_stage.find_child("castle_keep_upper_storey", true, false) != null, "Castle L4 gains a real upper keep storey")
	_check(_count_child_name_prefix(castle_l6_stage, "castle_tower_roof_", "castle_tower_roof_tile_course") >= 6, "Castle L6 gains additional side bastions")
	_check(castle_l7_stage.find_child("castle_keep_side_annex", true, false) != null, "Castle L7 gains a distinct keep annex")
	_check(castle_l9_stage.find_child("castle_royal_standard", true, false) != null, "Castle L9 gains its royal standard")
	for stage in [castle_l1_stage, castle_l3_stage, castle_l4_stage, castle_l6_stage, castle_l7_stage, castle_l9_stage]:
		if stage:
			_release_test_node(stage)
	var barracks_l1_stage := ModelLibrary.building("barracks", 1, "high")
	var barracks_l3_stage := ModelLibrary.building("barracks", 3, "high")
	var barracks_l5_stage := ModelLibrary.building("barracks", 5, "high")
	var barracks_l7_stage := ModelLibrary.building("barracks", 7, "high")
	var barracks_l9_stage := ModelLibrary.building("barracks", 9, "high")
	var barracks_l10_stage := ModelLibrary.building("barracks", 10, "high")
	_check(barracks_l1_stage.find_child("barracks_training_yard_fence", true, false) == null, "Barracks L1 is a modest field training camp")
	_check(barracks_l3_stage.find_child("barracks_training_yard_fence", true, false) != null, "Barracks L3 opens a fenced drill yard")
	_check(barracks_l5_stage.find_child("barracks_armoury_wing", true, false) != null, "Barracks L5 adds a separate armoury wing")
	_check(barracks_l7_stage.find_child("barracks_watch_post", true, false) != null, "Barracks L7 adds a guard watch post")
	_check(barracks_l9_stage.find_child("barracks_guard", true, false) != null, "Barracks L9 stations visible static guards")
	_check(barracks_l10_stage.find_child("barracks_parade_ground", true, false) != null, "Barracks L10 gains an elite parade ground")
	for stage in [barracks_l1_stage, barracks_l3_stage, barracks_l5_stage, barracks_l7_stage, barracks_l9_stage, barracks_l10_stage]:
		if stage:
			_release_test_node(stage)
	var academy_detail := ModelLibrary.building("academy", 4, "high")
	_check(academy_detail.find_child("building_stone_pilaster", true, false) != null, "Academy has stone pilasters")
	_check(academy_detail.find_child("building_recessed_window", true, false) != null, "Civic buildings have recessed windows and lintels")
	_check(academy_detail.find_child("building_window_mullion", true, false) != null and academy_detail.find_child("building_window_crossbar", true, false) != null, "Civic windows have timber mullions and crossbars")
	_check(academy_detail.find_child("building_entry_step", true, false) != null, "Public buildings have tiered entrance steps")
	_check(academy_detail.find_child("academy_observatory_dome", true, false) != null, "Academy silhouette includes an observatory dome")
	_release_test_node(academy_detail)
	var warehouse_detail := ModelLibrary.building("warehouse", 3, "med")
	_check(warehouse_detail.find_child("warehouse_loading_awning", true, false) != null, "Warehouse has a distinct loading awning")
	_release_test_node(warehouse_detail)
	var lumber_detail := ModelLibrary.building("lumber", 2, "med")
	_check(lumber_detail.find_child("lumber_waterwheel", true, false) != null, "Lumber mill has a waterwheel")
	_release_test_node(lumber_detail)
	var quarry_detail := ModelLibrary.building("quarry", 2, "med")
	_check(quarry_detail.find_child("quarry_derrick", true, false) != null, "Quarry has a lifting derrick")
	_release_test_node(quarry_detail)
	var hospital_detail := ModelLibrary.building("hospital", 2, "med")
	_check(hospital_detail.find_child("hospital_canvas_awning", true, false) != null, "Hospital has a canvas treatment awning")
	_release_test_node(hospital_detail)
	var workshop_detail := ModelLibrary.building("workshop", 2, "med")
	_check(workshop_detail.find_child("building_timber_post", true, false) != null and workshop_detail.find_child("building_timber_crossbeam", true, false) != null, "Workshop architecture has timber framing")
	_check(workshop_detail.find_child("building_oak_door_plank", true, false) != null and workshop_detail.find_child("building_door_iron_strap", true, false) != null, "Workshop doors have individual oak boards and iron straps")
	_release_test_node(workshop_detail)
	var scaffold := MeshFactory.make_scaffold()
	_check(scaffold != null and scaffold.name == "scaffold" and scaffold.get_child_count() >= 8, "Build scaffold is a full timber frame")
	if scaffold:
		_release_test_node(scaffold)
	var builder := MeshFactory.make_builder()
	_check(builder != null and builder.name == "builder", "Builder worker mesh exists")
	_check(ModelLibrary.has_unit("worker"), "Dedicated authored worker GLB is registered")
	if builder:
		_check(str(builder.get_meta("malek_source", "")) == "authored_worker_glb", "Kingdom worker uses the dedicated authored skinned GLB")
		var worker_skeleton := ModelLibrary.find_skel(builder)
		var worker_anim := ModelLibrary.find_anim(builder)
		_check(worker_skeleton != null and worker_skeleton.find_bone("head") >= 0 and worker_skeleton.find_bone("weapon") >= 0 and worker_skeleton.find_bone("forearm_l") >= 0 and worker_skeleton.find_bone("knee_r") >= 0 and worker_skeleton.find_bone("foot_l") >= 0, "Worker keeps articulated arms, legs and mattock attachment in the authored humanoid skeleton")
		_check(worker_anim != null, "Worker keeps its authored idle/work animation player")
		var worker_is_opaque := true
		for worker_node in builder.find_children("*", "MeshInstance3D", true, false):
			var worker_mesh := worker_node as MeshInstance3D
			if worker_mesh == null or worker_mesh.mesh == null:
				continue
			for worker_surface in range(worker_mesh.mesh.get_surface_count()):
				var worker_arrays := worker_mesh.mesh.surface_get_arrays(worker_surface)
				if worker_arrays.size() > Mesh.ARRAY_COLOR and worker_arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
					var worker_colors: PackedColorArray = worker_arrays[Mesh.ARRAY_COLOR]
					for worker_color in worker_colors:
						if worker_color.a < 0.999:
							worker_is_opaque = false
		_check(worker_is_opaque, "Worker GLB neutralizes faction mask alpha and renders fully opaque")
		_release_test_node(builder)
	var faris_visual := MeshFactory.make_unit("hero_faris", 0, true)
	_check(faris_visual != null and str(faris_visual.get_meta("malek_source", "")) == "glb", "Opening cavalry champion resolves to the authored mounted GLB")
	if faris_visual:
		var faris_skeleton := ModelLibrary.find_skel(faris_visual)
		_check(faris_skeleton != null and faris_skeleton.find_bone("horse") >= 0 and faris_skeleton.find_bone("leg_fl") >= 0 and faris_skeleton.find_bone("head") >= 0 and faris_skeleton.find_bone("weapon") >= 0, "Opening cavalry champion keeps the authored horse and rider skeleton")
		var faris_is_opaque := true
		for faris_node in faris_visual.find_children("*", "MeshInstance3D", true, false):
			var faris_mesh := faris_node as MeshInstance3D
			if faris_mesh == null or faris_mesh.mesh == null:
				continue
			for faris_surface in range(faris_mesh.mesh.get_surface_count()):
				var faris_arrays := faris_mesh.mesh.surface_get_arrays(faris_surface)
				if faris_arrays.size() > Mesh.ARRAY_COLOR and faris_arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
					var faris_colors: PackedColorArray = faris_arrays[Mesh.ARRAY_COLOR]
					for faris_color in faris_colors:
						if faris_color.a < 0.999:
							faris_is_opaque = false
		_check(faris_is_opaque, "Opening Faris hero preserves his colors without unintended GLB transparency")
		_release_test_node(faris_visual)

	# Verify every imported GLB material surface survives Godot's import tuning.
	# One MeshInstance3D can contain several surfaces; inspecting only surface 0
	# misses the fabric and forged-metal slots and previously hid a real override bug.
	var surface_probe := ModelLibrary.instance_unit("swordsman")
	var troop_rig := ModelLibrary.find_skel(surface_probe) if surface_probe else null
	_check(troop_rig != null and troop_rig.find_bone("neck") >= 0 and troop_rig.find_bone("forearm_l") >= 0 and troop_rig.find_bone("hand_l") >= 0 and troop_rig.find_bone("forearm_r") >= 0 and troop_rig.find_bone("hand_r") >= 0 and troop_rig.find_bone("knee_l") >= 0 and troop_rig.find_bone("foot_l") >= 0 and troop_rig.find_bone("knee_r") >= 0 and troop_rig.find_bone("foot_r") >= 0, "Troop rig has articulated neck, elbows, wrists, knees and ankles")
	var saw_organic_profile := false
	var saw_fabric_profile := false
	var saw_forged_profile := false
	if surface_probe:
		for surface_node in surface_probe.find_children("*", "MeshInstance3D", true, false):
			var surface_mesh := surface_node as MeshInstance3D
			if surface_mesh == null or surface_mesh.mesh == null:
				continue
			for surface_index in range(surface_mesh.mesh.get_surface_count()):
				var surface_material := surface_mesh.get_active_material(surface_index) as StandardMaterial3D
				if surface_material == null:
					continue
				var surface_name := surface_material.resource_name.to_lower()
				if "organic_surface" in surface_name:
					saw_organic_profile = surface_material.metallic <= 0.02 and surface_material.roughness >= 0.85
				elif "fabric_surface" in surface_name:
					saw_fabric_profile = surface_material.metallic <= 0.02 and surface_material.roughness >= 0.80
				elif "forged_surface" in surface_name:
					saw_forged_profile = surface_material.metallic >= 0.60 and surface_material.roughness <= 0.45
	_check(saw_organic_profile and saw_fabric_profile and saw_forged_profile, "Imported troop GLB preserves distinct organic, fabric and forged-metal PBR profiles")
	var neutral_probe_is_opaque := true
	if surface_probe:
		for neutral_node in surface_probe.find_children("*", "MeshInstance3D", true, false):
			var neutral_mesh := neutral_node as MeshInstance3D
			if neutral_mesh == null or neutral_mesh.mesh == null:
				continue
			for neutral_surface in range(neutral_mesh.mesh.get_surface_count()):
				var neutral_arrays := neutral_mesh.mesh.surface_get_arrays(neutral_surface)
				if neutral_arrays.size() > Mesh.ARRAY_COLOR and neutral_arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
					var neutral_colors: PackedColorArray = neutral_arrays[Mesh.ARRAY_COLOR]
					for neutral_color in neutral_colors:
						if neutral_color.a < 0.999:
							neutral_probe_is_opaque = false
	_check(neutral_probe_is_opaque, "Untinted imported troop surfaces render fully opaque")
	var primitive_root := Node3D.new()
	var primitive_probe := MeshInstance3D.new()
	primitive_probe.mesh = CylinderMesh.new()
	primitive_root.add_child(primitive_probe)
	ModelLibrary._tune_imported_materials(primitive_root)
	ModelLibrary.apply_neutral_vertex_alpha(primitive_root)
	ModelLibrary.apply_team_tint(primitive_root, 0)
	_check(primitive_probe.mesh is CylinderMesh, "PBR and dye processing leave procedural primitive meshes untouched")
	_check(primitive_probe.get_active_material(0) != null, "Procedural character attachments receive a valid fallback PBR material")
	_release_test_node(primitive_root)
	if surface_probe:
		_release_test_node(surface_probe)

	var siege_gate_visual := MeshFactory.make_siege_gate()
	_check(siege_gate_visual != null and siege_gate_visual.get_child_count() >= 10, "Dedicated timber-and-iron siege gate model builds")
	_release_test_node(siege_gate_visual)
	var assault_ladder_probe := MeshFactory.make_assault_ladder()
	_check(assault_ladder_probe.find_child("siege_ladder_side_rail", true, false) != null and assault_ladder_probe.find_child("siege_ladder_rung", true, false) != null, "Assault ladder has timber rails and climbing rungs")
	_check(assault_ladder_probe.find_child("siege_ladder_iron_hook", true, false) != null and assault_ladder_probe.find_child("siege_ladder_rear_brace", true, false) != null, "Assault ladder has iron wall hooks and rear braces")
	_release_test_node(assault_ladder_probe)
	var mounted_cavalry_probe := MeshFactory.make_mounted_cavalry("rider", MeshFactory.PLAYER)
	_check(mounted_cavalry_probe != null, "Rigged horse and mounted rider assemble")
	if mounted_cavalry_probe:
		_check(mounted_cavalry_probe.find_child("cavalry_saddle_blanket", true, false) != null and mounted_cavalry_probe.find_child("cavalry_saddle_seat", true, false) != null, "Mounted cavalry has a fitted saddle and team blanket")
		_check(mounted_cavalry_probe.find_child("cavalry_iron_stirrup", true, false) != null and mounted_cavalry_probe.find_child("cavalry_saddle_heraldry", true, false) != null, "Mounted cavalry has metal stirrups and unit heraldry")
		_release_test_node(mounted_cavalry_probe)

	# Exercise the real UnitActor death path: it must hide the intact mesh before
	# BattleController receives the signal and leaves exactly one wreckage field.
	var breach_controller := BattleController.new()
	var breach_world := Node3D.new()
	breach_controller.world_root = breach_world
	add_child(breach_world)
	var breach_gate := UnitActor.new()
	breach_gate.setup_structure("gate", 100.0, "gate")
	breach_gate.position = Vector3(-4.0, 0.0, 3.0)
	breach_gate.died.connect(breach_controller._on_died)
	breach_world.add_child(breach_gate)
	var gate_visual := breach_gate.find_child("structure_visual", false, false) as Node3D
	_check(gate_visual != null and gate_visual.visible, "Gate starts with intact visual visible")
	breach_gate.take_damage(101.0)
	var wreckage := breach_world.find_child("gate_debris", true, false)
	_check(gate_visual != null and not gate_visual.visible, "Real gate death hides intact structure mesh")
	_check(breach_controller.gate_breached and wreckage != null, "Gate death signal opens gate and spawns persistent debris")
	_check(wreckage != null and wreckage.get_child_count() >= 10, "Gate wreckage contains timber, iron and rubble pieces")
	_check(wreckage != null and wreckage.global_position.distance_to(breach_gate.global_position) < 0.01, "Gate wreckage stays at the destroyed gate position")
	breach_controller._on_died(breach_gate)
	var wreckage_count := 0
	for breach_child in breach_world.get_children():
		if str(breach_child.name) == "gate_debris":
			wreckage_count += 1
	_check(wreckage_count == 1, "Gate breach debris spawns only once")
	var wall_actor := UnitActor.new()
	wall_actor.setup_structure("wall_north", 80.0, "walls")
	wall_actor.position = Vector3(6.0, 0.0, -2.0)
	wall_actor.died.connect(breach_controller._on_died)
	breach_world.add_child(wall_actor)
	var north_visual := wall_actor.find_child("structure_visual", false, false) as Node3D
	wall_actor.take_damage(81.0)
	var north_wreck := breach_world.find_child("wall_north_debris", true, false)
	_check(north_visual != null and not north_visual.visible, "Real north-wall death hides intact wall mesh")
	_check(breach_controller.wall_north_breached and north_wreck != null, "North wall death opens its flank and spawns masonry")
	_check(north_wreck != null and north_wreck.get_child_count() >= 8, "Wall wreckage has fallen blocks and a merlon")
	_check(north_wreck != null and north_wreck.global_position.distance_to(wall_actor.global_position) < 0.01, "North wall wreckage stays at the destroyed wall position")
	_check(north_wreck != null and north_wreck.find_child("twisted_wall_iron_tie", true, false) != null, "Wall wreckage retains bent iron reinforcement")
	breach_controller._on_died(wall_actor)
	var north_count := 0
	for wall_child in breach_world.get_children():
		if str(wall_child.name) == "wall_north_debris":
			north_count += 1
	_check(north_count == 1, "North wall collapse debris spawns only once")
	var south_wall := UnitActor.new()
	south_wall.setup_structure("wall_south", 80.0, "walls")
	south_wall.died.connect(breach_controller._on_died)
	breach_world.add_child(south_wall)
	var south_visual := south_wall.find_child("structure_visual", false, false) as Node3D
	_check(south_visual != null and south_visual.visible, "South wall remains intact after north wall collapse")
	var tower_actor := UnitActor.new()
	tower_actor.setup_structure("watchtower_north", 80.0, "watchtower")
	tower_actor.position = Vector3(-5.0, 0.0, 7.0)
	tower_actor.died.connect(breach_controller._on_died)
	breach_world.add_child(tower_actor)
	var tower_visual := tower_actor.find_child("structure_visual", false, false) as Node3D
	tower_actor.take_damage(81.0)
	var tower_wreck := breach_world.find_child("watchtower_north_debris", true, false)
	_check(tower_visual != null and not tower_visual.visible, "Real watchtower death hides intact tower mesh")
	_check(tower_wreck != null and tower_wreck.get_child_count() >= 6, "Watchtower collapse leaves shaft, roof and rubble")
	_check(tower_wreck != null and tower_wreck.global_position.distance_to(tower_actor.global_position) < 0.01, "Watchtower wreckage stays at the destroyed tower position")
	_check(tower_wreck != null and tower_wreck.find_child("fallen_tower_roof", true, false) != null and tower_wreck.find_child("splintered_balcony_rail", true, false) != null, "Tower wreckage preserves roof and broken balcony silhouette")
	breach_controller._on_died(tower_actor)
	var tower_count := 0
	for tower_child in breach_world.get_children():
		if str(tower_child.name) == "watchtower_north_debris":
			tower_count += 1
	_check(tower_count == 1, "Watchtower wreckage is not duplicated by repeated death notifications")
	var south_tower := UnitActor.new()
	south_tower.setup_structure("watchtower_south", 80.0, "watchtower")
	south_tower.died.connect(breach_controller._on_died)
	breach_world.add_child(south_tower)
	south_tower.take_damage(81.0)
	var total_tower_wrecks := 0
	for tower_child in breach_world.get_children():
		if str(tower_child.name).begins_with("watchtower_") and str(tower_child.name).ends_with("_debris"):
			total_tower_wrecks += 1
	_check(total_tower_wrecks == 2, "North and south watchtowers collapse independently")
	# Test the still-intact south wall before applying its lethal damage.
	var flank_runner := UnitActor.new()
	flank_runner.team = 0
	flank_runner.role = "infantry"
	flank_runner.move_speed = 3.0
	flank_runner.position = Vector3(3.35, 0, -4.8)
	breach_world.add_child(flank_runner)
	breach_controller.gate_breached = true
	_check(not breach_controller.navigate_unit(flank_runner, Vector3(8, 0, -4.8), 0.5), "Collapsed north wall releases the north route to normal movement")
	var south_runner := UnitActor.new()
	south_runner.team = 0
	south_runner.role = "infantry"
	south_runner.move_speed = 3.0
	south_runner.position = Vector3(3.35, 0, 4.8)
	breach_world.add_child(south_runner)
	_check(breach_controller.navigate_unit(south_runner, Vector3(8, 0, 4.8), 0.5) and south_runner.global_position.x <= 3.36, "Intact south wall continues to block its outer face")
	_check(south_visual != null and south_visual.visible and not breach_controller.wall_south_breached, "South wall remains a live obstruction until separately destroyed")
	south_wall.take_damage(81.0)
	_check(south_visual != null and not south_visual.visible, "Real south-wall death hides intact wall mesh")
	_check(breach_controller.wall_south_breached, "South wall breach is tracked independently from north")
	var total_wall_wrecks := 0
	for wall_child in breach_world.get_children():
		if str(wall_child.name).begins_with("wall_") and str(wall_child.name).ends_with("_debris"):
			total_wall_wrecks += 1
	_check(total_wall_wrecks == 2, "North and south wall segments each retain their own wreckage")
	_release_test_node(breach_world)
	_release_test_node(breach_controller)
	for p in ArtMaterials.all_texture_paths():
		_check(FileAccess.file_exists(p), "Texture on disk: " + p)
	_check(ArtMaterials.ground_splat("med") != null, "Ground splat material builds")
	var label_probe := MeshFactory.make_nameplate("اختبار")
	_check(label_probe.font_size <= 30 and label_probe.pixel_size <= 0.0055 and not label_probe.no_depth_test, "World nameplates stay small and respect scene depth")
	_release_test_node(label_probe)
	var splat := ArtMaterials.ground_splat("med")
	_check(splat is ShaderMaterial, "Ground splat uses a GLES spatial shader")
	if splat is ShaderMaterial:
		var splat_mat := splat as ShaderMaterial
		_check(splat_mat.shader != null and splat_mat.shader.code.find("rock_tex") >= 0, "Ground splat mixes grass, dirt and rock textures")
		_check(splat_mat.shader != null and splat_mat.shader.code.find("sample_land") >= 0, "Ground splat dual-samples textures to reduce tiling")
		_check(splat_mat.shader != null and splat_mat.shader.code.find("noise21") >= 0 and splat_mat.shader.code.find("macro_noise") >= 0, "Ground albedo variation uses irregular multi-scale noise instead of repeating bands")
		_check(splat_mat.shader != null and splat_mat.shader.code.find("clamp(land") >= 0 and splat_mat.shader.code.find("0.82, 0.80, 0.72") >= 0, "Ground material prevents pale terrain textures from bleaching in daylight")
	var plaza_w := TerrainFactory.splat_weights_at(0.0, 0.0, "kingdom", TerrainFactory.height_at(0.0, 0.0, "kingdom"), 0.04, 0.0)
	_check(plaza_w.y > plaza_w.x and plaza_w.y > plaza_w.z and plaza_w.z < 0.22, "Keep plaza splat stays grass-led without rock patches")
	var road_h := TerrainFactory.height_at(0.0, 12.0, "kingdom")
	var road_w := TerrainFactory.splat_weights_at(0.0, 12.0, "kingdom", road_h, 0.08, 0.0)
	_check(road_w.x > 0.55 and road_w.x > road_w.y, "South approach splat is dirt-weighted")
	var road_edge_h := TerrainFactory.height_at(4.8, 14.0, "kingdom")
	var road_edge_w := TerrainFactory.splat_weights_at(4.8, 14.0, "kingdom", road_edge_h, 0.08, 0.0)
	var road_center_h := TerrainFactory.height_at(0.0, 14.0, "kingdom")
	var road_center_w := TerrainFactory.splat_weights_at(0.0, 14.0, "kingdom", road_center_h, 0.08, 0.0)
	_check(road_center_w.x > road_edge_w.x and road_edge_w.y > road_center_w.y, "Kingdom road fades naturally into grass at its shoulders")
	var ridge_h := TerrainFactory.height_at(28.0, 0.0, "kingdom")
	var ridge_hx := TerrainFactory.height_at(28.9, 0.0, "kingdom") - TerrainFactory.height_at(27.1, 0.0, "kingdom")
	var ridge_hz := TerrainFactory.height_at(28.0, 0.9, "kingdom") - TerrainFactory.height_at(28.0, -0.9, "kingdom")
	var ridge_slope := sqrt(ridge_hx * ridge_hx + ridge_hz * ridge_hz)
	var ridge_w := TerrainFactory.splat_weights_at(28.0, 0.0, "kingdom", ridge_h, ridge_slope, 0.0)
	_check(ridge_w.z > 0.08 or ridge_w.x > 0.18, "Outer slopes mix rock or packed dirt instead of flat lawn")
	var hill_rng := RandomNumberGenerator.new()
	hill_rng.seed = 17
	var hills_med := TerrainFactory.make_hills(Vector2(24, 24), "med", "kingdom", hill_rng)
	var hills_low := TerrainFactory.make_hills(Vector2(24, 24), "low", "kingdom", hill_rng)
	_check(hills_med != null and hills_med.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Medium-quality hills cast terrain shadows")
	_check(hills_low != null and hills_low.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Low-quality hills skip terrain shadow casting")
	if hills_med:
		_release_test_node(hills_med)
	if hills_low:
		_release_test_node(hills_low)
	GameState.settings["quality"] = "med"
	var kingdom_scene: Node = load("res://scenes/kingdom.tscn").instantiate()
	_check(kingdom_scene != null, "kingdom.tscn loads")
	add_child(kingdom_scene)
	var kingdom_camera := kingdom_scene.get("camera") as IsoCamera
	_check(kingdom_camera != null and kingdom_camera.home_distance >= 16.0 and kingdom_camera.home_distance <= 20.0, "Starter home camera frames the keep and king more closely")
	_check(kingdom_camera != null and kingdom_camera.height_ratio >= 0.68 and kingdom_camera.height_ratio <= 0.72, "Starter kingdom camera uses a readable lower isometric angle")	
	var kingdom_env: WorldEnvironment
	var kingdom_sun: DirectionalLight3D
	var kingdom_nodes: Array[Node] = [kingdom_scene]
	while not kingdom_nodes.is_empty():
		var candidate: Node = kingdom_nodes.pop_back()
		if candidate is WorldEnvironment:
			kingdom_env = candidate as WorldEnvironment
		if candidate is DirectionalLight3D:
			kingdom_sun = candidate as DirectionalLight3D
		for child in candidate.get_children():
			kingdom_nodes.append(child)
	_check(kingdom_env != null and kingdom_env.environment != null, "Kingdom scene has a configured WorldEnvironment")
	_check(kingdom_env != null and kingdom_env.environment != null and kingdom_env.environment.ambient_light_energy >= 0.32 and kingdom_env.environment.ambient_light_energy <= 0.40, "Kingdom ambient fill preserves shadow depth without bleaching pale stone")
	_check(kingdom_sun != null and kingdom_sun.light_energy >= 0.66 and kingdom_sun.light_energy <= 0.74, "Kingdom daylight key light preserves masonry highlights without clipping")
	_check(kingdom_env != null and kingdom_env.environment != null and kingdom_env.environment.tonemap_exposure >= 0.75 and kingdom_env.environment.tonemap_exposure <= 0.82, "Kingdom exposure retains daylight detail in bright materials")
	_check(kingdom_env != null and kingdom_env.environment != null and kingdom_env.environment.adjustment_enabled and kingdom_env.environment.adjustment_brightness >= 1.0, "Kingdom grade lifts scene brightness")
	_check(kingdom_env != null and kingdom_env.environment != null and kingdom_env.environment.adjustment_contrast >= 1.05 and kingdom_env.environment.adjustment_contrast <= 1.14 and kingdom_env.environment.adjustment_saturation >= 0.94 and kingdom_env.environment.adjustment_saturation <= 1.02, "Kingdom grade keeps natural contrast and grounded colors")
	var art := _scan_kingdom_art(kingdom_scene)
	print("STARTER_KINGDOM_ART ", art)
	_check(bool(art.get("hills", false)), "Starter kingdom retains the height mesh")
	_check(absf(TerrainFactory.height_at(0.0, 0.0, "kingdom")) < 0.12, "Keep plaza stays a level bowl")
	_check(TerrainFactory.height_at(28.0, 0.0, "kingdom") > 1.2, "Outer kingdom terrain rises into hills")
	_check(TerrainFactory.height_at(12.8, -8.6, "kingdom") < TerrainFactory.height_at(28.0, 0.0, "kingdom"), "Starter terrain keeps a lower natural basin for later water features")
	var terrain_samples: Array[float] = []
	for sample_pos in [Vector2(24.0, -8.0), Vector2(30.0, 12.0), Vector2(-29.0, 9.0), Vector2(-18.0, -30.0), Vector2(36.0, -18.0)]:
		terrain_samples.append(TerrainFactory.height_at(sample_pos.x, sample_pos.y, "kingdom"))
	var terrain_min := terrain_samples[0]
	var terrain_max := terrain_samples[0]
	for sample_height in terrain_samples:
		terrain_min = minf(terrain_min, sample_height)
		terrain_max = maxf(terrain_max, sample_height)
	_check(terrain_max - terrain_min > 0.55, "Kingdom outer landforms contain varied ridges and shallow valleys")
	var grove_tree_count := 0
	var grove_plant_count := 0
	for scenery in kingdom_scene.find_children("*", "Node3D", true, false):
		if scenery.name.begins_with("kingdom_grove_tree_"):
			grove_tree_count += 1
		elif scenery.name.begins_with("kingdom_grove_floor_plant_"):
			grove_plant_count += 1
	_check(grove_tree_count == 0 and grove_plant_count == 0, "Starter kingdom has no groves")
	_check(_count_child_name_prefix(kingdom_scene, "starter_tree_") <= 4 and int(art.get("kingdom_ridge_trees", 0)) == 0, "Starter landscape has at most four trees and no ridge treeline")
	_check(not bool(art.get("kingdom_pond", false)) and not bool(art.get("kingdom_river", false)), "Starter kingdom has no pond or river")
	_check(not bool(art.get("plaza_stone", false)), "Starter camp does not have a finished stone plaza")
	_check(int(art.get("well", 0)) >= 1, "Starter camp has a single well")
	_check(int(art.get("cart", 0)) >= 1, "Starter camp has a supply cart")
	_check(int(art.get("frontier_camp_firepit", 0)) == 0, "Starter camp has no firepit")
	_check(int(art.get("frontier_supply_wood", 0)) == 0 and int(art.get("frontier_supply_food", 0)) == 0, "Starter camp has no automatic supply piles")
	_check(int(art.get("frontier_field_tent", 0)) == 0, "Starter camp has no field tent")
	_check(kingdom_scene.find_child("kingdom_palisade", true, false) == null, "Starter camp has no palisade")
	_check(int(art.get("gate_watchtowers", 0)) == 0, "Starter kingdom does not begin with gate watchtowers")
	_check(kingdom_scene.find_child("kingdom_palisade", true, false) == null, "Starter kingdom has no completed outer palisade")
	_check(int(art.get("gate_guards", 0)) == 0, "Starter kingdom does not begin with a ready-made guard garrison")
	_check(int(art.get("gate_torches", 0)) == 0, "Starter kingdom has no finished torch-lit gate")
	_check(int(art.get("village_houses", 0)) == 0, "Starter kingdom begins without completed village hamlets")
	_check(int(art.get("village_fences", 0)) == 0 and int(art.get("village_gardens", 0)) == 0, "Starter kingdom has no developed village yards or gardens")
	_check(not bool(art.get("giant_road", false)), "Starter kingdom has no full-length dirt plane over the hills")
	var starter_visuals: Dictionary = kingdom_scene.get("visuals")
	_check(starter_visuals.has("castle") and not starter_visuals.has("farm") and not starter_visuals.has("barracks"), "Only the keep is visible before the first instruction")
	var malik_node := kingdom_scene.find_child("KingdomHero_malik", true, false) as Node3D
	_check(malik_node != null, "King Malik stands beside the keep from the first minute")
	var king_camera := get_viewport().get_camera_3d()
	var king_pixels := 0.0
	if malik_node != null and king_camera != null:
		king_pixels = king_camera.unproject_position(malik_node.global_position).distance_to(king_camera.unproject_position(malik_node.to_global(Vector3(0, 1.85, 0))))
	_check(king_pixels >= 28.0 and king_pixels <= 125.0, "King Malik has a readable on-screen silhouette without towering over the keep")
	var malik_label := malik_node.find_child("HeroNameplate", true, false) as Label3D if malik_node else null
	_check(malik_label != null and malik_node != null and is_equal_approx(malik_label.scale.x * malik_node.scale.x, 1.0), "King Malik nameplate counter-scales to avoid oversized text")
	var starter_castle := kingdom_scene.find_child("KingdomBuilding_castle", true, false)
	_check(starter_castle != null and starter_castle.find_child("starter_keep_body", true, false) != null and starter_castle.find_child("starter_keep_lookout", true, false) != null, "Opening royal hall has a timber body and a raised stone lookout")
	_check(starter_castle != null and starter_castle.find_child("starter_keep_roof", true, false) != null and starter_castle.find_child("starter_keep_banner", true, false) == null, "Opening headquarters has a roof but no banner")
	_check(starter_castle != null and starter_castle.find_child("castle_tower_roof", true, false) == null, "Opening keep has no finished fortress corner towers")
	_check(kingdom_scene.find_child("KingdomGateGuardLeft", true, false) == null, "No gate guards are spawned in the opening camp")
	_check(kingdom_scene.find_child("KingdomWorker_0", true, false) != null and kingdom_scene.find_child("KingdomWorker_1", true, false) != null, "The opening camp has two builder workers")
	_check(int(art.get("well", 0)) == 1 and int(art.get("cart", 0)) == 1, "Starter camp contains exactly one well and one cart")
	TutorialDirector.notify_opened("castle")
	var after_keep_open: Dictionary = kingdom_scene.get("visuals")
	_check(not after_keep_open.has("farm") and not after_keep_open.has("barracks") and kingdom_scene.find_child("KingdomPlot_farm", true, false) != null, "Opening the keep reveals a farm plot, not a completed farm")
	kingdom_scene.call("_on_upgrade_building", "farm")
	_check(GameState.building_busy("farm"), "Farm construction starts through the actual kingdom build-button handler")
	var farm_site: Node = after_keep_open.get("farm")
	_check(farm_site != null and farm_site.find_child("scaffold", true, false) != null, "Starting the farm displays its construction scaffold")
	# Follow the actual route a frame at a time; a single ten-second movement
	# step cannot consume the intermediate waypoints around solid buildings.
	for frame in 240:
		kingdom_scene.call("_process", 0.1)
	var first_builder := kingdom_scene.find_child("KingdomWorker_0", true, false) as Node3D
	# Assert against the farm's own slot, not a hardcoded coordinate: the slot grid
	# is owned by KingdomController.SLOTS and has moved once already.
	var farm_slot: Vector3 = Vector3(-13, 0, -5)
	if farm_site is Node3D:
		farm_slot = (farm_site as Node3D).position
	_check(first_builder != null and first_builder.position.distance_to(farm_slot) < 4.0, "A builder walks from the keep camp to the active farm doorstep")
	GameState._resolve_timers(GameState.now() + 3600.0)
	_check(GameState.building_level("farm") == 1 and GameState.tutorial_step == 2, "Completing the farm advances the tutorial to opening the farm")
	TutorialDirector.notify_opened("farm")
	var after_farm_open: Dictionary = kingdom_scene.get("visuals")
	_check(GameState.tutorial_step == 3 and not after_farm_open.has("barracks") and kingdom_scene.find_child("KingdomPlot_barracks", true, false) != null, "Opening the farm reveals a barracks plot, not a completed barracks")
	_release_test_node(kingdom_scene)
	# The developed settlement must still receive the full environment and defenses.
	GameState.tutorial_done = true
	GameState.tutorial_step = ProgressRules.step_count()
	GameState.districts_unlocked = 4
	var developed_kingdom: Node = load("res://scenes/kingdom.tscn").instantiate()
	add_child(developed_kingdom)
	var developed_art := _scan_kingdom_art(developed_kingdom)
	_check(int(developed_art.get("village_houses", 0)) >= 2, "Village hamlets appear only at the developed settlement stage")
	print("DEVELOPED_KINGDOM_ART ", developed_art)
	var expected_roads := 0
	for id in developed_kingdom.get_script().get_script_constant_map()["SLOTS"]:
		if id != "castle" and GameState.is_district_open(str(id)) and (GameState.building_level(str(id)) > 0 or GameState.building_busy(str(id))):
			expected_roads += 1
	_check(expected_roads > 0 and int(developed_art.get("building_roads", 0)) == expected_roads, "Developed kingdom has terrain-following roads only to built or busy sites")
	_check(int(developed_art.get("castle_corner_roofs", 0)) >= 2, "Level-one developed keep has two uniquely named front corner tower roofs")
	_check(int(developed_art.get("gate_torches", 0)) == 2, "Developed kingdom has two torch-lit gate posts")
	_check(int(developed_art.get("village_houses", 0)) >= 2, "Developed kingdom grows village cottages")
	_check(_count_child_name_prefix(developed_kingdom, "kingdom_river_damp_patch_") >= 4, "Developed river has terrain-following damp bank transitions")
	_check(_count_child_name_prefix(developed_kingdom, "kingdom_riverbank_grass_") >= 2, "Developed river has sparse outer-bank grass accents")
	var village_paths := developed_kingdom.find_child("kingdom_hamlet_paths", true, false) as Node3D
	var grounded_paths := 0
	if village_paths != null:
		for path in village_paths.get_children():
			if not path is MeshInstance3D or path.mesh == null:
				continue
			var vertices: PackedVector3Array = path.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var valid: bool = vertices.size() >= 36 and path.mesh.get_aabb().size.length() > 6.0
			for vertex in vertices:
				var ground := TerrainFactory.rendered_mesh_height_at(vertex.x, vertex.z, Vector2(108.8, 95.2), GameState.quality(), "kingdom")
				valid = valid and absf(vertex.y - ground - 0.035) < 0.005
			if valid:
				grounded_paths += 1
	_check(grounded_paths == 8, "All eight cottage paths have continuous geometry grounded on rendered terrain")
	_check(int(developed_art.get("village_fences", 0)) >= 8, "Developed village has fenced yards")
	_check(int(developed_art.get("village_gardens", 0)) >= 2, "Developed village has kitchen gardens")
	_check(int(developed_art.get("orchard_trees", 0)) >= 1, "Developed kingdom has an orchard")
	_check(int(developed_art.get("flower_beds", 0)) >= 2, "Developed village has flower beds")
	_check(int(developed_art.get("castle_arrow_slits", 0)) >= 8, "Castle towers have recessed defensive arrow slits")
	_check(int(developed_art.get("castle_tower_bands", 0)) >= 4, "Two level-one castle towers each have two projecting stone courses")
	_check(int(developed_art.get("kingdom_rock_outcrops", 0)) >= 4, "Kingdom has layered natural rock outcrops")
	_check(bool(developed_art.get("kingdom_river", false)), "Kingdom has a continuous river through its carved valley")
	_check(int(developed_art.get("kingdom_riverbank_stones", 0)) >= 6, "Kingdom river has natural stone banks")
	_check(int(developed_art.get("kingdom_river_reeds", 0)) >= 4, "Kingdom river has reed clusters")
	_check(int(developed_art.get("kingdom_river_foam", 0)) >= 3, "Kingdom river catches light with pale-water streaks")
	_check(int(developed_art.get("kingdom_river_pebbles", 0)) >= 6, "Kingdom river edge has varied rounded pebbles")
	_check(int(developed_art.get("kingdom_fallen_logs", 0)) >= 2, "Kingdom slopes have fallen timber details")
	_check(int(developed_art.get("kingdom_fern_clumps", 0)) >= 4, "Kingdom slopes have natural fern ground cover")
	_check(int(developed_art.get("kingdom_ridge_spurs", 0)) >= 8, "Kingdom mountain ridges have irregular rock shoulders")
	_check(int(developed_art.get("kingdom_scree_fans", 0)) >= 3, "Kingdom outer slopes have scattered natural scree fans")
	_check(int(developed_art.get("kingdom_ridge_trees", 0)) >= 5, "Kingdom mountain slopes have sparse treelines")
	_check(int(developed_art.get("kingdom_far_peaks", 0)) >= 3, "Kingdom has a distant layered mountain horizon")
	_check(bool(developed_art.get("distant_shrub_multimesh", false)), "Distant kingdom shrubs are batched into a mobile-friendly MultiMesh")
	_check(int(developed_art.get("kingdom_path_cobbles", 0)) >= 8, "Castle approach has individually laid cobbles")
	_check(int(developed_art.get("village_timber_posts", 0)) >= 8, "Village houses have exposed timber framing")
	# Expansion during a live kingdom must produce the same settlement exactly
	# once, including paths. Use a temporary owned environment as the probe.
	var original_environment: Node = developed_kingdom.get("environment_root")
	var expansion_environment := Node3D.new()
	(developed_kingdom.get("world") as Node3D).add_child(expansion_environment)
	developed_kingdom.set("environment_root", expansion_environment)
	GameState.districts_unlocked = 3
	developed_kingdom.call("_rebuild_buildings")
	_check(expansion_environment.find_child("kingdom_hamlet_paths", true, false) == null, "Hamlet paths stay absent before district four")
	GameState.districts_unlocked = 4
	developed_kingdom.call("_rebuild_buildings")
	var dynamic_paths := expansion_environment.find_children("kingdom_hamlet_paths", "Node3D", true, false)
	var dynamic_houses := expansion_environment.find_children("village_house_*", "Node3D", true, false)
	_check(dynamic_paths.size() == 1 and not dynamic_houses.is_empty(), "Live expansion creates connected hamlet once")
	developed_kingdom.call("_rebuild_buildings")
	developed_kingdom.call("_rebuild_buildings")
	_check(expansion_environment.find_children("kingdom_hamlet_paths", "Node3D", true, false).size() == 1 and expansion_environment.find_children("village_house_*", "Node3D", true, false).size() == dynamic_houses.size(), "Repeated state signals do not duplicate the hamlet")
	developed_kingdom.set("environment_root", original_environment)
	(developed_kingdom.get("world") as Node3D).remove_child(expansion_environment)
	expansion_environment.queue_free()
	# Resource workers represent production visually; their delivery loop must
	# never create stock, and a full store stops a new production trip.
	var resource_worker: Dictionary = {}
	for actor in developed_kingdom.get("wanderers"):
		if str(actor.get("kind", "")) == "resource_worker" and str(actor.get("site", "")) == "farm":
			resource_worker = actor
			break
	_check(not resource_worker.is_empty(), "Completed farm receives a resource worker")
	if not resource_worker.is_empty():
		var worker_node: Node3D = resource_worker["n"]
		var cargo: Node3D = resource_worker["cargo"]
		var before_worker_resources := GameState.resources.duplicate(true)
		_check(resource_worker.has("anim") and cargo != null and not cargo.visible, "Worker has cached animation and hidden cargo at site")
		resource_worker["phase"] = "work"
		resource_worker["phase_time"] = 0.0
		developed_kingdom.call("_tick_resource_worker", resource_worker, 0.1)
		_check(str(resource_worker["phase"]) == "to_store" and not cargo.visible and int(resource_worker.get("carried", 0)) == 0, "Worker without earned stock travels without displaying fictional cargo")
		_check(not (resource_worker.get("route", []) as Array).is_empty(), "Worker plans a bounded path to its drop-off")
		worker_node.position = resource_worker["trip_target"]
		resource_worker["route_index"] = (resource_worker["route"] as Array).size() - 1
		developed_kingdom.call("_tick_resource_worker", resource_worker, 0.1)
		_check(str(resource_worker["phase"]) == "unload" and not cargo.visible, "Arrival unloads the visual cargo")
		resource_worker["phase_time"] = 0.0
		developed_kingdom.call("_tick_resource_worker", resource_worker, 0.1)
		_check(str(resource_worker["phase"]) == "to_site" and GameState.resources == before_worker_resources, "Delivery returns to work without granting resources")
		GameState.resources["food"] = int(GameState.storage_caps()["food"])
		developed_kingdom.call("_tick_resource_worker", resource_worker, 0.1)
		_check(str(resource_worker["phase"]) == "rest" and not cargo.visible, "Worker rests when food storage is full")
		GameState.resources["food"] = int(GameState.storage_caps()["food"]) - 1
		developed_kingdom.call("_tick_resource_worker", resource_worker, 0.1)
		_check(str(resource_worker["phase"]) == "to_site", "Worker resumes once storage has room")
		GameState.resources = before_worker_resources
	# Training or losing troops must not reset an unrelated visual delivery.
	if not resource_worker.is_empty():
		var continuing_node: Node3D = resource_worker["n"]
		resource_worker["phase"] = "to_store"
		resource_worker["cargo"].visible = true
		var saved_army := GameState.army.duplicate(true)
		GameState.army["swordsman"] = int(GameState.army.get("swordsman", 0)) + 1
		GameState.army_changed.emit()
		var retained_worker: Dictionary = {}
		for actor in developed_kingdom.get("wanderers"):
			if str(actor.get("kind", "")) == "resource_worker" and str(actor.get("site", "")) == "farm":
				retained_worker = actor
				break
		_check(not retained_worker.is_empty() and retained_worker.get("n") == continuing_node and str(retained_worker.get("phase", "")) == "to_store" and retained_worker["cargo"].visible, "Army changes preserve worker position, cargo and delivery phase")
		GameState.army = saved_army
		GameState.army_changed.emit()
	var builder_actor: Dictionary = {}
	for actor in developed_kingdom.get("wanderers"):
		if str(actor.get("kind", "")) == "builder":
			builder_actor = actor
			break
	_check(not builder_actor.is_empty(), "Developed kingdom has a mobile construction crew")
	if not builder_actor.is_empty():
		var builder_node: Node3D = builder_actor["n"]
		var builder_resources := GameState.resources.duplicate(true)
		GameState.buildings["academy"] = {"level": 0, "pending_level": 1, "busy_until": GameState.now() + 3600.0}
		developed_kingdom.call("_refresh_worker_navigation")
		var building_sites: Array = developed_kingdom.get("_construction_sites")
		developed_kingdom.call("_tick_builder", builder_actor, 0.1, building_sites)
		_check(str(builder_actor.get("job", "")) == "academy" and str(builder_actor.get("phase", "")) == "to_build" and not (builder_actor.get("route", []) as Array).is_empty(), "Builder routes to a real active construction")
		builder_node.position = builder_actor["trip_target"]
		builder_actor["route_index"] = (builder_actor["route"] as Array).size() - 1
		developed_kingdom.call("_tick_builder", builder_actor, 0.1, building_sites)
		_check(str(builder_actor.get("phase", "")) == "building", "Builder begins work on arrival")
		GameState.buildings.erase("academy")
		developed_kingdom.call("_refresh_worker_navigation")
		developed_kingdom.call("_tick_builder", builder_actor, 0.1, developed_kingdom.get("_construction_sites"))
		_check(str(builder_actor.get("phase", "")) == "return" and GameState.resources == builder_resources, "Builder returns when construction ends without producing resources")
	# A worker can stand near the final point while the route first leads away
	# around an obstacle. Never skip those waypoints or prematurely unload.
	var detour_node := Node3D.new()
	developed_kingdom.add_child(detour_node)
	var detour := {"n": detour_node, "route": [Vector3(0, 0, 2), Vector3(0.1, 0, 0)], "route_index": 0, "route_version": developed_kingdom.get("_worker_path_version"), "route_destination": Vector3(0.1, 0, 0), "trip_target": Vector3(0.1, 0, 0)}
	developed_kingdom.call("_advance_worker_route", detour, 0.1)
	_check(int(detour["route_index"]) == 0 and (detour["t"] as Vector3).is_equal_approx(Vector3(0, 0, 2)), "Nearby destination does not bypass obstacle detour")
	detour_node.queue_free()
	var motion_node := Node3D.new()
	developed_kingdom.add_child(motion_node)
	# Exercise acceleration in the open plaza, outside the castle's solid keep.
	motion_node.position = Vector3(0, 0, 8)
	var motion_actor := {"n": motion_node, "t": Vector3(3, 0, 8), "still": false}
	developed_kingdom.call("_move_wanderer", motion_actor, 0.05)
	_check(motion_node.position.x > 0.0 and motion_node.position.x < 1.55 * 0.05, "Kingdom actors accelerate rather than instantly jumping to full speed")
	developed_kingdom.call("_move_wanderer", motion_actor, 10.0)
	_check(motion_node.position.is_equal_approx(Vector3(3, 0, 8)), "Actor movement reaches a waypoint without overshooting")
	motion_node.queue_free()
	var king_actor: Dictionary = {}
	for actor in developed_kingdom.get("wanderers"):
		if str(actor.get("hero_id", "")) == "malik":
			king_actor = actor
			break
	_check(not king_actor.is_empty() and king_actor.has("patrol"), "King patrol is present in the developed kingdom")
	if not king_actor.is_empty() and king_actor.has("patrol"):
		var king_node: Node3D = king_actor["n"]
		var king_resources := GameState.resources.duplicate(true)
		king_actor["patrol_wait"] = 0.0
		developed_kingdom.call("_tick_patrol", king_actor, 0.1)
		_check(king_node.position.distance_to(king_actor["t"]) > 0.2 and GameState.resources == king_resources, "King selects a patrol destination without changing resources")
	var city_frame_before: Node = developed_kingdom.get("city_frame_root")
	var farm_plot_before := developed_kingdom.find_child("KingdomPlot_gold_mine", true, false)
	GameState.buildings_changed.emit()
	_check(developed_kingdom.get("city_frame_root") == city_frame_before and developed_kingdom.find_child("KingdomPlot_gold_mine", true, false) == farm_plot_before, "Unchanged state reuses city frame and plots")
	_check(int(developed_art.get("gate_watchtowers", 0)) == 0, "Gate watchtowers are absent before construction")
	GameState.buildings["watchtower"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.buildings_changed.emit()
	_check(developed_kingdom.find_child("GateWatchtowerLeft", true, false) != null and developed_kingdom.find_child("GateWatchtowerRight", true, false) != null, "Gate watchtowers appear after construction")
	_check(int(developed_art.get("gate_guards", 0)) == 0, "No gate guards before walls are built")
	GameState.buildings["walls"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.buildings_changed.emit()
	_check(developed_kingdom.find_child("KingdomGateGuardLeft", true, false) != null and developed_kingdom.find_child("KingdomGateGuardRight", true, false) != null, "Gate guards appear after walls are built")
	var patrolling_guards := 0
	for actor in developed_kingdom.get("wanderers"):
		if str(actor.get("kind", "")) == "gate_guard" and actor.has("patrol"):
			patrolling_guards += 1
	_check(patrolling_guards == 2, "Built walls receive two bounded gate patrols")
	_release_test_node(developed_kingdom)
	GameState.reset_new_game()
	for building_id in ["castle", "barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "academy", "hospital", "workshop", "hero_hall", "training_grounds", "walls", "watchtower", "alliance"]:
		var building_node := MeshFactory.make_building(building_id, 3)
		_check(building_node != null and building_node.get_child_count() > 0, "Building model builds: " + building_id)
		if building_id == "barracks":
			_check(building_node.find_child("barracks_training_target", true, false) != null, "Barracks has visible training targets")
		if building_id == "farm":
			_check(building_node.find_child("farm_hay_bale", true, false) != null, "Farm has stored hay bales")
		if building_id == "workshop":
			_check(building_node.find_child("workshop_anvil", true, false) != null, "Workshop has a smithing anvil")
		_release_test_node(building_node)
	_check(GameState.building_level("castle") == 1 and GameState.building_level("farm") == 0, "New game starts castle-only")
	_check(GameState.districts_unlocked == 1, "New game starts as a camp district")
	_check(GameState.is_district_open("farm") and not GameState.is_district_open("academy"), "Academy stays locked until later districts")
	GameState.resources["wood"] = 400
	GameState.resources["stone"] = 400
	GameState.resources["gold"] = 400
	_check(GameState.expand_district() and GameState.districts_unlocked == 2, "Expanding the camp opens the village district")
	GameState.reset_new_game()
	_check(GameState.army_count("swordsman") == 0, "New game begins without a trained garrison")
	_check(bool(GameState.heroes_state["malik"].get("unlocked", false)) and GameState.selected_heroes.has("malik"), "King Malik is the starting playable hero")

	# Tactical formation and role-priority regression checks.
	var legacy_formation_probe := BattleController.new()
	var infantry_slot := legacy_formation_probe._formation_position("infantry", 0, Vector3(-8, 0, 0), 0)
	var archer_slot := legacy_formation_probe._formation_position("archer", 0, Vector3(-8, 0, 0), 0)
	var cavalry_slot := legacy_formation_probe._formation_position("cavalry", 0, Vector3(-8, 0, 0), 0)
	_check(infantry_slot.x > archer_slot.x, "Infantry deploy ahead of ranged support")
	_check(absf(cavalry_slot.z) >= 4.0, "Cavalry deploy on a flank lane")
	legacy_formation_probe.formation_style = "guard"
	var guard_archer := legacy_formation_probe._formation_position("archer", 0, Vector3(-8, 0, 0), 0)
	var guard_infantry := legacy_formation_probe._formation_position("infantry", 0, Vector3(-8, 0, 0), 0)
	_check(guard_archer.x < archer_slot.x and absf(guard_infantry.z) < absf(infantry_slot.z), "Defensive formation protects ranged troops with a tighter line")
	legacy_formation_probe.formation_style = "assault"
	var assault_infantry := legacy_formation_probe._formation_position("infantry", 0, Vector3(-8, 0, 0), 0)
	_check(assault_infantry.x > infantry_slot.x, "Assault formation actually advances the frontline")
	var enemy_assault := legacy_formation_probe._formation_position("infantry", 1, Vector3(8, 0, 0), 0)
	legacy_formation_probe.formation_style = "balanced"
	_check(enemy_assault == legacy_formation_probe._formation_position("infantry", 1, Vector3(8, 0, 0), 0), "Player formation choice does not alter the enemy deployment")
	_check(not Catalog.units["dragon"].get("skill", {}).is_empty(), "Dragon has a data-driven boss ability")
	_check(not Catalog.units["giant"].get("skill", {}).is_empty(), "Giant has a data-driven boss ability")
	_check(Catalog.units.has("ballista") and ModelLibrary.has_unit("ballista"), "Ballista is a playable siege unit")
	_check(Catalog.units.has("ram") and ModelLibrary.has_unit("ram"), "Battering ram is a playable melee siege unit")
	_check(Catalog.units.has("trebuchet") and ModelLibrary.has_unit("trebuchet"), "Trebuchet is a playable siege unit")	
	GameState.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	_check(not GameState.start_training("ballista", 1), "Siege engines require a workshop before training")
	GameState.research_lv["siege_atk"] = 1
	_check(GameState.unit_stat_bonus("siege", "atk") > 1.0, "Siege attack research improves siege units")
	GameState.reset_new_game()
	var cavalry_probe := UnitActor.new()
	var infantry_target := UnitActor.new()
	var archer_target := UnitActor.new()
	add_child(cavalry_probe)
	add_child(infantry_target)
	add_child(archer_target)
	cavalry_probe.role = "cavalry"
	infantry_target.role = "infantry"
	archer_target.role = "archer"
	infantry_target.position = Vector3(3, 0, 0)
	archer_target.position = Vector3(3.5, 0, 0)
	var tactical_brain := UnitBrain.new(cavalry_probe, [], [infantry_target, archer_target], self)
	_check(tactical_brain._select_target() == archer_target, "Cavalry prioritizes exposed ranged targets")
	var guard_probe := UnitActor.new()
	var protected_archer := UnitActor.new()
	var nearby_raider := UnitActor.new()
	var archer_threat := UnitActor.new()
	add_child(guard_probe)
	add_child(protected_archer)
	add_child(nearby_raider)
	add_child(archer_threat)
	guard_probe.role = "infantry"
	guard_probe.position = Vector3.ZERO
	protected_archer.role = "archer"
	protected_archer.attack_range = 7.5
	protected_archer.position = Vector3(8, 0, 0)
	nearby_raider.position = Vector3(3, 0, 0)
	archer_threat.position = Vector3(8.2, 0, 0)
	var guard_brain := UnitBrain.new(guard_probe, [guard_probe, protected_archer], [nearby_raider, archer_threat], self)
	_check(guard_brain._select_target() == archer_threat, "Infantry bodyguards intercept enemies threatening nearby archers")
	var ram_probe := UnitActor.new()
	var gate_probe := UnitActor.new()
	var enemy_probe := UnitActor.new()
	add_child(ram_probe)
	add_child(gate_probe)
	add_child(enemy_probe)
	ram_probe.role = "siege"
	ram_probe.def_id = "ram"
	gate_probe.def_id = "gate"
	gate_probe.role = "structure"
	gate_probe.is_structure = true
	gate_probe.position = Vector3(5, 0, 0)
	enemy_probe.role = "infantry"
	enemy_probe.position = Vector3(3, 0, 0)
	var ram_brain := UnitBrain.new(ram_probe, [], [enemy_probe, gate_probe], self)
	_check(ram_brain._select_target() == gate_probe, "Battering ram prioritizes the enemy gate")
	var siege_probe := BattleController.new()
	var siege_world := Node3D.new()
	add_child(siege_world)
	siege_probe.world_root = siege_world
	var tower_target := UnitActor.new()
	tower_target.team = 0
	tower_target.position = Vector3.ZERO
	siege_world.add_child(tower_target)
	var tower_probe := UnitActor.new()
	tower_probe.position = Vector3(5, 0, 0)
	tower_probe.setup_structure("watchtower_north", 460.0, "watchtower")
	siege_world.add_child(tower_probe)
	siege_probe.player_units = [tower_target]
	siege_probe.enemy_units = [tower_probe]
	siege_probe._tick_defense_towers(0.1)
	var tower_fired := false
	for child in siege_world.get_children():
		if child is Projectile:
			tower_fired = true
	_check(tower_fired, "Enemy watchtower fires a tracking projectile at an approaching unit")
	var obstacle_probe := UnitActor.new()
	obstacle_probe.position = Vector3.ZERO
	siege_world.add_child(obstacle_probe)
	var detour_point := siege_probe.navigation_destination(obstacle_probe, Vector3(10, 0, 0))
	_check(absf(detour_point.z) > 2.5 and absf(detour_point.x - 5.0) < 0.2, "Moving units receive a detour around tower collision space")
	var gate_runner := UnitActor.new()
	gate_runner.team = 0
	gate_runner.role = "infantry"
	gate_runner.move_speed = 3.0
	gate_runner.position = Vector3(3.35, 0, 0)
	siege_world.add_child(gate_runner)
	siege_probe.gate_breached = false
	_check(siege_probe.navigate_unit(gate_runner, Vector3(8, 0, 0), 0.5) and gate_runner.global_position.x <= 3.36, "Infantry waits at intact gate instead of clipping through wall")
	siege_probe.gate_breached = true
	gate_runner.position = Vector3(3.35, 0, 2)
	_check(siege_probe.navigate_unit(gate_runner, Vector3(8, 0, 2), 0.5) and absf(gate_runner.global_position.z) < 2.0, "After gate breach infantry aligns with the opened passage")
	var climbing_cavalry := UnitActor.new()
	climbing_cavalry.team = 0
	climbing_cavalry.role = "cavalry"
	climbing_cavalry.move_speed = 4.0
	var cavalry_lane := -4.8 if int(climbing_cavalry.get_instance_id()) % 2 == 0 else 4.8
	climbing_cavalry.position = Vector3(3.35, 0, cavalry_lane)
	siege_world.add_child(climbing_cavalry)
	siege_probe.gate_breached = false
	siege_probe.navigate_unit(climbing_cavalry, Vector3(8, 0, cavalry_lane), 0.1)
	siege_probe.navigate_unit(climbing_cavalry, Vector3(8, 0, cavalry_lane), 0.5)
	_check(climbing_cavalry.is_climbing and climbing_cavalry.global_position.y > 0.5, "Cavalry visibly climbs the assault ladder over the wall")
	siege_probe.navigate_unit(climbing_cavalry, Vector3(8, 0, cavalry_lane), 1.0)
	_check(not climbing_cavalry.is_climbing and climbing_cavalry.global_position.x >= 6.3, "Climbing cavalry reaches the inner side of the wall")
	_release_test_node(gate_runner)
	_release_test_node(climbing_cavalry)
	_release_test_node(obstacle_probe)
	_release_test_node(tower_target)
	_release_test_node(tower_probe)
	_release_test_node(siege_world)
	var pursuing_infantry := UnitActor.new()
	var distant_enemy := UnitActor.new()
	add_child(pursuing_infantry)
	add_child(distant_enemy)
	pursuing_infantry.team = 0
	pursuing_infantry.role = "infantry"
	pursuing_infantry.move_speed = 3.0
	pursuing_infantry.attack_range = 1.3
	pursuing_infantry.position = Vector3(-8, 0, 0)
	pursuing_infantry.rally = Vector3(-8, 0, 0)
	distant_enemy.team = 1
	distant_enemy.position = Vector3(8, 0, 0)
	pursuing_infantry.target = distant_enemy
	var pursuit_brain := UnitBrain.new(pursuing_infantry, [pursuing_infantry], [distant_enemy], self)
	for _step in 8:
		pursuit_brain.tick(0.5)
	_check(pursuing_infantry.global_position.x > 0.0, "Infantry can pursue distant enemies beyond its formation anchor")
	_release_test_node(pursuing_infantry)
	_release_test_node(distant_enemy)
	_release_test_node(cavalry_probe)
	_release_test_node(guard_probe)
	_release_test_node(protected_archer)
	_release_test_node(nearby_raider)
	_release_test_node(archer_threat)
	_release_test_node(ram_probe)
	_release_test_node(gate_probe)
	_release_test_node(enemy_probe)
	_release_test_node(infantry_target)
	_release_test_node(archer_target)
	_release_test_node(legacy_formation_probe)

	var scenes := [
		"res://scenes/boot.tscn",
		"res://scenes/intro.tscn",
		"res://scenes/name_kingdom.tscn",
		"res://scenes/title.tscn",
		"res://scenes/kingdom.tscn",
		"res://scenes/battle.tscn",
		"res://scenes/campaign.tscn",
		"res://scenes/world_map.tscn",
		"res://scenes/gallery.tscn",
	]
	for path in scenes:
		var packed := load(path) as PackedScene
		_check(packed != null, "Scene resource loads: " + path)
		if packed == null or path == "res://scenes/boot.tscn":
			continue
		if path == "res://scenes/battle.tscn":
			App.pending_battle = {"stage_id": "c1s1", "player": {"swordsman": 2}, "enemy": {"bandit": 2}}
		var instance := packed.instantiate()
		_check(instance != null, "Scene instantiates: " + path)
		if instance == null:
			continue
		add_child(instance)
		await get_tree().process_frame
		instance.queue_free()
		await get_tree().process_frame
		if path == "res://scenes/battle.tscn":
			App.pending_battle = {}

	GameState.reset_new_game()
	GameState.army["swordsman"] = 4
	var home_swords := GameState.army_count("swordsman")
	var blocked := GameState.start_march("village_a", {"swordsman": 1}, [])
	_check(blocked == "", "Locked chapter target rejects march")
	_check(GameState.army_count("swordsman") == home_swords, "Rejected march does not deduct troops")
	_check(GameState.start_march("not_a_real_node", {"swordsman": 1}, []) == "", "Unknown world node rejects march")
	_check(GameState.start_march("oasis", {"swordsman": -1}, []) == "", "Negative troop count rejects march")
	var resource_march := GameState.start_march("oasis", {"swordsman": 1}, [])
	_check(resource_march != "", "Unlocked resource node accepts a valid march")
	GameState.reset_new_game()

	GameState.buildings["hospital"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.army["swordsman"] = 0
	GameState.wounded = {"swordsman": 1}
	GameState._heal_wounded(1.0)
	_check(GameState.army_count("swordsman") == 0 and GameState.wounded_total() == 1, "Hospital keeps fractional healing progress")
	GameState._heal_wounded(6.0)
	_check(GameState.army_count("swordsman") == 1 and GameState.wounded_total() == 0, "Hospital heals after accumulated time")

	GameState.heal_frac = 0.42
	GameState.prod_frac["food"] = 0.37
	var snapshot := GameState.to_save()
	GameState.heal_frac = 0.0
	GameState.prod_frac = {}
	GameState.apply_save(snapshot)
	_check(absf(GameState.heal_frac - 0.42) < 0.001, "Healing fraction survives save and restore")
	_check(absf(float(GameState.prod_frac.get("food", 0.0)) - 0.37) < 0.001, "Production fraction survives save and restore")
	_check(int(snapshot.get("version", 0)) == 10, "Save version is 10")

	GameState.reset_new_game()
	GameState.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	var before := GameState.army_count("swordsman")
	var training_started := GameState.start_training("swordsman", 2)
	_check(training_started, "Training starts when affordable")
	_check(GameState.army_count("swordsman") == before, "Training does not add troops before completion")
	GameState._resolve_timers(GameState.now() + 3600.0)
	_check(GameState.army_count("swordsman") == before + 2, "Completed training adds the selected troop count")

	GameState.reset_new_game()
	_check(bool(GameState.heroes_state["malik"].get("unlocked", false)), "King Malik is already unlocked at the start")
	GameState.apply_battle_outcome(true, {}, "c1s1", 3)
	_check(bool(GameState.heroes_state["malik"].get("unlocked", false)), "First campaign victory unlocks Malik")
	_check(GameState.selected_heroes.has("malik"), "Newly unlocked hero joins the selected team")
	var sword_uid := ""
	var armor_uid := ""
	for item in GameState.inventory:
		if str(item.get("def_id", "")) == "iron_sword":
			sword_uid = str(item.get("uid", ""))
		elif str(item.get("def_id", "")) == "scale_mail":
			armor_uid = str(item.get("uid", ""))
	_check(sword_uid != "" and armor_uid != "", "Starter equipment exists in inventory")
	_check(GameState.equip_item("malik", sword_uid, "weapon"), "Hero can equip a matching weapon")
	_check(GameState.equip_item("malik", armor_uid, "armor"), "Hero can equip matching armor")
	_check(str(GameState.heroes_state["malik"]["gear"].get("weapon", "")) == sword_uid, "Weapon slot stores the equipped item")
	GameState.heroes_state["layla"] = {"unlocked": true, "level": 1, "xp": 0, "gear": {}}
	_check(not GameState.equip_item("layla", sword_uid, "weapon"), "Equipped item cannot be duplicated across heroes")
	_check(not GameState.equip_item("malik", armor_uid, "weapon"), "Equipment cannot be placed in the wrong slot")
	var enemy_probe_controller := BattleController.new()
	enemy_probe_controller.stage_id = "c1s1"
	enemy_probe_controller.world_root = Node3D.new()
	add_child(enemy_probe_controller.world_root)
	enemy_probe_controller._spawn_side({}, 1, Vector3.ZERO, ["malik"])
	var baseline_enemy := Hero.new()
	baseline_enemy.from_state("malik", {"level": 3, "gear": {}})
	var expected_enemy_stats := baseline_enemy.battle_stats()
	_check(enemy_probe_controller.enemy_units.size() == 1 and is_equal_approx(enemy_probe_controller.enemy_units[0].atk, float(expected_enemy_stats["atk"])) and is_equal_approx(enemy_probe_controller.enemy_units[0].defense, float(expected_enemy_stats["def"])), "Enemy hero never inherits the player's equipped items")
	enemy_probe_controller.world_root.queue_free()
	enemy_probe_controller.free()
	GameState.unequip_slot("malik", "weapon")
	_check(str(GameState.find_item(sword_uid).get("equipped_hero", "")) == "", "Unequipping returns the item to inventory")

	GameState.reset_new_game()
	GameState.army["swordsman"] = 4
	GameState.unlocked_stage = "c2s1"
	var army_before_march := GameState.army_count("swordsman")
	var march_id := GameState.start_march("village_a", {"swordsman": 4}, [])
	_check(march_id != "", "Unlocked combat target accepts a march")
	_check(GameState.army_count("swordsman") == army_before_march - 4, "March removes dispatched troops from home army")
	_check(int(GameState.army_away.get("swordsman", 0)) == 4, "Dispatched troops are tracked as away")
	if march_id != "":
		GameState.marches[0]["status"] = "arrived"
		_check(not GameState.begin_march_battle(march_id).is_empty(), "Arrived march can enter battle")
		GameState.apply_battle_outcome(true, {"swordsman": 1}, "c2s1", 2)
		_check(GameState.army_count("swordsman") == army_before_march - 4 and int(GameState.army_away.get("swordsman", 0)) == 3 and str(GameState.march_by_id(march_id).get("status", "")) == "returning", "March survivors remain away during their return journey")
		_check(bool(GameState.occupied.get("village_a", false)), "Successful world battle occupies its target")
		var return_at := float(GameState.march_by_id(march_id).get("return_arrive", 0.0))
		GameState._tick_marches(return_at)
		_check(GameState.army_count("swordsman") == army_before_march - 1, "March victory returns survivors exactly once after travel")
		_check(int(GameState.army_away.get("swordsman", 0)) == 0 and GameState.marches.is_empty(), "Returning march clears away army and mission")

	GameState.reset_new_game()
	GameState.army["swordsman"] = 4
	GameState.unlocked_stage = "c2s1"
	var defeat_home := GameState.army_count("swordsman")
	var defeat_march := GameState.start_march("village_a", {"swordsman": 4}, [])
	if defeat_march != "":
		GameState.marches[0]["status"] = "arrived"
		GameState.begin_march_battle(defeat_march)
		GameState.apply_battle_outcome(false, {"swordsman": 4}, "c2s1", 0)
		_check(GameState.army_count("swordsman") == defeat_home - 4, "Defeated march does not return lost troops")
		_check(int(GameState.army_away.get("swordsman", 0)) == 0 and GameState.marches.is_empty(), "Defeat clears the march and away count")
		_check(not bool(GameState.occupied.get("village_a", false)), "Defeat does not occupy the target")

	# A home campaign and an away army are different transactions, including
	# after restoring an interrupted in-battle march from a save.
	GameState.reset_new_game()
	GameState.army["swordsman"] = 10
	GameState.unlocked_stage = "c2s1"
	var isolated_march := GameState.start_march("village_a", {"swordsman": 4}, [])
	_check(isolated_march != "", "Context isolation probe can dispatch an army")
	if isolated_march != "":
		GameState.marches[0]["status"] = "arrived"
		GameState.begin_march_battle(isolated_march)
		GameState.apply_campaign_battle_outcome(false, {"swordsman": 2}, "c1s1", 0)
		_check(GameState.army_count("swordsman") == 4 and int(GameState.army_away.get("swordsman", 0)) == 4 and not GameState.march_by_id(isolated_march).is_empty(), "Home campaign losses cannot consume or return an unrelated march")
		var wounded_before := int(GameState.wounded.get("swordsman", 0))
		GameState.apply_march_battle_outcome(false, {"swordsman": 99}, "c1s1", 0, isolated_march)
		_check(not GameState.march_by_id(isolated_march).is_empty() and int(GameState.wounded.get("swordsman", 0)) == wounded_before, "Wrong stage cannot settle a march")
		GameState.apply_march_battle_outcome(false, {"swordsman": 99}, "c2s1", 0, isolated_march)
		_check(GameState.army_count("swordsman") == 4 and GameState.march_by_id(isolated_march).is_empty() and int(GameState.wounded.get("swordsman", 0)) - wounded_before <= 4, "March casualties are capped to troops actually sent")
		var wounded_after := GameState.wounded.duplicate(true)
		GameState.apply_march_battle_outcome(false, {"swordsman": 4}, "c2s1", 0, isolated_march)
		_check(GameState.wounded == wounded_after and GameState.army_count("swordsman") == 4, "A completed march outcome cannot be applied twice")
		App.pending_battle = {"sentinel": true}
		App.go_battle({"march_id": isolated_march, "stage_id": "c2s1", "player": {"swordsman": 99}})
		_check(App.pending_battle.has("sentinel"), "A finished march cannot be retried with stale troops")
		App.pending_battle = {}

	GameState.reset_new_game()
	GameState.army["swordsman"] = 4
	# Isolate cargo accounting from separately tested quest rewards.
	GameState.quest_claimed["q_world_gather"] = true
	GameState.daily_day = QuestManager.snapshot_day()
	GameState.daily_claimed["d_world_gather"] = true
	var gold_before_gather := int(GameState.resources.get("gold", 0))
	var gather_home := GameState.army_count("swordsman")
	var gather_id := GameState.start_march("oasis", {"swordsman": 1}, [])
	if gather_id != "":
		GameState.marches[0]["status"] = "arrived"
		_check(GameState.begin_march_battle(gather_id).is_empty(), "A resource-only march cannot enter a fake battle")
		var gathered := GameState.gather_arrived(gather_id)
		_check(int(gathered.get("gold", 0)) == 20, "One soldier reserves only its carrying capacity")
		_check(int(GameState.resources.get("gold", 0)) == gold_before_gather and GameState.army_count("swordsman") == gather_home - 1, "Collection does not instantly grant cargo or return troops")
		_check(int(GameState.resource_node_stock("oasis").get("gold", 0)) == 60 and GameState.gather_arrived(gather_id).is_empty(), "Finite stock is reserved once")
		var gather_finish := float(GameState.march_by_id(gather_id)["gather_finish"])
		var return_finish := float(GameState.march_by_id(gather_id)["return_arrive"])
		GameState._tick_marches(gather_finish - 0.01)
		_check(str(GameState.march_by_id(gather_id).get("status", "")) == "gathering", "Army stays at the node until collection completes")
		GameState._tick_marches(gather_finish)
		_check(str(GameState.march_by_id(gather_id).get("status", "")) == "returning" and GameState.has_active_march(), "Collected cargo travels home on a timed return")
		var gather_save := GameState.to_save().duplicate(true)
		GameState.apply_save(gather_save)
		_check(str(GameState.march_by_id(gather_id).get("status", "")) == "returning" and int(GameState.resource_node_stock("oasis").get("gold", 0)) == 60, "Cargo and depleted node survive save/load")
		GameState._tick_marches(return_finish)
		_check(int(GameState.resources.get("gold", 0)) == gold_before_gather + 20 and GameState.army_count("swordsman") == gather_home and GameState.march_by_id(gather_id).is_empty(), "Cargo and troops arrive home together")
		GameState._tick_marches(return_finish + 1.0)
		_check(int(GameState.resources.get("gold", 0)) == gold_before_gather + 20 and GameState.army_count("swordsman") == gather_home, "Return cannot duplicate troops or cargo")

	GameState.reset_new_game()
	var gold_before := int(GameState.resources.get("gold", 0))
	GameState.apply_battle_outcome(false, {}, "c1s1", 0)
	_check(int(GameState.resources.get("gold", 0)) == gold_before and not GameState.campaign_stars.has("c1s1"), "Defeat grants no campaign reward")
	GameState.apply_battle_outcome(true, {}, "c1s1", 3)
	_check(GameState.campaign_stars.get("c1s1", 0) == 3, "Victory records campaign stars")
	_check(GameState.unlocked_stage == "c1s2", "Victory unlocks the next campaign stage")
	var gold_after_first := int(GameState.resources.get("gold", 0))
	GameState.apply_battle_outcome(true, {}, "c1s1", 3)
	_check(int(GameState.resources.get("gold", 0)) == gold_after_first, "Repeat victory does not grant campaign rewards again")
	_check(Catalog.next_stage("c1s5") == "c2s1", "Campaign stages follow numeric chapter order")
	_check(not ProgressRules.feature_open("heroes", {"c1s1_stars": 0, "castle": 2, "barracks": 1}), "Heroes stay gated without first win")
	_check(ProgressRules.feature_open("heroes", {"c1s1_stars": 1, "castle": 1, "barracks": 1}), "Heroes open after first campaign win")

	var impact_probe := Node3D.new()
	add_child(impact_probe)
	MeshFactory.spawn_boulder_impact(impact_probe, Vector3.ZERO)
	_check(impact_probe.get_child_count() >= 4, "Catapult impact creates a ground shock ring and dust puffs")
	impact_probe.queue_free()
	var ring_probe := Node3D.new()
	add_child(ring_probe)
	CombatVfx._shock_ring(ring_probe, Vector3.ZERO, Color(0.9, 0.55, 0.2), 5.0)
	var shock_mesh := ring_probe.get_child(0) as MeshInstance3D
	_check(shock_mesh != null and shock_mesh.mesh is TorusMesh, "Combat shockwave is a hollow torus ring, not a solid disc")
	if shock_mesh and shock_mesh.mesh is TorusMesh:
		var torus := shock_mesh.mesh as TorusMesh
		_check(torus.outer_radius > torus.inner_radius and torus.inner_radius > 0.0, "Shockwave ring has a measurable hollow centre")
	ring_probe.queue_free()
	var aoe_probe := Node3D.new()
	add_child(aoe_probe)
	MeshFactory.spawn_skill_burst(aoe_probe, Vector3.ZERO, Color(1.0, 0.55, 0.15), "aoe")
	_check(aoe_probe.get_child_count() >= 10, "AOE skill burst layers ring, pillars, sparks and crater")
	aoe_probe.queue_free()
	for skill_kind in ["heal", "shield", "buff", "charge"]:
		var skill_probe := Node3D.new()
		add_child(skill_probe)
		CombatVfx.skill_burst(skill_probe, Vector3.ZERO, Color(0.3, 0.72, 0.95), skill_kind, Vector3.LEFT)
		_check(skill_probe.get_child_count() >= 4, "%s skill has a layered visual burst" % skill_kind)
		if skill_kind == "buff":
			_check(skill_probe.find_child("buff_orbit", true, false) != null, "Buff creates a dedicated rotating orbit pivot")
		skill_probe.queue_free()
	var camera_probe := IsoCamera.new()
	add_child(camera_probe)
	camera_probe.punch(0.4)
	_check(camera_probe._shake >= 0.4, "Hero skill punch activates camera shake")
	camera_probe._process(0.1)
	_check(camera_probe._shake < 0.4, "Camera shake decays smoothly after the punch")
	camera_probe.queue_free()
	var saved_quality := str(GameState.settings.get("quality", "med"))
	GameState.settings["quality"] = "low"
	_check(CombatVfx._budget() == 4 and CombatVfx.trail_interval() >= 1.0, "Low quality uses the smallest VFX and disables projectile trails")
	var low_trail_probe := Node3D.new()
	add_child(low_trail_probe)
	CombatVfx.trail_ghost(low_trail_probe, Vector3.ZERO, "arrow")
	_check(low_trail_probe.get_child_count() == 0, "Low quality does not allocate trail meshes")
	low_trail_probe.queue_free()
	GameState.settings["quality"] = "med"
	_check(CombatVfx._budget() == 8 and is_equal_approx(CombatVfx.trail_interval(), 0.085), "Medium quality uses the balanced VFX budget")
	var trail_probe := Node3D.new()
	add_child(trail_probe)
	CombatVfx.trail_ghost(trail_probe, Vector3.ZERO, "arrow")
	var pooled_trail := trail_probe.get_child(0) as MeshInstance3D
	var pooled_trail_id := pooled_trail.get_instance_id() if pooled_trail else 0
	await get_tree().create_timer(0.26).timeout
	CombatVfx.trail_ghost(trail_probe, Vector3.ONE, "boulder")
	_check(trail_probe.get_child_count() == 1 and pooled_trail != null and pooled_trail.get_instance_id() == pooled_trail_id, "Projectile trail reuses its mesh and material after fade")
	_check(pooled_trail != null and is_equal_approx((pooled_trail.mesh as SphereMesh).radius, 0.14), "Reused trail updates its shape for boulder projectiles")
	trail_probe.queue_free()
	GameState.settings["quality"] = "high"
	_check(CombatVfx._budget() == 12 and is_equal_approx(CombatVfx.trail_interval(), 0.045), "High quality enables the richer VFX budget")
	GameState.settings["quality"] = saved_quality

	var bolt := Projectile.new()
	add_child(bolt)
	bolt.launch("magic", 0, 12.0, null, Vector3(0, 1, 0))
	var bolt_vis := bolt.find_child("bolt", true, false) as Node3D
	var visual_id := bolt_vis.get_instance_id() if bolt_vis else 0
	var magic_visual := bolt_vis.get_node_or_null("magic_visual") as Node3D if bolt_vis else null
	var arrow_visual := bolt_vis.get_node_or_null("arrow_visual") as Node3D if bolt_vis else null
	var boulder_visual := bolt_vis.get_node_or_null("boulder_visual") as Node3D if bolt_vis else null
	_check(bolt_vis != null and bolt_vis.get_child_count() >= 3, "Projectile prebuilds reusable arrow, magic and boulder visuals")
	_check(magic_visual != null and magic_visual.visible and arrow_visual != null and not arrow_visual.visible, "Magic projectile selects only its own visual")
	bolt.launch("arrow", 0, 8.0, null, Vector3(0, 1, 0))
	_check(bolt_vis != null and bolt_vis.get_instance_id() == visual_id and arrow_visual.visible and not magic_visual.visible, "Switching projectile kind reuses its visual container")
	var arrow_tip := arrow_visual.get_node_or_null("tip") as MeshInstance3D if arrow_visual else null
	var arrow_cone := arrow_tip.mesh as CylinderMesh if arrow_tip else null
	var cone_arrays := arrow_cone.get_mesh_arrays() if arrow_cone else []
	var cone_vertices: PackedVector3Array = cone_arrays[Mesh.ARRAY_VERTEX] if not cone_arrays.is_empty() else PackedVector3Array()
	var cone_apex := Vector3.ZERO
	for vertex in cone_vertices:
		if Vector2(vertex.x, vertex.z).length() < 0.001 and absf(vertex.y) > absf(cone_apex.y):
			cone_apex = vertex
	var world_apex_direction := arrow_tip.transform.basis * cone_apex.normalized() if arrow_tip and cone_apex.length() > 0.001 else Vector3.ZERO
	_check(arrow_tip != null and world_apex_direction.dot(Vector3.FORWARD) > 0.99, "Arrowhead's actual cone apex points along the projectile's forward -Z axis")
	bolt.launch("boulder", 0, 18.0, null, Vector3(0, 1, 0))
	_check(boulder_visual != null and boulder_visual.visible and bolt_vis.get_instance_id() == visual_id, "Boulder projectile switches visuals without rebuilding meshes")
	bolt.queue_free()
	var lost_target := UnitActor.new()
	add_child(lost_target)
	lost_target.global_position = Vector3(10, 0, 0)
	var continuing_bolt := Projectile.new()
	add_child(continuing_bolt)
	continuing_bolt.launch("arrow", 0, 8.0, lost_target, Vector3.ZERO)
	_check(continuing_bolt.global_transform.basis.z.dot(continuing_bolt.velocity.normalized()) < -0.99, "Projectile visual faces its initialized target heading")
	lost_target.alive = false
	var before_lost_target_step := continuing_bolt.global_position
	continuing_bolt._process(0.016)
	_check(continuing_bolt.velocity.length() > 0.0 and continuing_bolt.global_position != before_lost_target_step, "Projectile continues on its last heading when the target dies")
	continuing_bolt.queue_free()
	var orphan_bolt := Projectile.new()
	add_child(orphan_bolt)
	orphan_bolt.launch("arrow", 0, 8.0, null, Vector3.ZERO)
	orphan_bolt._process(0.016)
	_check(orphan_bolt.in_pool and not orphan_bolt.visible, "Projectile without a target retires instead of remaining motionless")
	lost_target.queue_free()
	var pool_world := Node3D.new()
	add_child(pool_world)
	var pool_ctrl := BattleController.new()
	pool_ctrl.world_root = pool_world
	var dummy_target := UnitActor.new()
	dummy_target.team = 1
	pool_world.add_child(dummy_target)
	dummy_target.position = Vector3(4, 0, 0)
	pool_ctrl._launch_projectile("arrow", 0, 8.0, dummy_target, Vector3(0, 1, 0))
	var pooled: Projectile = null
	for child in pool_world.get_children():
		if child is Projectile:
			pooled = child as Projectile
			break
	_check(pooled != null and pooled.visible, "Battle controller launches a live tracking projectile")
	var pooled_id := pooled.get_instance_id() if pooled else 0
	var pooled_visual_id := pooled.find_child("bolt", true, false).get_instance_id() if pooled and pooled.find_child("bolt", true, false) else 0
	if pooled:
		pooled._retire()
	_check(pool_ctrl._proj_pool.size() == 1 and pooled != null and pooled.in_pool, "Retired projectile enters the bounded reuse pool")
	pool_ctrl._launch_projectile("magic", 0, 12.0, dummy_target, Vector3(0, 1, 0))
	var reused: Projectile = null
	for child in pool_world.get_children():
		if child is Projectile and (child as Projectile).visible:
			reused = child as Projectile
			break
	var reused_visual := reused.find_child("bolt", true, false) if reused else null
	_check(reused != null and reused.get_instance_id() == pooled_id, "Projectile pool reuses the same projectile node")
	_check(reused_visual != null and reused_visual.get_instance_id() == pooled_visual_id, "Projectile pool reuses the same visual mesh hierarchy")
	if reused:
		reused.set_process(false)
		reused.recycler = Callable()
	for i in range(29):
		var overflow_projectile := Projectile.new()
		pool_world.add_child(overflow_projectile)
		overflow_projectile.in_pool = true
		overflow_projectile.recycler = Callable(pool_ctrl, "_recycle_projectile")
		pool_ctrl._recycle_projectile(overflow_projectile)
	_check(pool_ctrl._proj_pool.size() == 28, "Projectile recycler enforces its hard 28-node pool cap")
	var unique_pool_ids: Dictionary = {}
	for pooled_item in pool_ctrl._proj_pool:
		unique_pool_ids[(pooled_item as Projectile).get_instance_id()] = true
	_check(unique_pool_ids.size() == pool_ctrl._proj_pool.size(), "Projectile pool never stores duplicate node references")
	pool_world.queue_free()
	_release_test_node(pool_ctrl)

	var home_cam := IsoCamera.new()
	add_child(home_cam)
	home_cam.set_home(Vector3(2, 0, 3), 20.0)
	home_cam.focus = Vector3(10, 0, 10)
	home_cam.distance = 40.0
	home_cam.recenter(true)
	_check(home_cam.focus.is_equal_approx(Vector3(2, 0, 3)) and is_equal_approx(home_cam.distance, 20.0), "Instant recenter restores the camera home pose")
	home_cam.focus = Vector3(8, 0, -4)
	home_cam.distance = 36.0
	home_cam.recenter(false)
	home_cam._process(1.0)
	_check(home_cam.focus.distance_to(home_cam.home_focus) < 0.2 and absf(home_cam.distance - 20.0) < 0.5, "Animated recenter eases back to the keep")
	home_cam.focus = Vector3.ZERO
	home_cam._pan_by_screen_delta(Vector2(100, 0))
	var drag_focus := home_cam.focus
	_check(drag_focus.length() > 0.1, "Camera drag helper pans the world focus")
	home_cam._process(0.08)
	_check(home_cam.focus.distance_to(drag_focus) > 0.001, "Camera pan keeps moving with inertial glide")
	var pinch_cam := IsoCamera.new()
	add_child(pinch_cam)
	var pinch_start := pinch_cam.distance
	var finger_a := InputEventScreenTouch.new()
	finger_a.index = 0
	finger_a.position = Vector2(300, 300)
	finger_a.pressed = true
	pinch_cam._unhandled_input(finger_a)
	var finger_b := InputEventScreenTouch.new()
	finger_b.index = 1
	finger_b.position = Vector2(400, 300)
	finger_b.pressed = true
	pinch_cam._unhandled_input(finger_b)
	var pinch_drag := InputEventScreenDrag.new()
	pinch_drag.index = 1
	pinch_drag.position = Vector2(450, 300)
	pinch_cam._unhandled_input(pinch_drag)
	_check(pinch_cam.distance < pinch_start, "Native two-finger pinch zooms the camera in")
	pinch_cam._finish_touch(0)
	_check(pinch_cam._touches.size() == 1 and pinch_cam._dragging and is_equal_approx(pinch_cam._pinch, 0.0), "Releasing one finger keeps the remaining drag without a tap")
	var gui_consumed_release := InputEventScreenTouch.new()
	gui_consumed_release.index = 1
	gui_consumed_release.position = Vector2(450, 300)
	gui_consumed_release.pressed = false
	pinch_cam._input(gui_consumed_release)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(pinch_cam._touches.is_empty() and not pinch_cam._dragging, "GUI-consumed release clears a stuck touch gesture")
	var orphan_drag := InputEventScreenDrag.new()
	orphan_drag.index = 9
	orphan_drag.position = Vector2(500, 300)
	pinch_cam._unhandled_input(orphan_drag)
	_check(pinch_cam._touches.is_empty(), "A drag without a captured press cannot start a ghost gesture")
	# A queued GUI cleanup belongs only to the gesture that ended, even when
	# the OS reuses a touch index or mouse press before deferred calls run.
	pinch_cam._unhandled_input(finger_a)
	var reused_release := InputEventScreenTouch.new()
	reused_release.index = 0
	reused_release.pressed = false
	pinch_cam._input(reused_release)
	pinch_cam._unhandled_input(reused_release)
	pinch_cam._unhandled_input(finger_a)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(pinch_cam._touches.has(0) and pinch_cam._dragging, "Deferred release cannot cancel a reused touch index")
	pinch_cam._finish_touch(0)
	var finger_c := InputEventScreenTouch.new()
	finger_c.index = 2
	finger_c.position = Vector2(600, 300)
	finger_c.pressed = true
	pinch_cam._unhandled_input(finger_a)
	pinch_cam._unhandled_input(finger_b)
	pinch_cam._unhandled_input(finger_c)
	pinch_cam._finish_touch(0)
	_check(is_equal_approx(pinch_cam._pinch, 200.0) and pinch_cam._moved >= 18.0, "Three-to-two finger transition resets the pinch baseline")
	pinch_cam._finish_touch(1)
	pinch_cam._finish_touch(2)
	var mouse_press := InputEventMouseButton.new()
	mouse_press.button_index = MOUSE_BUTTON_LEFT
	mouse_press.position = Vector2(500, 300)
	mouse_press.pressed = true
	var mouse_release := InputEventMouseButton.new()
	mouse_release.button_index = MOUSE_BUTTON_LEFT
	mouse_release.position = mouse_press.position
	mouse_release.pressed = false
	pinch_cam._unhandled_input(mouse_press)
	pinch_cam._input(mouse_release)
	pinch_cam._unhandled_input(mouse_release)
	pinch_cam._unhandled_input(mouse_press)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(pinch_cam._dragging, "Deferred mouse release cannot cancel a new drag")
	pinch_cam._finish_mouse_drag()
	var accidental_taps := [0]
	pinch_cam.world_tapped.connect(func(_point): accidental_taps[0] += 1)
	var orphan_mouse_release := InputEventMouseButton.new()
	orphan_mouse_release.button_index = MOUSE_BUTTON_LEFT
	orphan_mouse_release.position = Vector2(500, 300)
	orphan_mouse_release.pressed = false
	pinch_cam._unhandled_input(orphan_mouse_release)
	_check(accidental_taps[0] == 0, "Mouse release without a world press cannot tap the kingdom")
	_release_test_node(pinch_cam)
	home_cam.double_tap_recenter = true
	home_cam.focus = Vector3(5, 0, 5)
	home_cam._last_tap_ms = Time.get_ticks_msec()
	home_cam._last_tap_pos = Vector2(10, 10)
	home_cam._emit_tap(Vector2(14, 12))
	_check(home_cam._recenter_t > 0.0, "Double-tap recenters the kingdom camera")
	home_cam.double_tap_recenter = false
	home_cam._recenter_t = 0.0
	home_cam.focus = Vector3(5, 0, 5)
	home_cam._last_tap_ms = Time.get_ticks_msec()
	home_cam._last_tap_pos = Vector2(10, 10)
	home_cam._emit_tap(Vector2(14, 12))
	_check(is_equal_approx(home_cam._recenter_t, 0.0), "Battle taps do not steal the army move with a recenter")
	home_cam.queue_free()
	var touch_btn := UIKit.gold_button("x", 40)
	_check(touch_btn.custom_minimum_size.x >= 56.0 and touch_btn.custom_minimum_size.y >= 56.0, "Gold buttons keep a 56px touch target")
	_release_test_node(touch_btn)
	# The headless runner cannot reproduce Android's OS-level touch-to-mouse
	# conversion or reliably dispatch synthetic pointer events through the GUI.
	# Keep the project configuration assertion here; validate real button taps on-device.
	_check(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false)), "Android touch-to-mouse emulation is enabled in project settings")
	var icon_btn := UIKit.icon_button("!")
	_check(icon_btn.custom_minimum_size.y >= 56.0, "Nav icons keep a thumb-sized hit area")
	_release_test_node(icon_btn)
	var meter := App.overlay.get_node_or_null("PerformanceMeter")
	_check(meter != null, "App overlay hosts the FPS / quality meter")
	var q_saved := str(GameState.settings.get("quality", "med"))
	var fps_saved: bool = bool(GameState.settings.get("show_fps", true))
	GameState.settings["quality"] = "low"
	App._apply_quality()
	_check(Engine.max_fps == 30, "Low quality caps FPS at 30")
	GameState.settings["quality"] = "med"
	App._apply_quality()
	_check(Engine.max_fps == 30, "Medium quality uses a refresh-compatible 30 FPS thermal budget")
	GameState.settings["quality"] = "high"
	App._apply_quality()
	_check(Engine.max_fps == 60, "High quality allows 60 FPS")
	GameState.settings["show_fps"] = false
	if meter:
		meter._process(0.0)
		_check(not meter.visible, "Settings can hide the FPS meter")
		GameState.settings["show_fps"] = true
		meter._process(0.0)
		_check(meter.visible, "FPS meter is on for device profiling")
	GameState.settings["quality"] = q_saved
	GameState.settings["show_fps"] = fps_saved
	App._apply_quality()

	# Release test-created nodes and static model/material caches before exit.
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	ModelLibrary._cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	await get_tree().process_frame
	# --- Audit regression: unified battle time (pause/speed) ---
	var bc := BattleController.new()
	bc.running = true
	bc.speed = 3.0
	_check(is_equal_approx(bc.combat_delta(0.1), 0.3), "combat_delta scales with battle speed")
	bc.running = false
	_check(bc.combat_delta(0.1) == 0.0, "combat_delta freezes while paused")
	_release_test_node(bc)

	# --- Audit regression: white flash never corrupts shared materials ---
	var ua := UnitActor.new()
	add_child(ua)
	var shared := MeshFactory.mat(Color(0.2, 0.4, 0.6), 0.0, 0.4)
	var original_color := shared.albedo_color
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = shared
	ua.add_child(mi)
	ua._pulse_white(0.05)
	ua._pulse_white(0.05)
	_check(shared.albedo_color == original_color, "white flash never writes to shared cached material")
	_release_test_node(ua)

	# --- Audit regression: monster training API guard ---
	GameState.reset_new_game()
	GameState.buildings["barracks"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.resources = {"food": 99999, "wood": 99999, "stone": 99999, "iron": 99999, "gold": 99999, "gems": 99}
	_check(not GameState.start_training("dragon", 1), "monsters cannot be trained via API")
	_check(not GameState.start_training("bandit", 1), "bandits cannot be trained via API")

	# Grades are actual training requirements, not visual labels; existing
	# troops are never removed when their recruitment building is unavailable.
	GameState.army["crossbow"] = 2
	var grade_resources := GameState.resources.duplicate(true)
	_check(not GameState.start_training("crossbow", 1) and GameState.resources == grade_resources and GameState.army_count("crossbow") == 2, "Grade-two training is locked without charging or removing existing troops")
	_check(int(GameState.training_missing_requirements("crossbow").get("barracks", 0)) == 2, "Grade-two recruitment reports the barracks requirement")
	GameState.buildings["barracks"]["level"] = 3
	_check(GameState.training_missing_requirements("mage").has("academy") and GameState.training_missing_requirements("trebuchet").has("workshop"), "Elite magic and siege grades require their specialist buildings")
	GameState.buildings["academy"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	GameState.buildings["workshop"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	var all_recruitable := true
	for unit_id in Catalog.units:
		var unit: Dictionary = Catalog.units[unit_id]
		if float(unit.get("train_time", 0.0)) <= 0.0:
			continue
		var before_count := GameState.army_count(str(unit_id))
		if not GameState.start_training(str(unit_id), 1):
			all_recruitable = false
			break
		GameState._resolve_timers(GameState.now() + 100000.0)
		if GameState.army_count(str(unit_id)) != before_count + 1:
			all_recruitable = false
			break
	_check(all_recruitable, "Every trainable grade completes a real training timer with its buildings")
	GameState.reset_new_game()
	GameState.resources = {"food": 99999, "wood": 99999, "stone": 99999, "iron": 99999, "gold": 99999, "gems": 99}

	# --- Audit regression: heal cost actually scales ---
	GameState.wounded = {"swordsman": 10}
	var hc_a := GameState.heal_cost_now()
	GameState.wounded = {"swordsman": 20}
	var hc_b := GameState.heal_cost_now()
	_check(int(hc_b["food"]) == int(hc_a["food"]) * 2, "heal cost scales with wounded count")
	GameState.wounded = {}

	# --- Audit regression: tutorial survives a freed kingdom host ---
	var host := CanvasLayer.new()
	add_child(host)
	TutorialDirector.attach_kingdom(null, host)
	_release_test_node(host)
	GameState.tutorial_done = false
	GameState.tutorial_step = ProgressRules.step_index("win_first")
	TutorialDirector.notify_battle(true, "c1s1")
	_check(GameState.tutorial_step > ProgressRules.step_index("win_first"), "tutorial advances after battle with freed HUD host")
	GameState.reset_new_game()
	TutorialDirector.skip()
	_check(GameState.tutorial_done, "Skipping tutorial marks guidance complete")
	_check(GameState.building_level("castle") == 1 and GameState.building_level("farm") == 1 and GameState.building_level("barracks") == 0 and GameState.building_level("lumber") == 0, "Skipping tutorial grants only a farm")
	_check(GameState.army_count("swordsman") == 0, "Skipping tutorial does not grant a prebuilt army")
	GameState.reset_new_game()

	# --- Phase 1: mesh-merge API remains (implementation is CI-safe) ---
	var merge_probe := Node3D.new()
	MeshFactory.merge_sibling_meshes(merge_probe, 3)
	_check(merge_probe.get_child_count() == 0, "static mesh merger API is callable and safe on an empty root")
	_release_test_node(merge_probe)
	MeshFactory.set_quality("med")
	MeshFactory.reset_torch_budget(2)
	var t1 := MeshFactory.make_torch()
	var t2 := MeshFactory.make_torch()
	var t3 := MeshFactory.make_torch()
	var lights := 0
	for torch in [t1, t2, t3]:
		for child in torch.get_children():
			if child is OmniLight3D:
				lights += 1
	_check(lights == 2, "torch light budget stops at the reset cap")
	_release_test_node(t1)
	_release_test_node(t2)
	_release_test_node(t3)

	var badge := MeshFactory.make_count_badge(12, Color(0.18, 0.48, 0.88))
	add_child(badge)
	_check(badge.name == "count_badge", "troop blob has a count badge")
	var has_tail := false
	for ch in badge.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is CylinderMesh:
			var cyl := (ch as MeshInstance3D).mesh as CylinderMesh
			if cyl.top_radius < 0.05 and absf((ch as MeshInstance3D).rotation_degrees.x) >= 170.0:
				has_tail = true
	_check(has_tail, "badge has a pointer tail")
	_release_test_node(badge)
	var shadow := MeshFactory.make_blob_shadow(0.4)
	add_child(shadow)
	_check(shadow.name == "blob_shadow", "troop blob has a blob shadow")
	_release_test_node(shadow)
	var impostor := MeshFactory.make_unit_impostor("swordsman", 0)
	add_child(impostor)
	var quads := 0
	for ch in impostor.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is QuadMesh:
			quads += 1
	_check(quads == 2, "impostor two quads")
	_release_test_node(impostor)
	var pal := MeshFactory.make_palisade_ring(4.0, 4.0, 12, 1.2)
	add_child(pal)
	_check(pal.get_child_count() > 4, "palisade ring builds posts and a gate")
	_release_test_node(pal)
	var ghost := MeshFactory.make_monster("ghost")
	add_child(ghost)
	_check(ghost.get_child_count() > 3, "ghost fallback has a white body")
	_release_test_node(ghost)
	var hand := MeshFactory.make_point_hand()
	add_child(hand)
	_check(hand.name == "point_hand", "tutorial pointing hand exists")
	_release_test_node(hand)
	var host3 := Node3D.new()
	add_child(host3)
	for i in 16:
		MeshFactory.pickup_float(host3, Vector3.ZERO, "+1")
	var pool: Array = host3.get_meta("pickup_float_pool", [])
	_check(pool.size() <= 12, "pickup floater pool is capped")
	_release_test_node(host3)
	_check(Catalog.units.has("ghost"), "catalog includes original ghost unit")
	var every_catalog_visual_valid := true
	for unit_id in Catalog.units:
		var catalog_visual_id := str((Catalog.units[unit_id] as Dictionary).get("visual", ""))
		var visual_node := MeshFactory.make_unit(catalog_visual_id, 0, false)
		var valid := visual_node != null and visual_node.get_child_count() > 0
		every_catalog_visual_valid = every_catalog_visual_valid and valid
		if visual_node:
			_release_test_node(visual_node)
	_check(every_catalog_visual_valid, "every Catalog unit visual builds through GLB or fallback")
	var ghost_visual := MeshFactory.make_unit("ghost", 0, false)
	_check(ghost_visual != null and ghost_visual.get_child_count() > 0 and str(ghost_visual.get_meta("malek_source", "")) == "fallback", "ghost uses a valid procedural fallback without ghost.glb")
	if ghost_visual:
		_release_test_node(ghost_visual)
	var ksrc := FileAccess.get_file_as_string("res://scripts/kingdom/KingdomController.gd")
	_check(ksrc.find("\"warehouse\": Vector3(-9.8, 0, 6.6)") >= 0, "warehouse slot sits outside the castle pad")
	_check(ksrc.find("\"hospital\": Vector3(9.8, 0, 6.6)") >= 0, "hospital slot sits outside the castle pad")
	_check(ksrc.find("\"walls\": Vector3(0, 0, 11)") >= 0, "walls slot sits outside the castle pad")

	# --- Regression: overlapping hit flashes restore the true instance material ---
	var flash_unit := UnitActor.new()
	add_child(flash_unit)
	var flash_mesh := MeshInstance3D.new()
	flash_mesh.mesh = BoxMesh.new()
	var flash_base := StandardMaterial3D.new()
	flash_base.albedo_color = Color(0.18, 0.32, 0.48)
	flash_mesh.material_override = flash_base
	flash_unit.add_child(flash_mesh)
	flash_unit._pulse_white(0.06)
	flash_unit._pulse_white(0.16)
	await get_tree().create_timer(0.08).timeout
	_check(flash_mesh.material_override != flash_base, "older flash tween cannot restore a newer flash early")
	await get_tree().create_timer(0.12).timeout
	# Timers and tween callbacks run in different phases. Allow the restoration
	# callback to complete under software rendering before inspecting material.
	for frame in 24:
		if flash_mesh.material_override == flash_base:
			break
		await get_tree().process_frame
	_check(flash_mesh.material_override == flash_base, "overlapping flashes restore the original per-unit material")
	_release_test_node(flash_unit)

	# --- Regression: direct skill calls cannot change combat state while paused ---
	var paused_battle := BattleController.new()
	var paused_caster := UnitActor.new()
	var paused_victim := UnitActor.new()
	paused_caster.skill = {"kind": "aoe", "radius": 8.0, "power": 2.0}
	paused_caster.atk = 100.0
	paused_caster.team = 0
	paused_victim.team = 1
	paused_victim.hp = 100.0
	paused_victim.max_hp = 100.0
	paused_battle.player_units = [paused_caster]
	paused_battle.enemy_units = [paused_victim]
	paused_battle.world_root = Node3D.new()
	var victim_hp_before := paused_victim.hp
	paused_battle.cast_skill(paused_caster)
	_check(is_equal_approx(paused_victim.hp, victim_hp_before), "paused battle rejects direct skill damage")
	_release_test_node(paused_battle)
	_release_test_node(paused_caster)
	_release_test_node(paused_victim)

	# Large armies retain their actual strength and casualties even when the
	# visual actor budget is lower than the number of soldiers.
	var squad_probe := BattleController.new()
	squad_probe.world_root = Node3D.new()
	add_child(squad_probe.world_root)
	squad_probe.spawn_plan_player = {"swordsman": 100, "archer": 3}
	squad_probe._spawn_side(squad_probe.spawn_plan_player, 0, Vector3.ZERO, [])
	var represented := 0
	var total_swords := 0
	var sample_squad: UnitActor = null
	for member in squad_probe.player_units:
		represented += member.squad_size
		if member.def_id == "swordsman":
			total_swords += member.squad_size
			if member.squad_size > 1:
				sample_squad = member
	_check(represented == 103 and total_swords == 100 and squad_probe.player_units.size() <= 22, "Large deployment represents every soldier with bounded actor count")
	if sample_squad != null:
		_check(is_equal_approx(sample_squad.max_hp, sample_squad.member_max_hp * sample_squad.squad_size), "Squad durability scales with the soldiers represented")
		var target_dummy := UnitActor.new()
		target_dummy.team = 1
		target_dummy.hp = 1000000.0
		target_dummy.max_hp = 1000000.0
		squad_probe.world_root.add_child(target_dummy)
		squad_probe.rng.seed = 99
		squad_probe.resolve_attack(sample_squad, target_dummy)
		var full_damage := 1000000.0 - target_dummy.hp
		target_dummy.hp = 1000000.0
		sample_squad.hp = sample_squad.member_max_hp
		squad_probe.rng.seed = 99
		squad_probe.resolve_attack(sample_squad, target_dummy)
		var one_damage := 1000000.0 - target_dummy.hp
		_check(is_equal_approx(full_damage, one_damage * sample_squad.squad_size), "Squad attack scales with surviving soldiers, not visual model count")
		sample_squad.hp = sample_squad.max_hp - sample_squad.member_max_hp - 1.0
		_check(sample_squad.living_squad_members() == sample_squad.squad_size - 1 and int(squad_probe.actual_losses().get("swordsman", 0)) == 1, "Partial squad damage records actual fallen soldiers")
		sample_squad.alive = false
		squad_probe._on_died(sample_squad)
		_check(int(squad_probe.actual_losses().get("swordsman", 0)) == sample_squad.squad_size, "Destroyed squad losses are counted exactly once")
	squad_probe.world_root.queue_free()
	squad_probe.free()

	# Ranged hero area skills must hit the enemy group, not the empty ground
	# around a backline caster, and must not spend cooldown without a target.
	var skill_battle := BattleController.new()
	skill_battle.running = true
	skill_battle.world_root = Node3D.new()
	add_child(skill_battle.world_root)
	var ranged_hero := UnitActor.new()
	ranged_hero.def_id = "layla"
	ranged_hero.team = 0
	ranged_hero.is_hero = true
	ranged_hero.attack_range = 8.0
	ranged_hero.atk = 10.0
	ranged_hero.skill = {"kind": "aoe", "radius": 2.0, "power": 1.0, "cooldown": 12.0}
	var skill_target := UnitActor.new()
	skill_target.team = 1
	skill_target.hp = 100.0
	skill_target.max_hp = 100.0
	var skill_neighbor := UnitActor.new()
	skill_neighbor.team = 1
	skill_neighbor.hp = 100.0
	skill_neighbor.max_hp = 100.0
	skill_battle.world_root.add_child(ranged_hero)
	skill_battle.world_root.add_child(skill_target)
	skill_battle.world_root.add_child(skill_neighbor)
	skill_target.position = Vector3(12, 0, 0)
	skill_neighbor.position = Vector3(13, 0, 0)
	skill_battle.player_units = [ranged_hero]
	skill_battle.enemy_units = [skill_target, skill_neighbor]
	skill_battle.cast_skill(ranged_hero)
	_check(is_equal_approx(ranged_hero.skill_cd, 0.0) and is_equal_approx(skill_target.hp, 100.0), "Ranged area skill keeps its cooldown when no enemy is in range")
	skill_target.position = Vector3(7, 0, 0)
	skill_neighbor.position = Vector3(8.5, 0, 0)
	skill_battle.cast_skill(ranged_hero)
	_check(skill_target.hp < 100.0 and skill_neighbor.hp < 100.0 and ranged_hero.skill_cd > 0.0, "Ranged area skill damages the target and nearby enemies")
	skill_battle.world_root.queue_free()
	skill_battle.free()

	# --- Regression: high-frequency spray effects reuse a bounded particle pool ---
	var vfx_host := Node3D.new()
	add_child(vfx_host)
	CombatVfx._spray(vfx_host, Vector3.ZERO, Color(1.0, 0.5, 0.2), 6)
	var first_pool: Array = vfx_host.get_meta("combat_vfx_particle_pool", [])
	var first_pool_size := first_pool.size()
	_check(first_pool_size == 6, "first spray creates its six pooled particles")
	await get_tree().create_timer(0.42).timeout
	CombatVfx._spray(vfx_host, Vector3.ZERO, Color(0.2, 0.6, 1.0), 6)
	var second_pool: Array = vfx_host.get_meta("combat_vfx_particle_pool", [])
	_check(second_pool.size() == first_pool_size, "subsequent spray reuses particles without allocating more nodes")
	_release_test_node(vfx_host)

	# --- Phase 0a: imported/locomotion clips loop linearly ---
	var loop_host := Node3D.new()
	add_child(loop_host)
	var loop_ap := AnimationPlayer.new()
	loop_ap.name = "AnimationPlayer"
	loop_host.add_child(loop_ap)
	var loop_lib := AnimationLibrary.new()
	var walk_clip := Animation.new()
	walk_clip.loop_mode = Animation.LOOP_NONE
	loop_lib.add_animation("walk", walk_clip)
	var attack_clip := Animation.new()
	attack_clip.loop_mode = Animation.LOOP_LINEAR
	loop_lib.add_animation("attack", attack_clip)
	loop_ap.add_animation_library("", loop_lib)
	ModelLibrary._loop_clips(loop_host)
	_check(walk_clip.loop_mode == Animation.LOOP_LINEAR, "walk loop_mode LINEAR")
	_check(attack_clip.loop_mode == Animation.LOOP_NONE, "attack clip stays one-shot")
	_release_test_node(loop_host)
	# Rider clips are sometimes namespaced by the imported glTF animation library.
	var rider_probe := UnitActor.new()
	var rider_probe_anim := AnimationPlayer.new()
	var rider_probe_library := AnimationLibrary.new()
	rider_probe_library.add_animation("Walking_A", Animation.new())
	rider_probe_library.add_animation("1H_Melee_Attack_Chop", Animation.new())
	rider_probe_library.add_animation("Hit_A", Animation.new())
	rider_probe_library.add_animation("Death_A", Animation.new())
	rider_probe_anim.add_animation_library("horse", rider_probe_library)
	rider_probe.add_child(rider_probe_anim)
	rider_probe.rider_anim = rider_probe_anim
	add_child(rider_probe)
	rider_probe._anim_limbs(true)
	_check(rider_probe_anim.current_animation == "horse/Walking_A", "Mounted rider resolves namespaced GLB locomotion clips even without a root animation player")
	rider_probe.play_clip("attack")
	_check(rider_probe_anim.current_animation == "horse/1H_Melee_Attack_Chop", "Mounted rider plays namespaced attack clip without root animation player")
	rider_probe.play_clip("hurt")
	_check(rider_probe_anim.current_animation == "horse/Hit_A", "Mounted rider plays namespaced hit-reaction clip")
	_check(rider_probe._play_rider_animation("death"), "Mounted rider resolves namespaced death clip")
	_check(rider_probe_anim.current_animation == "horse/Death_A", "Mounted rider plays namespaced death clip")
	_release_test_node(rider_probe)

	# --- Phase 0b: HP bar recolors a duplicated per-unit material ---
	var bar_unit := UnitActor.new()
	add_child(bar_unit)
	var bar_rng := RandomNumberGenerator.new()
	bar_unit.setup("swordsman", 0, {"hp": 100, "atk": 10, "range": 1.2, "visual": "swordsman"}, bar_rng)
	var mats_before := MeshFactory._mats.size()
	for i in 24:
		bar_unit.hp = 100.0 - float(i) * 3.0
		bar_unit._refresh_bar()
	_check(MeshFactory._mats.size() == mats_before, "_mats size stable across many _refresh_bar calls")
	_release_test_node(bar_unit)

	# --- Phase 0c: one-shot clips are not overwritten next frame ---
	var vic := UnitActor.new()
	add_child(vic)
	var vic_rng := RandomNumberGenerator.new()
	vic.setup("swordsman", 0, {"hp": 100, "visual": "swordsman"}, vic_rng)
	vic.play_clip("victory")
	_check(vic._clip_lock >= 1.0, "victory clip lock lasts at least 1s")
	var locked := ""
	if vic.anim:
		locked = vic.anim.current_animation
	vic.state = UnitActor.ST_MOVE
	vic._anim_limbs(true)
	_check(vic.anim != null and vic.anim.current_animation == locked and locked != "", "victory clip persists while locked")
	_release_test_node(vic)

	# --- Phase 0d: fallback walk spine matches CharacterFactory rest pose ---
	var walk_rig := CharacterFactory.build("swordsman", Color(0.10, 0.32, 0.32))
	add_child(walk_rig)
	var walk_ap := walk_rig.get_node("anim") as AnimationPlayer
	var walk_anim: Animation = walk_ap.get_animation("malek/walk") if walk_ap else null
	var spine_y := -1.0
	if walk_anim:
		for ti in walk_anim.get_track_count():
			if str(walk_anim.track_get_path(ti)).find("spine:position") >= 0:
				spine_y = (walk_anim.track_get_key_value(ti, 0) as Vector3).y
				break
	_check(is_equal_approx(spine_y, 0.70), "walk spine baseline matches CharacterFactory")
	_release_test_node(walk_rig)

	# --- Phase 0e: attack cooldown honors Catalog stats ---
	var cd_unit := UnitActor.new()
	add_child(cd_unit)
	cd_unit.setup("swordsman", 0, {"hp": 100, "range": 1.2, "cd": 2.5, "visual": "swordsman"}, RandomNumberGenerator.new())
	_check(is_equal_approx(cd_unit.attack_cd, 2.5), "attack_cd honors Catalog cd")
	_release_test_node(cd_unit)
	var cd_hero := UnitActor.new()
	add_child(cd_hero)
	cd_hero.setup("malik", 0, {"hp": 100, "range": 1.4, "cd": 2.0, "is_hero": true, "visual": "hero_malik"}, RandomNumberGenerator.new())
	_check(is_equal_approx(cd_hero.attack_cd, 1.8), "hero attack_cd applies 0.9 multiplier")
	_release_test_node(cd_hero)

	# --- Phase 1b: fallback units merge descendant meshes per rig node ---
	var fb := CharacterFactory.build("swordsman", Color(0.10, 0.32, 0.32))
	add_child(fb)
	var live_mi := 0
	for item in fb.find_children("*", "MeshInstance3D", true, false):
		if not (item as MeshInstance3D).is_queued_for_deletion():
			live_mi += 1
	_check(live_mi > 0 and live_mi <= 20, "fallback unit MeshInstance3D count drops")
	_check(fb.find_child("weapon", true, false) != null, "fallback weapon node remains")
	_check(fb.find_child("anim", true, false) != null, "fallback anim remains after merge")
	_release_test_node(fb)

	# --- Phase 2a: authored troop dye masks keep player/enemy cloth distinct ---
	var pcol := MeshFactory.hero_color("hero_malik", 0)
	var ecol := MeshFactory.hero_color("hero_malik", 1)
	_check(pcol != ecol, "enemy vs player fallback colors differ")
	var ally_soldier := MeshFactory.make_unit("swordsman", 0, false)
	var foe_soldier := MeshFactory.make_unit("swordsman", 1, false)
	var ally_mat: StandardMaterial3D = null
	var foe_mat: StandardMaterial3D = null
	var independent_surface_materials := false
	var ally_dyed := false
	var foe_dyed := false
	var dyes_differ := false
	var team_colors_opaque := true
	var dye_uv2_found := false
	if ally_soldier and foe_soldier:
		var ally_meshes := ally_soldier.find_children("*", "MeshInstance3D", true, false)
		var foe_meshes := foe_soldier.find_children("*", "MeshInstance3D", true, false)
		for mesh_index in range(mini(ally_meshes.size(), foe_meshes.size())):
			var ally_mi := ally_meshes[mesh_index] as MeshInstance3D
			var foe_mi := foe_meshes[mesh_index] as MeshInstance3D
			if ally_mi == null or foe_mi == null or ally_mi.mesh == null or foe_mi.mesh == null:
				continue
			var surface_count := mini(ally_mi.mesh.get_surface_count(), foe_mi.mesh.get_surface_count())
			for surface_index in range(surface_count):
				var ally_active := ally_mi.get_active_material(surface_index) as StandardMaterial3D
				var foe_active := foe_mi.get_active_material(surface_index) as StandardMaterial3D
				if ally_mat == null and ally_active != null:
					ally_mat = ally_active
				if foe_mat == null and foe_active != null:
					foe_mat = foe_active
				if ally_active != null and foe_active != null and ally_active != foe_active:
					independent_surface_materials = true
				var ally_arrays := ally_mi.mesh.surface_get_arrays(surface_index)
				var foe_arrays := foe_mi.mesh.surface_get_arrays(surface_index)
				if ally_arrays.size() <= Mesh.ARRAY_COLOR or foe_arrays.size() <= Mesh.ARRAY_COLOR:
					continue
				if not (ally_arrays[Mesh.ARRAY_COLOR] is PackedColorArray) or not (foe_arrays[Mesh.ARRAY_COLOR] is PackedColorArray):
					continue
				var ally_colors: PackedColorArray = ally_arrays[Mesh.ARRAY_COLOR]
				var foe_colors: PackedColorArray = foe_arrays[Mesh.ARRAY_COLOR]
				var vertex_count := mini(ally_colors.size(), foe_colors.size())
				if ally_arrays.size() > Mesh.ARRAY_TEX_UV2 and ally_arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
					var dye_uvs: PackedVector2Array = ally_arrays[Mesh.ARRAY_TEX_UV2]
					for dye_uv in dye_uvs:
						if dye_uv.x > 0.001:
							dye_uv2_found = true
							break
				for color_index in range(vertex_count):
					var ally_color: Color = ally_colors[color_index]
					var foe_color: Color = foe_colors[color_index]
					if ally_color.a < 0.999 or foe_color.a < 0.999:
						team_colors_opaque = false
					if ally_color.b > ally_color.r + 0.05:
						ally_dyed = true
					if foe_color.r > foe_color.b + 0.05:
						foe_dyed = true
					if ally_color != foe_color:
						dyes_differ = true
	_check(ally_mat != null and foe_mat != null and independent_surface_materials, "enemy soldier keeps independent per-surface material instances")
	_check(ally_dyed, "player soldier cloth reads blue")
	_check(foe_dyed, "enemy soldier cloth reads red")
	_check(dyes_differ, "team vertex colors are independent")
	_check(dye_uv2_found, "faction dye weights are carried in UV2 rather than opacity")
	_check(team_colors_opaque, "player and enemy troop vertex colors remain fully opaque")
	if ally_soldier:
		_release_test_node(ally_soldier)
	if foe_soldier:
		_release_test_node(foe_soldier)
	_check(Catalog.heroes.has("malik") and Catalog.heroes.has("layla") and Catalog.heroes.size() >= 6, "six-hero catalog remains intact")
	var old_save := GameState.to_save().duplicate(true)
	old_save["selected_heroes"] = ["malik", "layla", "layla", "wardun", "faris", "not_a_hero"]
	old_save["heroes_state"]["layla"] = {"unlocked": true, "level": 2, "xp": 10, "gear": {}, "skill_lv": 1}
	old_save["heroes_state"]["wardun"] = {"unlocked": true, "level": 3, "xp": 5, "gear": {}, "skill_lv": 1}
	old_save["heroes_state"]["faris"] = {"unlocked": true, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1}
	old_save["heroes_state"]["zahra"] = {"unlocked": false, "level": 1, "xp": 0, "gear": {}, "skill_lv": 1}
	GameState.apply_save(old_save)
	_check(GameState.active_selected_heroes() == ["malik", "layla", "wardun"], "old saves restore unlocked heroes without duplicates and respect the three-hero cap")
	_check(GameState.selectable_hero_ids().has("faris") and not GameState.selectable_hero_ids().has("zahra"), "only unlocked catalog heroes can be selected")
	_check(int(GameState.heroes_state["layla"]["level"]) == 2 and int(GameState.heroes_state["layla"]["xp"]) == 10, "restored hero progression survives save load")
	var hero_config_probe := BattleController.new()
	hero_config_probe.configure({"stage_id": "c1s1", "heroes": ["malik", "layla", "layla", "wardun", "faris", "zahra"]})
	_check(hero_config_probe.deploy_heroes == ["malik", "layla", "wardun"], "battle deployment rejects duplicates, locked heroes and excess heroes")
	hero_config_probe.free()
	GameState.army["swordsman"] = 6
	_check(GameState.start_march("oasis", {"swordsman": 1}, ["malik", "malik"]) == "", "A march rejects duplicate heroes without spending troops")
	_check(GameState.start_march("oasis", {"swordsman": 1}, ["zahra"]) == "" and GameState.army_count("swordsman") == 6, "Locked heroes cannot be sent on a march")
	var hero_march := GameState.start_march("oasis", {"swordsman": 1}, ["malik"])
	_check(hero_march != "" and GameState.hero_is_away("malik") and not GameState.available_selected_heroes().has("malik"), "Dispatched heroes are unavailable to a home campaign")
	var home_battle_probe := BattleController.new()
	home_battle_probe.configure({"stage_id": "c1s1", "heroes": ["malik", "layla"]})
	_check(home_battle_probe.deploy_heroes == ["layla"], "An away hero cannot be deployed in a simultaneous home battle")
	home_battle_probe.free()
	var malik_before: Dictionary = GameState.heroes_state["malik"].duplicate(true)
	var layla_before: Dictionary = GameState.heroes_state["layla"].duplicate(true)
	GameState.campaign_stars.erase("c1s1")
	GameState.apply_campaign_battle_outcome(true, {}, "c1s1", 1)
	_check(GameState.heroes_state["malik"] == malik_before and GameState.heroes_state["layla"] != layla_before, "Home victory awards XP only to available selected heroes")
	GameState.reset_new_game()

	# --- Audit regression: naming confirm actually advances on tap ---
	GameState.kingdom_named = false
	GameState.player_name = ""
	App.setup()
	App._sanitize_input_blockers()
	var naming: Node = load("res://scenes/name_kingdom.tscn").instantiate()
	add_child(naming)
	await get_tree().process_frame
	_check(naming != null, "naming screen present at boot")
	if naming:
		var btn: Button = null
		for c in naming.find_children("*", "Button", true, false):
			btn = c
		_check(btn != null, "naming confirm button exists")
		if btn:
			_check(btn.custom_minimum_size.y >= 56.0, "confirm touch target >= 56px")
			var overlay_blocked := false
			for layer in get_tree().root.get_children():
				if layer is CanvasLayer:
					for cc in layer.get_children():
						if cc is ColorRect and cc.visible and cc.mouse_filter != Control.MOUSE_FILTER_IGNORE:
							overlay_blocked = true
			_check(not overlay_blocked, "no visible blocking ColorRect overlay")
			GameState.kingdom_named = false
			btn.pressed.emit()
			_check(GameState.kingdom_named == true, "confirm tap names kingdom and advances")
		_release_test_node(naming)
	await App._fade_to(0.0)
	_check(App.fade != null and App.fade.visible == false, "fade hidden at alpha 0")
	_check(App.fade != null and App.fade.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fade ignores input")
	var ksrc_hud := FileAccess.get_file_as_string("res://scripts/kingdom/KingdomController.gd")
	_check(ksrc_hud.find("root.mouse_filter = Control.MOUSE_FILTER_IGNORE") >= 0, "kingdom HUD root ignores taps")
	GameState.reset_new_game()
	SaveSystem.save_game()

	# Release every test-owned scene child before dropping shared caches. The
	# earlier mid-suite cleanup is not sufficient: later tests create more
	# imported character materials and faction-dyed meshes.
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	# BuildingNode owns a separate template cache of extracted meshes and
	# materials. Clear it before the lower-level material caches so it cannot
	# keep imported texture resources alive after the test-owned nodes are gone.
	BuildingNode._template_cache.clear()
	BuildingNode._scorch_cache.clear()
	BuildingNode._white_tex = null
	BuildingNode._window_material = null
	ModelLibrary._cache.clear()
	ModelLibrary._surface_mat_cache.clear()
	ModelLibrary._dyed_cache.clear()
	ModelLibrary._grime_cache.clear()
	ModelLibrary._prestige_cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	MeshFactory._box_meshes.clear()
	# Let GLES3 retire the resources whose final references were just released.
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	if failures == 0:
		print("RUNTIME_SCENE_TESTS_PASSED")
	else:
		push_error("RUNTIME_SCENE_TESTS_FAILED=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
