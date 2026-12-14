extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state = root.get_node_or_null("GameState")
	if state == null:
		push_error("GameState autoload is unavailable")
		quit(1)
		return
	state.reset_new_game()
	var packed := load("res://scenes/kingdom.tscn") as PackedScene
	if packed == null:
		push_error("kingdom.tscn did not load")
		quit(1)
		return
	var kingdom := packed.instantiate()
	root.add_child(kingdom)
	await create_timer(1.0).timeout
	if not is_instance_valid(kingdom) or kingdom.find_child("starter_keep_body", true, false) == null:
		push_error("starter headquarters was not created")
		quit(1)
		return
	kingdom.free()
	print("KINGDOM_SCENE_SMOKE_PASSED")
	quit(0)
