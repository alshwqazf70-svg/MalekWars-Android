class_name CharacterFactory
extends RefCounted

## Original Malek Wars stylized soldiers. Each visual kit is a different silhouette.

# Quality label shared by the surface helpers below; refreshed on every build so
# the kit follows the same low/med/high switch as the rest of the art pipeline.
static var _role_quality := "med"


static func _dress(node: MeshInstance3D, role: String, quality: String) -> MeshInstance3D:
	# Every part is born with a flat MeshFactory colour. This swaps in the authored
	# Malek Wars sheet for the surface the part represents and tags it, so the merge
	# can keep mail, wool, leather, timber and skin in separate surfaces instead of
	# collapsing the whole kit onto one plastic-looking material.
	if node == null:
		return node
	var tint := Color.WHITE
	var source := node.material_override as StandardMaterial3D
	if source != null:
		tint = source.albedo_color
	node.material_override = _role_material(role, tint, quality)
	node.set_meta("mat_role", role)
	return node


static func _role_material(role: String, tint: Color, quality: String) -> StandardMaterial3D:
	match role:
		"metal":
			return ArtMaterials.metal(tint, quality)
		"cloth":
			return ArtMaterials.cloth(tint, quality)
		"leather":
			return ArtMaterials.leather(tint, quality)
		"wood":
			return ArtMaterials.wood(tint, quality)
	return ArtMaterials.skin(tint, quality)


static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, role: String,
		rot := Vector3.ZERO, metallic := 0.05) -> MeshInstance3D:
	return _dress(MeshFactory.add_box(parent, pos, size, color, rot, metallic), role, _role_quality)


static func _sphere(parent: Node3D, pos: Vector3, radius: float, color: Color, role: String,
		metallic := 0.0) -> MeshInstance3D:
	return _dress(MeshFactory.add_sphere(parent, pos, radius, color, metallic), role, _role_quality)


static func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color,
		role: String, metallic := 0.0) -> MeshInstance3D:
	return _dress(MeshFactory.add_capsule(parent, pos, radius, height, color, metallic), role, _role_quality)


static func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color,
		role: String, rot := Vector3.ZERO) -> MeshInstance3D:
	return _dress(MeshFactory.add_cyl(parent, pos, radius, height, color, rot), role, _role_quality)


static func _cone(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color,
		role: String) -> MeshInstance3D:
	return _dress(MeshFactory.add_cone(parent, pos, radius, height, color), role, _role_quality)


