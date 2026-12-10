class_name MeshFactory
extends RefCounted

static var _mats: Dictionary = {}
static var _quality: String = "med"

const PLAYER := Color(0.16, 0.44, 0.52)
const ENEMY := Color(0.62, 0.16, 0.16)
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


static func add_capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, metallic := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = maxf(height, radius * 2.0)
	capsule.radial_segments = 10 if _quality != "low" else 7
	capsule.rings = 4 if _quality != "low" else 3
	mi.mesh = capsule
	mi.position = pos
	mi.material_override = mat(color, metallic, 0.78)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10 if _quality != "low" else 7
	mi.mesh = c
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat(color)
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
	mi.mesh = c
	mi.position = pos
	mi.material_override = mat(color, 0.08, 0.55)
	parent.add_child(mi)
	return mi


static func add_prism(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PrismMesh.new()
	p.size = size
	mi.mesh = p
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat(color, 0.04, 0.7)
	parent.add_child(mi)
	return mi


static func make_ground(size: Vector2, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 6
	p.subdivide_depth = 6
	mi.mesh = p
	mi.material_override = mat(color, 0.0, 1.0)
	return mi


static func hero_color(visual: String, team: int) -> Color:
	match visual:
		"hero_malik":
			return Color(0.12, 0.38, 0.40)
		"hero_layla":
			return Color(0.18, 0.42, 0.22)
		"hero_faris":
			return Color(0.55, 0.48, 0.28)
		"hero_zahra":
			return Color(0.25, 0.55, 0.62)
		"hero_wardun":
			return Color(0.32, 0.34, 0.40)
		"hero_rami":
			return Color(0.55, 0.18, 0.10)
		"bandit":
			return Color(0.42, 0.28, 0.18)
		_:
			return PLAYER if team == 0 else ENEMY


static func make_humanoid(kind: String, team_color: Color, scale := 1.0, is_hero := false) -> Node3D:
	var root := Node3D.new()
	root.name = "rig"
	root.scale = Vector3.ONE * scale
	var armor := team_color.darkened(0.12)
	var cloth := team_color
	var metal := GOLD if is_hero else STEEL
	var skin := SKIN if not is_hero else SKIN.lightened(0.05)

	add_box(root, Vector3(0, 0.78, 0), Vector3(0.46, 0.58, 0.30), armor, Vector3.ZERO, 0.28)
	add_box(root, Vector3(0, 0.50, 0), Vector3(0.42, 0.16, 0.28), LEATHER)
	add_box(root, Vector3(0, 0.92, -0.17), Vector3(0.38, 0.48, 0.08), cloth) # cape/tabard
	if is_hero:
		add_box(root, Vector3(0, 0.70, -0.22), Vector3(0.40, 0.85, 0.07), cloth.lightened(0.08))

	var leg_l := Node3D.new()
	leg_l.name = "leg_l"
	leg_l.position = Vector3(-0.13, 0.42, 0)
	root.add_child(leg_l)
	add_capsule(leg_l, Vector3(0, -0.18, 0), 0.085, 0.40, Color(0.16, 0.15, 0.16))
	add_box(leg_l, Vector3(0, -0.38, 0.05), Vector3(0.18, 0.08, 0.28), LEATHER)

	var leg_r := Node3D.new()
	leg_r.name = "leg_r"
	leg_r.position = Vector3(0.13, 0.42, 0)
	root.add_child(leg_r)
	add_capsule(leg_r, Vector3(0, -0.18, 0), 0.085, 0.40, Color(0.16, 0.15, 0.16))
	add_box(leg_r, Vector3(0, -0.38, 0.05), Vector3(0.18, 0.08, 0.28), LEATHER)

	var arm_l := Node3D.new()
	arm_l.name = "arm_l"
	arm_l.position = Vector3(-0.30, 0.92, 0)
	root.add_child(arm_l)
	add_capsule(arm_l, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), 0.2)
	add_sphere(arm_l, Vector3(0, 0.02, 0), 0.10, armor, 0.25)
	add_box(arm_l, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), LEATHER, Vector3.ZERO, 0.12)

	var arm_r := Node3D.new()
	arm_r.name = "arm_r"
	arm_r.position = Vector3(0.30, 0.92, 0)
	root.add_child(arm_r)
	add_capsule(arm_r, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), 0.2)
	add_sphere(arm_r, Vector3(0, 0.02, 0), 0.10, armor, 0.25)
	add_box(arm_r, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), LEATHER, Vector3.ZERO, 0.12)

	var weapon := Node3D.new()
	weapon.name = "weapon"
	arm_r.add_child(weapon)
	match kind:
		"swordsman", "bandit", "hero_malik":
			add_box(weapon, Vector3(0.02, -0.35, 0.22), Vector3(0.06, 0.06, 0.78), metal, Vector3(12, 0, 8), 0.65)
			add_box(weapon, Vector3(0.02, -0.32, 0.02), Vector3(0.16, 0.05, 0.05), GOLD, Vector3.ZERO, 0.5)
		"spearman":
			add_cyl(weapon, Vector3(0.0, -0.1, 0.15), 0.03, 1.35, WOOD, Vector3(18, 0, 0))
			add_box(weapon, Vector3(0.0, 0.52, 0.32), Vector3(0.10, 0.10, 0.22), metal, Vector3(18, 0, 0), 0.5)
		"shield", "hero_wardun":
			add_box(arm_l, Vector3(-0.12, -0.12, 0.18), Vector3(0.08, 0.58, 0.44), metal, Vector3(0, 12, 0), 0.5)
			add_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.58), metal, Vector3(10, 0, 6), 0.5)
		"archer", "hero_layla":
			add_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.55, 0.05), WOOD)
			add_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.05, 0.42), WOOD)
			add_cyl(weapon, Vector3(0.0, -0.05, 0.22), 0.02, 0.65, WOOD, Vector3(70, 0, 0))
		"crossbow":
			add_box(weapon, Vector3(0.0, -0.12, 0.22), Vector3(0.12, 0.08, 0.50), WOOD)
			add_box(weapon, Vector3(0.0, -0.12, 0.42), Vector3(0.48, 0.06, 0.08), WOOD)
		"mage", "hero_zahra", "hero_rami":
			add_cyl(weapon, Vector3(0.0, 0.05, 0.08), 0.035, 1.25, WOOD)
			var orb := Color(0.3, 0.75, 1.0) if kind != "hero_rami" else Color(1.0, 0.35, 0.08)
			add_sphere(weapon, Vector3(0.0, 0.68, 0.08), 0.11, orb, 0.1)
		_:
			add_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.62), metal, Vector3(10, 0, 8), 0.5)

	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 1.12, 0)
	root.add_child(head)
	add_sphere(head, Vector3(0, 0, 0.015), 0.155, skin)
	# Open-faced helmet: crown, brow and cheek guards keep the face readable.
	add_cyl(head, Vector3(0, 0.105, 0), 0.17, 0.13, metal, Vector3.ZERO)
	add_sphere(head, Vector3(0, 0.16, -0.015), 0.145, metal, 0.48)
	add_box(head, Vector3(0, 0.055, 0.145), Vector3(0.23, 0.055, 0.045), metal, Vector3.ZERO, 0.42)
	add_box(head, Vector3(-0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, Vector3.ZERO, 0.38)
	add_box(head, Vector3(0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, Vector3.ZERO, 0.38)
	add_box(head, Vector3(0, -0.075, 0.16), Vector3(0.08, 0.035, 0.035), LEATHER)
	if is_hero:
		add_box(head, Vector3(0, 0.26, 0), Vector3(0.10, 0.20, 0.08), GOLD, Vector3.ZERO, 0.7)
		add_box(head, Vector3(-0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), GOLD, Vector3.ZERO, 0.7)
		add_box(head, Vector3(0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), GOLD, Vector3.ZERO, 0.7)
	add_box(root, Vector3(-0.28, 0.92, 0), Vector3(0.16, 0.14, 0.22), armor, Vector3.ZERO, 0.32)
	add_box(root, Vector3(0.28, 0.92, 0), Vector3(0.16, 0.14, 0.22), armor, Vector3.ZERO, 0.32)
	return root


static func make_cavalry(kind: String, team_color: Color, is_hero := false) -> Node3D:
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


static func make_unit(visual: String, team: int, is_hero := false) -> Node3D:
	if visual.begins_with("hero"):
		is_hero = true
	var col := hero_color(visual, team)
	if visual in ["wolf", "spider", "giant", "dragon"]:
		return make_monster(visual)
	if visual in ["knight", "rider", "hero_faris"]:
		return make_cavalry(visual, col, is_hero)
	if visual == "catapult":
		return make_catapult(col)
	return make_humanoid(visual, col, 1.18 if is_hero else 1.0, is_hero)


static func make_tree(biome: String, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var trunk_h := 1.3 + rng.randf() * 1.2
	add_cyl(root, Vector3(0, trunk_h * 0.5, 0), 0.13 + rng.randf() * 0.06, trunk_h, WOOD.darkened(0.12))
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
	add_sphere(root, Vector3(0, trunk_h + 0.38, 0), 0.75 + rng.randf() * 0.35, leaf)
	if _quality != "low":
		add_sphere(root, Vector3(0.28, trunk_h + 0.12, 0.12), 0.48, leaf.lightened(0.06))
		add_sphere(root, Vector3(-0.22, trunk_h + 0.18, -0.1), 0.40, leaf.darkened(0.05))
	return root


static func make_grass_tuft(color: Color = Color(0.20, 0.42, 0.14)) -> Node3D:
	var root := Node3D.new()
	add_box(root, Vector3(-0.10, 0.20, 0), Vector3(0.09, 0.40, 0.07), color, Vector3(0, 0, -22))
	add_box(root, Vector3(0.08, 0.22, 0.02), Vector3(0.09, 0.44, 0.07), color.lightened(0.08), Vector3(0, 0, 18))
	add_box(root, Vector3(0, 0.16, -0.08), Vector3(0.08, 0.32, 0.07), color.darkened(0.08), Vector3(18, 0, 0))
	return root


static func make_rock(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var s := 0.45 + rng.randf() * 0.75
	add_box(root, Vector3(0, s * 0.32, 0), Vector3(s, s * 0.65, s * 0.82), STONE, Vector3(0, rng.randf() * 50.0, 10))
	if rng.randf() > 0.5:
		add_box(root, Vector3(s * 0.25, s * 0.18, s * 0.1), Vector3(s * 0.5, s * 0.4, s * 0.4), STONE.darkened(0.08), Vector3(0, 20, 6))
	return root


static func make_road(length: float, width := 1.8) -> MeshInstance3D:
	return make_ground(Vector2(width, length), Color(0.45, 0.36, 0.24))


static func make_wall_segment(height := 2.2, length := 4.0) -> Node3D:
	var n := Node3D.new()
	add_box(n, Vector3(0, height * 0.5, 0), Vector3(length, height, 0.55), STONE)
	add_box(n, Vector3(-length * 0.45, height * 0.85, 0), Vector3(0.45, height * 0.55, 0.65), STONE.darkened(0.05))
	add_box(n, Vector3(length * 0.45, height * 0.85, 0), Vector3(0.45, height * 0.55, 0.65), STONE.darkened(0.05))
	for i in 4:
		add_box(n, Vector3(-length * 0.35 + i * (length * 0.22), height + 0.18, 0), Vector3(0.28, 0.36, 0.40), STONE)
	return n


static func make_scaffold() -> Node3D:
	var n := Node3D.new()
	add_cyl(n, Vector3(-0.7, 1.0, -0.7), 0.05, 2.0, WOOD)
	add_cyl(n, Vector3(0.7, 1.0, -0.7), 0.05, 2.0, WOOD)
	add_cyl(n, Vector3(-0.7, 1.0, 0.7), 0.05, 2.0, WOOD)
	add_cyl(n, Vector3(0.7, 1.0, 0.7), 0.05, 2.0, WOOD)
	add_box(n, Vector3(0, 1.5, 0), Vector3(1.6, 0.06, 1.6), WOOD)
	add_box(n, Vector3(0, 2.05, 0), Vector3(0.2, 0.9, 0.2), Color(0.7, 0.55, 0.15))
	return n


static func make_plot() -> Node3D:
	var n := Node3D.new()
	add_box(n, Vector3(0, 0.04, 0), Vector3(2.4, 0.08, 2.4), Color(0.35, 0.32, 0.26))
	add_box(n, Vector3(0, 0.12, -1.15), Vector3(2.4, 0.18, 0.08), WOOD)
	add_box(n, Vector3(0, 0.12, 1.15), Vector3(2.4, 0.18, 0.08), WOOD)
	add_box(n, Vector3(-1.15, 0.12, 0), Vector3(0.08, 0.18, 2.4), WOOD)
	add_box(n, Vector3(1.15, 0.12, 0), Vector3(0.08, 0.18, 2.4), WOOD)
	return n


static func make_building(id: String, level: int) -> Node3D:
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
				add_cyl(root, Vector3(0, 1.3, 0), 0.62, 2.6, STONE.darkened(0.08))
		"alliance":
			add_box(root, Vector3(0, 0.9, 0), Vector3(2.2, 1.8, 2.2), Color(0.20, 0.22, 0.30))
			add_box(root, Vector3(0, 2.0, 0), Vector3(0.9, 0.55, 0.9), Color(0.40, 0.40, 0.55))
			add_box(root, Vector3(0, 1.0, 1.15), Vector3(0.5, 1.1, 0.1), Color(0.15, 0.15, 0.2))
		_:
			add_box(root, Vector3(0, 0.7, 0), Vector3(1.6, 1.4, 1.6), STONE)
	# foundation plaza
	add_box(root, Vector3(0, 0.02, 0), Vector3(3.0, 0.04, 3.0), Color(0.40, 0.36, 0.30))
	return root


static func _hall(root: Node3D, wall: Color, roof: Color, tier: int) -> void:
	add_box(root, Vector3(0, 0.85, 0), Vector3(2.6, 1.7, 2.0), wall)
	add_prism(root, Vector3(0, 1.95, 0), Vector3(2.95, 0.85, 2.2), roof)
	add_box(root, Vector3(0, 0.7, 1.05), Vector3(0.7, 1.2, 0.12), WOOD)
	add_box(root, Vector3(0, 1.15, 1.02), Vector3(0.28, 0.38, 0.08), Color(0.12, 0.22, 0.32))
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
	add_box(root, Vector3(0, 0.08, 0), Vector3(5.2, 0.16, 5.2), Color(0.45, 0.38, 0.28))
	add_box(root, Vector3(0, 1.15, 0), Vector3(3.8, 2.2, 3.8), stone, Vector3.ZERO, 0.06)
	add_prism(root, Vector3(0, 2.55, 0), Vector3(4.1, 1.15, 4.1), roof)
	# corner towers with conical caps
	for xz in [Vector2(-1.85, -1.85), Vector2(1.85, -1.85), Vector2(-1.85, 1.85), Vector2(1.85, 1.85)]:
		add_cyl(root, Vector3(xz.x, 2.15, xz.y), 0.55, 4.2, stone_d)
		add_cone(root, Vector3(xz.x, 4.55, xz.y), 0.72, 1.15, roof)
		add_box(root, Vector3(xz.x, 1.6, xz.y + 0.42), Vector3(0.22, 0.38, 0.08), Color(0.12, 0.10, 0.08))
		add_box(root, Vector3(xz.x, 2.35, xz.y + 0.42), Vector3(0.18, 0.28, 0.08), Color(0.18, 0.28, 0.42))
	# gate
	add_box(root, Vector3(0, 0.95, 2.05), Vector3(1.35, 1.7, 0.28), Color(0.28, 0.16, 0.08))
	add_box(root, Vector3(0, 1.35, 2.18), Vector3(0.55, 1.05, 0.08), GOLD, Vector3.ZERO, 0.4)
	add_cyl(root, Vector3(-0.85, 1.1, 2.05), 0.12, 2.1, stone_d)
	add_cyl(root, Vector3(0.85, 1.1, 2.05), 0.12, 2.1, stone_d)
	# windows
	for x in [-0.7, 0.7]:
		add_box(root, Vector3(x, 1.85, 1.92), Vector3(0.28, 0.42, 0.08), Color(0.12, 0.22, 0.32))
	# battlements
	for i in 7:
		add_box(root, Vector3(-1.8 + float(i) * 0.6, 2.35, 1.95), Vector3(0.28, 0.42, 0.22), cream)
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
	add_cyl(n, Vector3(0, 1.15, 0), 0.04, 2.3, WOOD)
	add_box(n, Vector3(0.38, 1.95, 0), Vector3(0.76, 0.42, 0.05), color)
	add_box(n, Vector3(0.38, 1.95, 0), Vector3(0.76, 0.08, 0.06), GOLD)
	return n


static func make_torch() -> Node3D:
	var n := Node3D.new()
	add_cyl(n, Vector3(0, 0.55, 0), 0.04, 1.1, WOOD)
	add_sphere(n, Vector3(0, 1.15, 0), 0.10, Color(1.0, 0.45, 0.08))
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
	add_sphere(root, Vector3.ZERO, 0.42, fill)
	add_sphere(root, Vector3(0, 0.02, 0.08), 0.34, fill.lightened(0.12))
	var lab := Label3D.new()
	lab.text = str(n)
	lab.font_size = 52
	lab.pixel_size = 0.012
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.outline_size = 14
	lab.outline_modulate = Color(0, 0, 0, 1)
	lab.modulate = Color(1, 1, 1, 1)
	lab.no_depth_test = true
	lab.render_priority = 8
	if Fonts != null:
		Fonts.ensure()
		if Fonts.bold:
			lab.font = Fonts.bold
	root.add_child(lab)
	return root


static func make_troop_blob(count: int, team: int, visual: String) -> Node3D:
	var root := Node3D.new()
	var cap := 9
	if _quality == "high":
		cap = 16
	elif _quality == "low":
		cap = 5
	var shown := mini(maxi(count, 1), cap)
	var cols := maxi(2, int(ceil(sqrt(float(shown)))))
	for i in shown:
		var u := make_unit(visual, team, false)
		u.scale = Vector3(0.48, 0.48, 0.48)
		var cx := float(i % cols) - float(cols - 1) * 0.5
		var cz := float(int(i / cols)) - float(cols - 1) * 0.5
		u.position = Vector3(cx * 0.40, 0, cz * 0.40)
		root.add_child(u)
	var fill := Color(0.78, 0.14, 0.16) if team != 0 else Color(0.10, 0.42, 0.55)
	var badge := make_count_badge(count, fill)
	badge.position = Vector3(0, 1.85, 0)
	root.add_child(badge)
	return root


static func make_palisade_ring(rx: float, rz: float, posts: int, height: float) -> Node3D:
	var root := Node3D.new()
	var wood := Color(0.46, 0.30, 0.14)
	var tip := Color(0.34, 0.22, 0.09)
	for i in posts:
		var a := TAU * float(i) / float(posts)
		var da := absf(wrapf(a - PI * 0.5, -PI, PI))
		if da < 0.20:
			continue
		var h := height * (0.88 + 0.18 * absf(sin(float(i) * 1.37)))
		var post := Node3D.new()
		add_cyl(post, Vector3(0, h * 0.5, 0), 0.13, h, wood)
		add_box(post, Vector3(0, h + 0.14, 0), Vector3(0.14, 0.30, 0.14), tip)
		post.position = Vector3(cos(a) * rx, 0, sin(a) * rz)
		root.add_child(post)
		if i % 9 == 0:
			var f := make_flag(TEAL if i % 18 == 0 else GOLD)
			f.position = Vector3(cos(a) * (rx - 0.55), 0, sin(a) * (rz - 0.55))
			root.add_child(f)
	add_cyl(root, Vector3(-2.35, height * 0.75, rz), 0.22, height * 1.5, wood)
	add_cyl(root, Vector3(2.35, height * 0.75, rz), 0.22, height * 1.5, wood)
	add_box(root, Vector3(0, height * 1.42, rz), Vector3(4.9, 0.22, 0.42), WOOD)
	var fg := make_flag(TEAL)
	fg.position = Vector3(0, 0, rz - 0.2)
	root.add_child(fg)
	var fg2 := make_flag(GOLD)
	fg2.position = Vector3(1.4, 0, rz - 0.2)
	root.add_child(fg2)
	return root


static func make_nameplate(text: String) -> Label3D:
	var lab := Label3D.new()
	lab.text = text
	lab.font_size = 28
	lab.pixel_size = 0.018
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.outline_size = 10
	lab.outline_modulate = Color(0.05, 0.04, 0.02, 1)
	lab.modulate = GOLD
	lab.no_depth_test = true
	if Fonts != null:
		Fonts.ensure()
		if Fonts.regular:
			lab.font = Fonts.regular
	return lab
