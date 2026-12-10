class_name CharacterFactory
extends RefCounted

## Original Malek Wars stylized soldiers. Each visual kit is a different silhouette.


static func build(kind: String, team_color: Color, scale := 1.0, is_hero := false) -> Node3D:
	var root := Node3D.new()
	root.name = "rig"
	root.scale = Vector3.ONE * scale
	var kit := _kit(kind, is_hero)
	var armor: Color = kit.get("armor", team_color.darkened(0.1))
	var cloth: Color = kit.get("cloth", team_color)
	var metal: Color = kit.get("metal", MeshFactory.GOLD if is_hero else MeshFactory.STEEL)
	var skin: Color = kit.get("skin", MeshFactory.SKIN)
	var helm: String = str(kit.get("helm", "open"))

	var spine := Node3D.new()
	spine.name = "spine"
	spine.position = Vector3(0, 0.78, 0)
	root.add_child(spine)
	_torso(spine, kind, armor, cloth, is_hero)

	var leg_l := Node3D.new()
	leg_l.name = "leg_l"
	leg_l.position = Vector3(-0.13, 0.42, 0)
	root.add_child(leg_l)
	MeshFactory.add_capsule(leg_l, Vector3(0, -0.18, 0), 0.085, 0.40, kit.get("pants", Color(0.16, 0.15, 0.16)))
	MeshFactory.add_box(leg_l, Vector3(0, -0.38, 0.06), Vector3(0.18, 0.08, 0.28), MeshFactory.LEATHER)
	if kit.get("greaves", false):
		MeshFactory.add_cyl(leg_l, Vector3(0, -0.22, 0), 0.10, 0.22, metal)

	var leg_r := Node3D.new()
	leg_r.name = "leg_r"
	leg_r.position = Vector3(0.13, 0.42, 0)
	root.add_child(leg_r)
	MeshFactory.add_capsule(leg_r, Vector3(0, -0.18, 0), 0.085, 0.40, kit.get("pants", Color(0.16, 0.15, 0.16)))
	MeshFactory.add_box(leg_r, Vector3(0, -0.38, 0.06), Vector3(0.18, 0.08, 0.28), MeshFactory.LEATHER)
	if kit.get("greaves", false):
		MeshFactory.add_cyl(leg_r, Vector3(0, -0.22, 0), 0.10, 0.22, metal)

	var arm_l := Node3D.new()
	arm_l.name = "arm_l"
	arm_l.position = Vector3(-0.30, 0.92, 0)
	root.add_child(arm_l)
	MeshFactory.add_capsule(arm_l, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), 0.2)
	MeshFactory.add_sphere(arm_l, Vector3(0, 0.02, 0), 0.10, armor, 0.25)
	MeshFactory.add_box(arm_l, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), MeshFactory.LEATHER, Vector3.ZERO, 0.12)

	var arm_r := Node3D.new()
	arm_r.name = "arm_r"
	arm_r.position = Vector3(0.30, 0.92, 0)
	root.add_child(arm_r)
	MeshFactory.add_capsule(arm_r, Vector3(0, -0.16, 0.02), 0.075, 0.43, armor.darkened(0.08), 0.2)
	MeshFactory.add_sphere(arm_r, Vector3(0, 0.02, 0), 0.10, armor, 0.25)
	MeshFactory.add_box(arm_r, Vector3(0, -0.34, 0.06), Vector3(0.17, 0.10, 0.18), MeshFactory.LEATHER, Vector3.ZERO, 0.12)

	MeshFactory.add_box(root, Vector3(-0.28, 0.92, 0), Vector3(0.18, 0.16, 0.24), armor, Vector3.ZERO, 0.32)
	MeshFactory.add_box(root, Vector3(0.28, 0.92, 0), Vector3(0.18, 0.16, 0.24), armor, Vector3.ZERO, 0.32)
	if kit.get("pauldrons", false):
		MeshFactory.add_sphere(root, Vector3(-0.32, 0.98, 0), 0.14, metal, 0.4)
		MeshFactory.add_sphere(root, Vector3(0.32, 0.98, 0), 0.14, metal, 0.4)

	# Role-aware fallback detailing: plate infantry and named champions get metal articulation.
	if kit.get("armor_detail", false):
		MeshFactory.add_box(spine, Vector3(0, 0.285, 0.015), Vector3(0.34, 0.10, 0.33), metal, Vector3.ZERO, 0.48)
		for y in [-0.02, 0.13]:
			MeshFactory.add_box(spine, Vector3(0, y, 0.165), Vector3(0.38, 0.035, 0.035), metal, Vector3.ZERO, 0.62)
		for x in [-0.15, 0.15]:
			for y in [-0.16, 0.0, 0.16]:
				MeshFactory.add_sphere(spine, Vector3(x, y, 0.17), 0.018, MeshFactory.GOLD, 0.65)
		for limb in [arm_l, arm_r]:
			MeshFactory.add_box(limb, Vector3(0, -0.22, 0.105), Vector3(0.19, 0.16, 0.08), metal, Vector3.ZERO, 0.52)
			MeshFactory.add_box(limb, Vector3(0, -0.34, 0.09), Vector3(0.20, 0.07, 0.10), MeshFactory.LEATHER)
		for limb in [leg_l, leg_r]:
			MeshFactory.add_box(limb, Vector3(0, -0.25, 0.105), Vector3(0.18, 0.13, 0.07), metal, Vector3.ZERO, 0.46)
			MeshFactory.add_sphere(limb, Vector3(0, -0.24, 0.15), 0.025, MeshFactory.GOLD, 0.62)
	if is_hero:
		MeshFactory.add_box(spine, Vector3(0, 0.09, 0.205), Vector3(0.17, 0.22, 0.045), MeshFactory.GOLD, Vector3.ZERO, 0.58)
		MeshFactory.add_sphere(spine, Vector3(0, 0.09, 0.24), 0.055, cloth.lightened(0.25), 0.24)

	var weapon := Node3D.new()
	weapon.name = "weapon"
	arm_r.add_child(weapon)
	_weapon(kind, weapon, arm_l, metal)

	var head := Node3D.new()
	head.name = "head"
	head.position = Vector3(0, 1.14, 0)
	root.add_child(head)
	_face(head, skin, kit)
	_helm(head, helm, metal, cloth)

	AnimFactory.attach(root)
	return root


