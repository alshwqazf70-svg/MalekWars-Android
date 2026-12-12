extends Node

const PATH := "user://malek_wars_save.json"
const PATH_TMP := "user://malek_wars_save.tmp"
const PATH_BAK := "user://malek_wars_save.bak"
var _autosave_acc := 0.0


func _process(delta: float) -> void:
	GameState.tick(delta)
	_autosave_acc += delta
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_game()


func load_game() -> void:
	var data: Variant = _read_json(PATH)
	if typeof(data) != TYPE_DICTIONARY:
		data = _read_json(PATH_BAK)
	if typeof(data) != TYPE_DICTIONARY:
		GameState.reset_new_game()
		save_game()
		return
	GameState.apply_save(data)
	GameState.apply_offline_progress()
	save_game()


func _read_json(p: String) -> Variant:
	if not FileAccess.file_exists(p):
		return null
	# Silent validation: JSON.parse_string() prints an engine ERROR on failure,
	# which the CI awk filter treats as a test failure even for expected
	# negative-path probes. JSON.new().parse() reports errors without printing.
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK:
		return null
	return j.data


func save_game() -> void:
	GameState.last_tick_unix = GameState.now()
	GameState.settings["lang"] = "ar"
	var txt := JSON.stringify(GameState.to_save())
	var f := FileAccess.open(PATH_TMP, FileAccess.WRITE)
	if f == null:
		push_warning("تعذر كتابة الحفظ: %s" % FileAccess.get_open_error())
		return
	f.store_string(txt)
	f.flush()
	f.close()
	if FileAccess.file_exists(PATH):
		DirAccess.copy_absolute(PATH, PATH_BAK)
	DirAccess.rename_absolute(PATH_TMP, PATH)


func wipe() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	GameState.reset_new_game()
	save_game()
