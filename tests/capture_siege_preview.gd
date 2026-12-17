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
		"siege": true,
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
	for collapse_id in ["wall_north", "wall_south", "watchtower_north"]:
		var collapse_ok := await _capture_structure_collapse(battle, collapse_id, output_dir)
		if not collapse_ok:
			get_tree().quit(1)
			return
	await _capture_combat_vfx_previews(battle, output_dir)
	print("SIEGE_VISUAL_PREVIEWS_CAPTURED")
	battle.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	ModelLibrary._cache.clear()
	ArtMaterials._cache.clear()
	MeshFactory._mats.clear()
	await get_tree().process_frame
	get_tree().quit(0)


func _capture_combat_vfx_previews(battle: BattleController, output_dir: String) -> void:
	# Freeze the live battle and clear actors/projectiles so each effect is reviewed alone.
	battle.set_process(false)
	battle.set_physics_process(false)
	if battle.hud != null:
		battle.hud.visible = false
	for world_child in battle.world_root.get_children():
		if world_child is UnitActor or world_child is Projectile:
			world_child.visible = false
			world_child.set_process(false)
			world_child.set_physics_process(false)
	battle.camera.distance = 18.0
	battle.camera.fov = 60.0
	battle.camera.focus = Vector3(0, 0, 0)
	battle.camera._apply()
	var kinds := ["aoe", "heal", "shield", "buff", "charge"]
	var colors := [
		Color(1.0, 0.48, 0.12),
		Color(0.28, 0.9, 0.48),
		Color(0.32, 0.62, 1.0),
		Color(1.0, 0.78, 0.22),
		Color(0.98, 0.28, 0.12),
	]
	for i in range(kinds.size()):
		var fx_root := Node3D.new()
		battle.world_root.add_child(fx_root)
		CombatVfx.skill_burst(fx_root, Vector3.ZERO, colors[i], kinds[i], Vector3.RIGHT)
		await get_tree().create_timer(0.34).timeout
		var effect_image := get_viewport().get_texture().get_image()
		var effect_error := effect_image.save_png(output_dir.path_join("combat-vfx-%s.png" % kinds[i]))
		fx_root.queue_free()
		await get_tree().process_frame
		if effect_error != OK:
			push_error("Failed to save %s combat VFX preview: %s" % [kinds[i], effect_error])
			get_tree().quit(1)
			return
	var impact_root := Node3D.new()
	battle.world_root.add_child(impact_root)
	CombatVfx.melee_hit(impact_root, Vector3(-1.2, 0, 0), Vector3(1.2, 0, 0), Color(1.0, 0.78, 0.24))
	CombatVfx.death_burst(impact_root, Vector3(2.0, 0, 0), 1)
	await get_tree().create_timer(0.24).timeout
	var impact_image := get_viewport().get_texture().get_image()
	var impact_error := impact_image.save_png(output_dir.path_join("combat-vfx-impact.png"))
	impact_root.queue_free()
	if impact_error != OK:
		push_error("Failed to save combat impact preview: %s" % impact_error)
		get_tree().quit(1)
		return
	var projectile_root := Node3D.new()
	battle.world_root.add_child(projectile_root)
	var projectile_kinds := ["arrow", "magic", "boulder"]
	for i in range(projectile_kinds.size()):
		var projectile := Projectile.new()
		projectile_root.add_child(projectile)
		projectile.launch(projectile_kinds[i], 0, 0.0, null, Vector3(-2.2 + float(i) * 2.2, 2.0, -1.4))
		projectile.set_process(false)
	await get_tree().process_frame
	var projectile_image := get_viewport().get_texture().get_image()
	var projectile_error := projectile_image.save_png(output_dir.path_join("combat-vfx-projectiles.png"))
	projectile_root.queue_free()
	if projectile_error != OK:
		push_error("Failed to save projectile VFX preview: %s" % projectile_error)
		get_tree().quit(1)


func _capture_structure_collapse(battle: BattleController, structure_id: String, output_dir: String) -> bool:
	var target: UnitActor = null
	for structure in battle.enemy_units:
		if is_instance_valid(structure) and structure.is_structure and structure.def_id == structure_id and structure.alive:
			target = structure
			break
	if target == null:
		push_error("Missing siege structure for collapse capture: %s" % structure_id)
		return false
	target.take_damage(target.max_hp + 1.0)
	await get_tree().create_timer(1.15).timeout
	var image := get_viewport().get_texture().get_image()
	var file_name := "siege-%s-collapse-preview.png" % structure_id
	var error := image.save_png(output_dir.path_join(file_name))
	if error != OK:
		push_error("Failed to save %s: %s" % [file_name, error])
		return false
	return true