static func _torso(spine: Node3D, kind: String, armor: Color, cloth: Color, is_hero: bool) -> void:
	MeshFactory.add_box(spine, Vector3(0, 0.0, 0), Vector3(0.48, 0.58, 0.30), armor, Vector3.ZERO, 0.28)
	MeshFactory.add_box(spine, Vector3(0, -0.28, 0), Vector3(0.44, 0.16, 0.28), MeshFactory.LEATHER)
	match kind:
		"mage", "hero_zahra", "hero_rami":
			MeshFactory.add_box(spine, Vector3(0, -0.15, 0.02), Vector3(0.62, 0.95, 0.38), cloth)
			MeshFactory.add_box(spine, Vector3(0, 0.12, -0.12), Vector3(0.55, 0.7, 0.12), cloth.darkened(0.1))
		"archer", "hero_layla", "crossbow":
			MeshFactory.add_box(spine, Vector3(0, 0.02, 0.0), Vector3(0.42, 0.5, 0.26), cloth)
			MeshFactory.add_box(spine, Vector3(0, 0.05, -0.18), Vector3(0.16, 0.42, 0.12), MeshFactory.WOOD)
			MeshFactory.add_cyl(spine, Vector3(0.16, 0.12, -0.16), 0.04, 0.55, MeshFactory.WOOD, Vector3(0, 0, 90))
		"shield", "hero_wardun":
			MeshFactory.add_box(spine, Vector3(0, 0.02, 0), Vector3(0.58, 0.66, 0.36), armor.darkened(0.08), Vector3.ZERO, 0.4)
		"bandit":
			MeshFactory.add_box(spine, Vector3(0, -0.02, 0.02), Vector3(0.40, 0.48, 0.26), Color(0.36, 0.22, 0.12))
		_:
			MeshFactory.add_box(spine, Vector3(0, 0.14, -0.17), Vector3(0.38, 0.48, 0.08), cloth)
	if is_hero:
		MeshFactory.add_box(spine, Vector3(0, -0.08, -0.22), Vector3(0.42, 0.9, 0.07), cloth.lightened(0.08))


