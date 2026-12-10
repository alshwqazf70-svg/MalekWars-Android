extends Node

func _ready() -> void:
	call_deferred("_capture_siege_views")


func _capture_siege_views() -> void:
	App.setup()
	GameState.reset_new_game()
	var battle := load("res://scenes/battle.tscn").instantiate() as BattleController
	if battle == null:
		push_error("Could not instantiate battle scene for visual capture")
		get_tree().quit(1)
		return
	battle.configure({
		"stage_id": "c1s1",
		"march_id": "visual-preview",
		"player": {"ram": 1, "cavalry": 2, "swordsman": 5, "archer": 2, "ballista": 1},
		"enemy": {"bandit": 5, "archer": 2},
	})
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var output_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var battle_image := get_viewport().get_texture().get_image()
	var battle_error := battle_image.save_png(output_dir.path_join("siege-battle-preview.png"))
	if battle_error != OK:
		push_error("Failed to save siege battle preview: %s" % battle_error)
		get_tree().quit(1)
		return
	for structure in battle.enemy_units:
		if is_instance_valid(structure) and structure.is_structure and structure.def_id == "gate" and structure.alive:
			structure.take_damage(structure.max_hp + 1.0)
			break
	await get_tree().create_timer(1.45).timeout
	var breach_image := get_viewport().get_texture().get_image()
	var breach_error := breach_image.save_png(output_dir.path_join("siege-breach-preview.png"))
	if breach_error != OK:
		push_error("Failed to save siege breach preview: %s" % breach_error)
		get_tree().quit(1)
		return
	print("SIEGE_VISUAL_PREVIEWS_CAPTURED")
	get_tree().quit(0)
