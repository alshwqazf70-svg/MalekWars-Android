extends Node

const PATH := "user://malek_wars_save.json"
var _autosave_acc := 0.0


func _process(delta: float) -> void:
	GameState.tick(delta)
	_autosave_acc += delta
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_game()


func load_game() -> void:
	if not FileAccess.file_exists(PATH):
		GameState.reset_new_game()
		save_game()
		return
	var txt := FileAccess.get_file_as_string(PATH)
	var data: Variant = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Save corrupt; starting a new profile.")
		GameState.reset_new_game()
		save_game()
		return
	GameState.apply_save(data)
	GameState.apply_offline_progress()
	save_game()


func save_game() -> void:
	GameState.last_tick_unix = GameState.now()
	GameState.settings["lang"] = Loc.lang
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(GameState.to_save()))


func wipe() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	GameState.reset_new_game()
	save_game()