static func _face(head: Node3D, skin: Color, kit: Dictionary) -> void:
	MeshFactory.add_sphere(head, Vector3(0, 0, 0.02), 0.155, skin)
	MeshFactory.add_sphere(head, Vector3(-0.05, 0.03, 0.13), 0.028, Color(0.95, 0.95, 0.96))
	MeshFactory.add_sphere(head, Vector3(0.05, 0.03, 0.13), 0.028, Color(0.95, 0.95, 0.96))
	var iris: Color = kit.get("eyes", Color(0.18, 0.28, 0.22))
	MeshFactory.add_sphere(head, Vector3(-0.05, 0.03, 0.15), 0.016, iris)
	MeshFactory.add_sphere(head, Vector3(0.05, 0.03, 0.15), 0.016, iris)
	MeshFactory.add_box(head, Vector3(0, -0.01, 0.15), Vector3(0.04, 0.05, 0.04), skin.darkened(0.08))
	MeshFactory.add_box(head, Vector3(0, -0.07, 0.145), Vector3(0.07, 0.02, 0.03), Color(0.35, 0.16, 0.14))
	MeshFactory.add_box(head, Vector3(-0.05, 0.07, 0.13), Vector3(0.06, 0.018, 0.02), kit.get("brow", Color(0.12, 0.08, 0.06)))
	MeshFactory.add_box(head, Vector3(0.05, 0.07, 0.13), Vector3(0.06, 0.018, 0.02), kit.get("brow", Color(0.12, 0.08, 0.06)))
	var hair: Color = kit.get("hair", Color(0.12, 0.08, 0.05))
	if str(kit.get("hair_style", "short")) == "long":
		MeshFactory.add_box(head, Vector3(0, 0.02, -0.12), Vector3(0.22, 0.42, 0.12), hair)
		MeshFactory.add_box(head, Vector3(-0.16, -0.02, 0.02), Vector3(0.08, 0.36, 0.12), hair)
		MeshFactory.add_box(head, Vector3(0.16, -0.02, 0.02), Vector3(0.08, 0.36, 0.12), hair)
	elif str(kit.get("hair_style", "short")) == "beard":
		MeshFactory.add_box(head, Vector3(0, -0.12, 0.12), Vector3(0.12, 0.10, 0.08), hair)
		MeshFactory.add_box(head, Vector3(0, 0.12, -0.04), Vector3(0.22, 0.08, 0.22), hair)
	elif str(kit.get("hair_style", "short")) == "bun":
		MeshFactory.add_sphere(head, Vector3(0, 0.16, -0.08), 0.08, hair)
	elif str(kit.get("hair_style", "short")) != "none":
		MeshFactory.add_sphere(head, Vector3(0, 0.1, -0.04), 0.12, hair)


