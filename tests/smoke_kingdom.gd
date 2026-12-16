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
		# DIAG: the smoke check only sees the end state, so print why the handcrafted
		# keep is missing: starter mode, castle level, art quality and the actual
		# node names the castle visual was built from.
		var castle_visual: Node = kingdom.find_child("KingdomBuilding_castle", true, false) if is_instance_valid(kingdom) else null
		var names := PackedStringArray()
		if castle_visual != null:
			for entry in castle_visual.find_children("*", "", true, false):
				names.append(str(entry.name))
		print("DIAG smoke starter_mode=", kingdom.get("starter_visuals_active") if is_instance_valid(kingdom) else "n/a",
				" castle_level=", state.building_level("castle"), " quality=", state.quality(),
				" castle_visual=", castle_visual != null, " names=", ",".join(names))
		push_error("starter headquarters was not created")
		quit(1)
		return
	kingdom.free()
	print("KINGDOM_SCENE_SMOKE_PASSED")
	quit(0)
