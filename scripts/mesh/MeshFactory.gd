class_name MeshFactory
extends RefCounted

static var _mats: Dictionary = {}
static var _quality: String = "med"

const PLAYER := Color(0.18, 0.42, 0.55)
const ENEMY := Color(0.62, 0.16, 0.16)
const GOLD := Color(0.78, 0.62, 0.18)
const SKIN := Color(0.83, 0.64, 0.48)
const LEATHER := Color(0.38, 0.24, 0.14)
const STEEL := Color(0.62, 0.64, 0.68)
const WOOD := Color(0.42, 0.28, 0.14)
const STONE := Color(0.52, 0.50, 0.46)
const ROOF := Color(0.45, 0.16, 0.16)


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
	if _quality == "low":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	if emission.r + emission.g + emission.b > 0.02:
		m.emission_enabled = true
		m.emission = Color(emission.r, emission.g, emission.b)
		m.emission_energy_multiplier = 1.4
	_mats[key] = m
	return m


static func add_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO, metallic := 0.05) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat(color, metallic)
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
	mi.mesh = s
	mi.position = pos
	mi.material_override = mat(color, metallic)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 8 if _quality != "low" else 6
	mi.mesh = c
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func make_ground(size: Vector2, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 4
	p.subdivide_depth = 4
	mi.mesh = p
	mi.material_override = mat(color, 0.0, 1.0)
	return mi


static func make_humanoid(kind: String, team_color: Color, scale := 1.0, is_hero := false) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * scale
	var armor := team_color.darkened(0.15)
	var cloth := team_color
	var metal := STEEL if not is_hero else GOLD
	add_box(root, Vector3(0, 0.72, 0), Vector3(0.42, 0.55, 0.28), armor, Vector3.ZERO, 0.25)
	add_box(root, Vector3(0, 0.42, 0), Vector3(0.38, 0.18, 0.26), LEATHER)
	add_box(root, Vector3(-0.12, 0.18, 0), Vector3(0.16, 0.36, 0.16), Color(0.16, 0.16, 0.2))
	add_box(root, Vector3(0.12, 0.18, 0), Vector3(0.16, 0.36, 0.16), Color(0.16, 0.16, 0.2))
	add_box(root, Vector3(-0.12, 0.02, 0.04), Vector3(0.18, 0.08, 0.28), LEATHER)
	add_box(root, Vector3(0.12, 0.02, 0.04), Vector3(0.18, 0.08, 0.28), LEATHER)
	add_sphere(root, Vector3(0, 1.08, 0), 0.16, SKIN)
	add_sphere(root, Vector3(0, 1.16, 0.02), 0.18, metal, 0.55)
	add_box(root, Vector3(-0.28, 0.78, 0), Vector3(0.16, 0.16, 0.22), armor, Vector3.ZERO, 0.3)
	add_box(root, Vector3(0.28, 0.78, 0), Vector3(0.16, 0.16, 0.22), armor, Vector3.ZERO, 0.3)
	add_box(root, Vector3(0, 0.9, -0.16), Vector3(0.3, 0.4, 0.08), cloth)
	match kind:
		"swordsman", "bandit", "hero_malik":
			add_box(root, Vector3(0.34, 0.7, 0.12), Vector3(0.07, 0.07, 0.72), metal, Vector3(12, 0, 18), 0.6)
			add_box(root, Vector3(0.34, 0.55, 0.42), Vector3(0.12, 0.18, 0.04), GOLD, Vector3.ZERO, 0.5)
		"spearman":
			add_cyl(root, Vector3(0.32, 0.85, 0.1), 0.035, 1.35, WOOD, Vector3(18, 0, 12))
			add_box(root, Vector3(0.42, 1.42, 0.28), Vector3(0.12, 0.12, 0.22), metal, Vector3(18, 0, 0), 0.5)
		"shield", "hero_wardun":
			add_box(root, Vector3(-0.38, 0.72, 0.18), Vector3(0.08, 0.55, 0.42), metal, Vector3(0, 18, 0), 0.45)
			add_box(root, Vector3(0.34, 0.7, 0.1), Vector3(0.07, 0.07, 0.55), metal, Vector3(10, 0, 10), 0.5)
		"archer", "hero_layla":
			add_box(root, Vector3(-0.32, 0.75, 0.05), Vector3(0.05, 0.55, 0.05), WOOD, Vector3(0, 0, 12))
			add_box(root, Vector3(-0.32, 0.75, 0.05), Vector3(0.05, 0.05, 0.42), WOOD)
			add_cyl(root, Vector3(0.3, 0.85, 0.2), 0.02, 0.7, WOOD, Vector3(70, 0, 0))
		"crossbow":
			add_box(root, Vector3(0.28, 0.72, 0.22), Vector3(0.12, 0.08, 0.5), WOOD)
			add_box(root, Vector3(0.28, 0.72, 0.4), Vector3(0.46, 0.06, 0.08), WOOD)
		"mage", "hero_zahra", "hero_rami":
			add_box(root, Vector3(0, 0.55, 0), Vector3(0.55, 0.85, 0.4), cloth.darkened(0.2))
			add_cyl(root, Vector3(0.32, 0.9, 0.05), 0.04, 1.3, WOOD)
			add_sphere(root, Vector3(0.32, 1.55, 0.05), 0.1, GOLD if kind != "hero_rami" else Color(1, 0.4, 0.1), 0.2)
		"rider", "knight", "hero_faris":
			pass
		_:
			add_box(root, Vector3(0.32, 0.7, 0.1), Vector3(0.07, 0.07, 0.6), metal, Vector3(12, 0, 10), 0.5)
	if is_hero:
		add_box(root, Vector3(0, 1.38, 0), Vector3(0.08, 0.18, 0.08), GOLD, Vector3.ZERO, 0.7)
		add_box(root, Vector3(0, 0.7, -0.22), Vector3(0.34, 0.7, 0.06), cloth.lightened(0.1))
	return root


static func make_cavalry(kind: String, team_color: Color, is_hero := false) -> Node3D:
	var root := Node3D.new()
	var horse := Color(0.18, 0.12, 0.08) if kind != "hero_faris" else Color(0.12, 0.12, 0.14)
	add_box(root, Vector3(0, 0.55, 0), Vector3(0.42, 0.38, 0.95), horse)
	add_box(root, Vector3(0, 0.72, -0.52), Vector3(0.28, 0.28, 0.35), horse)
	add_box(root, Vector3(0, 0.82, -0.72), Vector3(0.22, 0.2, 0.22), horse)
	add_box(root, Vector3(-0.14, 0.22, 0.32), Vector3(0.1, 0.44, 0.1), horse)
	add_box(root, Vector3(0.14, 0.22, 0.32), Vector3(0.1, 0.44, 0.1), horse)
	add_box(root, Vector3(-0.14, 0.22, -0.32), Vector3(0.1, 0.44, 0.1), horse)
	add_box(root, Vector3(0.14, 0.22, -0.32), Vector3(0.1, 0.44, 0.1), horse)
	add_box(root, Vector3(0, 0.7, 0.5), Vector3(0.08, 0.08, 0.4), horse.darkened(0.2))
	var rider := make_humanoid("swordsman" if kind != "hero_faris" else "hero_faris", team_color, 0.72, is_hero)
	rider.position = Vector3(0, 0.72, -0.05)
	root.add_child(rider)
	if kind == "knight" or is_hero:
		add_box(root, Vector3(0, 0.62, 0), Vector3(0.5, 0.12, 0.7), STEEL, Vector3.ZERO, 0.4)
	return root


static func make_catapult(team_color: Color) -> Node3D:
	var root := Node3D.new()
	add_box(root, Vector3(0, 0.22, 0), Vector3(0.7, 0.16, 1.1), WOOD)
	add_box(root, Vector3(-0.28, 0.45, -0.1), Vector3(0.08, 0.7, 0.08), WOOD)
	add_box(root, Vector3(0.28, 0.45, -0.1), Vector3(0.08, 0.7, 0.08), WOOD)
	add_box(root, Vector3(0, 0.7, 0.05), Vector3(0.12, 0.12, 0.9), WOOD, Vector3(25, 0, 0))
	add_sphere(root, Vector3(0, 0.95, 0.4), 0.16, STONE)
	add_box(root, Vector3(0, 0.35, 0.2), Vector3(0.2, 0.12, 0.3), team_color)
	return root


static func make_monster(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"wolf":
			var fur := Color(0.22, 0.22, 0.26)
			add_box(root, Vector3(0, 0.42, 0), Vector3(0.38, 0.32, 0.9), fur)
			add_box(root, Vector3(0, 0.55, -0.52), Vector3(0.28, 0.28, 0.32), fur)
			add_box(root, Vector3(0, 0.48, -0.72), Vector3(0.22, 0.16, 0.2), fur)
			add_box(root, Vector3(-0.08, 0.78, -0.55), Vector3(0.08, 0.18, 0.06), fur)
			add_box(root, Vector3(0.08, 0.78, -0.55), Vector3(0.08, 0.18, 0.06), fur)
			add_box(root, Vector3(0, 0.5, 0.55), Vector3(0.08, 0.08, 0.45), fur)
			add_box(root, Vector3(-0.12, 0.18, 0.28), Vector3(0.1, 0.36, 0.1), fur)
			add_box(root, Vector3(0.12, 0.18, 0.28), Vector3(0.1, 0.36, 0.1), fur)
			add_box(root, Vector3(-0.12, 0.18, -0.28), Vector3(0.1, 0.36, 0.1), fur)
			add_box(root, Vector3(0.12, 0.18, -0.28), Vector3(0.1, 0.36, 0.1), fur)
		"spider":
			var body := Color(0.18, 0.08, 0.1)
			add_sphere(root, Vector3(0, 0.35, 0.1), 0.28, body)
			add_sphere(root, Vector3(0, 0.32, -0.28), 0.38, body.darkened(0.2))
			for i in 4:
				var z := -0.2 + i * 0.12
				add_box(root, Vector3(-0.42, 0.18, z), Vector3(0.5, 0.06, 0.06), body, Vector3(0, 0, 22))
				add_box(root, Vector3(0.42, 0.18, z), Vector3(0.5, 0.06, 0.06), body, Vector3(0, 0, -22))
		"giant":
			var rock := Color(0.45, 0.42, 0.38)
			add_box(root, Vector3(0, 1.1, 0), Vector3(0.9, 1.3, 0.55), rock, Vector3.ZERO, 0.1)
			add_sphere(root, Vector3(0, 1.95, 0), 0.38, Color(0.55, 0.48, 0.4))
			add_box(root, Vector3(-0.7, 1.2, 0), Vector3(0.28, 1.0, 0.28), rock)
			add_box(root, Vector3(0.7, 1.2, 0), Vector3(0.28, 1.0, 0.28), rock)
			add_box(root, Vector3(-0.25, 0.35, 0), Vector3(0.3, 0.7, 0.3), rock)
			add_box(root, Vector3(0.25, 0.35, 0), Vector3(0.3, 0.7, 0.3), rock)
			add_box(root, Vector3(0.85, 0.7, 0.2), Vector3(0.2, 0.2, 0.9), Color(0.35, 0.3, 0.28))
		"dragon":
			var scale_c := Color(0.45, 0.12, 0.08)
			add_box(root, Vector3(0, 0.9, 0), Vector3(0.7, 0.55, 1.6), scale_c, Vector3.ZERO, 0.2)
			add_box(root, Vector3(0, 1.15, -0.95), Vector3(0.45, 0.4, 0.55), scale_c)
			add_box(root, Vector3(0, 1.2, -1.28), Vector3(0.5, 0.28, 0.4), scale_c)
			add_box(root, Vector3(-0.18, 1.5, -1.15), Vector3(0.1, 0.28, 0.08), GOLD)
			add_box(root, Vector3(0.18, 1.5, -1.15), Vector3(0.1, 0.28, 0.08), GOLD)
			add_box(root, Vector3(-0.9, 1.15, 0.1), Vector3(1.4, 0.08, 0.7), Color(0.55, 0.18, 0.1), Vector3(0, 0, 18))
			add_box(root, Vector3(0.9, 1.15, 0.1), Vector3(1.4, 0.08, 0.7), Color(0.55, 0.18, 0.1), Vector3(0, 0, -18))
			add_box(root, Vector3(0, 0.85, 1.1), Vector3(0.18, 0.18, 1.0), scale_c)
			add_sphere(root, Vector3(0, 1.05, -1.45), 0.12, Color(1.0, 0.4, 0.05), 0.0)
		_:
			add_sphere(root, Vector3(0, 0.5, 0), 0.4, ENEMY)
	return root


static func make_unit(visual: String, team: int, is_hero := false) -> Node3D:
	var col := PLAYER if team == 0 else ENEMY
	if visual.begins_with("hero"):
		is_hero = true
	if visual in ["wolf", "spider", "giant", "dragon"]:
		return make_monster(visual)
	if visual in ["knight", "rider", "hero_faris"]:
		return make_cavalry(visual, col, is_hero)
	if visual == "catapult":
		return make_catapult(col)
	return make_humanoid(visual, col, 1.15 if is_hero else 1.0, is_hero)


static func make_tree(biome: String, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var trunk_h := 1.2 + rng.randf() * 1.1
	add_cyl(root, Vector3(0, trunk_h * 0.5, 0), 0.12 + rng.randf() * 0.06, trunk_h, WOOD.darkened(0.1))
	var leaf := Color(0.18, 0.38, 0.16)
	if biome == "snow":
		leaf = Color(0.82, 0.86, 0.88)
	elif biome == "desert":
		leaf = Color(0.42, 0.4, 0.18)
		add_cyl(root, Vector3(0, 0.7, 0), 0.08, 1.4, Color(0.22, 0.4, 0.16))
		add_box(root, Vector3(0.25, 1.0, 0), Vector3(0.5, 0.08, 0.08), Color(0.22, 0.4, 0.16))
		return root
	elif biome == "forest":
		leaf = Color(0.10, 0.28, 0.12)
	add_sphere(root, Vector3(0, trunk_h + 0.35, 0), 0.7 + rng.randf() * 0.35, leaf)
	if _quality != "low":
		add_sphere(root, Vector3(0.25, trunk_h + 0.15, 0.1), 0.45, leaf.lightened(0.05))
	return root


static func make_rock(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := 0.4 + rng.randf() * 0.7
	add_box(root, Vector3(0, s * 0.35, 0), Vector3(s, s * 0.7, s * 0.8), STONE, Vector3(0, rng.randf() * 40.0, 8))
	return root


static func make_building(id: String, level: int) -> Node3D:
	var root := Node3D.new()
	var lv_scale := 1.0 + 0.06 * float(clampi(level, 0, 10))
	root.scale = Vector3(lv_scale, lv_scale, lv_scale)
	match id:
		"castle":
			_keep(root, level)
		"barracks":
			add_box(root, Vector3(0, 0.7, 0), Vector3(2.4, 1.4, 1.8), Color(0.42, 0.28, 0.18))
			add_box(root, Vector3(0, 1.5, 0), Vector3(2.6, 0.2, 2.0), ROOF)
			add_box(root, Vector3(0.9, 0.5, 1.0), Vector3(0.15, 1.0, 0.15), WOOD)
		"farm":
			add_box(root, Vector3(0, 0.45, 0), Vector3(1.6, 0.9, 1.4), Color(0.55, 0.42, 0.22))
			add_box(root, Vector3(0, 1.05, 0), Vector3(1.8, 0.18, 1.6), Color(0.55, 0.22, 0.12))
			add_box(root, Vector3(1.4, 0.08, 0), Vector3(1.2, 0.12, 1.6), Color(0.28, 0.45, 0.16))
		"lumber":
			add_box(root, Vector3(0, 0.55, 0), Vector3(1.8, 1.1, 1.4), WOOD)
			add_cyl(root, Vector3(1.1, 0.3, 0.4), 0.18, 1.2, WOOD, Vector3(0, 0, 90))
			add_cyl(root, Vector3(1.1, 0.3, 0.0), 0.18, 1.2, WOOD, Vector3(0, 0, 90))
		"quarry":
			add_box(root, Vector3(0, 0.4, 0), Vector3(1.6, 0.8, 1.6), STONE)
			add_box(root, Vector3(0.6, 0.7, 0.2), Vector3(0.7, 0.7, 0.7), STONE.darkened(0.1))
		"iron_mine", "gold_mine":
			add_box(root, Vector3(0, 0.35, 0), Vector3(1.7, 0.7, 1.5), STONE.darkened(0.15))
			add_box(root, Vector3(0, 0.9, -0.4), Vector3(0.8, 0.8, 0.5), WOOD)
			var glow := GOLD if id == "gold_mine" else Color(0.45, 0.45, 0.5)
			add_box(root, Vector3(0.4, 0.2, 0.5), Vector3(0.3, 0.2, 0.3), glow, Vector3.ZERO, 0.4)
		"warehouse":
			add_box(root, Vector3(0, 0.8, 0), Vector3(2.2, 1.6, 1.8), Color(0.4, 0.32, 0.2))
			add_box(root, Vector3(0, 1.7, 0), Vector3(2.4, 0.2, 2.0), ROOF)
		"academy":
			add_box(root, Vector3(0, 0.8, 0), Vector3(1.8, 1.6, 1.8), Color(0.72, 0.68, 0.55))
			add_cyl(root, Vector3(0, 2.1, 0), 0.55, 1.0, Color(0.45, 0.16, 0.2))
			add_sphere(root, Vector3(0, 2.7, 0), 0.18, GOLD, 0.6)
		"hospital":
			add_box(root, Vector3(0, 0.7, 0), Vector3(2.0, 1.4, 1.6), Color(0.78, 0.76, 0.7))
			add_box(root, Vector3(0, 1.55, 0), Vector3(0.7, 0.12, 0.18), Color(0.7, 0.15, 0.15))
			add_box(root, Vector3(0, 1.55, 0), Vector3(0.18, 0.12, 0.7), Color(0.7, 0.15, 0.15))
		"workshop":
			add_box(root, Vector3(0, 0.65, 0), Vector3(1.9, 1.3, 1.6), Color(0.3, 0.3, 0.32))
			add_cyl(root, Vector3(0.7, 1.4, 0.2), 0.18, 0.9, Color(0.25, 0.25, 0.25))
		"hero_hall":
			add_box(root, Vector3(0, 0.9, 0), Vector3(2.2, 1.8, 1.8), Color(0.28, 0.16, 0.22))
			add_box(root, Vector3(0, 2.0, 0), Vector3(1.2, 0.4, 1.2), GOLD, Vector3.ZERO, 0.4)
			add_box(root, Vector3(0, 1.1, 1.0), Vector3(0.7, 1.2, 0.12), Color(0.15, 0.1, 0.08))
		"training_grounds":
			add_box(root, Vector3(0, 0.05, 0), Vector3(2.8, 0.08, 2.8), Color(0.45, 0.36, 0.22))
			add_box(root, Vector3(-0.8, 0.5, 0.8), Vector3(0.12, 1.0, 0.12), WOOD)
			add_box(root, Vector3(0.8, 0.5, -0.6), Vector3(0.12, 1.0, 0.12), WOOD)
		"walls":
			add_box(root, Vector3(0, 0.7, 0), Vector3(3.2, 1.4, 0.45), STONE)
			add_box(root, Vector3(-1.4, 1.3, 0), Vector3(0.45, 1.2, 0.45), STONE)
			add_box(root, Vector3(1.4, 1.3, 0), Vector3(0.45, 1.2, 0.45), STONE)
		"watchtower":
			add_cyl(root, Vector3(0, 1.1, 0), 0.45, 2.2, STONE)
			add_box(root, Vector3(0, 2.3, 0), Vector3(1.3, 0.25, 1.3), WOOD)
			add_cyl(root, Vector3(0, 2.7, 0), 0.12, 0.7, Color(0.7, 0.15, 0.12))
		"alliance":
			add_box(root, Vector3(0, 0.8, 0), Vector3(2.0, 1.6, 2.0), Color(0.2, 0.22, 0.28))
			add_box(root, Vector3(0, 1.8, 0), Vector3(0.8, 0.5, 0.8), Color(0.4, 0.4, 0.55))
		_:
			add_box(root, Vector3(0, 0.6, 0), Vector3(1.4, 1.2, 1.4), STONE)
	if level <= 0:
		for c in root.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).material_override = mat(Color(0.3, 0.3, 0.3, 0.45), 0.0, 1.0)
	return root


static func _keep(root: Node3D, level: int) -> void:
	add_box(root, Vector3(0, 1.2, 0), Vector3(3.2, 2.4, 3.2), Color(0.48, 0.46, 0.42), Vector3.ZERO, 0.05)
	add_box(root, Vector3(-1.5, 2.0, -1.5), Vector3(1.0, 4.0, 1.0), STONE)
	add_box(root, Vector3(1.5, 2.0, -1.5), Vector3(1.0, 4.0, 1.0), STONE)
	add_box(root, Vector3(-1.5, 2.0, 1.5), Vector3(1.0, 4.0, 1.0), STONE)
	add_box(root, Vector3(1.5, 2.0, 1.5), Vector3(1.0, 4.0, 1.0), STONE)
	add_box(root, Vector3(0, 2.6, 0), Vector3(2.2, 1.4, 2.2), Color(0.4, 0.18, 0.16))
	add_box(root, Vector3(0, 3.5, 0), Vector3(0.18, 1.6, 0.18), WOOD)
	add_box(root, Vector3(0.45, 4.05, 0), Vector3(0.9, 0.55, 0.08), Color(0.08, 0.28, 0.28))
	add_box(root, Vector3(0, 0.7, 1.7), Vector3(1.1, 1.4, 0.25), Color(0.28, 0.18, 0.12))
	if level >= 3:
		add_box(root, Vector3(2.6, 0.8, 0), Vector3(1.6, 1.6, 1.6), STONE.darkened(0.05))
	if level >= 6:
		add_cyl(root, Vector3(-2.6, 1.6, 0.8), 0.4, 3.2, STONE)


static func make_hp_bar() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.9, 0.08, 0.08)
	mi.mesh = b
	mi.position = Vector3(0, 1.7, 0)
	mi.material_override = mat(Color(0.2, 0.8, 0.28), 0.0, 0.4)
	return mi


static func make_flag(color: Color) -> Node3D:
	var n := Node3D.new()
	add_cyl(n, Vector3(0, 1.1, 0), 0.04, 2.2, WOOD)
	add_box(n, Vector3(0.35, 1.9, 0), Vector3(0.7, 0.4, 0.05), color)
	return n
