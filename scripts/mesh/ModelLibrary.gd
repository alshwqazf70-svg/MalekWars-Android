class_name ModelLibrary
extends RefCounted

const KENNEY := "res://assets/models/kenney/%s.glb"
const MALEK := "res://assets/models/malek/%s.glb"
const CURATED_UNITS := {
	"swordsman": "res://assets/models/curated/kaykit_barbarian.glb",
	"spearman": "res://assets/models/curated/kaykit_barbarian.glb",
	"archer": "res://assets/models/curated/kaykit_rogue.glb",
	"crossbow": "res://assets/models/curated/kaykit_rogue.glb",
	"mage": "res://assets/models/curated/kaykit_mage.glb",
}

const UNIT_FILE := {
	"swordsman": "swordsman",
	"spearman": "spearman",
	"shield": "shield",
	"archer": "archer",
	"crossbow": "crossbow",
	"mage": "mage",
	"bandit": "bandit",
	"rider": "rider",
	"knight": "knight",
	"hero_malik": "hero_malik",
	"hero_layla": "hero_layla",
	"hero_zahra": "hero_zahra",
	"hero_wardun": "hero_wardun",
	"hero_rami": "hero_rami",
	"hero_faris": "hero_faris",
	"wolf": "wolf",
	"spider": "spider",
	"giant": "giant",
	"dragon": "dragon",
	"catapult": "catapult",
	"ballista": "ballista",
	"ram": "ram",
	"trebuchet": "trebuchet",
}

static var _cache: Dictionary = {}


static func has_kenney(id: String) -> bool:
	return FileAccess.file_exists(KENNEY % id)


static func has_unit(visual: String) -> bool:
	var curated := str(CURATED_UNITS.get(visual, ""))
	if curated != "" and FileAccess.file_exists(curated):
		return true
	var key := str(UNIT_FILE.get(visual, visual))
	return FileAccess.file_exists(MALEK % key)


static func instance_kenney(id: String) -> Node3D:
	var path := KENNEY % id
	var packed := _packed(path)
	if packed == null:
		return null
	return packed.instantiate() as Node3D


static func instance_unit(visual: String) -> Node3D:
	var key := str(UNIT_FILE.get(visual, ""))
	if key == "":
		return null
	var curated_path := str(CURATED_UNITS.get(visual, ""))
	var use_curated := curated_path != "" and FileAccess.file_exists(curated_path)
	var model_path := curated_path if use_curated else MALEK % key
	var packed := _packed(model_path)
	if packed == null:
		return null
	var n := packed.instantiate() as Node3D
	if use_curated:
		# The coordinated KayKit characters share one authored scale and palette.
		# Normalize them together so infantry formations remain consistent.
		n.scale = Vector3.ONE * 0.55
	_loop_clips(n)
	var ap := find_anim(n)
	if ap:
		var idle_clip := idle_animation_name(ap)
		if idle_clip != "":
			ap.play(idle_clip)
	return n


static func add_piece(parent: Node3D, id: String, pos: Vector3, rot_y := 0.0, scl := 1.0) -> Node3D:
	var n := instance_kenney(id)
	if n == null:
		return null
	n.position = pos
	n.rotation_degrees.y = rot_y
	if not is_equal_approx(scl, 1.0):
		n.scale = Vector3.ONE * scl
	if id.begins_with("flag") or id.begins_with("tree"):
		n.set_script(preload("res://scripts/mesh/WindSway.gd"))
	parent.add_child(n)
	return n