static func _helm(head: Node3D, style: String, metal: Color, cloth: Color) -> void:
	match style:
		"open":
			MeshFactory.add_cyl(head, Vector3(0, 0.105, 0), 0.17, 0.13, metal)
			MeshFactory.add_sphere(head, Vector3(0, 0.16, -0.015), 0.145, metal, 0.48)
			MeshFactory.add_box(head, Vector3(0, 0.055, 0.145), Vector3(0.23, 0.055, 0.045), metal, Vector3.ZERO, 0.42)
			MeshFactory.add_box(head, Vector3(-0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, Vector3.ZERO, 0.38)
			MeshFactory.add_box(head, Vector3(0.135, -0.005, 0.02), Vector3(0.055, 0.15, 0.12), metal, Vector3.ZERO, 0.38)
		"visor":
			MeshFactory.add_sphere(head, Vector3(0, 0.08, 0), 0.18, metal, 0.5)
			MeshFactory.add_box(head, Vector3(0, 0.04, 0.16), Vector3(0.22, 0.04, 0.04), Color(0.05, 0.05, 0.06))
			MeshFactory.add_box(head, Vector3(0, 0.22, 0), Vector3(0.08, 0.18, 0.08), metal)
		"hood":
			MeshFactory.add_sphere(head, Vector3(0, 0.08, -0.02), 0.19, cloth.darkened(0.15))
			MeshFactory.add_box(head, Vector3(0, -0.02, -0.12), Vector3(0.28, 0.28, 0.16), cloth.darkened(0.18))
		"point":
			MeshFactory.add_cyl(head, Vector3(0, 0.1, 0), 0.16, 0.14, metal)
			MeshFactory.add_cone(head, Vector3(0, 0.26, 0), 0.14, 0.22, metal)
		"crown":
			MeshFactory.add_cyl(head, Vector3(0, 0.12, 0), 0.17, 0.08, MeshFactory.GOLD)
			MeshFactory.add_box(head, Vector3(0, 0.26, 0), Vector3(0.10, 0.20, 0.08), MeshFactory.GOLD, Vector3.ZERO, 0.7)
			MeshFactory.add_box(head, Vector3(-0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), MeshFactory.GOLD, Vector3.ZERO, 0.7)
			MeshFactory.add_box(head, Vector3(0.16, 0.22, 0), Vector3(0.08, 0.14, 0.06), MeshFactory.GOLD, Vector3.ZERO, 0.7)
		"none":
			pass


static func _weapon(kind: String, weapon: Node3D, arm_l: Node3D, metal: Color) -> void:
	match kind:
		"swordsman", "bandit", "hero_malik":
			MeshFactory.add_box(weapon, Vector3(0.02, -0.35, 0.22), Vector3(0.055, 0.055, 0.82), metal, Vector3(12, 0, 8), 0.65)
			MeshFactory.add_box(weapon, Vector3(0.02, -0.32, 0.02), Vector3(0.18, 0.05, 0.05), MeshFactory.GOLD, Vector3.ZERO, 0.5)
			MeshFactory.add_sphere(weapon, Vector3(0.02, -0.32, -0.12), 0.045, MeshFactory.GOLD, 0.4)
		"spearman":
			MeshFactory.add_cyl(weapon, Vector3(0.0, -0.1, 0.15), 0.03, 1.45, MeshFactory.WOOD, Vector3(18, 0, 0))
			MeshFactory.add_cone(weapon, Vector3(0.0, 0.58, 0.34), 0.07, 0.22, metal)
		"shield", "hero_wardun":
			MeshFactory.add_cyl(arm_l, Vector3(-0.12, -0.08, 0.18), 0.28, 0.08, metal, Vector3(90, 12, 0))
			MeshFactory.add_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.58), metal, Vector3(10, 0, 6), 0.5)
		"archer", "hero_layla":
			MeshFactory.add_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.58, 0.05), MeshFactory.WOOD)
			MeshFactory.add_box(arm_l, Vector3(-0.04, -0.05, 0.12), Vector3(0.05, 0.05, 0.46), MeshFactory.WOOD)
			MeshFactory.add_cyl(weapon, Vector3(0.0, -0.05, 0.22), 0.02, 0.65, MeshFactory.WOOD, Vector3(70, 0, 0))
		"crossbow":
			MeshFactory.add_box(weapon, Vector3(0.0, -0.12, 0.22), Vector3(0.12, 0.08, 0.50), MeshFactory.WOOD)
			MeshFactory.add_box(weapon, Vector3(0.0, -0.12, 0.42), Vector3(0.52, 0.06, 0.08), MeshFactory.WOOD)
			MeshFactory.add_box(weapon, Vector3(0.0, -0.12, 0.48), Vector3(0.04, 0.04, 0.22), MeshFactory.STEEL, Vector3.ZERO, 0.4)
		"mage", "hero_zahra":
			MeshFactory.add_cyl(weapon, Vector3(0.0, 0.05, 0.08), 0.035, 1.25, MeshFactory.WOOD)
			MeshFactory.add_sphere(weapon, Vector3(0.0, 0.68, 0.08), 0.12, Color(0.3, 0.75, 1.0), 0.1)
		"hero_rami":
			MeshFactory.add_cyl(weapon, Vector3(0.0, 0.05, 0.08), 0.04, 1.2, Color(0.25, 0.12, 0.08))
			MeshFactory.add_sphere(weapon, Vector3(0.0, 0.68, 0.08), 0.13, Color(1.0, 0.35, 0.08), 0.1)
		_:
			MeshFactory.add_box(weapon, Vector3(0.02, -0.28, 0.18), Vector3(0.06, 0.06, 0.62), metal, Vector3(10, 0, 8), 0.5)


