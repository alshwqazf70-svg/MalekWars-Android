class_name BuildingNode
extends Node3D

# Distance LOD. Micro props vanish first (they are a few pixels wide at that
# range), the working props - torch, scaffold, builders - after them. The two
# thresholds are separated by a hysteresis band so a camera drifting across the
# boundary cannot flicker a building's detail on and off.
const LOD_DETAIL_END := 26.0
const LOD_PROP_END := 30.0
const LOD_LIGHT_END := 14.0
const LOD_HYSTERESIS := 2.5
const TEMPLATE_CACHE_LIMIT := 128

# Kingdom banner colour, the same teal the settlement flags already use.
const FACTION_COLOR := Color(0.10, 0.34, 0.32)

# Construction reveal. Spatial, lit, no screen or depth textures, one uniform;
# everything above the reveal height is discarded so walls rise out of the
# ground. Compatibility-safe by design.
const REVEAL_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(0.62, 0.57, 0.48);
uniform sampler2D albedo_tex : source_color;
uniform float reveal_height = 100.0;
varying float world_y;
void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz.y;
}
void fragment() {
	if (world_y > reveal_height) {
		discard;
	}
	// Keep the facade's own albedo sheet: the old shader wrote the flat tint and
	// every unfinished building lost its stone, timber and tile detail.
	ALBEDO = texture(albedo_tex, UV).rgb * tint;
	ROUGHNESS = 0.92;
}
"""

# One template per (id, level, quality, starter): the model is built, batched and
# cached once, then every spawn instantiates its few merged meshes. Rebuilding the
# full ~40-node model for every level-up was the reason buildings were the only
# prop family in the game that never went through StaticBatcher (B4).
static var _template_cache: Dictionary = {}
static var _white_tex: ImageTexture
static var _window_material: StandardMaterial3D
static var _scorch_cache: Dictionary = {}

var building_id: String = ""
var level: int = 0
var _detail_nodes: Array = []
var _prop_nodes: Array = []
var _light_nodes: Array = []
var _model_meshes: Array = []
var _window_meshes: Array = []
var _reveal_materials: Array = []
var _lod_tier := -1
var _lights_on := false
var _reveal_pending := false
var _finish_pending := false
var _faction_banner: Node3D
var _rubble: Node3D
var _smoke: CPUParticles3D
var _damage := 0.0
var _damage_applied := -1.0
var _damage_clock := 0.0
var _facade_z := 0.0
var _top_y := 0.0
var _last_night := -1.0


func configure(
	id: String, lv: int, busy: bool, starter_mode := false, just_finished := false
) -> void:
	building_id = id
	level = lv
	set_meta("building_id", id)
	var vis := Node3D.new()
	vis.name = "vis"
	_instantiate_template(vis, id, lv, starter_mode)
	add_child(vis)
	var lv_scale := ModelLibrary.building_scale(id, maxi(lv, 1))
	if busy:
		var sc := MeshFactory.make_scaffold()
		sc.position.y = 0.05
		sc.scale = Vector3(lv_scale, 1.0, lv_scale)
		add_child(sc)
		_prop_nodes.append(sc)
		var worker := MeshFactory.make_builder()
		worker.position = Vector3(-1.15 * lv_scale, 0, 1.05 * lv_scale)
		add_child(worker)
		_prop_nodes.append(worker)
		if lv > 0:
			var worker_b := MeshFactory.make_builder()
			worker_b.position = Vector3(1.05 * lv_scale, 0, -0.85 * lv_scale)
			worker_b.rotation_degrees.y = 140.0
			add_child(worker_b)
			_prop_nodes.append(worker_b)
		_add_build_dust(lv_scale)
		_begin_reveal(lv)
	if lv > 0:
		if not starter_mode:
			var torch := MeshFactory.make_torch()
			torch.position = Vector3(1.4 * lv_scale, 0, 1.2 * lv_scale)
			add_child(torch)
			_prop_nodes.append(torch)
		_add_faction_banner(lv_scale)
		_add_night_windows()
		var plate := MeshFactory.make_nameplate("%s  %d" % [Loc.building_name(id), lv])
		_top_y = _building_top_y(vis, id, lv, starter_mode)
		plate.position = Vector3(0, _top_y + 0.65, 0)
		add_child(plate)
	_finish_pending = just_finished
	set_process(true)


func _process(delta: float) -> void:
	if _reveal_pending:
		_start_reveal_tween()
	if _finish_pending:
		_play_finish_burst()
	_update_night()
	_update_damage(delta)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		_apply_lod(0)
		return
	var distance := cam.global_position.distance_to(global_position)
	_apply_lod(_lod_tier_for(distance))
	_apply_light_lod(distance)


func _lod_tier_for(distance: float) -> int:
	var tier := maxi(_lod_tier, 0)
	if tier == 0 and distance > LOD_DETAIL_END:
		return 1
	if tier == 1:
		if distance < LOD_DETAIL_END - LOD_HYSTERESIS:
			return 0
		if distance > LOD_PROP_END:
			return 2
	if tier == 2 and distance < LOD_PROP_END - LOD_HYSTERESIS:
		return 1
	return tier


func _apply_lod(tier: int) -> void:
	if tier == _lod_tier:
		return
	_lod_tier = tier
	for node in _detail_nodes:
		if is_instance_valid(node):
			node.visible = tier < 1
	for node in _prop_nodes:
		if is_instance_valid(node):
			node.visible = tier < 2
	_refresh_banner()


func _apply_light_lod(distance: float) -> void:
	var wanted := distance <= LOD_LIGHT_END + (1.5 if _lights_on else 0.0)
	if wanted == _lights_on:
		return
	_lights_on = wanted
	for node in _light_nodes:
		if is_instance_valid(node):
			node.visible = wanted


func _instantiate_template(vis: Node3D, id: String, lv: int, starter_mode: bool) -> void:
	var entries := _template(id, lv, starter_mode)
	if not entries.is_empty():
		vis.set_meta("navigation_rects", entries[0].get("navigation_rects", []))
	var used_names := {}
	for entry in entries:
		var entry_name := str(entry.get("name", ""))
		if str(entry.get("kind", "mesh")) == "anchor":
			# A hollow named hull from the source model: keep the name addressable
			# on the live building even though its geometry was merged.
			var anchor := Node3D.new()
			anchor.name = _unique_name(used_names, entry_name)
			anchor.transform = entry["transform"]
			anchor.set_meta("no_batch", true)
			vis.add_child(anchor)
			continue
		if str(entry.get("kind", "mesh")) == "light":
			var light := OmniLight3D.new()
			light.transform = entry["transform"]
			light.light_color = entry.get("color", Color(1.0, 0.62, 0.28))
			light.light_energy = float(entry.get("energy", 1.15))
			light.omni_range = float(entry.get("range", 7.5))
			light.shadow_enabled = false
			light.visible = false
			light.name = "torch_light"
			vis.add_child(light)
			_light_nodes.append(light)
			continue
		var mi := MeshInstance3D.new()
		mi.name = _unique_name(used_names, entry_name)
		mi.mesh = entry["mesh"]
		mi.material_override = entry.get("material", null)
		mi.transform = entry["transform"]
		mi.cast_shadow = int(entry.get("shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
		mi.set_meta("no_batch", true)
		vis.add_child(mi)
		_model_meshes.append(mi)
		if bool(entry.get("detail", false)):
			_detail_nodes.append(mi)
	_facade_z = _measure_facade(entries)


func _unique_name(used: Dictionary, wanted: String) -> String:
	var base := wanted if wanted != "" else "part"
	if not used.has(base):
		used[base] = 1
		return base
	used[base] = int(used[base]) + 1
	return "%s_%d" % [base, int(used[base])]


static func _template(id: String, level: int, starter_mode: bool) -> Array:
	var quality := GameState.quality()
	# The handcrafted keep only replaces the model at level 1; a castle upgraded
	# during the tutorial has to show its real tier.
	var handcrafted := starter_mode and id == "castle" and level <= 1
	var key := "%s|%d|%s|%d" % [id, level, quality, 1 if handcrafted else 0]
	if _template_cache.has(key):
		return _template_cache[key]
	var model: Node3D
	if handcrafted:
		model = ModelLibrary.starter_keep()
	elif id in ["castle", "barracks"] and level > 0:
		model = ModelLibrary.building(id, level, quality)
	else:
		model = MeshFactory.make_building(id, level)
	var ground_rects := ModelLibrary.navigation_rects(model)
	StaticBatcher.batch_building(model)
	var entries := StaticBatcher.extract_meshes(model)
	model.free()
	if entries.is_empty():
		return entries
	entries[0]["navigation_rects"] = ground_rects
	if _template_cache.size() >= TEMPLATE_CACHE_LIMIT:
		_template_cache.clear()
	_template_cache[key] = entries
	return entries


# ----------------------------------------------------------------------------
# Construction reveal (6.1)
# ----------------------------------------------------------------------------

static func _white_texture() -> ImageTexture:
	# Not every surface has an albedo sheet: procedurally coloured parts fall back
	# to a 1x1 white pixel so the tint stays exactly as it was authored.
	if _white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


func _begin_reveal(lv: int) -> void:
	# A plot has nothing to reveal; low quality skips custom shaders entirely.
	if lv <= 0 or _model_meshes.is_empty() or GameState.quality() == "low":
		return
	_reveal_materials.clear()
	for node in _model_meshes:
		var mi := node as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var original: Material = mi.material_override
		var had_override := original != null
		if original == null:
			original = mi.get_active_material(0)
		var std := original as StandardMaterial3D
		if std == null:
			continue  # authored shader material: leave it untouched
		var host := ShaderMaterial.new()
		host.shader = _reveal_shader()
		var sheet: Texture2D = std.albedo_texture if std.albedo_texture != null else _white_texture()
		host.set_shader_parameter("albedo_tex", sheet)
		host.set_shader_parameter("tint", std.albedo_color)
		host.set_shader_parameter("reveal_height", 0.0)
		mi.material_override = host
		var entry := {"mi": mi, "host": host, "original": original, "had_override": had_override}
		_reveal_materials.append(entry)
	_reveal_pending = true


static func _reveal_shader() -> Shader:
	var shader := Shader.new()
	shader.code = REVEAL_SHADER
	return shader


func _start_reveal_tween() -> void:
	_reveal_pending = false
	if _reveal_materials.is_empty() or not is_inside_tree():
		return
	var top := 0.0
	for node in _model_meshes:
		if not is_instance_valid(node):
			continue
		var mi := node as MeshInstance3D
		var aabb := _safe_mesh_bounds(mi.mesh)
		top = maxf(top, (mi.transform * (aabb.position + aabb.size)).y)
	var tween := create_tween()
	tween.tween_method(_set_reveal_height, 0.0, top + 0.4, 1.8)
	# Restore the authored materials instead of leaving every facade on the
	# reveal shader for the rest of the session.
	tween.tween_callback(_restore_original_materials)


func _set_reveal_height(height: float) -> void:
	for entry in _reveal_materials:
		var host: ShaderMaterial = entry.get("host")
		if host != null:
			host.set_shader_parameter("reveal_height", height)


func _restore_original_materials() -> void:
	# Only touches surfaces this node swapped, so shared template materials and
	# hand-authored shaders are never overwritten.
	for entry in _reveal_materials:
		var mi: MeshInstance3D = entry.get("mi")
		if not is_instance_valid(mi):
			continue
		mi.material_override = entry["original"] if bool(entry.get("had_override", false)) else null
	_reveal_materials.clear()


func _add_build_dust(lv_scale: float) -> void:
	if GameState.quality() == "low":
		return
	var dust := CPUParticles3D.new()
	dust.name = "build_dust"
	dust.amount = 12
	dust.lifetime = 1.7
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 38.0
	dust.initial_velocity_min = 0.22
	dust.initial_velocity_max = 0.62
	dust.gravity = Vector3(0.15, -0.30, 0.0)
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.13
	dust.color = Color(0.74, 0.68, 0.57, 0.55)
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.85, 0.05, 0.85) * lv_scale
	dust.position = Vector3(0, 0.08, 0)
	var speck := BoxMesh.new()
	speck.size = Vector3(0.06, 0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = dust.color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	speck.material = mat
	dust.mesh = speck
	dust.material_override = mat
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.preprocess = 0.6
	dust.emitting = true
	add_child(dust)


func _play_finish_burst() -> void:
	_finish_pending = false
	if not is_inside_tree():
		return
	# "heal" is the gentle CombatVfx shape (rising wisps + soft dome); the "aoe"
	# variant is a battle burst with a crater, which would read as an attack.
	CombatVfx.skill_burst(self, Vector3(0, 0.5, 0), Color(0.96, 0.82, 0.40), "heal", Vector3.RIGHT)


# ----------------------------------------------------------------------------
# Faction banner and battle damage (6.3)
# ----------------------------------------------------------------------------

func _add_faction_banner(lv_scale: float) -> void:
	if level < 4:
		return
	var banner := Node3D.new()
	banner.name = "faction_banner"
	var pole := MeshFactory.add_cyl(banner, Vector3(0, 1.05, 0), 0.035, 2.10, Color(0.40, 0.28, 0.16))
	pole.material_override = ArtMaterials.wood(Color(0.40, 0.28, 0.16), GameState.quality())
	var flag := MeshFactory.make_flag(FACTION_COLOR)
	flag.position = Vector3(0, 1.92, 0.0)
	flag.scale = Vector3(0.78, 0.78, 0.78)
	banner.add_child(flag)
	var finial := MeshFactory.add_sphere(banner, Vector3(0, 2.13, 0), 0.055, MeshFactory.GOLD, 0.6)
	finial.material_override = ArtMaterials.metal(MeshFactory.GOLD, GameState.quality())
	banner.position = Vector3(-1.28 * lv_scale, 0, 1.12 * lv_scale)
	add_child(banner)
	_faction_banner = banner
	_refresh_banner()


func _refresh_banner() -> void:
	if not is_instance_valid(_faction_banner):
		return
	_faction_banner.visible = _damage < 0.4 and _lod_tier < 2


func apply_damage(ratio: float) -> void:
	var wanted := clampf(ratio, 0.0, 1.0)
	if is_equal_approx(wanted, _damage_applied):
		return
	_damage_applied = wanted
	_damage = wanted
	var overlay: Material = _scorch_material(_damage)
	for node in _model_meshes:
		if is_instance_valid(node):
			(node as MeshInstance3D).material_overlay = overlay
	if _damage > 0.25:
		_add_rubble()
	if is_instance_valid(_rubble):
		_rubble.visible = _damage > 0.25
	if _damage > 0.5:
		_add_smoke()
	if is_instance_valid(_smoke):
		_smoke.emitting = _damage > 0.5
	_refresh_banner()


func _update_damage(delta: float) -> void:
	_damage_clock -= delta
	if _damage_clock > 0.0:
		return
	_damage_clock = 0.5
	# A raid standing at the gates is the only live damage signal the kingdom has
	# (world_raid goes back to empty when it resolves), so the scorched state is a
	# pure reflection of it: no new state, no save fields, no gameplay effect.
	var damage := 0.0
	if str(GameState.world_raid.get("status", "")) == "in_battle":
		damage = 0.55
	apply_damage(damage)


static func _scorch_material(ratio: float) -> Material:
	if ratio <= 0.0:
		return null
	var step := clampi(int(ceil(ratio * 3.0)), 1, 3)
	if _scorch_cache.has(step):
		return _scorch_cache[step]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.09, 0.08, 0.18 * float(step))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scorch_cache[step] = mat
	return mat


func _add_rubble() -> void:
	if is_instance_valid(_rubble):
		return
	_rubble = Node3D.new()
	_rubble.name = "battle_rubble"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("rubble_%s" % building_id)
	var stone := ArtMaterials.stone(Color(0.56, 0.53, 0.47), GameState.quality())
	for i in range(5):
		var spot := Vector3(rng.randf_range(-1.1, 1.1), 0.07, rng.randf_range(-1.1, 1.1))
		var chunk := Vector3(
			rng.randf_range(0.16, 0.34), rng.randf_range(0.10, 0.20), rng.randf_range(0.16, 0.30)
		)
		var tilt := Vector3(0, rng.randf_range(0.0, 90.0), rng.randf_range(-12.0, 12.0))
		var block := MeshFactory.add_box(_rubble, spot, chunk, Color(0.56, 0.53, 0.47), tilt)
		block.material_override = stone
	_rubble.visible = false
	add_child(_rubble)


func _add_smoke() -> void:
	if is_instance_valid(_smoke):
		return
	_smoke = CPUParticles3D.new()
	_smoke.name = "battle_smoke"
	_smoke.amount = 10
	_smoke.lifetime = 2.6
	_smoke.direction = Vector3(0.2, 1, 0)
	_smoke.spread = 18.0
	_smoke.initial_velocity_min = 0.30
	_smoke.initial_velocity_max = 0.75
	_smoke.gravity = Vector3(0.25, 0.18, 0)
	_smoke.scale_amount_min = 0.12
	_smoke.scale_amount_max = 0.30
	_smoke.color = Color(0.28, 0.26, 0.24, 0.45)
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke.emission_box_extents = Vector3(0.5, 0.1, 0.5)
	_smoke.position = Vector3(0, maxf(1.4, _top_y * 0.55), 0)
	var puff := BoxMesh.new()
	puff.size = Vector3(0.22, 0.22, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _smoke.color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = mat
	_smoke.mesh = puff
	_smoke.material_override = mat
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.emitting = false
	add_child(_smoke)


# ----------------------------------------------------------------------------
# Night windows (6.4)
# ----------------------------------------------------------------------------

func _add_night_windows() -> void:
	if level <= 0 or _facade_z <= 0.05 or GameState.quality() == "low":
		return
	var mat := _window_material_for()
	for offset in [-0.44, 0.0, 0.44]:
		var pane := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.24, 0.32, 0.05)
		pane.mesh = box
		pane.material_override = mat
		var spread: float = float(offset) * maxf(1.0, _facade_z * 1.6)
		pane.transform = Transform3D(Basis.IDENTITY, Vector3(spread, 1.20, _facade_z + 0.02))
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pane.visible = false
		pane.name = "night_window"
		add_child(pane)
		_window_meshes.append(pane)


static func _window_material_for() -> StandardMaterial3D:
	if _window_material != null:
		return _window_material
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.80, 0.46)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.42)
	mat.emission_energy_multiplier = 0.0
	_window_material = mat
	return mat


func _update_night() -> void:
	if _window_meshes.is_empty():
		return
	var night := SkyWeather.night_level()
	if is_equal_approx(night, _last_night):
		return
	_last_night = night
	var mat := _window_material_for()
	mat.emission_energy_multiplier = night * 1.7
	var lit := night > 0.18
	for node in _window_meshes:
		if is_instance_valid(node):
			node.visible = lit


# ----------------------------------------------------------------------------
# Measurement helpers
# ----------------------------------------------------------------------------

func _safe_mesh_bounds(mesh: Mesh) -> AABB:
	if mesh == null:
		return AABB()
	# Headless Dummy has no surface storage for imported/primitive meshes;
	# use authored primitive bounds or the conservative fallback from ModelLibrary.
	if DisplayServer.get_name() == "headless" or RenderingServer.get_video_adapter_name().to_lower().contains("dummy"):
		return ModelLibrary._mesh_local_bounds(mesh)
	return mesh.get_aabb()


func _measure_facade(entries: Array) -> float:
	# Front wall plane: the furthest +z face of anything standing on the ground
	# within the central half metre, so night windows sit on the facade instead of
	# floating in front of a roof overhang.
	var front := 0.0
	for entry in entries:
		if str(entry.get("kind", "mesh")) != "mesh":
			continue
		var mesh := entry.get("mesh", null) as Mesh
		if mesh == null:
			continue
		var xf: Transform3D = entry["transform"]
		var aabb := xf * _safe_mesh_bounds(mesh)
		if aabb.position.y > 1.5 or aabb.size.y < 0.12:
			continue
		if aabb.position.x > 0.3 or aabb.end.x < -0.3:
			continue
		front = maxf(front, aabb.end.z)
	return minf(front, 1.35)


func _building_top_y(vis: Node3D, id: String, lv: int, starter_mode: bool) -> float:
	# Measured, not guessed: every level has a different footprint and height, so
	# a fixed 3.15 m plate used to end up buried inside warehouses, hero halls and
	# the academy. Measure the built model and fall back to a per-id estimate only
	# if it has no readable meshes.
	if id == "castle" and starter_mode and lv <= 1:
		return 2.25
	var top := -INF
	for child in vis.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := _safe_mesh_bounds(mi.mesh)
		var base := aabb.position
		var size := aabb.size
		for corner in 8:
			var point := base + Vector3(
				size.x * float(corner & 1),
				size.y * float((corner >> 1) & 1),
				size.z * float((corner >> 2) & 1)
			)
			top = maxf(top, (mi.transform * point).y)
	if top <= -INF:
		return _estimated_top_y(id, lv)
	return top


func _estimated_top_y(id: String, lv: int) -> float:
	var growth := float(mini(maxi(lv, 1), 10))
	match id:
		"castle":
			return 4.2 + 0.30 * growth
		"hero_hall", "academy", "watchtower":
			return 3.6 + 0.22 * growth
		"warehouse", "hospital":
			return 3.2 + 0.18 * growth
		"barracks":
			return 3.0 + 0.20 * growth
		_:
			return 2.8 + 0.12 * growth
