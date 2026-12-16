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

# One template per (id, level, quality, starter): the model is built, batched and
# cached once, then every spawn instantiates its few merged meshes. Rebuilding the
# full ~40-node model for every level-up was the reason buildings were the only
# prop family in the game that never went through StaticBatcher (B4).
static var _template_cache: Dictionary = {}

var building_id: String = ""
var level: int = 0
var _detail_nodes: Array = []
var _prop_nodes: Array = []
var _light_nodes: Array = []
var _lod_tier := -1
var _lights_on := false


func configure(id: String, lv: int, busy: bool, starter_mode := false) -> void:
	building_id = id
	level = lv
	set_meta("building_id", id)
	var vis := Node3D.new()
	vis.name = "vis"
	_instantiate_template(vis, id, lv, starter_mode and id == "castle")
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
	if lv > 0:
		if not starter_mode:
			var torch := MeshFactory.make_torch()
			torch.position = Vector3(1.4 * lv_scale, 0, 1.2 * lv_scale)
			add_child(torch)
			_prop_nodes.append(torch)
		var plate := MeshFactory.make_nameplate("%s  %d" % [Loc.building_name(id), lv])
		var top_y := _building_top_y(vis, id, lv, starter_mode)
		plate.position = Vector3(0, top_y + 0.65, 0)
		add_child(plate)
	set_process(true)


func _process(_delta: float) -> void:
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
	var used_names := {}
	for entry in entries:
		var entry_name := str(entry.get("name", ""))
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
		if bool(entry.get("detail", false)):
			_detail_nodes.append(mi)


func _unique_name(used: Dictionary, wanted: String) -> String:
	var base := wanted if wanted != "" else "part"
	if not used.has(base):
		used[base] = 1
		return base
	used[base] = int(used[base]) + 1
	return "%s_%d" % [base, int(used[base])]


static func _template(id: String, level: int, starter_mode: bool) -> Array:
	var quality := GameState.quality()
	var key := "%s|%d|%s|%d" % [id, level, quality, 1 if starter_mode else 0]
	if _template_cache.has(key):
		return _template_cache[key]
	var model: Node3D
	if starter_mode:
		model = ModelLibrary.starter_keep()
	elif id in ["castle", "barracks"] and level > 0:
		model = ModelLibrary.building(id, level, quality)
	else:
		model = MeshFactory.make_building(id, level)
	StaticBatcher.batch_building(model)
	var entries := StaticBatcher.extract_meshes(model)
	model.free()
	if entries.is_empty():
		return entries
	if _template_cache.size() >= TEMPLATE_CACHE_LIMIT:
		_template_cache.clear()
	_template_cache[key] = entries
	return entries


func _building_top_y(vis: Node3D, id: String, lv: int, starter_mode: bool) -> float:
	# Measured, not guessed: every level has a different footprint and height, so
	# a fixed 3.15 m plate used to end up buried inside warehouses, hero halls and
	# the academy. Measure the built model and fall back to a per-id estimate only
	# if it has no readable meshes.
	if starter_mode and id == "castle":
		return 2.25
	var top := -INF
	for child in vis.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := mi.get_aabb()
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
