extends Node3D

const CHARACTER_IDS := ["worker", "swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit", "knight", "hero_faris", "hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami"]
const VIEWS := ["front", "quarter", "profile", "rear"]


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
			# Generated character faces look toward local +Z. The previous -Z camera
			# photographed the backs while labelling the files "front".
			# Capture four real angles so facial anatomy, silhouette and gear
			# can be reviewed independently.
			var offset := Vector3(0.0, height * 0.06, height * 2.45)
			if view == "quarter":
				offset = Vector3(height * 1.05, height * 0.06, height * 2.05)
			elif view == "profile":
				offset = Vector3(height * 2.45, height * 0.06, 0.0)
			elif view == "rear":
				offset = Vector3(0.0, height * 0.06, -height * 2.45)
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
		# Capture actual evaluated walk poses, not merely the rest mesh. Compare
		# an animated leg bone so a missing/broken clip fails rather than producing
		# convincing-looking static screenshots.
		var animation := ModelLibrary.find_anim(actor)
		var skeleton := ModelLibrary.find_skel(actor)
		var walk := ModelLibrary.walk_animation_name(animation)
		var leg_name := "leg_fl" if character_id in ["knight", "hero_faris"] else "leg_l"
		var leg_index := skeleton.find_bone(leg_name) if skeleton else -1
		if animation == null or walk == "" or leg_index < 0:
			push_error("Missing walk clip or leg rig for " + character_id)
			get_tree().quit(1)
			return
		var clip := animation.get_animation(walk)
		animation.play(walk)
		animation.pause()
		var first_pose := Transform3D.IDENTITY
		for phase in range(2):
			animation.seek(float(phase) * clip.length * 0.5, true)
			skeleton.force_update_all_bone_transforms()
			var current_pose := skeleton.get_bone_global_pose(leg_index)
			if phase == 0:
				first_pose = current_pose
			elif first_pose.is_equal_approx(current_pose):
				push_error("Walk leg did not move for " + character_id)
				get_tree().quit(1)
				return
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var walking_image := get_viewport().get_texture().get_image()
			if walking_image == null or walking_image.is_empty():
				push_error("Could not capture walking pose for " + character_id)
				get_tree().quit(1)
				return
			var walk_path := output_dir.path_join("character-%s-walk-%d.png" % [character_id, phase])
			if walking_image.save_png(walk_path) != OK:
				push_error("Could not save walk capture: " + walk_path)
				get_tree().quit(1)
				return
		# Running is a distinct authored clip, not merely a faster walk speed.
		# Validate its evaluated leg pose so a missing clip cannot pass silently.
		var run := ""
		for clip_name in animation.get_animation_list():
			if ModelLibrary._clip_basename(str(clip_name)) == "run":
				run = str(clip_name)
				break
		if run == "":
			push_error("Missing run clip for " + character_id)
			get_tree().quit(1)
			return
		var run_clip := animation.get_animation(run)
		animation.play(run)
		animation.pause()
		var run_start := Transform3D.IDENTITY
		for phase in range(2):
			animation.seek(0.0 if phase == 0 else run_clip.length * 0.5, true)
			skeleton.force_update_all_bone_transforms()
			var run_pose := skeleton.get_bone_global_pose(leg_index)
			if phase == 0:
				run_start = run_pose
			elif run_start.is_equal_approx(run_pose):
				push_error("Run leg did not move for " + character_id)
				get_tree().quit(1)
				return
			if phase == 1:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var run_image := get_viewport().get_texture().get_image()
				if run_image == null or run_image.is_empty() or run_image.save_png(output_dir.path_join("character-%s-run.png" % character_id)) != OK:
					push_error("Could not capture running pose for " + character_id)
					get_tree().quit(1)
					return
		# Inspect a live attack pose as well as walking. The weapon joint must
		# actually move; screenshots retain the rider, tack and weapon together
		# for later independent review of intersections and rein placement.
		var attack := ""
		for clip_name in animation.get_animation_list():
			if ModelLibrary._clip_basename(str(clip_name)) == "attack":
				attack = str(clip_name)
				break
		var weapon_index := skeleton.find_bone("weapon")
		if attack == "" or weapon_index < 0:
			push_error("Missing attack clip or weapon bone for " + character_id)
			get_tree().quit(1)
			return
		animation.play(attack)
		animation.pause()
		var attack_start := Transform3D.IDENTITY
		for phase in range(2):
			animation.seek(0.0 if phase == 0 else 0.12, true)
			skeleton.force_update_all_bone_transforms()
			var weapon_pose := skeleton.get_bone_global_pose(weapon_index)
			if phase == 0:
				attack_start = weapon_pose
			elif attack_start.is_equal_approx(weapon_pose):
				push_error("Attack weapon bone did not move for " + character_id)
				get_tree().quit(1)
				return
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var attack_image := get_viewport().get_texture().get_image()
			if attack_image == null or attack_image.is_empty() or attack_image.save_png(output_dir.path_join("character-%s-attack-%d.png" % [character_id, phase])) != OK:
				push_error("Could not capture attack pose for " + character_id)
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