static func building(id: String, level: int, quality := "med") -> Node3D:
	var root := Node3D.new()
	root.name = "b_%s" % id
	if level <= 0:
		root.add_child(MeshFactory.make_plot())
		return root
	var tier := 1
	if level >= 4:
		tier = 2
	if level >= 7:
		tier = 3
	var dense := quality != "low"
	match id:
		"castle":
			_castle(root, tier, dense)
		"barracks":
			_barracks(root, tier, dense)
		"farm":
			_farm(root, tier, dense)
		"lumber":
			_lumber(root, tier, dense)
		"quarry":
			_quarry(root, dense)
		"iron_mine":
			_mine(root, false, dense)
		"gold_mine":
			_mine(root, true, dense)
		"warehouse":
			_stack(root, ["tower-square-base", "tower-square-mid-door", "tower-square-roof"], tier)
			add_piece(root, "wall-narrow-wood", Vector3(-1.25, 0, 1.25), 0, 0.9)
			add_piece(root, "wall-narrow-wood", Vector3(1.25, 0, 1.25), 0, 0.9)
			add_piece(root, "flag-wide", Vector3(0, 2.8 + 0.8 * float(tier), -0.2), 0, 0.9)
		"academy":
			_stack(root, ["tower-hexagon-base", "tower-hexagon-mid", "tower-hexagon-roof"], tier)
			add_piece(root, "tower-hexagon-top-wood", Vector3(0, 1.95, 0), 0, 1.08)
			add_piece(root, "flag-wide", Vector3(0, 2.6 + 0.9 * float(tier), 0), 0, 1.2)
			add_piece(root, "stairs-stone-square", Vector3(0, 0.02, 1.5), 0, 0.8)
		"hospital":
			_stack(root, ["tower-square-base", "tower-square-mid-windows", "tower-square-roof"], tier)
			add_piece(root, "flag-wide", Vector3(0.15, 2.7, 0.2), 0, 0.8)
			add_piece(root, "tower-square-mid-windows", Vector3(0, 0.02, 1.02), 180, 0.72)
			add_piece(root, "stairs-stone", Vector3(0, 0, 1.35), 0, 0.85)
		"workshop":
			add_piece(root, "tower-square-mid-door", Vector3(-0.7, 0, 0))
			var cat := instance_unit("catapult")
			if cat:
				cat.position = Vector3(1.1, 0, 0.4)
				cat.rotation_degrees.y = -25
				cat.scale = Vector3(0.85, 0.85, 0.85)
				root.add_child(cat)
			elif has_kenney("siege-catapult"):
				add_piece(root, "siege-catapult", Vector3(1.1, 0, 0.4), -25)
			if tier >= 2:
				var bal := instance_unit("ballista")
				if bal:
					bal.position = Vector3(1.3, 0, -0.9)
					bal.rotation_degrees.y = 40
					bal.scale = Vector3(0.8, 0.8, 0.8)
					root.add_child(bal)
				elif has_kenney("siege-ballista"):
					add_piece(root, "siege-ballista", Vector3(1.3, 0, -0.9), 40)
			if tier >= 3:
				var tre := instance_unit("trebuchet")
				if tre:
					tre.position = Vector3(-1.25, 0, -1.15)
					tre.rotation_degrees.y = -35
					tre.scale = Vector3(0.68, 0.68, 0.68)
					root.add_child(tre)
		"hero_hall":
			_stack(root, ["tower-square-base-color", "tower-square-mid-color", "tower-square-top-roof-high"], maxi(2, tier))
			add_piece(root, "tower-square-top-color", Vector3(0, 2.9, 0), 0, 0.9)
			add_piece(root, "flag-banner-long", Vector3(-0.8, 3.2, 0.2), 0, 1.3)
			add_piece(root, "flag-banner-long", Vector3(0.8, 3.2, 0.2), 180, 1.3)
			add_piece(root, "stairs-stone-square", Vector3(0, 0.02, 1.6), 0, 0.9)
		"training_grounds":
			add_piece(root, "wall-narrow", Vector3(-1.4, 0, 1.2), 0)
			add_piece(root, "wall-narrow", Vector3(1.4, 0, 1.2), 0)
			add_piece(root, "wall-narrow-gate", Vector3(0, 0, -1.3), 180)
			add_piece(root, "flag", Vector3(-1.4, 1.3, 1.2))
		"walls":
			add_piece(root, "wall", Vector3(0, 0, 0), 0, 1.6 + 0.15 * float(tier))
			if dense:
				add_piece(root, "wall-stud", Vector3(0.7, 0, 0), 0, 1.2)
		"watchtower":
			_stack(root, ["tower-hexagon-base", "tower-hexagon-mid", "tower-hexagon-top", "tower-hexagon-roof"], tier)
			add_piece(root, "tower-hexagon-roof-secondary", Vector3(0, 2.6, 0), 0, 0.86)
			add_piece(root, "flag", Vector3(0, 3.4, 0), 0, 1.2)
			add_piece(root, "stairs-stone", Vector3(0, 0, 1.25), 0, 0.85)
		"alliance":
			add_piece(root, "tower-square-arch", Vector3(0, 0, 0), 0, 1.3)
			add_piece(root, "flag-wide", Vector3(0, 2.2, 0))
		_:
			_stack(root, ["tower-square-base", "tower-square-mid", "tower-square-roof"], 1)
	var lv_scale := 1.0 + 0.05 * float(mini(level, 10))
	if id == "castle":
		lv_scale *= 1.35
	root.scale = Vector3(lv_scale, (1.0 + 0.06 * float(tier - 1)) * (1.25 if id == "castle" else 1.0), lv_scale)
	return root


