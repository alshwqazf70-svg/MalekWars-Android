extends Node3D

const CHARACTER_IDS := ["worker", "swordsman", "knight", "hero_faris"]
const VIEWS := ["front", "quarter"]


func _ready() -> void:
	call_deferred("_capture")


func _capture() -> void:
	App.setup()
	var output_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var camera := Camera3D.new()
	camera.name = "CharacterReviewCamera"
	camera.current = true
	camera.fov = 34.0
	add_child(camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0, -32.0, 0.0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12.0, 145.0, 0.0)
	fill.light_energy = 0.42
	fill.shadow_enabled = false
	add_child(fill)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.14, 0.17)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.70, 0.74)
	env.ambient_light_energy = 0.62
	world.environment = env
	add_child(world)

	for character_id in CHARACTER_IDS:
		var actor := ModelLibrary.instance_unit(character_id)
		if actor == null:
			push_error("Could not load character for Godot visual review: " + character_id)
			get_tree().quit(1)
			return
		add_child(actor)
		actor.position = Vector3.ZERO
		var bounds := _combined_bounds(actor)
		if bounds.size.length() < 0.1:
			push_error("Character has invalid visible bounds: " + character_id)
			get_tree().quit(1)
			return
		var center := bounds.get_center()
		var height := maxf(bounds.size.y, 1.0)
		for view in VIEWS:
			var offset := Vector3(0.0, height * 0.07, height * 2.45)
			if view == "quarter":
				offset = Vector3(height * 1.05, height * 0.06, height * 2.05)
			camera.position = center + offset
			camera.look_at(center, Vector3.UP)
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			if image == null or image.is_empty():
				push_error("Godot produced an empty character capture: " + character_id + "/" + view)
				get_tree().quit(1)
				return
			var path := output_dir.path_join("character-%s-%s.png" % [character_id, view])
			var err := image.save_png(path)
			if err != OK:
				push_error("Could not save Godot character capture: " + path)
				get_tree().quit(1)
				return
		actor.queue_free()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		ModelLibrary._cache.clear()
	print("CHARACTER_VISUAL_PREVIEWS_CAPTURED")
	get_tree().quit(0)


func _combined_bounds(actor: Node) -> AABB:
	var found := false
	var result := AABB()
	var meshes: Array = []
	if actor is MeshInstance3D:
		meshes.append(actor)
	meshes.append_array(actor.find_children("*", "MeshInstance3D", true, false))
	for item in meshes:
		var mesh_instance := item as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local := mesh_instance.mesh.get_aabb()
		var transform := mesh_instance.global_transform
		for x in [local.position.x, local.end.x]:
			for y in [local.position.y, local.end.y]:
				for z in [local.position.z, local.end.z]:
					var point := transform * Vector3(x, y, z)
					if not found:
						result = AABB(point, Vector3.ZERO)
						found = true
					else:
						result = result.expand(point)
	return result