static func build(kind: String, team_color: Color, scale := 1.0, is_hero := false) -> Node3D:
	var root := Node3D.new()
	root.name = "rig"
	root.scale = Vector3.ONE * scale
	_role_quality = MeshFactory.current_quality()
	var kit := _kit(kind, is_hero)
	var armor: Color = kit.get("armor", team_color.darkened(0.1))
	var cloth: Color = kit.get("cloth", team_color)
	if not is_hero:
		cloth = cloth.lerp(team_color, 0.55)
		armor = armor.lerp(team_color.darkened(0.1), 0.35)
	var metal: Color = kit.get("metal", MeshFactory.GOLD if is_hero else MeshFactory.STEEL)
	var skin: Color = kit.get("skin", MeshFactory.SKIN)
	var helm: String = str(kit.get("helm", "open"))
	# Heavy kits wear plate on the torso and limbs; light kits (mage, archer,
	# bandit) stay in wool and leather with only fittings in mail.
	var heavy := bool(kit.get("pauldrons", false)) or bool(kit.get("greaves", false)) or helm in ["visor", "point", "open"]

	var spine := Node3D.new()
	spine.name = "spine"
	spine.position = Vector3(0, 0.70, 0)
	spine.scale = Vector3(1.0, 0.88, 1.0)
	root.add_child(spine)
	_torso(spine, kind, armor, cloth, is_hero, heavy)
	_add_armor_finish(root, spine, kind, armor, cloth, metal, is_hero, heavy)

	var leg_l := Node3D.new()
	leg_l.name = "leg_l"
	leg_l.position = Vector3(-0.13, 0.38, 0)
	root.add_child(leg_l)
	_capsule(leg_l, Vector3(0, -0.18, 0), 0.085, 0.40, kit.get("pants", Color(0.16, 0.15, 0.16)), "cloth")
	_box(leg_l, Vector3(0, -0.38, 0.06), Vector3(0.18, 0.08, 0.28), MeshFactory.LEATHER, "leather")
	if kit.get("greaves", false):
		_cyl(leg_l, Vector3(0, -0.22, 0), 0.10, 0.22, metal, "metal")

	var leg_r := Node3D.new()
	leg_r.name = "leg_r"
	leg_r.position = Vector3(0.13, 0.38, 0)
	root.add_child(leg_r)
	_capsule(leg_r, Vector3(0, -0.18, 0), 0.085, 0.40, kit.get("pants", Color(0.16, 0.15, 0.16)), "cloth")
	_box(leg_r, Vector3(0, -0.38, 0.06), Vector3(0.18, 0.08, 0.28), MeshFactory.LEATHER, "leather")
	if kit.get("greaves", false):
		_cyl(leg_r, Vector3(0, -0.22, 0), 0.10, 0.22, metal, "metal")

	var arm_l := Node3D.new()
	arm_l.name = "arm_l"
	arm_l.position = Vector3(-0.30, 0.92, 0)
	root.add_child(arm_l)
	_capsule(arm_l, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), "metal" if heavy else "cloth", 0.2)
	_sphere(arm_l, Vector3(0, 0.02, 0), 0.10, armor, "metal" if heavy else "cloth", 0.25)
	_box(arm_l, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), MeshFactory.LEATHER, "leather", Vector3.ZERO, 0.12)

	var arm_r := Node3D.new()
	arm_r.name = "arm_r"
	arm_r.position = Vector3(0.30, 0.92, 0)
	root.add_child(arm_r)
	_capsule(arm_r, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), "metal" if heavy else "cloth", 0.2)
	_sphere(arm_r, Vector3(0, 0.02, 0), 0.10, armor, "metal" if heavy else "cloth", 0.25)
	_box(arm_r, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), MeshFactory.LEATHER, "leather", Vector3.ZERO, 0.12)

	_box(root, Vector3(-0.28, 0.92, 0), Vector3(0.18, 0.16, 0.24), armor, "metal", Vector3.ZERO, 0.32)
	_box(root, Vector3(0.28, 0.92, 0), Vector3(0.18, 0.16, 0.24), armor, "metal", Vector3.ZERO, 0.32)
	if kit.get("pauldrons", false):
		_sphere(root, Vector3(-0.32, 0.98, 0), 0.14, metal, "metal", 0.4)
		_sphere(root, Vector3(0.32, 0.98, 0), 0.14, metal, "metal", 0.4)

	var weapon := Node3D.new()
	weapon.name = "weapon"
	arm_r.add_child(weapon)
	_weapon(kind, weapon, arm_l, metal)

	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 1.02, 0)
	# 1.28/1.38 produced a chibi head (about 1/5.6 of the body). 1.06/1.12 lands
	# the fallback near the 1/7.5 the authored GLBs target while keeping the
	# heroic extra presence for champions.
	head.scale = Vector3(1.12, 1.12, 1.12) if is_hero else Vector3(1.06, 1.06, 1.06)
	root.add_child(head)
	_face(head, skin, kit)
	_helm(head, helm, metal, cloth)

	MeshFactory.merge_character_meshes(root)
	AnimFactory.attach(root)
	return root