static func _stack(root: Node3D, parts: Array, tier: int) -> void:
	if parts.is_empty():
		return
	# Always include the roof/top cap. The previous tier slicing omitted it
	# entirely at level 1, leaving most early buildings as unfinished flat towers.
	var y := 0.0
	add_piece(root, str(parts[0]), Vector3(0, y, 0))
	y += 1.05
	if parts.size() == 2:
		add_piece(root, str(parts[1]), Vector3(0, y, 0))
		return
	if parts.size() == 3:
		if tier >= 2:
			add_piece(root, str(parts[1]), Vector3(0, y, 0))
			y += 0.95
		add_piece(root, str(parts[2]), Vector3(0, y, 0))
		return
	# Four-piece towers gain an extra floor as their tier rises, but retain
	# the top cornice and roof at every level.
	if tier >= 2 and parts.size() >= 4:
		add_piece(root, str(parts[1]), Vector3(0, y, 0))
		y += 0.95
	add_piece(root, str(parts[parts.size() - 2]), Vector3(0, y, 0))
	y += 0.9
	add_piece(root, str(parts[parts.size() - 1]), Vector3(0, y, 0))


static func _castle(root: Node3D, tier: int, dense: bool) -> void:
	var h := 3 if dense else 2
	h = mini(h + (tier - 1), 4)
	var half := 3.5
	# Raised stone foundation makes the keep read as one designed structure.
	add_piece(root, "tower-square-base-border", Vector3(0, 0, 0), 0, 4.2)
	add_piece(root, "stairs-stone-square", Vector3(0, 0.02, half + 1.45), 0, 1.35)
	# curtain walls
	for i in 7:
		var t := -3.0 + float(i)
		if i == 3:
			add_piece(root, "wall-doorway", Vector3(0, 0, half), 0)
			add_piece(root, "gate", Vector3(0, 0.05, half + 0.12), 0, 1.6)
			add_piece(root, "door", Vector3(0, 0.02, half + 0.18), 0, 1.8)
			add_piece(root, "metal-gate", Vector3(0, 0.1, half + 0.05), 0, 1.3)
			add_piece(root, "stairs-stone", Vector3(0, 0, half + 0.85), 0)
		else:
			add_piece(root, "wall", Vector3(t, 0, half), 0)
		add_piece(root, "wall", Vector3(t, 0, -half), 180)
	for i in 7:
		var t := -3.0 + float(i)
		add_piece(root, "wall", Vector3(half, 0, t), 90)
		add_piece(root, "wall", Vector3(-half, 0, t), -90)
	var corners := [Vector3(half, 0, half), Vector3(-half, 0, half), Vector3(half, 0, -half), Vector3(-half, 0, -half)]
	for c in corners:
		_tower_at(root, c, h, true)
		add_piece(root, "flag-banner-long", c + Vector3(0, 1.05 * float(h) + 0.2, 0), 0, 1.1)
	# Inner keep: layered towers, a gatehouse, roof accents and visible windows.
	_tower_at(root, Vector3(-0.85, 0, -0.55), h + 1, false)
	_tower_at(root, Vector3(0.85, 0, -0.55), h, false)
	add_piece(root, "tower-square-arch", Vector3(0, 0, 0.9), 0, 1.15)
	add_piece(root, "tower-square-top-color", Vector3(0, 2.0 + 0.95 * float(h), -0.55), 0, 1.05)
	add_piece(root, "flag-wide", Vector3(0, 1.05 * float(h + 1) + 0.3, -0.4), 0, 1.4)
	# Recessed-looking windows and corner stonework break up broad flat wall faces.
	for side in [-1.0, 1.0]:
		for z in [-1.55, -0.25]:
			add_piece(root, "tower-square-mid-windows", Vector3(side * 2.45, 0.02, z), 90 if side > 0 else -90, 0.72)
		add_piece(root, "wall-pillar", Vector3(side * 2.75, 0, 1.55), 0, 0.9)
	if dense:
		add_piece(root, "wall-pillar", Vector3(1.6, 0, 1.6))
		add_piece(root, "wall-pillar", Vector3(-1.6, 0, 1.6))
		add_piece(root, "rocks-small", Vector3(2.2, 0, -2.4), 20)
		add_piece(root, "rocks-large", Vector3(-2.5, 0, -2.3), -12, 0.55)
		add_piece(root, "tree-small", Vector3(-2.6, 0, 2.2))
		var torch_a := MeshFactory.make_torch()
		torch_a.position = Vector3(-1.9, 0, 2.75)
		root.add_child(torch_a)
		var torch_b := MeshFactory.make_torch()
		torch_b.position = Vector3(1.9, 0, 2.75)
		root.add_child(torch_b)