static func _kit(kind: String, is_hero: bool) -> Dictionary:
	match kind:
		"swordsman":
			return {"helm": "open", "hair_style": "short", "pauldrons": false, "greaves": false, "armor_detail": true, "cloth": Color(0.10, 0.32, 0.32)}
		"spearman":
			return {"helm": "point", "hair_style": "none", "pants": Color(0.28, 0.22, 0.14), "cloth": Color(0.42, 0.28, 0.14)}
		"shield", "hero_wardun":
			return {"helm": "visor", "hair_style": "none", "pauldrons": true, "greaves": true, "armor_detail": true, "armor": Color(0.38, 0.40, 0.46), "metal": MeshFactory.STEEL}
		"archer", "hero_layla":
			return {"helm": "hood", "hair_style": "long", "hair": Color(0.12, 0.06, 0.04), "cloth": Color(0.16, 0.38, 0.20), "eyes": Color(0.22, 0.45, 0.28)}
		"crossbow":
			return {"helm": "open", "hair_style": "short", "cloth": Color(0.28, 0.22, 0.16)}
		"mage", "hero_zahra":
			return {"helm": "hood", "hair_style": "bun", "hair": Color(0.45, 0.32, 0.18), "cloth": Color(0.22, 0.48, 0.52), "armor": Color(0.55, 0.50, 0.40)}
		"hero_rami":
			return {"helm": "hood", "hair_style": "none", "cloth": Color(0.52, 0.14, 0.08), "armor": Color(0.28, 0.10, 0.08), "eyes": Color(0.8, 0.25, 0.1)}
		"hero_malik":
			return {"helm": "crown", "hair_style": "beard", "hair": Color(0.18, 0.12, 0.08), "cloth": Color(0.10, 0.34, 0.36), "pauldrons": true, "armor_detail": true, "eyes": Color(0.15, 0.32, 0.28)}
		"hero_faris":
			return {"helm": "open", "hair_style": "short", "pauldrons": true, "armor_detail": true, "cloth": Color(0.55, 0.46, 0.22), "armor": Color(0.62, 0.52, 0.28), "metal": MeshFactory.GOLD}
		"bandit":
			return {"helm": "none", "hair_style": "short", "cloth": Color(0.4, 0.22, 0.12), "armor": Color(0.32, 0.2, 0.12)}
		_:
			return {"helm": "open" if not is_hero else "crown", "hair_style": "short"}