static func _add_armor_finish(root: Node3D, spine: Node3D, kind: String, armor: Color, cloth: Color,
		metal: Color, is_hero: bool, heavy: bool) -> void:
	# Layered fittings give every troop readable crafted detail without changing its rig.
	var leather := Color(0.20, 0.12, 0.075)
	var belt := _box(spine, Vector3(0, -0.235, 0.175), Vector3(0.46, 0.075, 0.055), leather, "leather")
	belt.name = "armor_waist_belt"
	var buckle := _box(spine, Vector3(0, -0.235, 0.211), Vector3(0.105, 0.085, 0.025), MeshFactory.GOLD if is_hero else metal, "metal", Vector3.ZERO, 0.58)
	buckle.name = "armor_belt_buckle"
	_sphere(spine, Vector3(-0.17, -0.235, 0.213), 0.022, metal, "metal", 0.48)
	_sphere(spine, Vector3(0.17, -0.235, 0.213), 0.022, metal, "metal", 0.48)
	if kind not in ["mage", "hero_zahra", "hero_rami", "archer", "hero_layla"]:
		var breast := _box(spine, Vector3(0, 0.045, 0.164), Vector3(0.29, 0.30, 0.035), armor.lightened(0.10), "metal", Vector3.ZERO, 0.38)
		breast.name = "armor_breastplate_panel"
		for side in [-1.0, 1.0]:
			var rivet := _sphere(spine, Vector3(side * 0.115, 0.13, 0.19), 0.022, MeshFactory.GOLD if is_hero else metal, "metal", 0.62)
			rivet.name = "armor_breastplate_rivet"
			_box(spine, Vector3(side * 0.19, 0.12, 0.17), Vector3(0.045, 0.34, 0.035), leather, "leather", Vector3(0, 0, side * -8.0))
	if kind in ["shield", "hero_wardun", "hero_malik", "hero_faris", "swordsman"]:
		var crest_color: Color = MeshFactory.GOLD if is_hero else cloth.lightened(0.12)
		var crest := _box(spine, Vector3(0, 0.17, 0.205), Vector3(0.12, 0.13, 0.025), crest_color,
				"metal" if is_hero else "cloth", Vector3.ZERO, 0.32)
		crest.name = "armor_unit_crest"
	for side in [-1.0, 1.0]:
		var wrist := _cyl(root, Vector3(side * 0.30, 0.53, 0.055), 0.088, 0.105, metal, "metal", Vector3(90, 0, 0))
		wrist.name = "armor_wrist_cuff"
		var knee := _box(root, Vector3(side * 0.13, 0.205, 0.105), Vector3(0.16, 0.105, 0.055), armor.darkened(0.04), "metal" if heavy else "leather", Vector3.ZERO, 0.28)
		knee.name = "armor_knee_guard"
	if is_hero:
		var mantle := _box(spine, Vector3(0, -0.12, -0.19), Vector3(0.34, 0.56, 0.045), cloth.darkened(0.12), "cloth")
		mantle.name = "hero_mantle_back"
		var insignia := _sphere(spine, Vector3(0, 0.19, 0.20), 0.055, MeshFactory.GOLD, "metal", 0.58)
		insignia.name = "hero_chest_insignia"


static func _torso(spine: Node3D, kind: String, armor: Color, cloth: Color, is_hero: bool,
		heavy: bool) -> void:
	_box(spine, Vector3(0, 0.0, 0), Vector3(0.48, 0.58, 0.30), armor, "metal" if heavy else "cloth", Vector3.ZERO, 0.28)
	_box(spine, Vector3(0, -0.28, 0), Vector3(0.44, 0.16, 0.28), MeshFactory.LEATHER, "leather")
	match kind:
		"mage", "hero_zahra", "hero_rami":
			_box(spine, Vector3(0, -0.15, 0.02), Vector3(0.62, 0.95, 0.38), cloth, "cloth")
			_box(spine, Vector3(0, 0.12, -0.12), Vector3(0.55, 0.7, 0.12), cloth.darkened(0.1), "cloth")
		"archer", "hero_layla", "crossbow":
			_box(spine, Vector3(0, 0.02, 0.0), Vector3(0.42, 0.5, 0.26), cloth, "cloth")
			_box(spine, Vector3(0, 0.05, -0.18), Vector3(0.16, 0.42, 0.12), MeshFactory.WOOD, "wood")
			_cyl(spine, Vector3(0.16, 0.12, -0.16), 0.04, 0.55, MeshFactory.WOOD, "wood", Vector3(0, 0, 90))
		"shield", "hero_wardun":
			_box(spine, Vector3(0, 0.02, 0), Vector3(0.58, 0.66, 0.36), armor.darkened(0.08), "metal", Vector3.ZERO, 0.4)
		"bandit":
			_box(spine, Vector3(0, -0.02, 0.02), Vector3(0.40, 0.48, 0.26), Color(0.36, 0.22, 0.12), "leather")
		_:
			_box(spine, Vector3(0, 0.14, -0.17), Vector3(0.38, 0.48, 0.08), cloth, "cloth")
	if is_hero:
		_box(spine, Vector3(0, -0.08, -0.22), Vector3(0.42, 0.9, 0.07), cloth.lightened(0.08), "cloth")