static func _tower_at(root: Node3D, pos: Vector3, floors: int, hex: bool) -> void:
	var y := 0.0
	if hex:
		add_piece(root, "tower-hexagon-base", pos + Vector3(0, y, 0))
		y += 1.05
		for i in maxi(0, floors - 2):
			add_piece(root, "tower-hexagon-mid", pos + Vector3(0, y, 0))
			# Alternate trim bands to create a readable masonry rhythm.
			if i % 2 == 0:
				add_piece(root, "tower-hexagon-top-wood", pos + Vector3(0, y + 0.12, 0), 0, 0.92)
			y += 0.95
		add_piece(root, "tower-hexagon-top", pos + Vector3(0, y, 0))
		y += 0.85
		add_piece(root, "tower-hexagon-roof", pos + Vector3(0, y, 0))
		add_piece(root, "flag-pennant", pos + Vector3(0, y + 1.1, 0), 0, 0.9)
	else:
		add_piece(root, "tower-square-base", pos + Vector3(0, y, 0))
		y += 1.02
		for i in maxi(0, floors - 2):
			add_piece(root, "tower-square-mid-windows" if i == 0 else "tower-square-mid", pos + Vector3(0, y, 0))
			if i == 0:
				add_piece(root, "tower-square-base-border", pos + Vector3(0, y + 0.05, 0), 0, 0.88)
			y += 0.95
		add_piece(root, "tower-square-top-roof-high-windows", pos + Vector3(0, y, 0))


static func _barracks(root: Node3D, tier: int, dense: bool) -> void:
	add_piece(root, "tower-square-base", Vector3(-0.8, 0, 0))
	add_piece(root, "tower-square-mid-door", Vector3(-0.8, 1.02, 0))
	add_piece(root, "tower-square-roof", Vector3(-0.8, 1.95, 0))
	add_piece(root, "wall", Vector3(0.7, 0, 0.6), 0)
	add_piece(root, "wall", Vector3(0.7, 0, -0.6), 0)
	add_piece(root, "wall-pillar", Vector3(-1.9, 0, 0.0), 0, 0.85)
	add_piece(root, "flag-banner-short", Vector3(-0.8, 2.65, 0.1), 0, 0.9)
	add_piece(root, "stairs-stone", Vector3(-0.8, 0, 1.25), 0, 0.8)
	add_piece(root, "tower-square-mid-windows", Vector3(0.7, 0, 0.6), 90, 0.72)
	if tier >= 2:
		add_piece(root, "tower-square-base", Vector3(1.4, 0, -0.2))
		add_piece(root, "tower-square-mid", Vector3(1.4, 1.02, -0.2))
		add_piece(root, "tower-square-roof", Vector3(1.4, 1.95, -0.2), 0, 0.9)
	if dense:
		add_piece(root, "siege-ram", Vector3(1.6, 0, 1.1), -30, 0.8)
		add_piece(root, "siege-ballista", Vector3(0.5, 0, -1.25), 25, 0.62)
		add_piece(root, "flag-pennant", Vector3(1.35, 2.6, -0.2), 0, 0.8)


