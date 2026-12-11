extends SceneTree

## Loads scenes and the bundled Arabic font. Requires --path to the project.


func _initialize() -> void:
	var failed := 0
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Regular.ttf"), "arabic regular font")
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Bold.ttf"), "arabic bold font")
	failed += _ok(FileAccess.file_exists("res://assets/fonts/NotoNaskhArabic-Bold.ttf"), "arabic naskh font")
	var ff := FontFile.new()
	var err := ff.load_dynamic_font("res://assets/fonts/NotoSansArabic-Regular.ttf")
	if err != OK:
		ff.data = FileAccess.get_file_as_bytes("res://assets/fonts/NotoSansArabic-Regular.ttf")
	failed += _ok(err == OK or ff.data.size() > 1000, "arabic font loads")
	failed += _ok(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")), "touch emulates mouse clicks")
	failed += _ok(FileAccess.file_exists("res://assets/materials/stone_wall.jpg"), "stone albedo")
	failed += _ok(FileAccess.file_exists("res://assets/materials/grass_ground.jpg"), "grass albedo")
	failed += _ok(FileAccess.file_exists("res://assets/materials/dirt_path.jpg"), "dirt albedo")
	failed += _ok(ArtMaterials.ground_splat("med") != null, "ground splat material")
	var kingdom: Node = load("res://scenes/kingdom.tscn").instantiate()
	root.add_child(kingdom)
	var names := PackedStringArray()
	var plaza_uses_stone := false
	var giant_road := false
	var building_roads := 0
	var walk: Array[Node] = [kingdom]
	while not walk.is_empty():
		var node: Node = walk.pop_back()
		names.append(str(node.name))
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if str(node.name) == "plaza" and mesh_instance.material_override is StandardMaterial3D:
				var tex := (mesh_instance.material_override as StandardMaterial3D).albedo_texture
				plaza_uses_stone = tex != null and str(tex.resource_path).ends_with("stone_wall.jpg")
			if mesh_instance.mesh is PlaneMesh:
				var plane := mesh_instance.mesh as PlaneMesh
				if plane.size.y >= 50.0 and plane.size.x >= 4.0 and mesh_instance.position.y > -0.1:
					giant_road = true
				if plane.size.x <= 1.3 and plane.size.y >= 4.0:
					building_roads += 1
		for child in node.get_children():
			walk.append(child)
	var joined := ",".join(names)
	print("KINGDOM_SCENE_NODE_NAMES ", joined)
	failed += _ok(joined.contains("kingdom_pond"), "kingdom.tscn contains kingdom_pond")
	failed += _ok(joined.contains("well") and joined.contains("cart") and joined.contains("market_stall"), "kingdom.tscn contains well/cart/stall")
	failed += _ok(joined.contains("barrel") and joined.contains("crate"), "kingdom.tscn contains barrel and crate")
	failed += _ok(plaza_uses_stone, "kingdom.tscn plaza albedo is stone_wall.jpg")
	failed += _ok(building_roads >= 8, "kingdom.tscn has building dirt roads")
	failed += _ok(not giant_road, "kingdom.tscn has no hovering full-length dirt plane")
	kingdom.free()
	failed += _ok(FileAccess.file_exists("res://preview/img/castle.jpg"), "preview castle still")
	var mounted_knight := ModelLibrary.instance_unit("knight")
	failed += _ok(mounted_knight != null, "authored mounted knight GLB loads")
	if mounted_knight:
		var knight_skeleton := ModelLibrary.find_skel(mounted_knight)
		failed += _ok(knight_skeleton != null and knight_skeleton.find_bone("horse") >= 0, "knight has a horse skeleton")
		failed += _ok(knight_skeleton != null and knight_skeleton.find_bone("head") >= 0, "mounted knight has a rider skeleton")
		mounted_knight.free()
	var faris_model := ModelLibrary.instance_unit("hero_faris")
	failed += _ok(faris_model != null, "mounted hero Faris GLB loads")
	if faris_model:
		var faris_skeleton := ModelLibrary.find_skel(faris_model)
		failed += _ok(faris_skeleton != null and faris_skeleton.find_bone("horse") >= 0, "hero Faris has a horse skeleton")
		faris_model.free()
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
		"res://scripts/combat/BattleController.gd",
		"res://scripts/combat/Projectile.gd",
		"res://scripts/ai/UnitBrain.gd",
		"res://scripts/ai/BossBrain.gd",
		"res://scripts/units/UnitActor.gd",
	]:
		var script_resource := load(script_path)
		failed += _ok(script_resource != null, "script compiles: %s" % script_path)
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
	if failed == 0:
		print("SCENE_TESTS_PASSED")
	else:
		print("SCENE_TESTS_FAILED=%d" % failed)
	quit(0 if failed == 0 else 1)


func _ok(cond: bool, name: String) -> int:
	if cond:
		print("PASS ", name)
		return 0
	print("FAIL ", name)
	return 1