static func _face(head: Node3D, skin: Color, kit: Dictionary) -> void:
	_sphere(head, Vector3(0, 0.02, 0.02), 0.155, skin, "skin")
	_sphere(head, Vector3(0, -0.06, 0.04), 0.12, skin.darkened(0.04), "skin")
	_sphere(head, Vector3(-0.07, 0.00, 0.08), 0.055, skin, "skin")
	_sphere(head, Vector3(0.07, 0.00, 0.08), 0.055, skin, "skin")
	# Two 0.034 m glossy white scleras dominated the whole face. A single dark
	# eyeball per socket plus a hair of catchlight reads as an eye at gameplay
	# distance without the doll look.
	var iris: Color = kit.get("eyes", Color(0.18, 0.28, 0.22))
	for side in [-1.0, 1.0]:
		var ex := float(side) * 0.055
		var eyeball := iris.darkened(0.55)
		MeshFactory.add_sphere(head, Vector3(ex, 0.03, 0.132), 0.019, eyeball, 0.05)
		MeshFactory.add_sphere(head, Vector3(ex, 0.03, 0.148), 0.011, iris, 0.08)
		MeshFactory.add_sphere(head, Vector3(ex - 0.005, 0.041, 0.155), 0.004, Color(0.96, 0.96, 0.94), 0.0)
	MeshFactory.add_box(head, Vector3(-0.055, 0.048, 0.138), Vector3(0.072, 0.018, 0.012), skin.darkened(0.12))
	MeshFactory.add_box(head, Vector3(0.055, 0.048, 0.138), Vector3(0.072, 0.018, 0.012), skin.darkened(0.12))
	MeshFactory.add_box(head, Vector3(-0.055, 0.012, 0.138), Vector3(0.068, 0.014, 0.010), skin.darkened(0.10))
	MeshFactory.add_box(head, Vector3(0.055, 0.012, 0.138), Vector3(0.068, 0.014, 0.010), skin.darkened(0.10))
	MeshFactory.add_box(head, Vector3(-0.048, 0.042, 0.168), Vector3(0.012, 0.01, 0.01), Color(1, 1, 1))
	MeshFactory.add_box(head, Vector3(0.062, 0.042, 0.168), Vector3(0.012, 0.01, 0.01), Color(1, 1, 1))
	# Shape the bridge and tip separately so the face reads as a human profile,
	# not a single rectangular protrusion at isometric gameplay distance.
	_capsule(head, Vector3(0, 0.005, 0.145), 0.018, 0.072, skin.darkened(0.06), "skin")
	_sphere(head, Vector3(0, -0.025, 0.174), 0.027, skin.darkened(0.045), "skin")
	MeshFactory.add_box(head, Vector3(0, -0.065, 0.148), Vector3(0.055, 0.016, 0.028), Color(0.42, 0.18, 0.16))
	MeshFactory.add_box(head, Vector3(0, -0.082, 0.146), Vector3(0.062, 0.018, 0.030), Color(0.38, 0.14, 0.13))
	MeshFactory.add_box(head, Vector3(-0.055, 0.078, 0.13), Vector3(0.07, 0.016, 0.03), kit.get("brow", Color(0.12, 0.08, 0.06)))
	MeshFactory.add_box(head, Vector3(0.055, 0.078, 0.13), Vector3(0.07, 0.016, 0.03), kit.get("brow", Color(0.12, 0.08, 0.06)))
	_sphere(head, Vector3(-0.155, 0.01, 0.0), 0.028, skin, "skin")
	_sphere(head, Vector3(0.155, 0.01, 0.0), 0.028, skin, "skin")
	var hair: Color = kit.get("hair", Color(0.12, 0.08, 0.05))
	if str(kit.get("hair_style", "short")) == "long":
		_box(head, Vector3(0, 0.02, -0.12), Vector3(0.22, 0.42, 0.12), hair, "cloth")
		_box(head, Vector3(-0.16, -0.02, 0.02), Vector3(0.08, 0.36, 0.12), hair, "cloth")
		_box(head, Vector3(0.16, -0.02, 0.02), Vector3(0.08, 0.36, 0.12), hair, "cloth")
	elif str(kit.get("hair_style", "short")) == "beard":
		_box(head, Vector3(0, -0.12, 0.12), Vector3(0.12, 0.10, 0.08), hair, "cloth")
		_box(head, Vector3(0, 0.12, -0.04), Vector3(0.22, 0.08, 0.22), hair, "cloth")
	elif str(kit.get("hair_style", "short")) == "bun":
		_sphere(head, Vector3(0, 0.16, -0.08), 0.08, hair, "cloth")
	elif str(kit.get("hair_style", "short")) != "none":
		_sphere(head, Vector3(0, 0.1, -0.04), 0.12, hair, "cloth")