static func _farm(root: Node3D, tier: int, dense: bool) -> void:
	add_piece(root, "wall-narrow-wood", Vector3(-1.2, 0, 1.0), 0)
	add_piece(root, "wall-narrow-wood", Vector3(1.2, 0, 1.0), 0)
	add_piece(root, "wall-narrow-wood", Vector3(-1.2, 0, -1.0), 180)
	add_piece(root, "wall-narrow-wood", Vector3(1.2, 0, -1.0), 180)
	add_piece(root, "tree-small", Vector3(0.9, 0, 0.2))
	add_piece(root, "tree-log", Vector3(-0.85, 0.06, 0.85), 90, 0.7)
	if dense:
		add_piece(root, "tree-small", Vector3(-0.8, 0, -0.3), 40)
		add_piece(root, "tree-large", Vector3(1.45, 0, -0.9), -18, 0.72)
		add_piece(root, "rocks-small", Vector3(-1.45, 0, 0.1), 25, 0.55)
	if tier >= 2:
		add_piece(root, "tower-square-base", Vector3(0, 0, 0), 0, 0.85)
		add_piece(root, "flag-pennant", Vector3(0, 2.4, -0.2), 0, 0.8)


static func _lumber(root: Node3D, _tier: int, dense: bool) -> void:
	add_piece(root, "tree-large", Vector3(-0.7, 0, 0.2))
	add_piece(root, "tree-log", Vector3(0.8, 0, 0.4), 90)
	add_piece(root, "tree-log", Vector3(0.9, 0, -0.3), 70)
	add_piece(root, "wall-narrow-wood", Vector3(0, 0, -1.1), 0)
	add_piece(root, "tree-trunk", Vector3(-1.25, 0, -0.65), 90, 0.9)
	if dense:
		add_piece(root, "tree-trunk", Vector3(1.2, 0, 0.9))
		add_piece(root, "tree-large", Vector3(-1.45, 0, 0.9), 25, 0.65)
		add_piece(root, "rocks-small", Vector3(0.2, 0, -1.15), 0, 0.55)


static func _quarry(root: Node3D, dense: bool) -> void:
	add_piece(root, "rocks-large", Vector3(0, 0, 0))
	add_piece(root, "rocks-small", Vector3(0.9, 0, 0.6), 25)
	add_piece(root, "rocks-large", Vector3(-0.85, 0, 0.65), 18, 0.72)
	add_piece(root, "tree-log", Vector3(0.2, 0, 1.1), 70, 0.8)
	if dense:
		add_piece(root, "rocks-small", Vector3(-0.7, 0, -0.5), -15)
		add_piece(root, "wall-narrow-wood", Vector3(1.2, 0, -0.8), 90, 0.7)


static func _mine(root: Node3D, gold: bool, dense: bool) -> void:
	add_piece(root, "rocks-large", Vector3(0.4, 0, 0.2))
	add_piece(root, "tower-square-base" if not gold else "tower-square-base-color", Vector3(-0.7, 0, -0.3), 0, 0.9)
	add_piece(root, "wall-narrow-wood", Vector3(-0.75, 0, 1.1), 0, 0.85)
	add_piece(root, "wall-narrow-wood", Vector3(0.75, 0, 1.1), 0, 0.85)
	add_piece(root, "flag-pennant", Vector3(-0.7, 2.1, -0.3), 0, 0.7)
	if dense:
		add_piece(root, "rocks-small", Vector3(1.0, 0, -0.6))
		add_piece(root, "rocks-small", Vector3(-1.2, 0, 0.6), -20, 0.6)


static func _packed(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	if not FileAccess.file_exists(path):
		return null
	var res = load(path)
	if res is PackedScene:
		_cache[path] = res
		return res
	return null


static func idle_animation_name(ap: AnimationPlayer) -> String:
	if ap == null:
		return ""
	for clip in ap.get_animation_list():
		var normalized := str(clip).to_lower()
		if normalized == "idle" or normalized == "malek/idle" or normalized.ends_with("|idle_a") or normalized.ends_with("/idle_a") or normalized == "idle_a":
			return str(clip)
	return ""


static func find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		return ap
	return n.find_child("anim", true, false) as AnimationPlayer


static func find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	var found := n.find_children("*", "Skeleton3D", true, false)
	if found.size() > 0:
		return found[0] as Skeleton3D
	return null


static func _loop_clips(_n: Node) -> void:
	# Imported GLB clips are read-only. UnitActor / gallery replay idle when the player stops.
	pass
