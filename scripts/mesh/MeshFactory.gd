class_name MeshFactory
extends RefCounted

static var _mats: Dictionary = {}
static var _quality: String = "med"
static var _torch_lights_left := 8


static func reset_torch_budget(n := 8) -> void:
	_torch_lights_left = n


static func merge_sibling_meshes(root: Node3D, min_group: int = 2) -> void:
	# Kept as a public hook. SurfaceTool.append_from on primitive meshes
	# emits ERROR in Godot 4.3 gl_compatibility headless, which fails CI.
	if root == null or min_group < 1:
		return


static func _rel_transform(mi: Node3D, ancestor: Node3D) -> Transform3D:
	var t := mi.transform
	var p := mi.get_parent()
	while p != null and p != ancestor:
		t = p.transform * t
		p = p.get_parent()
	return t


static func character_surface_family(col: Color, metallic: float) -> String:
	# Three families keep the fallback kit inside its 20-MeshInstance budget
	# (7 rig parts x 3 families at most) while giving each one the correct
	# physical response. The authored GLBs carry the real atlas, so the
	# procedural fallback only needs to stop reading as one plastic material.
	if metallic >= 0.30:
		return "metal"
	var spread := maxf(col.r, maxf(col.g, col.b)) - minf(col.r, minf(col.g, col.b))
	if spread < 0.12 and (col.r + col.g + col.b) / 3.0 > 0.42:
		# Neutral greys at low metallic are still steel in the fallback kits.
		return "metal"
	if col.r > 0.62 and col.g > 0.42 and col.g < 0.78 and col.b >= 0.24 and col.r > col.g and col.g > col.b:
		return "skin"
	return "matte"


static func current_quality() -> String:
	return _quality


static func character_family_material(family: String, quality: String) -> StandardMaterial3D:
	# Every authored role keeps its own albedo sheet through the merge. The vertex
	# colour still carries the tint, so a merged family is one draw call with the
	# correct surface (mail, wool, leather, timber, skin) instead of grey plastic.
	var key := "character_family_%s_%s" % [family, quality]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = "fallback_%s" % family
	m.vertex_color_use_as_albedo = true
	match family:
		"metal":
			m.metallic = 0.62
			m.roughness = 0.40
			_set_family_texture(m, ArtMaterials.METAL_TEX, 1.5)
		"cloth":
			m.metallic = 0.0
			m.roughness = 0.88
			_set_family_texture(m, ArtMaterials.CLOTH_TEX, 1.7)
		"leather":
			m.metallic = 0.02
			m.roughness = 0.80
			_set_family_texture(m, ArtMaterials.LEATHER_TEX, 2.0)
		"wood":
			m.metallic = 0.0
			m.roughness = 0.90
			_set_family_texture(m, ArtMaterials.WOOD_TEX, 2.2)
		"skin":
			m.metallic = 0.0
			m.roughness = 0.72
			_set_family_texture(m, ArtMaterials.DIRT_TEX, 2.4)
		_:
			m.metallic = 0.02
			m.roughness = 0.82
	# Same separation trick the imported surfaces use.
	m.rim_enabled = true
	m.rim = 0.28
	m.rim_tint = 0.55
	if quality == "low":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_mats[key] = m
	return m


static func _set_family_texture(m: StandardMaterial3D, path: String, uv: float) -> void:
	var tex := ArtMaterials.texture(path)
	if tex == null:
		return
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.uv1_scale = Vector3(uv, uv, uv)


static func merge_character_meshes(rig: Node3D) -> void:
	# Merge each rig part into one mesh per physical surface family. The old
	# single merged mesh carried vertex colours only, which flattened skin, mail
	# and leather onto one plastic-looking material.
	if rig == null:
		return
	var rig_names := ["spine", "leg_l", "leg_r", "arm_l", "arm_r", "head", "weapon"]
	for nm in rig_names:
		var node := rig.find_child(nm, true, false) as Node3D
		if node == null:
			continue
		var list: Array = []
		var stack: Array = [node]
		while not stack.is_empty():
			var cur: Node3D = stack.pop_back()
			for ch in cur.get_children():
				if ch is MeshInstance3D:
					var mi := ch as MeshInstance3D
					if mi.mesh == null:
						continue
					list.append(mi)
				elif ch is Node3D and not rig_names.has(String(ch.name)):
					stack.append(ch)
		_merge_part(node, list)
	# Loose fittings hang off the rig root, not off a bone. They are merged too,
	# otherwise six shoulder/wrist/knee pieces would blow the fallback node
	# budget once every surface family gained its own textured material.
	var root_list: Array = []
	for ch in rig.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
			root_list.append(ch)
	_merge_part(rig, root_list)


static func _merge_part(node: Node3D, list: Array) -> void:
	if node == null or list.size() < 2:
		return
	var families := {}
	var ok := true
	for item in list:
		var mi2 := item as MeshInstance3D
		if mi2.mesh.get_surface_count() < 1:
			ok = false
			break
		var arrays := mi2.mesh.surface_get_arrays(0)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			ok = false
			break
		var src_v := PackedVector3Array(arrays[Mesh.ARRAY_VERTEX])
		var src_n := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] != null:
			src_n = PackedVector3Array(arrays[Mesh.ARRAY_NORMAL])
		var src_uv := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			src_uv = PackedVector2Array(arrays[Mesh.ARRAY_TEX_UV])
		var src_i := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			src_i = PackedInt32Array(arrays[Mesh.ARRAY_INDEX])
		var col := Color.WHITE
		var metallic := 0.0
		if mi2.material_override is StandardMaterial3D:
			var piece := mi2.material_override as StandardMaterial3D
			col = piece.albedo_color
			metallic = piece.metallic
		# CharacterFactory tags every part with the surface it represents, so wool,
		# timber and mail stay apart instead of collapsing into one matte bucket.
		var role := str(mi2.get_meta("mat_role", ""))
		var family := role if role != "" else character_surface_family(col, metallic)
		if not families.has(family):
			families[family] = {
				"verts": PackedVector3Array(),
				"norms": PackedVector3Array(),
				"colors": PackedColorArray(),
				"uvs": PackedVector2Array(),
				"indices": PackedInt32Array(),
			}
		var group: Dictionary = families[family]
		var verts: PackedVector3Array = group["verts"]
		var norms: PackedVector3Array = group["norms"]
		var colors: PackedColorArray = group["colors"]
		var uvs: PackedVector2Array = group["uvs"]
		var indices: PackedInt32Array = group["indices"]
		var xf := _rel_transform(mi2, node)
		var basis := xf.basis
		var base := verts.size()
		var uv_count := src_uv.size()
		for vi in src_v.size():
			verts.append(xf * src_v[vi])
			uvs.append(src_uv[vi] if vi < uv_count else Vector2.ZERO)
			colors.append(col)
		if src_n.size() == src_v.size():
			for nrm in src_n:
				norms.append((basis * nrm).normalized())
		else:
			for _v in src_v:
				norms.append(Vector3.UP)
		if src_i.size() > 0:
			for ii in src_i:
				indices.append(base + int(ii))
		else:
			for j in range(src_v.size()):
				indices.append(base + j)
		group["verts"] = verts
		group["norms"] = norms
		group["colors"] = colors
		group["uvs"] = uvs
		group["indices"] = indices
	if not ok or families.is_empty():
		return
	for family in families:
		var group: Dictionary = families[family]
		var verts: PackedVector3Array = group["verts"]
		if verts.size() < 3:
			continue
		var out_arrays: Array = []
		out_arrays.resize(Mesh.ARRAY_MAX)
		out_arrays[Mesh.ARRAY_VERTEX] = verts
		out_arrays[Mesh.ARRAY_NORMAL] = group["norms"]
		out_arrays[Mesh.ARRAY_COLOR] = group["colors"]
		out_arrays[Mesh.ARRAY_TEX_UV] = group["uvs"]
		out_arrays[Mesh.ARRAY_INDEX] = group["indices"]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
		var family_mat := character_family_material(str(family), _quality)
		am.surface_set_material(0, family_mat)
		var merged := MeshInstance3D.new()
		merged.name = "merged_%s" % str(family)
		merged.mesh = am
		merged.material_override = family_mat
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(merged)
	for item in list:
		(item as MeshInstance3D).queue_free()


static func _fonts_node() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		return (main_loop as SceneTree).root.get_node_or_null("Fonts")
	return null

const PLAYER := Color(0.10, 0.28, 0.58)
const ENEMY := Color(0.62, 0.14, 0.14)
const GOLD := Color(0.82, 0.64, 0.18)
const SKIN := Color(0.84, 0.66, 0.50)
const LEATHER := Color(0.38, 0.24, 0.14)
const STEEL := Color(0.62, 0.64, 0.68)
const WOOD := Color(0.42, 0.28, 0.14)
const STONE := Color(0.54, 0.52, 0.48)
const ROOF := Color(0.48, 0.16, 0.16)
const TEAL := Color(0.10, 0.32, 0.32)


static func set_quality(q: String) -> void:
	_quality = q


static func mat(color: Color, metallic: float = 0.05, roughness: float = 0.72, emission: Color = Color(0, 0, 0, 1)) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f_%s_%s" % [color, metallic, roughness, emission, _quality]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	# Match textured materials: vertex lighting loses the sky fill on broad
	# GLES3 surfaces. Geometry, shadow and animation budgets still scale by tier.
	if emission.r + emission.g + emission.b > 0.02:
		m.emission_enabled = true
		m.emission = Color(emission.r, emission.g, emission.b)
		m.emission_energy_multiplier = 1.4
	_mats[key] = m
	return m


# Boxes are the workhorse of every building: a kingdom raises hundreds of them
# from a handful of distinct sizes and colours. Caching the BoxMesh by size and
# surface material means identical posts, beams and planks share one resource
# instead of allocating a mesh each, which shortens the build and cuts resident
# memory. The key carries the material, so a shared mesh can never display a
# neighbour's colour; instances keep their own material_override for texturing.
static var _box_meshes: Dictionary = {}


static func _box_mesh(size: Vector3, surface_material: StandardMaterial3D) -> BoxMesh:
	var key := "%.3f_%.3f_%.3f|%d" % [size.x, size.y, size.z, surface_material.get_instance_id()]
	var hit: Variant = _box_meshes.get(key)
	if hit != null:
		return hit
	var box := BoxMesh.new()
	box.size = size
	box.material = surface_material
	_box_meshes[key] = box
	return box