static func _helm(head: Node3D, style: String, metal: Color, cloth: Color) -> void:
	match style:
		"open":
			_cyl(head, Vector3(0, 0.105, 0), 0.17, 0.13, metal, "metal")
			_sphere(head, Vector3(0, 0.16, -0.015), 0.145, metal, "metal", 0.48)
			_box(head, Vector3(0, 0.055, 0.145), Vector3(0.23, 0.055, 0.045), metal, "metal", Vector3.ZERO, 0.42)
			_box(head, Vector3(-0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, "metal", Vector3.ZERO, 0.38)
			_box(head, Vector3(0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, "metal", Vector3.ZERO, 0.38)
		"visor":
			_sphere(head, Vector3(0, 0.08, 0), 0.18, metal, "metal", 0.5)
			MeshFactory.add_box(head, Vector3(0, 0.04, 0.16), Vector3(0.22, 0.04, 0.04), Color(0.05, 0.05, 0.06))
			_box(head, Vector3(0, 0.22, 0), Vector3(0.08, 0.18, 0.08), metal, "metal")
		"hood":
			_sphere(head, Vector3(0, 0.08, -0.02), 0.19, cloth.darkened(0.15), "cloth")
			_box(head, Vector3(0, -0.02, -0.12), Vector3(0.28, 0.28, 0.16), cloth.darkened(0.18), "cloth")
		"point":
			_cyl(head, Vector3(0, 0.1, 0), 0.16, 0.14, metal, "metal")
			_cone(head, Vector3(0, 0.26, 0), 0.14, 0.22, metal, "metal")
		"crown":
			_cyl(head, Vector3(0, 0.12, 0), 0.17, 0.08, MeshFactory.GOLD, "metal")
			_box(head, Vector3(0, 0.26, 0), Vector3(0.10, 0.20, 0.08), MeshFactory.GOLD, "metal", Vector3.ZERO, 0.7)
			_box(head, Vector3(-0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), MeshFactory.GOLD, "metal", Vector3.ZERO, 0.7)
			_box(head, Vector3(0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), MeshFactory.GOLD, "metal", Vector3.ZERO, 0.7)
		"none":
			pass


static func _weapon(kind: String, weapon: Node3D, arm_l: Node3D, metal: Color) -> void:
	match kind:
		"swordsman", "bandit", "hero_malik":
			_box(weapon, Vector3(0.02, -0.35, 0.22), Vector3(0.055, 0.055, 0.82), metal, "metal", Vector3(12, 0, 8), 0.65)
			_box(weapon, Vector3(0.02, -0.32, 0.02), Vector3(0.18, 0.05, 0.05), MeshFactory.GOLD, "metal", Vector3.ZERO, 0.5)
			_sphere(weapon, Vector3(0.02, -0.32, -0.12), 0.045, MeshFactory.GOLD, "metal", 0.4)
		"spearman":
			_cyl(weapon, Vector3(0.0, -0.1, 0.15), 0.03, 1.45, MeshFactory.WOOD, "wood", Vector3(18, 0, 0))
			_cone(weapon, Vector3(0.0, 0.58, 0.34), 0.07, 0.22, metal, "metal")
		"shield", "hero_wardun":
			_cyl(arm_l, Vector3(-0.12, -0.08, 0.18), 0.28, 0.08, metal, "metal", Vector3(90, 12, 0))
			_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.58), metal, "metal", Vector3(10, 0, 6), 0.5)
		"archer", "hero_layla":
			_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.58, 0.05), MeshFactory.WOOD, "wood")
			_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.05, 0.46), MeshFactory.WOOD, "wood")
			_cyl(weapon, Vector3(0.0, -0.05, 0.22), 0.02, 0.65, MeshFactory.WOOD, "wood", Vector3(70, 0, 0))
		"crossbow":
			_box(weapon, Vector3(0.0, -0.12, 0.22), Vector3(0.12, 0.08, 0.50), MeshFactory.WOOD, "wood")
			_box(weapon, Vector3(0.0, -0.12, 0.42), Vector3(0.52, 0.06, 0.08), MeshFactory.WOOD, "wood")
			_box(weapon, Vector3(0.0, -0.12, 0.48), Vector3(0.04, 0.04, 0.22), MeshFactory.STEEL, "metal", Vector3.ZERO, 0.4)
		"mage", "hero_zahra":
			_cyl(weapon, Vector3(0.0, 0.05, 0.08), 0.035, 1.25, MeshFactory.WOOD, "wood")
			MeshFactory.add_sphere(weapon, Vector3(0.0, 0.68, 0.08), 0.12, Color(0.3, 0.75, 1.0), 0.1)
		"hero_rami":
			_cyl(weapon, Vector3(0.0, 0.05, 0.08), 0.04, 1.2, Color(0.25, 0.12, 0.08), "wood")
			MeshFactory.add_sphere(weapon, Vector3(0.0, 0.68, 0.08), 0.13, Color(1.0, 0.35, 0.08), 0.1)
		_:
			_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.62), metal, "metal", Vector3(10, 0, 8), 0.5)


