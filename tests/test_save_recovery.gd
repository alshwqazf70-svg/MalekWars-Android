extends SceneTree

# Destructive test: CI MUST provide a fresh, dedicated XDG_DATA_HOME.
const SAVE_PATH := "user://malek_wars_save.json"
const BACKUP_PATH := "user://malek_wars_save.bak"

var state
var save_system
var failures := 0
var checks := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("SAVE_RECOVERY_FAILED: " + message)


func _run() -> void:
	if OS.get_environment("MALEK_TEST_ISOLATED_SAVE") != "1":
		push_error("SAVE_RECOVERY_FAILED: isolated test environment is required")
		quit(1)
		return
	state = root.get_node("GameState")
	save_system = root.get_node("SaveSystem")
	state.reset_new_game()
	state.tutorial_done = true
	state.player_name = "نسخة سليمة"
	state.buildings["castle"]["level"] = 3
	state.buildings["farm"] = {"level": 1, "pending_level": 2, "busy_until": state.now() + 3600.0}
	state.training = {"unit": "swordsman", "count": 6, "finish_at": state.now() + 3600.0}
	save_system.save_game()
	check(save_system._is_valid_save_file(SAVE_PATH), "primary saved")
	state.player_name = "النسخة التالية"
	state.buildings["castle"]["level"] = 5
	save_system.save_game()
	check(save_system._is_valid_save_file(BACKUP_PATH), "previous save retained as backup")
	var corrupt := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	check(corrupt != null, "can simulate a damaged primary in isolated data")
	if corrupt == null:
		quit(1)
		return
	corrupt.store_string("{broken json")
	corrupt.close()
	save_system.load_game()
	check(state.player_name == "نسخة سليمة" and state.building_level("castle") == 3, "load recovers original backup rather than resetting")
	check(state.building_level("farm") == 1 and int(state.buildings["farm"].get("pending_level", 0)) == 2, "pending construction survives recovery")
	check(str(state.training.get("unit", "")) == "swordsman" and int(state.training.get("count", 0)) == 6, "pending training survives recovery")
	check(save_system._is_valid_save_file(SAVE_PATH) and save_system._is_valid_save_file(BACKUP_PATH), "recovery leaves valid primary and backup")
	var restored: Variant = save_system._read_json(SAVE_PATH)
	check(typeof(restored) == TYPE_DICTIONARY and str(restored.get("player_name", "")) == "نسخة سليمة", "recovered state persisted")
	var structurally_bad := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	check(structurally_bad != null, "can simulate structurally damaged JSON")
	if structurally_bad != null:
		structurally_bad.store_string(JSON.stringify({"version": 4, "buildings": "not a dictionary"}))
		structurally_bad.close()
		check(not save_system._is_valid_save_file(SAVE_PATH), "valid JSON with invalid state types is rejected")
		save_system.load_game()
		check(state.building_level("castle") == 3 and state.player_name == "نسخة سليمة", "structural damage also recovers backup")
		check(save_system._is_valid_save_file(BACKUP_PATH), "structural recovery preserves backup")
	# Both copies damaged: never overwrite them with a fresh game.
	var bad_primary := "{bad primary"
	var bad_backup := "{bad backup"
	var primary_file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	primary_file.store_string(bad_primary)
	primary_file.close()
	var backup_file := FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
	backup_file.store_string(bad_backup)
	backup_file.close()
	save_system.load_game()
	check(str(save_system.load_error) != "", "unrecoverable damage blocks loading")
	save_system.save_game()
	check(FileAccess.get_file_as_string(SAVE_PATH) == bad_primary and FileAccess.get_file_as_string(BACKUP_PATH) == bad_backup, "automatic saves preserve both damaged files")
	var newer: Dictionary = state.to_save().duplicate(true)
	newer["version"] = int(newer.get("version", 4)) + 1
	var newer_file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	newer_file.store_string(JSON.stringify(newer))
	newer_file.close()
	var original_newer := FileAccess.get_file_as_string(SAVE_PATH)
	save_system.load_game()
	check(str(save_system.load_error) != "", "newer save version blocks this older build")
	save_system.save_game()
	check(FileAccess.get_file_as_string(SAVE_PATH) == original_newer and FileAccess.get_file_as_string(BACKUP_PATH) == bad_backup, "newer save and backup remain untouched")
	# A future version can change even currently mandatory field types. It must
	# not be mistaken for corruption and replaced with an older valid backup.
	var good_backup: Dictionary = state.to_save().duplicate(true)
	good_backup["version"] = state.SAVE_VERSION
	var good_backup_text := JSON.stringify(good_backup)
	backup_file = FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
	backup_file.store_string(good_backup_text)
	backup_file.close()
	var future_schema := JSON.stringify({"version": state.SAVE_VERSION + 1, "buildings": ["future schema"]})
	primary_file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	primary_file.store_string(future_schema)
	primary_file.close()
	save_system.load_game()
	check(str(save_system.load_error).contains("أحدث"), "newer primary with an incompatible schema is recognized before recovery")
	save_system.save_game()
	check(FileAccess.get_file_as_string(SAVE_PATH) == future_schema and FileAccess.get_file_as_string(BACKUP_PATH) == good_backup_text, "newer incompatible primary and older valid backup remain byte-for-byte unchanged")
	# The same protection applies if the only readable copy is a newer backup.
	primary_file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	primary_file.store_string(bad_primary)
	primary_file.close()
	backup_file = FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
	backup_file.store_string(future_schema)
	backup_file.close()
	save_system.load_game()
	check(str(save_system.load_error).contains("أحدث"), "newer incompatible backup is recognized before structural validation")
	check(FileAccess.get_file_as_string(SAVE_PATH) == bad_primary and FileAccess.get_file_as_string(BACKUP_PATH) == future_schema, "newer backup and damaged primary are not overwritten")
	print("SAVE_RECOVERY_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("SAVE_RECOVERY_PASSED")
	quit(0 if failures == 0 else 1)