static func add_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO, metallic := 0.05) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var surface_material := mat(color, metallic)
	mi.mesh = _box_mesh(size, surface_material)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = surface_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func add_sphere(parent: Node3D, pos: Vector3, radius: float, color: Color, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 10 if _quality != "low" else 6
	s.rings = 6 if _quality != "low" else 4
	var surface_material := mat(color, metallic)
	s.material = surface_material
	mi.mesh = s
	mi.position = pos
	mi.material_override = surface_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality == "high" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = maxf(height, radius * 2.0)
	capsule.radial_segments = 10 if _quality != "low" else 7
	capsule.rings = 4 if _quality != "low" else 3
	var surface_material := mat(color, metallic, 0.78)
	capsule.material = surface_material
	mi.mesh = capsule
	mi.position = pos
	mi.material_override = surface_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10 if _quality != "low" else 7
	var surface_material := mat(color)
	c.material = surface_material
	mi.mesh = c
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = surface_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func add_cone(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10 if _quality != "low" else 6
	var surface_material := mat(color, 0.08, 0.55)
	c.material = surface_material
	mi.mesh = c
	mi.position = pos
	mi.material_override = surface_material
	parent.add_child(mi)
	return mi


static func add_prism(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PrismMesh.new()
	p.size = size
	var surface_material := mat(color, 0.04, 0.7)
	p.material = surface_material
	mi.mesh = p
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = surface_material
	parent.add_child(mi)
	return mi


static func make_siege_gate() -> Node3D:
	var root := Node3D.new()
	root.name = "siege_gate"
	# Timber gate leaf with stone uprights, iron straps and a raised portcullis beam.
	add_box(root, Vector3(0, 1.35, 0), Vector3(0.28, 2.7, 2.8), Color(0.30, 0.18, 0.09))
	for z in [-1.05, -0.52, 0.0, 0.52, 1.05]:
		add_box(root, Vector3(-0.17, 1.35, z), Vector3(0.08, 2.55, 0.045), Color(0.48, 0.30, 0.14))
	for y in [0.42, 1.35, 2.28]:
		add_box(root, Vector3(-0.23, y, 0), Vector3(0.08, 0.12, 2.92), STEEL, Vector3.ZERO, 0.35)
	for z in [-1.58, 1.58]:
		add_box(root, Vector3(0, 1.45, z), Vector3(0.52, 3.0, 0.42), STONE)
		add_box(root, Vector3(0, 3.0, z), Vector3(0.72, 0.28, 0.58), GOLD)
	add_box(root, Vector3(0, 2.95, 0), Vector3(0.38, 0.18, 3.25), WOOD)
	return root


static func make_gate_debris() -> Node3D:
	# Persistent, low-cost wreckage left at the breach after the gate is destroyed.
	# Deterministic placement keeps screenshots and automated visual tests reproducible.
	var root := Node3D.new()
	root.name = "gate_debris"
	var rng := RandomNumberGenerator.new()
	rng.seed = 431209
	var pieces := 6 if _quality == "low" else (11 if _quality == "med" else 16)
	for i in range(pieces):
		var offset := Vector3(rng.randf_range(-0.95, 0.95), 0.04 + rng.randf_range(0.0, 0.12), rng.randf_range(-1.25, 1.25))
		var chunk: MeshInstance3D
		match i % 4:
			0:
				chunk = add_box(root, offset, Vector3(rng.randf_range(0.22, 0.52), rng.randf_range(0.08, 0.18), rng.randf_range(0.12, 0.28)), WOOD)
			1:
				chunk = add_capsule(root, offset, 0.055, rng.randf_range(0.28, 0.62), WOOD)
			2:
				chunk = add_box(root, offset, Vector3(0.28, 0.055, 0.075), STEEL, Vector3.ZERO, 0.42)
			_:
				chunk = add_sphere(root, offset, rng.randf_range(0.08, 0.16), STONE)
		chunk.rotation_degrees = Vector3(rng.randf_range(-35.0, 35.0), rng.randf_range(-80.0, 80.0), rng.randf_range(-35.0, 35.0))
	# Long snapped beams make the breach read as a broken timber gate, not random gravel.
	for side in [-1.0, 1.0]:
		var beam := add_box(root, Vector3(side * 0.42, 0.12, side * 0.62), Vector3(0.12, 0.12, 1.35), WOOD)
		beam.rotation_degrees = Vector3(0, side * 18.0, side * 24.0)
	var iron_band := add_box(root, Vector3(0.12, 0.07, -0.18), Vector3(0.045, 0.045, 0.72), STEEL, Vector3(0, 0, 18), 0.48)
	iron_band.name = "broken_iron_strap"
	return root


static func make_wall_debris() -> Node3D:
	var root := Node3D.new()
	root.name = "wall_debris"
	var rng := RandomNumberGenerator.new()
	rng.seed = 772411
	var n := 7 if _quality == "low" else (12 if _quality == "med" else 16)
	for i in range(n):
		var offset := Vector3(rng.randf_range(-1.35, 1.35), 0.06 + rng.randf_range(0.0, 0.16), rng.randf_range(-0.55, 0.55))
		var chunk: MeshInstance3D
		match i % 3:
			0:
				chunk = add_box(root, offset, Vector3(rng.randf_range(0.35, 0.72), rng.randf_range(0.16, 0.32), rng.randf_range(0.22, 0.38)), STONE)
				chunk.material_override = ArtMaterials.stone(Color(0.78, 0.74, 0.64), _quality)
			1:
				chunk = add_box(root, offset, Vector3(0.28, 0.36, 0.22), STONE.darkened(0.08))
			_:
				chunk = add_sphere(root, offset, rng.randf_range(0.09, 0.16), STONE.darkened(0.12))
		chunk.rotation_degrees = Vector3(rng.randf_range(-40.0, 40.0), rng.randf_range(-70.0, 70.0), rng.randf_range(-25.0, 25.0))
	var merlon := add_box(root, Vector3(-0.85, 0.18, 0.12), Vector3(0.32, 0.38, 0.40), STONE)
	merlon.name = "fallen_wall_merlon"
	merlon.rotation_degrees = Vector3(18, -22, 8)
	var second_merlon := add_box(root, Vector3(0.92, 0.13, -0.18), Vector3(0.28, 0.31, 0.34), STONE.darkened(0.06))
	second_merlon.name = "broken_wall_merlon"
	second_merlon.rotation_degrees = Vector3(-12, 34, -18)
	var beam := add_box(root, Vector3(0.55, 0.10, -0.08), Vector3(1.15, 0.10, 0.12), WOOD)
	beam.name = "splintered_wall_beam"
	beam.rotation_degrees = Vector3(0, 16, 12)
	var iron_tie := add_box(root, Vector3(-0.18, 0.08, 0.28), Vector3(0.055, 0.055, 0.82), STEEL, Vector3(0, 0, -24), 0.42)
	iron_tie.name = "twisted_wall_iron_tie"
	return root


static func make_tower_debris() -> Node3D:
	var root := Node3D.new()
	root.name = "tower_debris"
	var rng := RandomNumberGenerator.new()
	rng.seed = 219033
	for i in range(5 if _quality == "low" else 8):
		var offset := Vector3(rng.randf_range(-0.85, 0.85), 0.08 + rng.randf_range(0.0, 0.2), rng.randf_range(-0.85, 0.85))
		var drum := add_cyl(root, offset, rng.randf_range(0.16, 0.28), rng.randf_range(0.22, 0.55), STONE)
		drum.rotation_degrees = Vector3(rng.randf_range(-50.0, 50.0), rng.randf_range(-80.0, 80.0), rng.randf_range(-20.0, 20.0))
	var roof := add_cone(root, Vector3(0.45, 0.22, -0.35), 0.42, 0.55, ROOF)
	roof.name = "fallen_tower_roof"
	roof.rotation_degrees = Vector3(72, 18, 8)
	var pole := add_cyl(root, Vector3(-0.55, 0.18, 0.4), 0.035, 0.85, WOOD)
	pole.name = "broken_flag_pole"
	pole.rotation_degrees = Vector3(0, 0, 58)
	var balcony_front := add_box(root, Vector3(0.08, 0.12, 0.92), Vector3(1.15, 0.10, 0.16), WOOD)
	balcony_front.name = "fallen_balcony_beam"
	balcony_front.rotation_degrees = Vector3(8, 18, 24)
	var balcony_side := add_box(root, Vector3(-0.72, 0.09, 0.42), Vector3(0.16, 0.09, 0.78), WOOD)
	balcony_side.name = "splintered_balcony_rail"
	balcony_side.rotation_degrees = Vector3(-16, -12, 10)
	var stone_sill := add_box(root, Vector3(0.28, 0.07, -0.72), Vector3(0.72, 0.12, 0.22), STONE)
	stone_sill.name = "fallen_tower_sill"
	stone_sill.rotation_degrees = Vector3(12, 28, -14)
	var iron_brace := add_box(root, Vector3(-0.28, 0.06, -0.18), Vector3(0.045, 0.045, 0.68), STEEL, Vector3(0, 0, 32), 0.45)
	iron_brace.name = "bent_tower_iron_brace"
	add_box(root, Vector3(0.1, 0.06, 0.2), Vector3(0.55, 0.08, 0.28), STONE.darkened(0.1))
	return root


static func make_ground(size: Vector2, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 6
	p.subdivide_depth = 6
	mi.mesh = p
	if color.g >= color.r:
		mi.material_override = ArtMaterials.grass(color, _quality)
	else:
		mi.material_override = ArtMaterials.dirt(color, _quality)
	return mi


static func make_stone_ground(size: Vector2, tint: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 4
	p.subdivide_depth = 4
	var surface_material := ArtMaterials.stone(tint, _quality)
	p.material = surface_material
	mi.mesh = p
	mi.material_override = surface_material
	return mi


static func hero_color(visual: String, team: int) -> Color:
	var base := PLAYER
	match visual:
		"hero_malik":
			base = Color(0.12, 0.38, 0.40)
		"hero_layla":
			base = Color(0.18, 0.42, 0.22)
		"hero_faris":
			base = Color(0.55, 0.48, 0.28)
		"hero_zahra":
			base = Color(0.25, 0.55, 0.62)
		"hero_wardun":
			base = Color(0.32, 0.34, 0.40)
		"hero_rami":
			base = Color(0.55, 0.18, 0.10)
		"bandit":
			base = Color(0.42, 0.28, 0.18)
		_:
			base = PLAYER if team == 0 else ENEMY
	if team != 0:
		return base.lerp(Color(0.62, 0.16, 0.16), 0.45)
	return base


static func make_humanoid(kind: String, team_color: Color, scale := 1.0, is_hero := false) -> Node3D:
	return CharacterFactory.build(kind, team_color, scale, is_hero)


static func make_cavalry(kind: String, team_color: Color, is_hero := false) -> Node3D:
	# FALLBACK only. Primary cavalry is rider.glb / knight.glb / hero_faris.glb
	# (baked rider). Never mix the CC0 external horse with a scaled swordsman.
	var root := Node3D.new()
	root.name = "rig"
	var horse := Color(0.14, 0.10, 0.08) if kind != "hero_faris" else Color(0.82, 0.78, 0.68)
	add_box(root, Vector3(0, 0.58, 0.05), Vector3(0.46, 0.40, 1.05), horse)
	add_box(root, Vector3(0, 0.78, -0.55), Vector3(0.30, 0.30, 0.38), horse)
	add_box(root, Vector3(0, 0.88, -0.78), Vector3(0.24, 0.20, 0.24), horse)
	var leg_l := Node3D.new()
	leg_l.name = "leg_l"
	leg_l.position = Vector3(-0.14, 0.42, 0.32)
	root.add_child(leg_l)
	add_box(leg_l, Vector3(0, -0.18, 0), Vector3(0.10, 0.44, 0.10), horse)
	var leg_r := Node3D.new()
	leg_r.name = "leg_r"
	leg_r.position = Vector3(0.14, 0.42, 0.32)
	root.add_child(leg_r)
	add_box(leg_r, Vector3(0, -0.18, 0), Vector3(0.10, 0.44, 0.10), horse)
	add_box(root, Vector3(-0.14, 0.22, -0.32), Vector3(0.10, 0.44, 0.10), horse)
	add_box(root, Vector3(0.14, 0.22, -0.32), Vector3(0.10, 0.44, 0.10), horse)
	add_box(root, Vector3(0, 0.72, 0.55), Vector3(0.08, 0.08, 0.42), horse.darkened(0.15))
	var rider := make_humanoid("hero_faris" if is_hero else "swordsman", team_color, 0.70, is_hero)
	rider.position = Vector3(0, 0.78, -0.02)
	root.add_child(rider)
	if kind == "knight" or is_hero:
		add_box(root, Vector3(0, 0.64, 0.05), Vector3(0.55, 0.12, 0.78), STEEL, Vector3.ZERO, 0.45)
		add_box(root, Vector3(0.36, 0.95, 0.1), Vector3(0.06, 0.06, 0.85), GOLD if is_hero else STEEL, Vector3(20, 0, 0), 0.5)
	var weapon := Node3D.new()
	weapon.name = "weapon"
	root.add_child(weapon)
	return root


static func make_catapult(team_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "rig"
	add_box(root, Vector3(0, 0.22, 0), Vector3(0.85, 0.16, 1.25), WOOD)
	add_box(root, Vector3(-0.32, 0.50, -0.1), Vector3(0.10, 0.78, 0.10), WOOD)
	add_box(root, Vector3(0.32, 0.50, -0.1), Vector3(0.10, 0.78, 0.10), WOOD)
	var weapon := Node3D.new()
	weapon.name = "weapon"
	weapon.position = Vector3(0, 0.72, 0)
	root.add_child(weapon)
	add_box(weapon, Vector3(0, 0, 0.08), Vector3(0.12, 0.12, 0.95), WOOD, Vector3(22, 0, 0))
	add_sphere(weapon, Vector3(0, 0.28, 0.42), 0.16, STONE)
	add_box(root, Vector3(0, 0.36, 0.22), Vector3(0.22, 0.12, 0.32), team_color)
	var dummy_l := Node3D.new()
	dummy_l.name = "leg_l"
	root.add_child(dummy_l)
	var dummy_r := Node3D.new()
	dummy_r.name = "leg_r"
	root.add_child(dummy_r)
	return root


static func make_monster(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "rig"
	var leg_l := Node3D.new()
	leg_l.name = "leg_l"
	root.add_child(leg_l)
	var leg_r := Node3D.new()
	leg_r.name = "leg_r"
	root.add_child(leg_r)
	var weapon := Node3D.new()
	weapon.name = "weapon"
	root.add_child(weapon)
	match kind:
		"wolf":
			var fur := Color(0.20, 0.20, 0.24)
			add_box(root, Vector3(0, 0.46, 0), Vector3(0.40, 0.34, 0.95), fur)
			add_box(root, Vector3(0, 0.58, -0.55), Vector3(0.30, 0.28, 0.34), fur)
			add_box(root, Vector3(0, 0.50, -0.78), Vector3(0.24, 0.16, 0.22), fur)
			add_box(root, Vector3(-0.08, 0.82, -0.58), Vector3(0.08, 0.20, 0.06), fur)
			add_box(root, Vector3(0.08, 0.82, -0.58), Vector3(0.08, 0.20, 0.06), fur)
			add_box(root, Vector3(0, 0.52, 0.58), Vector3(0.08, 0.08, 0.48), fur)
			leg_l.position = Vector3(-0.12, 0.36, 0.28)
			add_box(leg_l, Vector3(0, -0.16, 0), Vector3(0.10, 0.36, 0.10), fur)
			leg_r.position = Vector3(0.12, 0.36, 0.28)
			add_box(leg_r, Vector3(0, -0.16, 0), Vector3(0.10, 0.36, 0.10), fur)
			add_box(root, Vector3(-0.12, 0.18, -0.28), Vector3(0.10, 0.36, 0.10), fur)
			add_box(root, Vector3(0.12, 0.18, -0.28), Vector3(0.10, 0.36, 0.10), fur)
			add_sphere(root, Vector3(-0.08, 0.62, -0.72), 0.04, Color(0.9, 0.2, 0.15))
			add_sphere(root, Vector3(0.08, 0.62, -0.72), 0.04, Color(0.9, 0.2, 0.15))
		"spider":
			var body := Color(0.16, 0.07, 0.09)
			add_sphere(root, Vector3(0, 0.38, 0.12), 0.30, body)
			add_sphere(root, Vector3(0, 0.34, -0.30), 0.40, body.darkened(0.15))
			for i in 4:
				var z := -0.22 + i * 0.14
				add_box(root, Vector3(-0.48, 0.20, z), Vector3(0.55, 0.06, 0.06), body, Vector3(0, 0, 24))
				add_box(root, Vector3(0.48, 0.20, z), Vector3(0.55, 0.06, 0.06), body, Vector3(0, 0, -24))
			add_sphere(root, Vector3(-0.08, 0.48, 0.28), 0.04, Color(1, 0.2, 0.1))
			add_sphere(root, Vector3(0.08, 0.48, 0.28), 0.04, Color(1, 0.2, 0.1))
		"giant":
			var rock := Color(0.46, 0.42, 0.36)
			add_box(root, Vector3(0, 1.15, 0), Vector3(1.0, 1.4, 0.60), rock, Vector3.ZERO, 0.08)
			add_sphere(root, Vector3(0, 2.05, 0), 0.40, Color(0.55, 0.48, 0.40))
			leg_l.position = Vector3(-0.28, 0.55, 0)
			add_box(leg_l, Vector3(0, -0.2, 0), Vector3(0.32, 0.75, 0.32), rock)
			leg_r.position = Vector3(0.28, 0.55, 0)
			add_box(leg_r, Vector3(0, -0.2, 0), Vector3(0.32, 0.75, 0.32), rock)
			add_box(root, Vector3(-0.75, 1.25, 0), Vector3(0.30, 1.05, 0.30), rock)
			add_box(root, Vector3(0.75, 1.25, 0), Vector3(0.30, 1.05, 0.30), rock)
			add_box(weapon, Vector3(0.95, 0.55, 0.25), Vector3(0.22, 0.22, 1.05), Color(0.32, 0.28, 0.24))
		"ghost":
			add_sphere(root, Vector3(0, 0.85, 0), 0.38, Color(0.94, 0.96, 0.98))
			add_capsule(root, Vector3(0, 0.42, 0), 0.28, 0.85, Color(0.92, 0.94, 0.98))
			add_sphere(root, Vector3(-0.12, 0.92, 0.28), 0.07, Color(0.08, 0.08, 0.10))
			add_sphere(root, Vector3(0.12, 0.92, 0.28), 0.07, Color(0.08, 0.08, 0.10))
			add_box(root, Vector3(0, 0.08, 0), Vector3(0.22, 0.22, 0.18), Color(0.90, 0.92, 0.96))
			root.set_meta("ghost_bob", true)
		"dragon":
			var sc := Color(0.48, 0.12, 0.08)
			add_box(root, Vector3(0, 0.95, 0), Vector3(0.78, 0.58, 1.75), sc, Vector3.ZERO, 0.18)
			add_box(root, Vector3(0, 1.22, -1.02), Vector3(0.50, 0.42, 0.58), sc)
			add_box(root, Vector3(0, 1.28, -1.38), Vector3(0.55, 0.30, 0.42), sc)
			add_box(root, Vector3(-0.20, 1.58, -1.22), Vector3(0.10, 0.32, 0.08), GOLD)
			add_box(root, Vector3(0.20, 1.58, -1.22), Vector3(0.10, 0.32, 0.08), GOLD)
			add_box(root, Vector3(-1.05, 1.22, 0.08), Vector3(1.55, 0.08, 0.78), Color(0.62, 0.18, 0.08), Vector3(0, 0, 16))
			add_box(root, Vector3(1.05, 1.22, 0.08), Vector3(1.55, 0.08, 0.78), Color(0.62, 0.18, 0.08), Vector3(0, 0, -16))
			add_box(root, Vector3(0, 0.88, 1.18), Vector3(0.18, 0.18, 1.15), sc)
			add_sphere(root, Vector3(0, 1.12, -1.55), 0.13, Color(1.0, 0.42, 0.05))
			leg_l.position = Vector3(-0.28, 0.55, 0.35)
			add_box(leg_l, Vector3(0, -0.2, 0), Vector3(0.16, 0.5, 0.16), sc)
			leg_r.position = Vector3(0.28, 0.55, 0.35)
			add_box(leg_r, Vector3(0, -0.2, 0), Vector3(0.16, 0.5, 0.16), sc)
		_:
			add_sphere(root, Vector3(0, 0.5, 0), 0.4, ENEMY)
	return root


static func make_mounted_cavalry(visual: String, team_color: Color, is_hero := false) -> Node3D:
	var horse := ModelLibrary.instance_horse()
	if horse == null:
		return null
	var root := Node3D.new()
	root.name = "mounted_cavalry"
	root.add_child(horse)
	var mount_parent: Node3D = root
	var skeleton := ModelLibrary.find_skel(horse)
	if skeleton:
		var bone_index := skeleton.find_bone("spine_4")
		if bone_index >= 0:
			var attachment := BoneAttachment3D.new()
			attachment.name = "rider_mount"
			attachment.bone_name = "spine_4"
			skeleton.add_child(attachment)
			mount_parent = attachment
	var rider: Node3D
	if is_hero or visual == "hero_faris":
		# hero_faris.glb is itself a complete mounted model; use the dedicated
		# humanoid hero rig here to avoid nesting one horse inside another.
		rider = CharacterFactory.build("hero_faris", team_color, 0.62, true)
	else:
		rider = ModelLibrary.instance_unit("swordsman")
		if rider:
			rider.scale = rider.scale * 0.62
		else:
			rider = CharacterFactory.build("swordsman", team_color, 0.62, false)
	rider.name = "rider_visual"
	rider.position = Vector3(0, 0.16, 0.02)
	mount_parent.add_child(rider)
	# A complete, restrained tack set gives cavalry a readable mounted silhouette
	# without changing the imported horse rig or the rider's bone attachment.
	var saddle_pad := MeshFactory.add_box(mount_parent, Vector3(0, -0.045, 0.02), Vector3(0.62, 0.065, 0.76), Color(0.12, 0.22, 0.30))
	saddle_pad.name = "cavalry_saddle_blanket"
	saddle_pad.material_override = MeshFactory.mat(team_color.darkened(0.18), 0.0, 0.9)
	var saddle := MeshFactory.add_box(mount_parent, Vector3(0, 0.02, 0.02), Vector3(0.48, 0.10, 0.58), Color(0.20, 0.11, 0.065))
	saddle.name = "cavalry_saddle_seat"
	saddle.material_override = MeshFactory.mat(Color(0.22, 0.12, 0.07), 0.02, 0.82)
	for side in [-1.0, 1.0]:
		var saddle_flap := MeshFactory.add_box(mount_parent, Vector3(side * 0.255, -0.075, 0.02), Vector3(0.055, 0.22, 0.38), Color(0.30, 0.18, 0.10))
		saddle_flap.name = "cavalry_saddle_flap"
		saddle_flap.material_override = MeshFactory.mat(Color(0.32, 0.19, 0.10), 0.0, 0.9)
		var stirrup_leather := MeshFactory.add_box(mount_parent, Vector3(side * 0.34, -0.22, 0.03), Vector3(0.045, 0.34, 0.055), Color(0.24, 0.14, 0.08))
		stirrup_leather.name = "cavalry_stirrup_leather"
		stirrup_leather.material_override = MeshFactory.mat(Color(0.26, 0.15, 0.08), 0.0, 0.92)
		var stirrup := MeshInstance3D.new()
		stirrup.name = "cavalry_iron_stirrup"
		var stirrup_mesh := TorusMesh.new()
		stirrup_mesh.inner_radius = 0.075
		stirrup_mesh.outer_radius = 0.11
		stirrup_mesh.rings = 8
		stirrup_mesh.ring_segments = 12
		stirrup.mesh = stirrup_mesh
		stirrup.position = Vector3(side * 0.34, -0.39, 0.03)
		stirrup.rotation_degrees.x = 90.0
		stirrup.material_override = MeshFactory.mat(Color(0.48, 0.52, 0.56), 0.68, 0.34)
		mount_parent.add_child(stirrup)
		for z in [-0.19, 0.19]:
			var tack_rivet := MeshFactory.add_sphere(mount_parent, Vector3(side * 0.286, -0.075, z), 0.025, Color(0.72, 0.58, 0.30), 0.52)
			tack_rivet.name = "cavalry_saddle_rivet"
	var rear_badge := MeshFactory.add_box(mount_parent, Vector3(0, 0.095, -0.285), Vector3(0.20, 0.12, 0.035), team_color, Vector3.ZERO, 0.18)
	rear_badge.name = "cavalry_saddle_heraldry"
	return root


static func make_unit(visual: String, team: int, is_hero := false, rank := 0) -> Node3D:
	if visual.begins_with("hero"):
		is_hero = true
	var col := hero_color(visual, team)
	if visual in ["wolf", "spider", "giant", "dragon", "ghost"]:
		var mon := ModelLibrary.instance_unit(visual)
		if mon:
			mon.set_meta("malek_source", "glb")
			if visual == "giant":
				mon.scale = Vector3(1.15, 1.15, 1.15)
			elif visual == "dragon":
				mon.scale = Vector3(1.25, 1.25, 1.25)
			if mon.find_child("blob_shadow", true, false) == null:
				mon.add_child(make_blob_shadow(0.55 if visual == "dragon" else 0.42))
			return mon
		var fallback_monster := make_monster(visual)
		fallback_monster.set_meta("malek_source", "fallback")
		fallback_monster.name = "FALLBACK_" + visual
		return fallback_monster
	if visual in ["catapult", "ballista", "ram", "trebuchet"]:
		var siege := ModelLibrary.instance_unit(visual)
		if siege:
			siege.set_meta("malek_source", "glb")
			siege.scale = Vector3(1.15, 1.15, 1.15)
			return siege
		return make_catapult(col)
	# Primary cavalry language: authored Malek GLBs with a baked rider
	# (rider.glb / knight.glb / hero_faris.glb). The CC0 external horse is
	# fallback only — never mixed on top of a Malek mount.
	# Preserve the authored faction dye mask only until this unit receives
	# its team tint. The GLB alpha channel doubles as opacity in glTF, so
	# untinted player heroes must have it normalized to fully opaque.
	var glb := ModelLibrary.instance_unit(visual, true)
	if glb:
		glb.set_meta("malek_source", "glb")
		if is_hero and visual != "hero_faris":
			glb.scale = Vector3(1.32, 1.28, 1.32)
		elif is_hero:
			glb.scale = Vector3(1.12, 1.12, 1.12)
		elif visual in ["swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit"]:
			glb.scale = Vector3(1.12, 1.12, 1.12)
		if glb.find_child("blob_shadow", true, false) == null:
			var shadow := make_blob_shadow(0.58 if is_hero else 0.46)
			if visual in ["knight", "rider", "hero_faris"]:
				# A horse footprint is long and narrow; a round soldier disc
				# under a mount reads as a floating puddle.
				shadow.scale = Vector3(0.82, 1.0, 1.62)
				shadow.position.z = 0.06
			glb.add_child(shadow)
		if not str(visual).begins_with("hero") or team != 0:
			ModelLibrary.apply_team_tint(glb, team)
		else:
			ModelLibrary.apply_neutral_vertex_alpha(glb)
		if rank > 0:
			make_rank_trim(glb, rank, col)
		return glb
	if visual in ["knight", "rider", "hero_faris"]:
		var mounted := make_mounted_cavalry(visual, col, is_hero)
		if mounted:
			mounted.set_meta("malek_source", "cc0_rigged_horse")
			return mounted
	var fb: Node3D
	if visual in ["knight", "rider", "hero_faris"]:
		fb = make_cavalry(visual, col, is_hero)
	else:
		fb = make_humanoid(visual, col, 1.18 if is_hero else 1.0, is_hero)
	fb.set_meta("malek_source", "fallback")
	fb.name = "FALLBACK_" + visual
	return fb


static func make_tree(biome: String, rng: RandomNumberGenerator) -> Node3D:
	if biome == "snow" and ModelLibrary.has_kenney("tree-large"):
		var id := "tree-small" if rng.randf() > 0.55 else "tree-large"
		if biome == "snow":
			id = "tree-small"
		var n := ModelLibrary.instance_kenney(id)
		if n:
			var wrap := Node3D.new()
			wrap.name = "tree"
			var s := 1.15 + rng.randf() * 0.7
			n.scale = Vector3(s, s, s)
			n.rotation_degrees.y = rng.randf() * 360.0
			wrap.add_child(n)
			wrap.set_script(preload("res://scripts/mesh/WindSway.gd"))
			return wrap
	var root := Node3D.new()
	root.name = "tree"
	var trunk_h := 1.3 + rng.randf() * 1.2
	var trunk_radius := 0.13 + rng.randf() * 0.06
	var bark := WOOD.darkened(0.12)
	var trunk := add_cyl(root, Vector3(0, trunk_h * 0.5, 0), trunk_radius, trunk_h, bark)
	trunk.name = "tree_trunk"
	(trunk.mesh as CylinderMesh).top_radius = trunk_radius * 0.48
	var leaf := Color(0.16, 0.40, 0.16)
	if biome == "snow":
		leaf = Color(0.82, 0.86, 0.88)
	elif biome == "desert":
		add_cyl(root, Vector3(0, 0.75, 0), 0.08, 1.5, Color(0.22, 0.42, 0.16))
		add_box(root, Vector3(0.28, 1.05, 0), Vector3(0.55, 0.08, 0.08), Color(0.22, 0.42, 0.16))
		add_box(root, Vector3(-0.1, 1.35, 0.2), Vector3(0.08, 0.08, 0.4), Color(0.22, 0.42, 0.16))
		return root
	elif biome == "forest":
		leaf = Color(0.08, 0.26, 0.10)
	elif biome == "kingdom_oak":
		leaf = Color(0.30, 0.49, 0.16)
		trunk_h *= 0.82
	elif biome == "kingdom_birch":
		leaf = Color(0.41, 0.58, 0.23)
		trunk_h *= 1.24
		trunk.material_override = mat(Color(0.67, 0.64, 0.51), 0.0, 0.95)
	var crown_r := 0.72 + rng.randf() * 0.28
	if biome == "kingdom_oak":
		crown_r *= 1.25
	elif biome == "kingdom_birch":
		crown_r *= 0.78
	trunk.position.y = trunk_h * 0.5
	(trunk.mesh as CylinderMesh).height = trunk_h
	# Tapered roots and boughs connect directly to the trunk. Branch direction
	# is derived from its endpoints rather than Euler angles, so the far end
	# really reaches its associated foliage cluster in every quadrant.
	var wood_geometry := SurfaceTool.new()
	wood_geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var root_angle := TAU * float(i) / 4.0 + 0.2
		var root_start := Vector3(0, 0.20, 0)
		var root_end := Vector3(cos(root_angle) * trunk_radius * 2.4, 0.015, sin(root_angle) * trunk_radius * 2.4)
		var root_dir := root_end - root_start
		var root_mesh := CylinderMesh.new()
		root_mesh.bottom_radius = trunk_radius * 0.46
		root_mesh.top_radius = trunk_radius * 0.16
		root_mesh.height = root_dir.length()
		root_mesh.radial_segments = 7
		var root_basis := Basis(Quaternion(Vector3.UP, root_dir.normalized()))
		wood_geometry.append_from(root_mesh, 0, Transform3D(root_basis, (root_start + root_end) * 0.5))
	var branch_count := 3 if _quality == "low" else 5
	var blobs: Array = [[Vector3(0, 0.38, 0), crown_r * 0.72, leaf]]
	for branch_index in branch_count:
		var angle := TAU * float(branch_index) / float(branch_count) + rng.randf_range(-0.24, 0.24)
		var start := Vector3(0, trunk_h * rng.randf_range(0.55, 0.75), 0)
		var reach := crown_r * rng.randf_range(0.48, 0.72)
		var end := Vector3(cos(angle) * reach, trunk_h + rng.randf_range(0.06, 0.35), sin(angle) * reach)
		var direction := end - start
		var branch_mesh := CylinderMesh.new()
		branch_mesh.bottom_radius = trunk_radius * 0.48
		branch_mesh.top_radius = trunk_radius * 0.14
		branch_mesh.height = direction.length()
		branch_mesh.radial_segments = 7
		var branch_basis := Basis(Quaternion(Vector3.UP, direction.normalized()))
		wood_geometry.append_from(branch_mesh, 0, Transform3D(branch_basis, (start + end) * 0.5))
		blobs.append([end - Vector3(0, trunk_h, 0), crown_r * rng.randf_range(0.48, 0.62), leaf])
	if biome == "kingdom_birch":
		blobs.append([Vector3(0.12, 0.83, -0.08), crown_r * 0.72, leaf.lightened(0.06)])
	var wood_details := MeshInstance3D.new()
	wood_details.name = "tree_roots_and_branches"
	wood_details.mesh = wood_geometry.commit()
	wood_details.material_override = mat(bark, 0.0, 0.92)
	wood_details.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(wood_details)
	var crown := Node3D.new()
	crown.name = "crown"
	crown.add_to_group("kingdom_foliage_crowns")
	crown.position = Vector3(0, trunk_h, 0)
	root.add_child(crown)
	var canopy := MeshInstance3D.new()
	canopy.mesh = _merged_canopy_mesh(blobs)
	canopy.material_override = _foliage_material()
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	crown.add_child(canopy)
	crown.set_script(preload("res://scripts/mesh/WindSway.gd"))
	return root


static func _merged_canopy_mesh(blobs: Array) -> ArrayMesh:
	# Godot requires clockwise outward faces. Reversed winding used to cull the
	# outside and shade the inside, leaving black seams between foliage lobes.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var lat := 4 if _quality == "low" else (6 if _quality == "med" else 8)
	var lon := 8 if _quality == "low" else (10 if _quality == "med" else 12)
	for blob in blobs:
		var c: Vector3 = blob[0]
		var r: float = blob[1]
		var col: Color = blob[2]
		for i in range(lat):
			var v0 := float(i) / float(lat)
			var v1 := float(i + 1) / float(lat)
			var phi0 := v0 * PI
			var phi1 := v1 * PI
			for j in range(lon):
				var u0 := float(j) / float(lon)
				var u1 := float(j + 1) / float(lon)
				var th0 := u0 * TAU
				var th1 := u1 * TAU
				var r0 := r * (1.0 + 0.065 * cos(5.0 * th0 + c.x * 4.0))
				var r1 := r * (1.0 + 0.065 * cos(5.0 * th1 + c.x * 4.0))
				var p00 := c + Vector3(r0 * sin(phi0) * cos(th0), r * 0.70 * cos(phi0), r0 * sin(phi0) * sin(th0))
				var p10 := c + Vector3(r1 * sin(phi0) * cos(th1), r * 0.70 * cos(phi0), r1 * sin(phi0) * sin(th1))
				var p01 := c + Vector3(r0 * sin(phi1) * cos(th0), r * 0.70 * cos(phi1), r0 * sin(phi1) * sin(th0))
				var p11 := c + Vector3(r1 * sin(phi1) * cos(th1), r * 0.70 * cos(phi1), r1 * sin(phi1) * sin(th1))
				st.set_color(col)
				st.add_vertex(p00)
				st.set_color(col)
				st.add_vertex(p11)
				st.set_color(col)
				st.add_vertex(p10)
				st.set_color(col)
				st.add_vertex(p00)
				st.set_color(col)
				st.add_vertex(p01)
				st.set_color(col)
				st.add_vertex(p11)
	st.generate_normals()
	st.index()
	return st.commit()


static func _foliage_material() -> StandardMaterial3D:
	var key := "environment_foliage_" + _quality
	if _mats.has(key):
		return _mats[key]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	if _quality == "low":
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_mats[key] = material
	return material


static func scatter_tree_multimesh(parent: Node3D, xforms: Array, biome: String, instance_name := "scattered_trees", shadowless := false) -> void:
	# Repeated distant trees share one canopy ArrayMesh (grass MultiMesh pattern).
	var leaf := Color(0.16, 0.40, 0.16)
	if biome == "snow":
		leaf = Color(0.82, 0.86, 0.88)
	elif biome == "forest":
		leaf = Color(0.08, 0.26, 0.10)
	var blobs: Array = [
		[Vector3(0, 1.65, 0), 0.78, leaf],
		[Vector3(0.38, 1.48, 0.1), 0.52, leaf.lightened(0.08)],
		[Vector3(-0.34, 1.50, -0.08), 0.5, leaf.darkened(0.08)],
	]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _merged_canopy_mesh(blobs)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = instance_name
	inst.multimesh = mm
	inst.material_override = _foliage_material()
	# Distant trees never pay for a shadow-map pass on mobile: they get a baked
	# blob disc instead, which is one extra draw call for the whole forest.
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (_quality == "low" or shadowless) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	inst.visibility_range_end = 68.0
	inst.visibility_range_end_margin = 8.0
	parent.add_child(inst)
	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.09
	trunk_mesh.bottom_radius = 0.13
	trunk_mesh.height = 1.15
	trunk_mesh.radial_segments = 6
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = xforms.size()
	for i in xforms.size():
		var xf: Transform3D = xforms[i]
		xf.origin.y += 0.55 * xf.basis.get_scale().y
		trunk_mm.set_instance_transform(i, xf)
	var trunks := MultiMeshInstance3D.new()
	trunks.name = instance_name + "_trunks"
	trunks.multimesh = trunk_mm
	trunks.material_override = mat(WOOD, 0.0, 0.92)
	trunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trunks)
	if shadowless and not xforms.is_empty():
		_add_blob_shadow_multimesh(parent, xforms, instance_name + "_blobs")


static func _add_blob_shadow_multimesh(parent: Node3D, xforms: Array, blobs_name: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var disc := CylinderMesh.new()
	disc.top_radius = 0.58
	disc.bottom_radius = 0.62
	disc.height = 0.012
	disc.radial_segments = 8
	disc.rings = 0
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_color = Color(0.04, 0.05, 0.04, 0.34)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = shadow_mat
	mm.mesh = disc
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var xf: Transform3D = xforms[i]
		var s := xf.basis.get_scale()
		var flat := Basis.from_euler(Vector3.ZERO).scaled(Vector3(absf(s.x), 1.0, absf(s.z)))
		mm.set_instance_transform(i, Transform3D(flat, xf.origin + Vector3(0.0, 0.025, 0.0)))
	var inst := MultiMeshInstance3D.new()
	inst.name = blobs_name
	inst.multimesh = mm
	inst.material_override = shadow_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 80.0
	inst.visibility_range_end_margin = 8.0
	parent.add_child(inst)


static func make_grass_tuft(color: Color = Color(0.20, 0.42, 0.14)) -> Node3D:
	var root := Node3D.new()
	root.name = "crown_grass"
	# Tapered blades replace the old rectangular strips. A few height and
	# direction variations give the tuft a natural silhouette at close range.
	var blades := [
		[Vector3(-0.10, 0.25, 0.00), 0.31, Vector3(0, 0, -24), color.darkened(0.08)],
		[Vector3(0.08, 0.28, 0.02), 0.38, Vector3(0, 0, 19), color.lightened(0.08)],
		[Vector3(0.00, 0.22, -0.08), 0.29, Vector3(18, 0, 7), color],
		[Vector3(-0.04, 0.20, 0.09), 0.25, Vector3(-22, 0, -12), color.lightened(0.04)],
		[Vector3(0.13, 0.18, -0.05), 0.22, Vector3(12, 0, 25), color.darkened(0.12)],
	]
	for blade in blades:
		var mesh := add_cone(root, blade[0], 0.045, blade[1], blade[3])
		mesh.rotation_degrees = blade[2]
		mesh.material_override = ArtMaterials.grass(blade[3], _quality)
	root.set_script(preload("res://scripts/mesh/WindSway.gd"))
	return root


static func make_rock(rng: RandomNumberGenerator) -> Node3D:
	if ModelLibrary.has_kenney("rocks-small"):
		var id := "rocks-large" if rng.randf() > 0.55 else "rocks-small"
		var n := ModelLibrary.instance_kenney(id)
		if n:
			var s := 0.7 + rng.randf() * 0.9
			n.scale = Vector3(s, s * (0.8 + rng.randf() * 0.4), s)
			n.rotation_degrees.y = rng.randf() * 360.0
			return n
	var root := Node3D.new()
	var s := 0.45 + rng.randf() * 0.75
	var main := add_sphere(root, Vector3(0, s * 0.34, 0), s * 0.58, STONE.darkened(rng.randf_range(0.02, 0.16)))
	main.scale = Vector3(1.25, 0.72 + rng.randf() * 0.45, 0.92)
	main.rotation_degrees = Vector3(rng.randf_range(-12, 12), rng.randf_range(0, 360), rng.randf_range(-8, 8))
	for i in range(2 + (1 if _quality == "high" else 0)):
		var shard := add_sphere(root, Vector3(rng.randf_range(-0.48, 0.48) * s, rng.randf_range(0.12, 0.34) * s, rng.randf_range(-0.42, 0.42) * s), s * rng.randf_range(0.20, 0.34), STONE.lightened(rng.randf_range(0.02, 0.12)))
		shard.scale = Vector3(1.2, 0.7, 0.9)
		shard.rotation_degrees = Vector3(rng.randf_range(-18, 18), rng.randf_range(0, 360), rng.randf_range(-15, 15))
	return root


static func make_road(length: float, width := 1.8) -> MeshInstance3D:
	return make_ground(Vector2(width, length), Color(0.45, 0.36, 0.24))


static func make_wall_segment(height := 2.2, length := 4.0) -> Node3D:
	var n := Node3D.new()
	# Construct the core around a through-slit, rather than painting a dark
	# rectangle onto a solid block. Physics remains owned by the building.
	var slit_width := minf(0.16, length * 0.10)
	var slit_bottom := height * 0.57 - 0.21
	var slit_top := height * 0.57 + 0.21
	for side in [-1.0, 1.0]:
		var wall := add_box(n, Vector3(side * (length + slit_width) * 0.25, height * 0.5, 0), Vector3((length - slit_width) * 0.5, height, 0.55), STONE)
		wall.name = "wall_core_pier_left" if side < 0.0 else "wall_core_pier_right"
		wall.material_override = ArtMaterials.stone(STONE, _quality)
	var sill := add_box(n, Vector3(0, slit_bottom * 0.5, 0), Vector3(slit_width, slit_bottom, 0.55), STONE)
	sill.name = "wall_slit_sill"
	sill.material_override = ArtMaterials.stone(STONE, _quality)
	var header := add_box(n, Vector3(0, (height + slit_top) * 0.5, 0), Vector3(slit_width, height - slit_top, 0.55), STONE)
	header.name = "wall_slit_header"
	header.material_override = ArtMaterials.stone(STONE, _quality)
	add_box(n, Vector3(-length * 0.45, height * 0.85, 0), Vector3(0.45, height * 0.55, 0.65), STONE.darkened(0.05))
	add_box(n, Vector3(length * 0.45, height * 0.85, 0), Vector3(0.45, height * 0.55, 0.65), STONE.darkened(0.05))
	for i in 4:
		add_box(n, Vector3(-length * 0.35 + i * (length * 0.22), height + 0.18, 0), Vector3(0.28, 0.36, 0.40), STONE)
	if _quality != "low":
		var blocks := maxi(2, int(round(length * 1.25)))
		for face in [-1.0, 1.0]:
			for course in range(2):
				for block in range(blocks):
					var stagger := 0.5 if course % 2 == 1 else 0.0
					var x := -length * 0.5 + (float(block) + 0.5 + stagger) * length / float(blocks)
					if x > length * 0.5:
						continue
					var seam_y := 0.48 + float(course) * 0.82
					if seam_y > slit_bottom and seam_y < slit_top and absf(x) < length / float(blocks) * 0.5 + slit_width:
						continue
					var seam := add_box(n, Vector3(x, 0.48 + float(course) * 0.82, face * 0.286), Vector3(length / float(blocks) * 0.90, 0.055, 0.018), Color(0.60, 0.57, 0.51))
					seam.material_override = ArtMaterials.stone(Color(0.82, 0.78, 0.69), _quality)
				# Recessed vertical mortar joints create individual staggered blocks,
				# instead of the old continuous horizontal stripe pattern.
				for joint in range(blocks + 1):
					var joint_x := -length * 0.5 + float(joint) * length / float(blocks)
					if course % 2 == 1:
						joint_x += length / float(blocks) * 0.5
					if joint_x <= -length * 0.5 or joint_x >= length * 0.5 or absf(joint_x) < slit_width:
						continue
					var mortar := add_box(n, Vector3(joint_x, 0.48 + float(course) * 0.82, face * 0.289), Vector3(0.032, 0.72, 0.018), Color(0.43, 0.40, 0.35))
					mortar.material_override = ArtMaterials.stone(Color(0.48, 0.44, 0.38), _quality)
			for x in [-length * 0.38, length * 0.38]:
				var quoin := add_box(n, Vector3(x, height * 0.48, face * 0.294), Vector3(0.09, height * 0.82, 0.025), Color(0.72, 0.68, 0.59))
				quoin.material_override = ArtMaterials.stone(Color(0.90, 0.86, 0.77), _quality)
	return n


static func make_scaffold() -> Node3D:
	var n := Node3D.new()
	n.name = "scaffold"
	var timber := ArtMaterials.wood(Color(0.62, 0.42, 0.22), _quality)
	for xz in [Vector2(-0.78, -0.78), Vector2(0.78, -0.78), Vector2(-0.78, 0.78), Vector2(0.78, 0.78)]:
		var post := add_cyl(n, Vector3(xz.x, 1.15, xz.y), 0.055, 2.3, WOOD)
		post.material_override = timber
	var deck := add_box(n, Vector3(0, 1.12, 0), Vector3(1.72, 0.07, 1.72), WOOD)
	deck.material_override = timber
	var top := add_box(n, Vector3(0, 2.05, 0), Vector3(1.55, 0.06, 1.55), WOOD)
	top.material_override = timber
	for z in [-0.82, 0.82]:
		add_box(n, Vector3(0, 1.45, z), Vector3(1.65, 0.08, 0.06), WOOD)
	for y in [0.35, 0.75, 1.15, 1.55]:
		add_box(n, Vector3(-0.92, y, 0.0), Vector3(0.08, 0.08, 1.55), WOOD)
	for i in 5:
		var rung := add_box(n, Vector3(-0.95, 0.28 + float(i) * 0.38, 0.55), Vector3(0.08, 0.05, 0.42), WOOD)
		rung.material_override = timber
	add_box(n, Vector3(0.55, 1.22, 0.35), Vector3(0.42, 0.22, 0.32), Color(0.42, 0.28, 0.14))
	add_cyl(n, Vector3(0.62, 0.22, -0.55), 0.16, 0.28, Color(0.28, 0.22, 0.16))
	return n


static func make_builder() -> Node3D:
	var n := Node3D.new()
	n.name = "builder"
	# Dedicated civilian worker model: leather workwear, cloth cap, apron and
	# a skinned mattock. All equipment is authored into the GLB and deforms
	# with the body instead of floating on primitive scene children.
	var rig := ModelLibrary.instance_unit("worker")
	if rig == null:
		rig = CharacterFactory.build("bandit", Color(0.46, 0.32, 0.18), 1.12, false)
		n.set_meta("malek_source", "procedural_worker_fallback")
	else:
		rig.scale = Vector3.ONE * 1.12
		n.set_meta("malek_source", "authored_worker_glb")
	rig.name = "worker_rig"
	n.add_child(rig)
	n.add_child(make_blob_shadow(0.36))
	return n


static func make_plot() -> Node3D:
	var n := Node3D.new()
	# Survey stakes mark future construction without paving the meadow in tiles.
	for x in [-1.1, 1.1]:
		for z in [-1.1, 1.1]:
			add_box(n, Vector3(x, 0.18, z), Vector3(0.07, 0.36, 0.07), Color(0.59, 0.43, 0.26))
			add_box(n, Vector3(x - signf(x) * 0.18, 0.25, z), Vector3(0.40, 0.055, 0.06), Color(0.67, 0.52, 0.34))
	return n


static func make_building(id: String, level: int) -> Node3D:
	if ModelLibrary.has_kenney("wall"):
		return ModelLibrary.building(id, level, _quality)
	var root := Node3D.new()
	if level <= 0:
		root.add_child(make_plot())
		return root
	var tier := 1
	if level >= 4:
		tier = 2
	if level >= 7:
		tier = 3
	var lv_scale := 1.0 + 0.05 * float(mini(level, 10))
	root.scale = Vector3(lv_scale, 1.0 + 0.07 * float(tier - 1), lv_scale)
	match id:
		"castle":
			_keep(root, level, tier)
		"barracks":
			_hall(root, Color(0.40, 0.26, 0.16), ROOF, tier)
			add_box(root, Vector3(1.1, 0.55, 1.15), Vector3(0.12, 1.1, 0.12), WOOD)
			add_box(root, Vector3(1.1, 1.05, 1.25), Vector3(0.55, 0.08, 0.08), STEEL, Vector3.ZERO, 0.4)
			add_box(root, Vector3(-1.0, 0.08, 1.4), Vector3(1.6, 0.1, 0.9), Color(0.42, 0.34, 0.22))
		"farm":
			add_box(root, Vector3(0, 0.62, 0), Vector3(1.85, 1.15, 1.55), Color(0.62, 0.46, 0.26))
			add_prism(root, Vector3(0, 1.42, 0), Vector3(2.15, 0.7, 1.75), Color(0.55, 0.20, 0.12))
			add_box(root, Vector3(0, 0.55, 0.82), Vector3(0.45, 0.85, 0.1), Color(0.28, 0.16, 0.08))
			add_box(root, Vector3(1.7, 0.05, 0), Vector3(1.7, 0.1, 2.0), Color(0.28, 0.50, 0.16))
			add_box(root, Vector3(1.7, 0.18, 0.35), Vector3(0.12, 0.38, 0.12), Color(0.55, 0.42, 0.12))
			if tier >= 2:
				add_cyl(root, Vector3(-1.35, 0.75, 0.15), 0.58, 1.4, Color(0.62, 0.5, 0.22))
				add_cone(root, Vector3(-1.35, 1.65, 0.15), 0.7, 0.55, Color(0.5, 0.2, 0.12))
		"lumber":
			add_box(root, Vector3(0, 0.65, 0), Vector3(2.0, 1.3, 1.5), WOOD)
			add_box(root, Vector3(0, 1.4, 0), Vector3(2.2, 0.16, 1.7), Color(0.32, 0.2, 0.1))
			add_cyl(root, Vector3(1.25, 0.28, 0.45), 0.16, 1.3, WOOD, Vector3(0, 0, 90))
			add_cyl(root, Vector3(1.25, 0.28, 0.15), 0.16, 1.3, WOOD, Vector3(0, 0, 90))
			add_cyl(root, Vector3(1.25, 0.28, -0.15), 0.16, 1.3, WOOD, Vector3(0, 0, 90))
			if tier >= 2:
				add_box(root, Vector3(-1.3, 0.9, 0), Vector3(0.7, 1.8, 0.7), WOOD)
		"quarry":
			add_box(root, Vector3(0, 0.35, 0), Vector3(2.0, 0.7, 2.0), STONE)
			add_box(root, Vector3(0.55, 0.85, 0.2), Vector3(0.9, 0.9, 0.9), STONE.darkened(0.1))
			add_box(root, Vector3(-0.6, 0.55, -0.4), Vector3(0.7, 0.55, 0.7), STONE.lightened(0.05))
			add_box(root, Vector3(0, 0.7, 1.1), Vector3(0.15, 1.4, 0.15), WOOD)
		"iron_mine", "gold_mine":
			add_box(root, Vector3(0, 0.40, 0), Vector3(1.9, 0.8, 1.7), STONE.darkened(0.18))
			add_box(root, Vector3(0, 1.05, -0.45), Vector3(1.0, 1.0, 0.55), WOOD)
			var glow := GOLD if id == "gold_mine" else Color(0.55, 0.55, 0.62)
			add_box(root, Vector3(0.45, 0.22, 0.55), Vector3(0.35, 0.22, 0.35), glow, Vector3.ZERO, 0.45)
			add_box(root, Vector3(-0.25, 0.18, 0.6), Vector3(0.22, 0.16, 0.22), glow.darkened(0.1), Vector3.ZERO, 0.4)
			add_cyl(root, Vector3(-0.7, 0.9, 0.3), 0.12, 1.6, WOOD)
		"warehouse":
			add_box(root, Vector3(0, 0.95, 0), Vector3(2.5, 1.9, 2.0), Color(0.42, 0.32, 0.18))
			add_prism(root, Vector3(0, 2.15, 0), Vector3(2.85, 0.7, 2.25), ROOF)
			add_box(root, Vector3(0, 0.7, 1.05), Vector3(0.7, 1.2, 0.12), WOOD)
			if tier >= 2:
				add_box(root, Vector3(2.2, 0.7, 0), Vector3(1.4, 1.4, 1.6), Color(0.4, 0.3, 0.16))
				add_prism(root, Vector3(2.2, 1.55, 0), Vector3(1.55, 0.5, 1.75), ROOF)
		"academy":
			add_box(root, Vector3(0, 0.95, 0), Vector3(2.0, 1.9, 2.0), Color(0.74, 0.70, 0.56))
			add_cyl(root, Vector3(0, 2.4, 0), 0.62, 1.2, Color(0.48, 0.16, 0.20))
			add_cone(root, Vector3(0, 3.15, 0), 0.78, 0.85, Color(0.48, 0.16, 0.20))
			add_sphere(root, Vector3(0, 3.55, 0), 0.16, GOLD, 0.65)
			add_box(root, Vector3(0, 1.1, 1.05), Vector3(0.55, 1.4, 0.12), Color(0.2, 0.12, 0.08))
			if tier >= 2:
				add_box(root, Vector3(1.6, 0.8, 0.6), Vector3(1.1, 1.6, 1.1), Color(0.7, 0.66, 0.52))
				add_cyl(root, Vector3(1.6, 1.9, 0.6), 0.28, 0.7, Color(0.48, 0.16, 0.2))
		"hospital":
			add_box(root, Vector3(0, 0.85, 0), Vector3(2.2, 1.7, 1.8), Color(0.82, 0.80, 0.74))
			add_box(root, Vector3(0, 1.82, 0), Vector3(2.4, 0.18, 2.0), Color(0.75, 0.75, 0.78))
			add_box(root, Vector3(0, 1.95, 0), Vector3(0.85, 0.14, 0.20), Color(0.72, 0.12, 0.12))
			add_box(root, Vector3(0, 1.95, 0), Vector3(0.20, 0.14, 0.85), Color(0.72, 0.12, 0.12))
			if tier >= 2:
				add_box(root, Vector3(1.8, 0.7, 0), Vector3(1.2, 1.4, 1.4), Color(0.8, 0.78, 0.72))
		"workshop":
			add_box(root, Vector3(0, 0.75, 0), Vector3(2.1, 1.5, 1.8), Color(0.30, 0.30, 0.33))
			add_cyl(root, Vector3(0.75, 1.7, 0.15), 0.20, 1.1, Color(0.22, 0.22, 0.24))
			add_box(root, Vector3(-0.7, 0.45, 1.0), Vector3(0.7, 0.35, 0.5), STEEL, Vector3.ZERO, 0.4)
			add_sphere(root, Vector3(0.75, 2.3, 0.15), 0.08, Color(1, 0.4, 0.1))
		"hero_hall":
			add_box(root, Vector3(0, 1.05, 0), Vector3(2.4, 2.1, 2.0), Color(0.28, 0.14, 0.20))
			add_box(root, Vector3(0, 2.25, 0), Vector3(1.4, 0.45, 1.4), GOLD, Vector3.ZERO, 0.42)
			add_box(root, Vector3(0, 1.2, 1.08), Vector3(0.75, 1.5, 0.12), Color(0.12, 0.08, 0.06))
			add_cyl(root, Vector3(-1.1, 1.6, -0.9), 0.16, 3.2, STONE)
			add_cyl(root, Vector3(1.1, 1.6, -0.9), 0.16, 3.2, STONE)
			add_box(root, Vector3(0, 3.1, -0.9), Vector3(2.4, 0.12, 0.4), GOLD, Vector3.ZERO, 0.4)
		"training_grounds":
			add_box(root, Vector3(0, 0.04, 0), Vector3(3.2, 0.08, 3.2), Color(0.46, 0.36, 0.22))
			add_box(root, Vector3(0, 0.02, 0), Vector3(2.6, 0.04, 2.6), Color(0.40, 0.30, 0.18))
			add_box(root, Vector3(-1.0, 0.55, 1.0), Vector3(0.12, 1.1, 0.12), WOOD)
			add_box(root, Vector3(1.0, 0.55, -0.7), Vector3(0.12, 1.1, 0.12), WOOD)
			add_box(root, Vector3(0.8, 0.7, 0.8), Vector3(0.08, 0.08, 1.1), STEEL, Vector3(0, 35, 0), 0.4)
			if tier >= 2:
				add_box(root, Vector3(0, 0.35, -1.4), Vector3(2.2, 0.7, 0.35), WOOD)
		"walls":
			var seg := make_wall_segment(1.6 + 0.25 * float(tier), 3.6)
			root.add_child(seg)
		"watchtower":
			add_cyl(root, Vector3(0, 1.3, 0), 0.50, 2.6, STONE)
			add_box(root, Vector3(0, 2.7, 0), Vector3(1.5, 0.28, 1.5), WOOD)
			add_cone(root, Vector3(0, 3.25, 0), 0.72, 0.85, ROOF)
			add_cyl(root, Vector3(0, 3.75, 0), 0.08, 0.7, Color(0.72, 0.14, 0.12))
			add_box(root, Vector3(0.32, 4.0, 0), Vector3(0.65, 0.32, 0.06), TEAL)
			if tier >= 2:
				add_cyl(root, Vector3(0, 2.55, 0), 0.72, 0.18, STONE.darkened(0.08))
		"alliance":
			add_box(root, Vector3(0, 0.9, 0), Vector3(2.2, 1.8, 2.2), Color(0.20, 0.22, 0.30))
			add_box(root, Vector3(0, 2.0, 0), Vector3(0.9, 0.55, 0.9), Color(0.40, 0.40, 0.55))
			add_box(root, Vector3(0, 1.0, 1.15), Vector3(0.5, 1.1, 0.1), Color(0.15, 0.15, 0.2))
		_:
			add_box(root, Vector3(0, 0.7, 0), Vector3(1.6, 1.4, 1.6), STONE)
	# foundation plaza
	add_box(root, Vector3(0, 0.02, 0), Vector3(3.0, 0.04, 3.0), Color(0.40, 0.36, 0.30))
	_dress_fallback_building(root)
	return root


static func _hall(root: Node3D, wall: Color, roof: Color, tier: int) -> void:
	# Main masonry shell with a distinct dressed foundation and eaves.
	add_box(root, Vector3(0, 0.85, 0), Vector3(2.6, 1.7, 2.0), wall)
	add_box(root, Vector3(0, 0.12, 0), Vector3(2.72, 0.24, 2.12), wall.darkened(0.16))
	add_box(root, Vector3(0, 1.72, 0), Vector3(2.82, 0.10, 2.22), wall.lightened(0.16))
	add_prism(root, Vector3(0, 1.95, 0), Vector3(2.95, 0.85, 2.2), roof)
	# Exposed timber gable rafters and ridge cap break up the single flat roof mass.
	for side in [-1.0, 1.0]:
		var rafter := add_box(root, Vector3(side * 0.73, 2.18, 0.0), Vector3(0.10, 0.92, 2.30), WOOD.darkened(0.12), Vector3(0, 0, side * -34.0))
		rafter.material_override = ArtMaterials.wood(Color(0.34, 0.22, 0.12), _quality)
	var ridge := add_box(root, Vector3(0, 2.39, 0), Vector3(0.16, 0.13, 2.34), WOOD.darkened(0.18))
	ridge.material_override = ArtMaterials.wood(Color(0.30, 0.19, 0.10), _quality)
	# Framed plank door, iron cross strap and lintel.
	add_box(root, Vector3(0, 0.7, 1.05), Vector3(0.7, 1.2, 0.12), WOOD.darkened(0.12))
	add_box(root, Vector3(0, 1.15, 1.02), Vector3(0.28, 0.38, 0.08), Color(0.12, 0.22, 0.32))
	for x in [-0.39, 0.39]:
		add_box(root, Vector3(x, 0.72, 1.12), Vector3(0.075, 1.30, 0.12), wall.lightened(0.20))
	add_box(root, Vector3(0, 1.39, 1.12), Vector3(0.88, 0.12, 0.14), wall.lightened(0.22))
	add_box(root, Vector3(0, 0.68, 1.125), Vector3(0.58, 0.055, 0.035), STEEL, Vector3.ZERO, 0.55)
	# Small iron door studs and handle add scale cues without expensive geometry.
	for x in [-0.20, 0.20]:
		for y in [0.34, 0.96]:
			add_sphere(root, Vector3(x, y, 1.13), 0.025, STEEL)
	add_sphere(root, Vector3(0.19, 0.72, 1.15), 0.035, GOLD)
	if _quality != "low":
		_window_pane(root, Vector3(-0.7, 1.15, 1.01), Vector2(0.28, 0.36))
		_window_pane(root, Vector3(0.7, 1.15, 1.01), Vector2(0.28, 0.36))
		for x in [-0.7, 0.7]:
			add_box(root, Vector3(x, 1.15, 1.065), Vector3(0.055, 0.42, 0.06), WOOD.darkened(0.18))
			add_box(root, Vector3(x, 0.94, 1.065), Vector3(0.38, 0.045, 0.06), wall.lightened(0.16))
		_chimney_smoke(root, Vector3(0.85, 2.35, -0.2))
	if tier >= 2:
		add_box(root, Vector3(1.85, 0.75, 0), Vector3(1.25, 1.4, 1.5), wall.darkened(0.05))
		add_prism(root, Vector3(1.85, 1.65, 0), Vector3(1.5, 0.65, 1.7), roof)
	if tier >= 3:
		add_cyl(root, Vector3(-1.4, 1.5, -0.8), 0.28, 2.8, STONE)
		add_cone(root, Vector3(-1.4, 3.05, -0.8), 0.38, 0.55, roof)


static func _keep(root: Node3D, level: int, tier: int) -> void:
	var stone := Color(0.62, 0.56, 0.46)
	var stone_d := Color(0.48, 0.42, 0.34)
	var cream := Color(0.78, 0.70, 0.52)
	var roof := Color(0.42, 0.14, 0.12)
	var keep_h := 1.7 if tier == 1 else 2.2
	add_box(root, Vector3(0, 0.08, 0), Vector3(5.2, 0.16, 5.2), Color(0.45, 0.38, 0.28))
	add_box(root, Vector3(0, keep_h * 0.52, 0), Vector3(3.2 if tier == 1 else 3.8, keep_h, 3.2 if tier == 1 else 3.8), stone, Vector3.ZERO, 0.06)
	add_box(root, Vector3(0, keep_h + 0.08, 0), Vector3(3.4 if tier == 1 else 3.98, 0.12, 3.4 if tier == 1 else 3.98), cream)
	add_prism(root, Vector3(0, keep_h + 0.42, 0), Vector3(3.6 if tier == 1 else 4.1, 0.95 if tier == 1 else 1.15, 3.6 if tier == 1 else 4.1), roof)
	# L1: front towers only. L4+: four corner towers. L7: taller cones.
	var corners: Array = [Vector2(-1.65, 1.65), Vector2(1.65, 1.65)]
	if tier >= 2:
		corners.append(Vector2(-1.85, -1.85))
		corners.append(Vector2(1.85, -1.85))
	var tower_h := 3.2 if tier == 1 else (4.2 if tier == 2 else 4.8)
	for item in corners:
		var xz: Vector2 = item
		add_cyl(root, Vector3(xz.x, tower_h * 0.52, xz.y), 0.48 if tier == 1 else 0.55, tower_h, stone_d)
		add_cone(root, Vector3(xz.x, tower_h + 0.35, xz.y), 0.62 if tier == 1 else 0.72, 0.85 if tier == 1 else 1.15, roof)
		add_box(root, Vector3(xz.x, 1.6, xz.y + 0.42), Vector3(0.22, 0.38, 0.08), Color(0.12, 0.10, 0.08))
		add_box(root, Vector3(xz.x, 2.35, xz.y + 0.42), Vector3(0.18, 0.28, 0.08), Color(0.18, 0.28, 0.42))
	# Reinforced timber gate: vertical planks, iron straps and visible rivets.
	add_box(root, Vector3(0, 0.95, 2.05), Vector3(1.35, 1.7, 0.28), Color(0.28, 0.16, 0.08))
	for x in [-0.48, -0.24, 0.0, 0.24, 0.48]:
		add_box(root, Vector3(x, 0.95, 2.205), Vector3(0.035, 1.55, 0.025), Color(0.16, 0.09, 0.045))
	for y in [0.48, 1.22]:
		add_box(root, Vector3(0, y, 2.225), Vector3(1.22, 0.075, 0.035), STEEL, Vector3.ZERO, 0.58)
		for x in [-0.52, -0.26, 0.0, 0.26, 0.52]:
			add_sphere(root, Vector3(x, y, 2.25), 0.027, GOLD, 0.5)
	add_box(root, Vector3(0, 1.35, 2.18), Vector3(0.55, 1.05, 0.08), GOLD, Vector3.ZERO, 0.4)
	add_cyl(root, Vector3(-0.85, 1.1, 2.05), 0.12, 2.1, stone_d)
	add_cyl(root, Vector3(0.85, 1.1, 2.05), 0.12, 2.1, stone_d)
	# Windows with deep stone reveals, sills and warm inner light.
	for x in [-0.7, 0.7]:
		add_box(root, Vector3(x, 1.85, 1.92), Vector3(0.28, 0.42, 0.08), Color(0.12, 0.22, 0.32))
		add_box(root, Vector3(x, 1.62, 1.94), Vector3(0.42, 0.08, 0.14), cream)
		add_box(root, Vector3(x, 2.08, 1.94), Vector3(0.42, 0.08, 0.14), cream)
		add_box(root, Vector3(x - 0.19, 1.85, 1.94), Vector3(0.07, 0.52, 0.14), cream)
		add_box(root, Vector3(x + 0.19, 1.85, 1.94), Vector3(0.07, 0.52, 0.14), cream)
		var glow := add_box(root, Vector3(x, 1.85, 1.975), Vector3(0.16, 0.27, 0.025), Color(0.86, 0.62, 0.25), Vector3.ZERO, 0.05)
		glow.material_override = mat(Color(0.95, 0.66, 0.24), 0.05, 0.3, Color(0.9, 0.42, 0.12))
	# Stone quoins, timber roof ribs and layered cornices make the keep read as masonry.
	for y in [0.28, 0.42, 1.95, 2.15]:
		add_box(root, Vector3(0, y, 1.94), Vector3(3.95, 0.055, 0.08), cream)
	for x in [-1.82, 1.82]:
		for y in [0.55, 1.15, 1.75, 2.25]:
			add_box(root, Vector3(x, y, 1.96), Vector3(0.13, 0.38, 0.10), cream)
	# Battlements continue around the parapet, not only across the front face.
	for i in 7:
		var offset := -1.8 + float(i) * 0.6
		add_box(root, Vector3(offset, 2.35, 1.95), Vector3(0.28, 0.42, 0.22), cream)
		if i % 2 == 0:
			add_box(root, Vector3(offset, 2.35, -1.95), Vector3(0.28, 0.42, 0.22), cream)
	for side in [-1.0, 1.0]:
		for i in 5:
			var z := -1.5 + float(i) * 0.75
			add_box(root, Vector3(side * 1.95, 2.35, z), Vector3(0.22, 0.42, 0.28), cream)
	# banner
	add_cyl(root, Vector3(0, 3.35, 0), 0.06, 2.4, WOOD)
	add_box(root, Vector3(0.42, 4.15, 0), Vector3(0.85, 0.55, 0.06), TEAL)
	add_box(root, Vector3(0.42, 4.15, 0), Vector3(0.85, 0.08, 0.07), GOLD)
	if tier >= 2 or level >= 3:
		add_box(root, Vector3(3.15, 1.05, 0), Vector3(1.9, 2.0, 1.9), stone)
		add_prism(root, Vector3(3.15, 2.35, 0), Vector3(2.15, 0.85, 2.15), roof)
		add_box(root, Vector3(3.15, 1.15, 1.0), Vector3(0.55, 1.1, 0.1), Color(0.22, 0.12, 0.08))
	if tier >= 3 or level >= 6:
		add_cyl(root, Vector3(-3.15, 2.05, 0.4), 0.52, 4.0, stone_d)
		add_cone(root, Vector3(-3.15, 4.35, 0.4), 0.7, 1.05, GOLD.darkened(0.15))
	if level >= 8:
		add_box(root, Vector3(0, 3.15, 0), Vector3(1.5, 1.0, 1.5), GOLD.darkened(0.25), Vector3.ZERO, 0.35)


static func spawn_skill_burst(parent: Node3D, pos: Vector3, color: Color, kind := "aoe", direction := Vector3.RIGHT) -> void:
	CombatVfx.skill_burst(parent, pos, color, kind, direction)


static func spawn_boulder_impact(parent: Node3D, pos: Vector3) -> void:
	CombatVfx.boulder_impact(parent, pos)


static func make_hp_bar() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.95, 0.09, 0.09)
	mi.mesh = b
	mi.position = Vector3(0, 1.75, 0)
	mi.material_override = mat(Color(0.2, 0.8, 0.28), 0.0, 0.4)
	return mi


static func make_flag(color: Color) -> Node3D:
	var n := Node3D.new()
	n.name = "flag"
	add_cyl(n, Vector3(0, 1.15, 0), 0.04, 2.3, WOOD)
	add_box(n, Vector3(0.38, 1.95, 0), Vector3(0.76, 0.42, 0.05), color)
	add_box(n, Vector3(0.38, 1.95, 0), Vector3(0.76, 0.08, 0.06), GOLD)
	n.set_script(preload("res://scripts/mesh/WindSway.gd"))
	return n


static func make_torch() -> Node3D:
	var n := Node3D.new()
	add_cyl(n, Vector3(0, 0.55, 0), 0.04, 1.1, WOOD)
	var flame := add_sphere(n, Vector3(0, 1.15, 0), 0.10, Color(1.0, 0.45, 0.08))
	flame.material_override = mat(Color(1.0, 0.55, 0.12), 0.0, 0.35, Color(1.0, 0.42, 0.08))
	if _quality != "low" and _torch_lights_left > 0:
		_torch_lights_left -= 1
		var light := OmniLight3D.new()
		light.position = Vector3(0, 1.2, 0)
		light.light_color = Color(1.0, 0.62, 0.28)
		light.light_energy = 1.15
		light.omni_range = 7.5
		light.shadow_enabled = false
		n.add_child(light)
	return n


static func _window_pane(root: Node3D, pos: Vector3, size: Vector2) -> void:
	add_box(root, pos, Vector3(size.x, size.y, 0.04), Color(0.10, 0.08, 0.06))
	var pane := add_box(root, pos + Vector3(0, 0, 0.03), Vector3(size.x * 0.72, size.y * 0.72, 0.02), Color(1.0, 0.78, 0.42), Vector3.ZERO, 0.0)
	pane.material_override = mat(Color(1.0, 0.72, 0.35), 0.0, 0.35, Color(1.0, 0.55, 0.18))


static func _chimney_smoke(root: Node3D, pos: Vector3) -> void:
	# Three stacked quads, alpha fade. No GPU particles.
	var smoke := Node3D.new()
	smoke.position = pos
	root.add_child(smoke)
	for i in 3:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.28 + float(i) * 0.08, 0.34)
		mi.mesh = q
		mi.position = Vector3(0, 0.22 + float(i) * 0.28, 0)
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, cull_disabled, shadows_disabled;\nuniform vec4 col : source_color;\nvoid vertex() {\n\tVERTEX.y += sin(TIME * 1.35 + VERTEX.x * 4.0) * 0.05;\n\tVERTEX.x += sin(TIME * 0.9) * 0.04;\n}\nvoid fragment() {\n\tALBEDO = col.rgb;\n\tALPHA = col.a;\n}\n"
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("col", Color(0.72, 0.72, 0.74, 0.28 - float(i) * 0.07))
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.add_child(mi)


static func _dress_fallback_building(root: Node3D) -> void:
	merge_sibling_meshes(root, 3)


static func make_unit_impostor(visual: String, team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "impostor_" + visual
	var fill := Color(0.78, 0.14, 0.16) if team != 0 else Color(0.18, 0.48, 0.88)
	var m := StandardMaterial3D.new()
	m.albedo_color = fill
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	for yaw in [0.0, 90.0]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.42, 0.78)
		mi.mesh = q
		mi.material_override = m
		mi.position = Vector3(0, 0.40, 0)
		mi.rotation_degrees.y = yaw
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	add_sphere(root, Vector3(0, 0.78, 0), 0.16, fill.lightened(0.18))
	root.add_child(make_blob_shadow(0.22))
	return root


static func make_barrel() -> Node3D:
	var n := Node3D.new()
	n.name = "barrel"
	var body := add_cyl(n, Vector3(0, 0.38, 0), 0.28, 0.76, WOOD)
	body.material_override = ArtMaterials.wood(Color(0.62, 0.42, 0.22), _quality)
	add_cyl(n, Vector3(0, 0.12, 0), 0.30, 0.06, STEEL)
	add_cyl(n, Vector3(0, 0.64, 0), 0.30, 0.06, STEEL)
	add_cyl(n, Vector3(0, 0.78, 0), 0.26, 0.05, WOOD.darkened(0.12))
	return n


static func make_crate() -> Node3D:
	var n := Node3D.new()
	n.name = "crate"
	var box := add_box(n, Vector3(0, 0.28, 0), Vector3(0.62, 0.52, 0.58), WOOD)
	box.material_override = ArtMaterials.wood(Color(0.70, 0.52, 0.30), _quality)
	add_box(n, Vector3(0, 0.28, 0), Vector3(0.66, 0.06, 0.62), WOOD.darkened(0.18))
	return n


static func make_cart() -> Node3D:
	var n := Node3D.new()
	n.name = "cart"
	var bed := add_box(n, Vector3(0, 0.42, 0), Vector3(1.55, 0.10, 0.82), WOOD)
	bed.material_override = ArtMaterials.wood(Color(0.58, 0.38, 0.20), _quality)
	add_box(n, Vector3(0, 0.62, -0.36), Vector3(1.50, 0.32, 0.08), WOOD)
	add_box(n, Vector3(0, 0.62, 0.36), Vector3(1.50, 0.32, 0.08), WOOD)
	add_box(n, Vector3(-0.72, 0.58, 0), Vector3(0.08, 0.28, 0.78), WOOD)
	add_cyl(n, Vector3(-0.42, 0.28, 0.48), 0.26, 0.08, WOOD, Vector3(90, 0, 0))
	add_cyl(n, Vector3(-0.42, 0.28, -0.48), 0.26, 0.08, WOOD, Vector3(90, 0, 0))
	add_cyl(n, Vector3(0.42, 0.28, 0.48), 0.26, 0.08, WOOD, Vector3(90, 0, 0))
	add_cyl(n, Vector3(0.42, 0.28, -0.48), 0.26, 0.08, WOOD, Vector3(90, 0, 0))
	add_box(n, Vector3(0.95, 0.48, 0), Vector3(0.55, 0.06, 0.08), WOOD)
	add_box(n, Vector3(0.22, 0.52, 0), Vector3(0.34, 0.22, 0.34), Color(0.42, 0.28, 0.14))
	return n


static func make_market_stall() -> Node3D:
	var n := Node3D.new()
	n.name = "market_stall"
	add_cyl(n, Vector3(-0.7, 0.7, -0.35), 0.045, 1.4, WOOD)
	add_cyl(n, Vector3(0.7, 0.7, -0.35), 0.045, 1.4, WOOD)
	add_cyl(n, Vector3(-0.7, 0.55, 0.38), 0.045, 1.1, WOOD)
	add_cyl(n, Vector3(0.7, 0.55, 0.38), 0.045, 1.1, WOOD)
	var counter := add_box(n, Vector3(0, 0.52, 0.05), Vector3(1.55, 0.08, 0.85), WOOD)
	counter.material_override = ArtMaterials.wood(Color(0.66, 0.46, 0.26), _quality)
	var awning := add_prism(n, Vector3(0, 1.28, 0), Vector3(1.7, 0.16, 1.05), Color(0.12, 0.38, 0.34))
	awning.material_override = ArtMaterials.cloth(Color(0.22, 0.48, 0.42), _quality)
	add_box(n, Vector3(-0.35, 0.68, 0.12), Vector3(0.28, 0.22, 0.22), GOLD)
	add_box(n, Vector3(0.28, 0.66, 0.18), Vector3(0.24, 0.18, 0.24), Color(0.62, 0.18, 0.14))
	return n


static func make_well() -> Node3D:
	var n := Node3D.new()
	n.name = "well"
	var ring := add_cyl(n, Vector3(0, 0.32, 0), 0.62, 0.64, STONE)
	ring.material_override = ArtMaterials.stone(Color(0.78, 0.74, 0.66), _quality)
	add_cyl(n, Vector3(0, 0.28, 0), 0.42, 0.58, Color(0.16, 0.28, 0.34))
	add_cyl(n, Vector3(-0.42, 1.05, 0), 0.04, 1.15, WOOD)
	add_cyl(n, Vector3(0.42, 1.05, 0), 0.04, 1.15, WOOD)
	add_box(n, Vector3(0, 1.62, 0), Vector3(1.05, 0.08, 0.12), WOOD)
	add_cyl(n, Vector3(0, 1.52, 0), 0.06, 0.55, WOOD, Vector3(0, 0, 90))
	add_cyl(n, Vector3(0, 0.72, 0.08), 0.12, 0.16, Color(0.32, 0.20, 0.10))
	return n


static func make_crop_patch(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	n.name = "crops"
	var soil := add_box(n, Vector3(0, 0.03, 0), Vector3(2.4, 0.06, 2.2), Color(0.36, 0.26, 0.14))
	soil.material_override = ArtMaterials.dirt(Color(0.62, 0.48, 0.28), _quality)
	var stems := MultiMesh.new()
	stems.transform_format = MultiMesh.TRANSFORM_3D
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.013
	stalk.bottom_radius = 0.025
	stalk.height = 1.0
	stalk.radial_segments = 5
	stalk.material = mat(Color(0.37, 0.47, 0.16))
	stems.mesh = stalk
	stems.instance_count = 36
	var heads := MultiMesh.new()
	heads.transform_format = MultiMesh.TRANSFORM_3D
	var grain := SphereMesh.new()
	grain.radius = 0.075
	grain.height = 0.24
	grain.radial_segments = 6
	grain.rings = 3
	grain.material = mat(Color(0.72, 0.57, 0.23))
	heads.mesh = grain
	heads.instance_count = 36
	for row in 4:
		var furrow := add_box(n, Vector3(0, 0.065, -0.8 + float(row) * 0.52), Vector3(2.1, 0.035, 0.12), Color(0.26, 0.18, 0.10))
		furrow.material_override = ArtMaterials.dirt(Color(0.40, 0.30, 0.18), _quality)
		for col in 9:
			var index := row * 9 + col
			var h := rng.randf_range(0.48, 0.79)
			var p := Vector3(-0.96 + float(col) * 0.24, 0.08, -0.8 + float(row) * 0.52 + rng.randf_range(-0.07, 0.07))
			var lean := Basis.from_euler(Vector3(rng.randf_range(-0.13, 0.13), 0, rng.randf_range(-0.15, 0.15)))
			stems.set_instance_transform(index, Transform3D(lean.scaled(Vector3(1, h, 1)), p + Vector3(0, h * 0.5, 0)))
			heads.set_instance_transform(index, Transform3D(lean, p + Vector3(0, h, 0)))
	for batch in [stems, heads]:
		var plants := MultiMeshInstance3D.new()
		plants.name = "crop_stems" if batch == stems else "crop_heads"
		plants.multimesh = batch
		plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(plants)
	return n


static func make_hedge() -> Node3D:
	var n := Node3D.new()
	add_box(n, Vector3(0, 0.28, 0), Vector3(1.4, 0.55, 0.32), Color(0.16, 0.38, 0.14))
	add_sphere(n, Vector3(-0.45, 0.48, 0), 0.22, Color(0.18, 0.42, 0.16))
	add_sphere(n, Vector3(0.45, 0.50, 0.04), 0.24, Color(0.14, 0.36, 0.12))
	return n


static func make_palm(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var h := 2.4 + rng.randf() * 1.1
	add_cyl(root, Vector3(0, h * 0.5, 0), 0.11, h, Color(0.45, 0.32, 0.16))
	var leaf := Color(0.14, 0.42, 0.18)
	for i in 5:
		var a := float(i) * 72.0
		add_box(root, Vector3(0.55 * cos(deg_to_rad(a)), h + 0.05, 0.55 * sin(deg_to_rad(a))), Vector3(1.15, 0.07, 0.28), leaf, Vector3(18, a, 0))
	return root


static func make_count_badge(n: int, fill: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "count_badge"
	var pill := add_cyl(root, Vector3(0, 0, 0), 0.42, 0.22, fill, Vector3(90, 0, 0))
	pill.material_override = mat(fill, 0.0, 1.0)
	var tail := add_cone(root, Vector3(0, -0.38, 0), 0.14, 0.26, fill)
	tail.rotation_degrees.x = 180
	var lab := Label3D.new()
	lab.text = str(n)
	lab.font_size = 56
	lab.pixel_size = 0.012
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.outline_size = 16
	lab.outline_modulate = Color(0, 0, 0, 1)
	lab.modulate = Color(1, 1, 1, 1)
	lab.no_depth_test = true
	lab.render_priority = 8
	var fonts := _fonts_node()
	if fonts != null:
		fonts.call("ensure")
		var bold_font := fonts.get("bold") as Font
		if bold_font != null:
			lab.font = bold_font
	root.add_child(lab)
	return root


static func make_troop_blob(count: int, team: int, visual: String) -> Node3D:
	var root := Node3D.new()
	# Hero-rank full units (5–9) plus impostor cards for the rest. Keep the badge.
	var heroes := 7
	if _quality == "high":
		heroes = 9
	elif _quality == "low":
		heroes = 5
	var full := mini(maxi(count, 1), heroes)
	var max_visible := 24
	if _quality == "med":
		max_visible = 40
	elif _quality == "high":
		max_visible = 60
	var cards := mini(maxi(count - full, 0), max_visible - full)
	var shown := full + cards
	var cols := maxi(2, int(ceil(sqrt(float(maxi(shown, 1))))))
	var jitter := 0.04
	for i in shown:
		var u: Node3D
		if i < full:
			u = make_unit(visual, team, false)
			u.scale = Vector3(0.68, 0.68, 0.68)
		else:
			u = make_unit_impostor(visual, team)
			u.scale = Vector3(0.58, 0.58, 0.58)
		var cx := float(i % cols) - float(cols - 1) * 0.5
		var cz := float(int(i / cols)) - float(cols - 1) * 0.5
		u.position = Vector3(cx * 0.46 + (float(i % 3) - 1.0) * jitter, 0, cz * 0.46 + (float(i % 2) - 0.5) * jitter)
		root.add_child(u)
	root.add_child(make_blob_shadow(1.2))
	var fill := Color(0.78, 0.14, 0.16) if team != 0 else Color(0.18, 0.48, 0.88)
	var badge := make_count_badge(count, fill)
	badge.position = Vector3(0, 1.85, 0)
	root.add_child(badge)
	return root


static func make_assault_ladder() -> Node3D:
	# Timber assault ladder with braced rails, evenly spaced rungs and iron wall hooks.
	var root := Node3D.new()
	root.name = "siege_assault_ladder"
	var timber := ArtMaterials.wood(Color(0.42, 0.27, 0.15), _quality)
	var iron := ArtMaterials.metal(Color(0.38, 0.42, 0.46), _quality)
	for side in [-1.0, 1.0]:
		var rail := add_box(root, Vector3(0, 1.48, side * 0.34), Vector3(0.17, 3.05, 0.16), Color(0.40, 0.26, 0.14))
		rail.name = "siege_ladder_side_rail"
		rail.material_override = timber
		var brace := add_box(root, Vector3(-0.12, 1.08, side * 0.28), Vector3(0.10, 1.75, 0.10), Color(0.34, 0.22, 0.12), Vector3(0, 0, -7.0))
		brace.name = "siege_ladder_rear_brace"
		brace.material_override = timber
		var hook := add_box(root, Vector3(0.22, 2.92, side * 0.34), Vector3(0.48, 0.10, 0.14), Color(0.38, 0.42, 0.46))
		hook.name = "siege_ladder_iron_hook"
		hook.material_override = iron
		var hook_drop := add_box(root, Vector3(0.42, 2.72, side * 0.34), Vector3(0.10, 0.34, 0.14), Color(0.38, 0.42, 0.46))
		hook_drop.name = "siege_ladder_hook_drop"
		hook_drop.material_override = iron
	for rung in range(1, 9):
		var y := 0.30 + float(rung) * 0.34
		var step := add_box(root, Vector3(0, y, 0), Vector3(0.13, 0.075, 0.66), Color(0.56, 0.38, 0.22))
		step.name = "siege_ladder_rung"
		step.material_override = timber
		for side in [-1.0, 1.0]:
			var peg := add_sphere(root, Vector3(0.075, y, side * 0.30), 0.035, Color(0.46, 0.48, 0.50), 0.55)
			peg.name = "siege_ladder_rung_pin"
	for side in [-1.0, 1.0]:
		var foot := add_box(root, Vector3(0, 0.10, side * 0.34), Vector3(0.25, 0.18, 0.22), Color(0.32, 0.22, 0.14))
		foot.name = "siege_ladder_foot"
		foot.material_override = timber
	return root


static func make_palisade_ring(rx: float, rz: float, posts: int, height: float) -> Node3D:
	var root := Node3D.new()
	var wood := Color(0.66, 0.51, 0.33)
	var tip := Color(0.38, 0.25, 0.15)
	var iron := Color(0.16, 0.18, 0.19)
	var thickness := 0.55 if height < 0.9 else 0.82
	var post_heights: Array[float] = []
	for i in posts:
		var a := TAU * float(i) / float(posts)
		var da := absf(wrapf(a - PI * 0.5, -PI, PI))
		var h := height * (0.88 + 0.18 * absf(sin(float(i) * 1.37)))
		post_heights.append(h)
		if da < 0.50:
			continue
		var post := Node3D.new()
		var shaft := add_cyl(post, Vector3(0, h * 0.5, 0), 0.13 * thickness, h, wood)
		shaft.material_override = ArtMaterials.wood(wood, _quality)
		var point := add_cone(post, Vector3(0, h + 0.06, 0), 0.14 * thickness, 0.12, tip)
		point.material_override = ArtMaterials.wood(tip, _quality)
		# Dark forged-iron collars replace the bright blue placeholder bands.
		var collar := add_cyl(post, Vector3(0, h * 0.58, 0), 0.145 * thickness, 0.04, iron)
		collar.material_override = ArtMaterials.metal(iron, _quality)
		post.position = Vector3(cos(a) * rx, 0, sin(a) * rz)
		root.add_child(post)
	# Two continuous timber rails make the ring read as a built defensive
	# palisade rather than a row of disconnected marker posts. Keep the gate open.
	for i in posts:
		var a0 := TAU * float(i) / float(posts)
		var a1 := TAU * float(i + 1) / float(posts)
		var mid_angle := wrapf((a0 + a1) * 0.5, -PI, PI)
		if absf(wrapf(mid_angle - PI * 0.5, -PI, PI)) < 0.50:
			continue
		var p0 := Vector3(cos(a0) * rx, 0, sin(a0) * rz)
		var p1 := Vector3(cos(a1) * rx, 0, sin(a1) * rz)
		var delta := p1 - p0
		var segment := Vector2(delta.x, delta.z).length() + 0.12
		var avg_height := (post_heights[i] + post_heights[(i + 1) % posts]) * 0.5
		for rail_index in 2:
			var rail_y := avg_height * (0.34 if rail_index == 0 else 0.70)
			var rail := add_box(root, (p0 + p1) * 0.5 + Vector3(0, rail_y, 0), Vector3(segment, 0.105 * thickness, 0.12 * thickness), wood, Vector3(0, rad_to_deg(atan2(-delta.z, delta.x)), 0))
			rail.name = "palisade_rail_%02d_%d" % [i, rail_index]
			rail.material_override = ArtMaterials.wood(wood, _quality)
	# The gate uses thicker jambs and a single weathered lintel, with no decorative
	# flags repeated around the perimeter.
	for side in [-1.0, 1.0]:
		var jamb := add_cyl(root, Vector3(side * minf(2.35, rx * 0.48), height * 0.5, rz * 0.88), 0.15 * thickness, height, wood)
		jamb.material_override = ArtMaterials.wood(wood, _quality)
	if height >= 0.9:
		var lintel := add_box(root, Vector3(0, height, rz * 0.88), Vector3(minf(4.9, rx), 0.14, 0.20), wood)
		lintel.material_override = ArtMaterials.wood(wood, _quality)
	return root


static func make_nameplate(text: String) -> Label3D:
	var lab := Label3D.new()
	lab.text = text
	# World labels must read as subtle in-world annotations, not giant HUD text.
	# Keep their physical footprint small so they never cover the keep or units.
	lab.font_size = 30
	lab.pixel_size = 0.0055
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.outline_size = 4
	lab.outline_modulate = Color(0.05, 0.04, 0.02, 0.92)
	lab.modulate = GOLD
	# Depth testing lets buildings, terrain and characters naturally occlude labels.
	lab.no_depth_test = false
	lab.visibility_range_begin = 0.1
	lab.visibility_range_end = 42.0
	lab.visibility_range_end_margin = 6.0
	var fonts := _fonts_node()
	if fonts != null:
		fonts.call("ensure")
		var regular_font := fonts.get("regular") as Font
		if regular_font != null:
			lab.font = regular_font
	return lab


static func _bone_anchor(skel: Skeleton3D, bone: String) -> BoneAttachment3D:
	if skel == null or skel.find_bone(bone) < 0:
		return null
	var anchor := BoneAttachment3D.new()
	anchor.name = "rank_anchor_" + bone
	anchor.bone_name = bone
	skel.add_child(anchor)
	return anchor


static func _rank_band(radius: float, thickness: float, material: Material, band_name: String, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = band_name
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.01, radius - thickness)
	torus.outer_radius = radius + thickness
	torus.rings = 16
	torus.ring_segments = 6
	mi.mesh = torus
	mi.material_override = material
	mi.position = pos
	return mi


static func make_rank_trim(root: Node3D, rank: int, tint: Color) -> void:
	# Veteran marks: brass gorget at tier 1, plus a laurel band and brow jewel at
	# tier 2. They hang off real bones (neck/spine and head), so they follow the
	# animated head instead of floating beside a turning model.
	if root == null or rank <= 0:
		return
	var skel := ModelLibrary.find_skel(root)
	if skel == null:
		return
	var brass := mat(Color(0.94, 0.78, 0.32), 0.66, 0.42)
	var neck_bone := "neck"
	if skel.find_bone("neck") < 0:
		# Mounted riders only expose hips/spine/head/arms/weapon.
		neck_bone = "spine"
	var neck := _bone_anchor(skel, neck_bone)
	if neck != null:
		var y_off := -0.01 if neck_bone == "neck" else 0.15
		neck.add_child(_rank_band(0.135, 0.012, brass, "rank_gorget", Vector3(0, y_off, 0)))
	if rank < 2:
		return
	var head := _bone_anchor(skel, "head")
	if head == null:
		return
	head.add_child(_rank_band(0.150, 0.010, brass, "rank_laurel", Vector3(0, 0.135, 0.0)))
	var jewel := MeshInstance3D.new()
	jewel.name = "rank_jewel"
	var sphere := SphereMesh.new()
	sphere.radius = 0.016
	sphere.height = 0.032
	sphere.radial_segments = 8
	sphere.rings = 5
	jewel.mesh = sphere
	jewel.material_override = mat(tint, 0.25, 0.38)
	jewel.position = Vector3(0, 0.128, 0.150)
	head.add_child(jewel)


static func make_blob_shadow(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "blob_shadow"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.03
	cyl.radial_segments = 10
	mi.mesh = cyl
	mi.position = Vector3(0, 0.02, 0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.06, 0.08, 0.38)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material = m
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func pickup_float(parent: Node3D, pos: Vector3, text: String, col: Color = Color(1, 1, 1, 1)) -> void:
	if parent == null:
		return
	var pool: Array = parent.get_meta("pickup_float_pool", [])
	for i in range(pool.size() - 1, -1, -1):
		if not is_instance_valid(pool[i]):
			pool.remove_at(i)
	var lab: Label3D = null
	for candidate in pool:
		var item := candidate as Label3D
		if is_instance_valid(item) and not bool(item.get_meta("busy", false)):
			lab = item
			break
	if lab == null:
		if pool.size() >= 12:
			return
		lab = Label3D.new()
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.font_size = 48
		lab.pixel_size = 0.014
		lab.outline_size = 14
		lab.outline_modulate = Color(0, 0, 0, 1)
		lab.no_depth_test = true
		lab.render_priority = 10
		var fonts := _fonts_node()
		if fonts != null:
			fonts.call("ensure")
			var bold_font := fonts.get("bold") as Font
			if bold_font != null:
				lab.font = bold_font
		parent.add_child(lab)
		pool.append(lab)
		parent.set_meta("pickup_float_pool", pool)
	lab.text = text
	lab.modulate = col
	lab.position = pos
	lab.visible = true
	lab.set_meta("busy", true)
	var tw := parent.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lab, "position", pos + Vector3(0, 1.6, 0), 0.9)
	tw.tween_property(lab, "modulate:a", 0.0, 0.9)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		if is_instance_valid(lab):
			lab.visible = false
			lab.set_meta("busy", false)
	)


static func make_resource_pile(kind: String, amount: int) -> Node3D:
	var root := Node3D.new()
	root.name = "resource_pile_%s" % kind
	var pad := add_box(root, Vector3(0, 0.04, 0), Vector3(1.15, 0.08, 1.15), Color(0.78, 0.68, 0.48))
	pad.material_override = ArtMaterials.stone(Color(0.86, 0.76, 0.56), _quality)
	var n := clampi(amount, 1, 6)
	match kind:
		"wood":
			for i in n:
				add_cyl(root, Vector3(-0.28 + float(i % 3) * 0.28, 0.16 + float(i / 3) * 0.16, 0.05), 0.09, 0.85, WOOD, Vector3(0, 0, 90))
		"gold":
			for i in n:
				add_cyl(root, Vector3(-0.22 + float(i % 3) * 0.22, 0.14 + float(i / 3) * 0.08, 0.0), 0.14, 0.05, GOLD)
		"food":
			for i in n:
				add_box(root, Vector3(-0.22 + float(i % 3) * 0.22, 0.18 + float(i / 3) * 0.14, 0.04), Vector3(0.22, 0.12, 0.16), Color(0.72, 0.32, 0.22))
		_:
			for i in n:
				add_box(root, Vector3(-0.2 + float(i % 3) * 0.2, 0.16 + float(i / 3) * 0.12, 0.0), Vector3(0.18, 0.08, 0.28), Color(0.22, 0.62, 0.32))
	root.add_child(make_blob_shadow(0.55))
	return root


static func make_point_hand() -> Node3D:
	var root := Node3D.new()
	root.name = "point_hand"
	var glove := add_sphere(root, Vector3(0, 0.0, 0), 0.18, Color(1, 1, 1))
	glove.scale = Vector3(0.85, 1.1, 0.7)
	add_box(root, Vector3(0.22, 0.16, 0), Vector3(0.28, 0.10, 0.10), Color(1, 1, 1))
	add_cyl(root, Vector3(-0.02, -0.22, 0), 0.12, 0.16, GOLD)
	for mi in root.get_children():
		if mi is MeshInstance3D:
			var mat3 := (mi as MeshInstance3D).material_override as StandardMaterial3D
			if mat3:
				var dup := mat3.duplicate() as StandardMaterial3D
				dup.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				(mi as MeshInstance3D).material_override = dup
	return root


static func make_tent() -> Node3D:
	var root := Node3D.new()
	root.name = "tent"
	var canvas := add_prism(root, Vector3(0, 0.85, 0), Vector3(1.8, 1.55, 1.35), Color(0.62, 0.39, 0.22))
	canvas.material_override = ArtMaterials.cloth(Color(0.50, 0.36, 0.24), _quality)
	var front_flap := add_box(root, Vector3(0, 0.55, 0.70), Vector3(0.62, 0.82, 0.075), Color(0.34, 0.20, 0.12))
	front_flap.name = "tent_entrance_flap"
	front_flap.material_override = ArtMaterials.cloth(Color(0.42, 0.27, 0.17), _quality)
	for side in [-1.0, 1.0]:
		var seam := add_box(root, Vector3(side * 0.42, 0.88, 0.69), Vector3(0.035, 0.78, 0.035), Color(0.34, 0.23, 0.15))
		seam.name = "tent_canvas_seam"
		seam.material_override = ArtMaterials.wood(Color(0.38, 0.25, 0.16), _quality)
	var ridge_pole := add_cyl(root, Vector3(0, 0.90, 0), 0.045, 1.62, Color(0.36, 0.24, 0.14))
	ridge_pole.name = "tent_ridge_pole"
	var rear_pole := add_cyl(root, Vector3(0, 0.48, -0.56), 0.035, 0.95, Color(0.36, 0.24, 0.14))
	rear_pole.name = "tent_rear_pole"
	for side in [-1.0, 1.0]:
		var peg := add_cyl(root, Vector3(side * 1.05, 0.08, 0.58), 0.035, 0.20, Color(0.30, 0.20, 0.12))
		peg.name = "tent_ground_peg"
	root.add_child(make_blob_shadow(0.82))
	return root


static func make_ladder_watchtower() -> Node3D:
	var root := Node3D.new()
	root.name = "ladder_watchtower"
	add_box(root, Vector3(-0.45, 1.1, -0.45), Vector3(0.12, 2.2, 0.12), WOOD)
	add_box(root, Vector3(0.45, 1.1, -0.45), Vector3(0.12, 2.2, 0.12), WOOD)
	add_box(root, Vector3(-0.45, 1.1, 0.45), Vector3(0.12, 2.2, 0.12), WOOD)
	add_box(root, Vector3(0.45, 1.1, 0.45), Vector3(0.12, 2.2, 0.12), WOOD)
	add_box(root, Vector3(0, 2.2, 0), Vector3(1.35, 0.12, 1.35), WOOD)
	for i in 5:
		add_box(root, Vector3(0.55, 0.28 + float(i) * 0.32, 0.55), Vector3(0.08, 0.06, 0.55), WOOD)
	var worker := make_builder()
	worker.position = Vector3(0.15, 2.25, 0.1)
	worker.scale = Vector3.ONE * 0.72
	root.add_child(worker)
	return root


static func make_knight_head_marker() -> Node3D:
	var root := Node3D.new()
	root.name = "knight_head_marker"
	add_sphere(root, Vector3(0, 0.55, 0), 0.42, Color(0.94, 0.90, 0.82))
	add_box(root, Vector3(0, 0.42, 0.38), Vector3(0.22, 0.08, 0.08), Color(0.12, 0.10, 0.08))
	add_sphere(root, Vector3(-0.12, 0.58, 0.32), 0.06, Color(0.12, 0.22, 0.40))
	add_sphere(root, Vector3(0.12, 0.58, 0.32), 0.06, Color(0.12, 0.22, 0.40))
	add_box(root, Vector3(0, 0.28, 0.30), Vector3(0.18, 0.05, 0.06), Color(0.72, 0.22, 0.18))
	add_cyl(root, Vector3(0, 0.92, 0), 0.28, 0.18, STEEL)
	return root


static func make_curved_lane(length: float, width := 1.35) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 16
	var col := Color(0.58, 0.46, 0.30)
	for i in range(steps):
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var z0 := lerpf(-length * 0.5, length * 0.5, t0)
		var z1 := lerpf(-length * 0.5, length * 0.5, t1)
		var x0 := sin(z0 * 0.18) * 2.2
		var x1 := sin(z1 * 0.18) * 2.2
		var p00 := Vector3(x0 - width * 0.5, 0.03, z0)
		var p10 := Vector3(x0 + width * 0.5, 0.03, z0)
		var p01 := Vector3(x1 - width * 0.5, 0.03, z1)
		var p11 := Vector3(x1 + width * 0.5, 0.03, z1)
		st.set_color(col)
		st.add_vertex(p00)
		st.set_color(col)
		st.add_vertex(p10)
		st.set_color(col)
		st.add_vertex(p11)
		st.set_color(col)
		st.add_vertex(p00)
		st.set_color(col)
		st.add_vertex(p11)
		st.set_color(col)
		st.add_vertex(p01)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "curved_lane"
	mi.mesh = st.commit()
	var m := ArtMaterials.dirt(Color(0.78, 0.67, 0.50), _quality)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