static func _kit(kind: String, is_hero: bool) -> Dictionary:
	match kind:
		"swordsman":
			return {"helm": "open", "hair_style": "short", "pauldrons": false, "greaves": false, "cloth": Color(0.10, 0.32, 0.32)}
		"spearman":
			return {"helm": "point", "hair_style": "none", "pants": Color(0.28, 0.22, 0.14), "cloth": Color(0.42, 0.28, 0.14)}
		"shield", "hero_wardun":
			return {"helm": "visor", "hair_style": "none", "pauldrons": true, "greaves": true, "armor": Color(0.38, 0.40, 0.46), "metal": MeshFactory.STEEL}
		"archer", "hero_layla":
			return {"helm": "hood", "hair_style": "long", "hair": Color(0.12, 0.06, 0.04), "cloth": Color(0.16, 0.38, 0.20), "eyes": Color(0.22, 0.45, 0.28)}
		"crossbow":
			return {"helm": "open", "hair_style": "short", "cloth": Color(0.28, 0.22, 0.16)}
		"mage", "hero_zahra":
			return {"helm": "hood", "hair_style": "bun", "hair": Color(0.45, 0.32, 0.18), "cloth": Color(0.22, 0.48, 0.52), "armor": Color(0.55, 0.50, 0.40)}
		"hero_rami":
			return {"helm": "hood", "hair_style": "none", "cloth": Color(0.52, 0.14, 0.08), "armor": Color(0.28, 0.10, 0.08), "eyes": Color(0.8, 0.25, 0.1)}
		"hero_malik":
			return {"helm": "crown", "hair_style": "beard", "hair": Color(0.18, 0.12, 0.08), "cloth": Color(0.10, 0.34, 0.36), "pauldrons": true, "eyes": Color(0.15, 0.32, 0.28)}
		"hero_faris":
			return {"helm": "open", "hair_style": "short", "pauldrons": true, "cloth": Color(0.55, 0.46, 0.22), "armor": Color(0.62, 0.52, 0.28), "metal": MeshFactory.GOLD}
		"bandit":
			return {"helm": "none", "hair_style": "short", "cloth": Color(0.4, 0.22, 0.12), "armor": Color(0.32, 0.2, 0.12)}
		_:
			return {"helm": "open" if not is_hero else "crown", "hair_style": "short"}
