extends Node

func _ready() -> void:
	call_deferred("_capture")


func _capture() -> void:
	App.setup()
	GameState.reset_new_game()
	GameState.settings["quality"] = "med"
	var kingdom: Node3D = load("res://scenes/kingdom.tscn").instantiate() as Node3D
	if kingdom == null:
		push_error("Could not instantiate kingdom.tscn")
		get_tree().quit(1)
		return
	add_child(kingdom)
	for child in kingdom.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	var output_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(output_dir.path_join("kingdom-scene-preview.png"))
	if err != OK:
		push_error("Failed to save kingdom preview: %s" % err)
		get_tree().quit(1)
		return
	print("KINGDOM_VISUAL_PREVIEW_CAPTURED")
	kingdom.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	ModelLibrary._cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	await get_tree().process_frame
	get_tree().quit(0)
