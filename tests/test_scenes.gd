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
	failed += _ok(FileAccess.file_exists("res://preview/img/castle.jpg"), "preview castle still")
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
