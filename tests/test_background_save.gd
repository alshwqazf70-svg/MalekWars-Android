extends SceneTree

var failures := 0


func _initialize() -> void:
	var state = root.get_node("GameState")
	var save_system = root.get_node("SaveSystem")
	state.reset_new_game()
	state.player_name = "قبل الخلفية"
	save_system.save_game()
	state.player_name = "بعد الخلفية"
	save_system._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	var parser := JSON.new()
	var error := parser.parse(FileAccess.get_file_as_string("user://malek_wars_save.json"))
	var passed := error == OK and str(parser.data.get("player_name", "")) == "بعد الخلفية"
	if passed:
		print("BACKGROUND_SAVE_PASSED")
	else:
		failures += 1
		push_error("BACKGROUND_SAVE_FAILED: pause notification did not persist current state")
	quit(failures)
