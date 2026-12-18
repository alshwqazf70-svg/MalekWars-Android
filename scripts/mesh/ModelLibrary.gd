class_name ModelLibrary
extends RefCounted

const KENNEY := "res://assets/models/kenney/%s.glb"
const MALEK := "res://assets/models/malek/%s.glb"
const HORSE := "res://assets/models/external/horse_animations.glb"
const UNIT_FILE := {
	"swordsman": "swordsman",
	"spearman": "spearman",
	"shield": "shield",
	"archer": "archer",
	"crossbow": "crossbow",
	"mage": "mage",
	"bandit": "bandit",
	"worker": "worker",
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

const MICRO_DETAIL_SPOTS := [
	Vector3(1.60, 0, 0.10), Vector3(-1.60, 0, 0.10),
	Vector3(0.15, 0, 1.60), Vector3(0.15, 0, -1.60),
	Vector3(1.18, 0, 1.18), Vector3(-1.18, 0, 1.18),
	Vector3(1.18, 0, -1.18), Vector3(-1.18, 0, -1.18),
	Vector3(0.78, 0, 1.34), Vector3(-0.78, 0, 1.34),
]



# One palette for every building surface. New work draws from here instead of
# inventing a fifth shade of stone; legacy passes keep their inline colours so a
# palette change cannot silently restyle shipped silhouettes.
const PALETTE := {
	"stone": Color(0.66, 0.61, 0.52),
	"stone_pale": Color(0.78, 0.72, 0.62),
	"timber": Color(0.34, 0.22, 0.13),
	"roof": Color(0.55, 0.12, 0.10),
	"cloth": Color(0.10, 0.34, 0.32),
	"metal": Color(0.48, 0.52, 0.56),
	"gold": Color(0.82, 0.64, 0.18),
	"dirt": Color(0.40, 0.36, 0.30),
	"straw": Color(0.74, 0.66, 0.44),
	"terracotta": Color(0.62, 0.36, 0.24),
	"grass": Color(0.26, 0.44, 0.20),
	"ember": Color(1.0, 0.70, 0.34),
}

static var _cache: Dictionary = {}
# Tuned surface materials shared by every runtime instance of the same source
# glTF material, and the faction-dyed meshes reused by later spawns.
static var _surface_mat_cache: Dictionary = {}
static var _dyed_cache: Dictionary = {}
static var _grime_cache: Dictionary = {}
static var _prestige_cache: Dictionary = {}

# Battle-damage ramp. Four shared steps are enough to read "fresh / bloodied /
# battered" at battle distance and keep the material count flat.
const GRIME_TINTS := [
	Color(1.0, 1.0, 1.0, 1.0),
	Color(0.88, 0.85, 0.80, 1.0),
	Color(0.74, 0.68, 0.60, 1.0),
	Color(0.60, 0.52, 0.44, 1.0),
]


static func has_kenney(id: String) -> bool:
	return ResourceLoader.exists(KENNEY % id)


static func has_unit(visual: String) -> bool:
	var key := str(UNIT_FILE.get(visual, ""))
	return key != "" and ResourceLoader.exists(MALEK % key)


static func instance_kenney(id: String) -> Node3D:
	var path := KENNEY % id
	var packed := _packed(path)
	if packed == null:
		return null
	var n := packed.instantiate() as Node3D
	_polish_kenney_piece(n)
	return n


static func instance_unit(visual: String, preserve_dye_mask := false) -> Node3D:
	var key := str(UNIT_FILE.get(visual, ""))
	if key == "":
		return null
	# All troop, hero, monster and siege visuals resolve to the authored Malek
	# GLBs. Never silently replace a troop class with a generic third-party kit.
	var packed := _packed(MALEK % key)
	if packed == null:
		return null
	var n := packed.instantiate() as Node3D
	_tune_imported_materials(n)
	if not preserve_dye_mask:
		apply_neutral_vertex_alpha(n)
	_loop_clips(n)
	var ap := find_anim(n)
	if ap:
		var idle_clip := idle_animation_name(ap)
		if idle_clip != "":
			ap.play(idle_clip)
	return n


static func instance_horse() -> Node3D:
	var packed := _packed(HORSE)
	if packed == null:
		return null
	var horse := packed.instantiate() as Node3D
	if horse == null:
		return null
	horse.name = "horse_visual"
	_loop_clips(horse)
	var ap := find_anim(horse)
	if ap:
		var idle_clip := idle_animation_name(ap)
		if idle_clip == "":
			for clip in ["idle", "Idle", "Rest_Pose"]:
				if ap.has_animation(clip):
					idle_clip = clip
					break
		if idle_clip != "":
			ap.play(idle_clip)
	return horse


static func add_piece(parent: Node3D, id: String, pos: Vector3, rot_y := 0.0, scl := 1.0) -> Node3D:
	var n := instance_kenney(id)
	if n == null:
		return null
	n.position = pos
	n.rotation_degrees.y = rot_y
	if not is_equal_approx(scl, 1.0):
		n.scale = Vector3.ONE * scl
	if id.begins_with("flag") or id.begins_with("tree"):
		if id.begins_with("tree"):
			n.name = "tree"
		else:
			n.name = "flag"
		n.set_script(preload("res://scripts/mesh/WindSway.gd"))
	parent.add_child(n)
	return n


static func starter_keep() -> Node3D:
	# Original fortified hall: light plaster inside a timber frame and a raised
	# rear lookout establish the royal landmark from the first minute.
	var root := Node3D.new()
	root.name = "starter_keep"
	root.scale = Vector3(1.42, 1.35, 1.42)
	var foundation := MeshFactory.add_box(root, Vector3(0, 0.10, 0), Vector3(3.2, 0.20, 3.0), Color(0.55, 0.50, 0.42))
	foundation.name = "starter_keep_foundation"
	foundation.material_override = ArtMaterials.stone(Color(0.66, 0.59, 0.47), "med")
	# A hollow shell, not a solid block: the front is split around the door
	# and windows. Keep the named body node used by progression/scene checks.
	var body := Node3D.new()
	body.name = "starter_keep_body"
	root.add_child(body)
	var wall_material := MeshFactory.mat(Color(0.72, 0.63, 0.44), 0.0, 0.95)
	for side in [-1.0, 1.0]:
		var side_wall := MeshFactory.add_box(body, Vector3(side * 1.21, 0.75, 0), Vector3(0.18, 1.10, 2.4), Color(0.42, 0.28, 0.16))
		side_wall.name = "starter_keep_side_wall"
		side_wall.material_override = wall_material
	var rear_wall := MeshFactory.add_box(body, Vector3(0, 0.75, -1.11), Vector3(2.24, 1.10, 0.18), Color(0.42, 0.28, 0.16))
	rear_wall.name = "starter_keep_rear_wall"
	rear_wall.material_override = wall_material
	for interval in [Vector2(-1.12, -0.93), Vector2(-0.59, -0.28), Vector2(0.28, 0.59), Vector2(0.93, 1.12)]:
		var front_pier := MeshFactory.add_box(body, Vector3((interval.x + interval.y) * 0.5, 0.75, 1.11), Vector3(interval.y - interval.x, 1.10, 0.18), Color(0.42, 0.28, 0.16))
		front_pier.name = "starter_keep_front_pier"
		front_pier.material_override = wall_material
	for side in [-1.0, 1.0]:
		var below_window := MeshFactory.add_box(body, Vector3(side * 0.76, 0.425, 1.11), Vector3(0.34, 0.45, 0.18), Color(0.42, 0.28, 0.16))
		below_window.name = "starter_keep_window_sill_wall"
		below_window.material_override = wall_material
	var front_header := MeshFactory.add_box(body, Vector3(0, 1.185, 1.11), Vector3(2.24, 0.23, 0.18), Color(0.42, 0.28, 0.16))
	front_header.name = "starter_keep_front_header"
	front_header.material_override = wall_material
	var timber := ArtMaterials.wood(Color(0.28, 0.17, 0.09), "med")
	for x in [-1.22, 1.22]:
		for z in [-1.10, 1.10]:
			var post := MeshFactory.add_box(root, Vector3(x, 0.78, z), Vector3(0.16, 1.28, 0.16), Color(0.32, 0.20, 0.11))
			post.name = "starter_keep_timber_post"
			post.material_override = timber
	for y in [0.28, 1.25]:
		var beam := MeshFactory.add_box(root, Vector3(0, y, 1.215), Vector3(2.52, 0.12, 0.13), Color(0.34, 0.21, 0.11))
		beam.name = "starter_keep_front_beam"
		beam.material_override = timber
	var roof := MeshFactory.add_prism(root, Vector3(0, 1.50, 0), Vector3(3.15, 0.62, 2.92), Color(0.38, 0.20, 0.12))
	roof.name = "starter_keep_roof"
	roof.material_override = ArtMaterials.roof(Color(0.46, 0.23, 0.13), "med")
	for side in [-1.0, 1.0]:
		var window := MeshFactory.add_box(root, Vector3(side * 0.76, 0.86, 1.225), Vector3(0.34, 0.42, 0.055), Color(0.92, 0.62, 0.24))
		window.name = "starter_keep_warm_window"
		window.material_override = MeshFactory.mat(Color(0.95, 0.58, 0.20), 0.0, 0.32, Color(0.72, 0.28, 0.06))
		for edge in [-1.0, 1.0]:
			var jamb := MeshFactory.add_box(root, Vector3(side * 0.76 + edge * 0.22, 0.86, 1.265), Vector3(0.07, 0.54, 0.07), Color(0.30, 0.18, 0.09))
			jamb.material_override = timber
		var sill := MeshFactory.add_box(root, Vector3(side * 0.76, 0.61, 1.27), Vector3(0.52, 0.08, 0.10), Color(0.55, 0.36, 0.18))
		sill.material_override = timber
	var door := MeshFactory.add_box(root, Vector3(0, 0.55, 1.22), Vector3(0.55, 1.05, 0.08), Color(0.22, 0.14, 0.08))
	door.name = "starter_keep_door"
	door.material_override = ArtMaterials.wood(Color(0.28, 0.18, 0.10), "med")
	var lintel := MeshFactory.add_box(root, Vector3(0, 1.13, 1.30), Vector3(0.78, 0.12, 0.18), Color(0.34, 0.21, 0.11))
	lintel.material_override = timber
	var step := MeshFactory.add_box(root, Vector3(0, 0.08, 1.50), Vector3(0.90, 0.14, 0.35), Color(0.60, 0.55, 0.46))
	step.name = "starter_keep_step"
	step.material_override = ArtMaterials.stone(Color(0.70, 0.63, 0.50), "med")
	var roof_ridge := MeshFactory.add_box(root, Vector3(0, 1.83, 0), Vector3(0.14, 0.12, 2.62), Color(0.30, 0.18, 0.10))
	roof_ridge.name = "starter_keep_roof_ridge"
	roof_ridge.material_override = timber
	# Hand-cut roof edging and restrained tile courses give the small keep a
	# finished silhouette without turning the opening camp into a castle.
	for side in [-1.0, 1.0]:
		var eave := MeshFactory.add_box(root, Vector3(side * 1.43, 1.31, 0), Vector3(0.12, 0.13, 2.82), Color(0.30, 0.18, 0.10))
		eave.name = "starter_keep_roof_eave"
		eave.material_override = timber
		for course in range(2):
			var tile_line := MeshFactory.add_box(root, Vector3(side * (0.48 + float(course) * 0.43), 1.78 - float(course) * 0.16, 0), Vector3(0.055, 0.045, 2.68), Color(0.34, 0.18, 0.12))
			tile_line.name = "starter_keep_roof_tile_course"
			tile_line.material_override = ArtMaterials.roof(Color(0.38, 0.20, 0.13), "med")
	# Diagonal braces make the timber frame read as joined construction.
	for side in [-1.0, 1.0]:
		var brace := MeshFactory.add_box(root, Vector3(side * 0.91, 0.53, 1.235), Vector3(0.11, 0.72, 0.12), Color(0.28, 0.17, 0.09), Vector3(0, 0, side * -34.0))
		brace.name = "starter_keep_timber_brace"
		brace.material_override = timber
	# Individual corner stones break up the single-piece foundation silhouette.
	for x in [-1.42, 1.42]:
		for z in [-1.30, 1.30]:
			var corner_stone := MeshFactory.add_box(root, Vector3(x, 0.22, z), Vector3(0.34, 0.22, 0.30), Color(0.62, 0.55, 0.44))
			corner_stone.name = "starter_keep_corner_stone"
			corner_stone.material_override = ArtMaterials.stone(Color(0.64, 0.57, 0.46), "med")
	# A low rear chimney suggests a working hearth while staying below the roofline.
	var chimney := MeshFactory.add_box(root, Vector3(-0.88, 1.82, -0.58), Vector3(0.38, 0.78, 0.42), Color(0.42, 0.37, 0.31))
	chimney.name = "starter_keep_chimney"
	chimney.material_override = ArtMaterials.stone(Color(0.48, 0.42, 0.34), "med")
	var chimney_cap := MeshFactory.add_box(root, Vector3(-0.88, 2.23, -0.58), Vector3(0.52, 0.12, 0.54), Color(0.34, 0.30, 0.25))
	chimney_cap.name = "starter_keep_chimney_cap"
	chimney_cap.material_override = ArtMaterials.stone(Color(0.40, 0.35, 0.29), "med")
	var lookout := Node3D.new()
	lookout.name = "starter_keep_lookout"
	root.add_child(lookout)
	var stone := ArtMaterials.stone(Color(0.86, 0.79, 0.63), "med")
	var shaft := MeshFactory.add_box(lookout, Vector3(0.55, 1.45, -0.58), Vector3(1.18, 2.9, 1.18), Color(0.72, 0.66, 0.52))
	shaft.material_override = stone
	var crown := MeshFactory.add_box(lookout, Vector3(0.55, 2.94, -0.58), Vector3(1.40, 0.20, 1.40), Color(0.76, 0.70, 0.56))
	crown.material_override = stone
	for side in [-1.0, 1.0]:
		for edge in [-1.0, 1.0]:
			var merlon := MeshFactory.add_box(lookout, Vector3(0.55 + side * 0.55, 3.20, -0.58 + edge * 0.55), Vector3(0.30, 0.38, 0.30), Color(0.76, 0.70, 0.56))
			merlon.material_override = stone
	var slit := MeshFactory.add_box(lookout, Vector3(0.55, 2.45, 0.02), Vector3(0.13, 0.40, 0.03), Color(0.13, 0.18, 0.17))
	slit.material_override = MeshFactory.mat(Color(0.13, 0.18, 0.17), 0.0, 1.0)
	var pennant := MeshFactory.make_flag(Color(0.12, 0.47, 0.43))
	pennant.position = Vector3(0.55, 3.06, -0.58)
	pennant.scale = Vector3.ONE * 0.55
	lookout.add_child(pennant)
	return root


static func building_scale(id: String, level: int) -> float:
	# One authoritative horizontal growth curve, shared by the model, the props
	# that orbit it (torch, scaffold, builders) and the worker-navigation
	# obstacle radius. Keeping these in lockstep is what stops level 10
	# buildings from swallowing their own nameplate or the workers' path.
	var lv := float(mini(level, 10))
	var lv_scale := minf(1.0 + 0.05 * lv, 1.25)
	if id == "castle":
		lv_scale = minf(1.0 + 0.04 * lv, 1.28)
	elif id in ["farm", "lumber", "warehouse", "workshop"]:
		lv_scale = minf(lv_scale * 1.06, 1.30)
	elif id == "barracks":
		lv_scale = minf(1.06 + 0.025 * lv, 1.28)
	return lv_scale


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
	# Other buildings retain their original tier thresholds and geometry.
	if id in ["castle", "barracks"]:
		tier = 1
		if level >= 3:
			tier = 2
		if level >= 5:
			tier = 3
		if level >= 8:
			tier = 4
		if level >= 10:
			tier = 5
	var dense := quality != "low"
	match id:
		"castle":
			_castle(root, tier, dense, quality, level)
		"barracks":
			_barracks(root, tier, dense, level, quality)
		"farm":
			_farm(root, tier, dense)
			if level >= 3:
				var shed := MeshFactory.add_box(root, Vector3(1.28, 0.70, -0.72), Vector3(0.72, 1.40, 1.20), Color(0.61, 0.45, 0.28))
				shed.name = "farm_seed_store"
				shed.material_override = ArtMaterials.wood(Color(0.72, 0.58, 0.39), quality)
				var shed_roof := MeshFactory.add_prism(root, Vector3(1.28, 1.63, -0.72), Vector3(0.92, 0.46, 1.42), Color(0.48, 0.28, 0.16))
				shed_roof.material_override = ArtMaterials.roof(Color(0.66, 0.40, 0.23), quality)
			# The controller renders the saved crop phase; no permanent ripe plants.
		"lumber":
			_lumber(root, tier, dense)
		"quarry":
			_quarry(root, dense)
		"iron_mine":
			_mine(root, false, dense)
		"gold_mine":
			_mine(root, true, dense)
		"warehouse":
			_granary(root, level, quality)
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
	if id not in ["walls", "training_grounds", "castle"]:
		# 3.0 m instead of 3.6 m: at the level-10 cap (1.30x) the plate is
		# 3.9 m wide, which still fits a 4.4 m minimum slot spacing.
		var pad := MeshFactory.add_box(root, Vector3(0, 0.015, 0), Vector3(3.0, 0.05, 3.0), Color(0.40, 0.36, 0.30))
		pad.material_override = ArtMaterials.stone(Color(0.82, 0.76, 0.64), quality)
		var pole := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
		pole.position = Vector3(1.55, 0, -1.35)
		pole.scale = Vector3(0.72, 0.72, 0.72)
		root.add_child(pole)
	_add_building_identity_details(root, id, tier, quality)
	_add_settlement_signature(root, id, tier, level, quality)
	_add_kingdom_building_art(root, id, tier, quality)
	_add_architectural_finish(root, id, tier, quality)
	_tier_dress(root, id, tier, dense)
	_add_resource_upgrade_silhouette(root, id, tier, quality)
	_add_advanced_architectural_details(root, id, tier, level, quality)
	_add_tier_architecture(root, id, tier, level, quality)
	_add_level_micro_detail(root, id, level, quality)
	BuildingProgression.add_architecture(root, id, level, quality)
	_texturize_building(root, quality)
	_add_facade_joinery_and_roof_finish(root, id, tier, level, quality)
	_add_wall_junction_ao(root, id, tier, quality)
	var lv_scale := building_scale(id, level)
	# Height now grows on every level instead of only on tier breaks, so a level 6
	# and a level 10 building no longer share a silhouette (B6). At the cap the
	# vertical factor (1.30-1.48) sits in the same range as the horizontal one
	# (1.25-1.30) instead of trailing it by 40 percent.
	var height_scale := (1.0 + 0.024 * float(mini(level, 10))) * (1.0 + 0.045 * float(tier - 1))
	if id == "castle":
		height_scale *= 1.06
	root.scale = Vector3(lv_scale, height_scale, lv_scale)
	return root


static func _add_level_micro_detail(root: Node3D, id: String, level: int, quality: String) -> void:
	# One small prop per level, so progress reads from close up instead of only at
	# the three tier breaks (B5). Purely visual: no gameplay value is touched.
	if quality == "low" or level < 2:
		return
	if id == "castle":
		# The keep is already the densest model in the game and its courtyard
		# layout changes at every tier; loose props there would land inside a wing.
		return
	var spots := _micro_spot_candidates(root)
	var kinds := ["crate", "barrel", "lantern", "banner", "planter", "bush", "crest", "pottery", "finial"]
	for i in range(mini(level - 1, kinds.size())):
		var spot := _free_micro_spot(root, spots)
		if spot == Vector3.INF:
			return
		var prop := _micro_prop(str(kinds[i]), quality)
		prop.position = spot
		prop.name = "micro_detail_%s" % str(kinds[i])
		root.add_child(prop)


static func _micro_spot_candidates(root: Node3D) -> Array:
	# Props sit just outside the model's *measured* ground footprint, so a crate
	# cannot end up inside the wall panel of a wide building like the wall segment
	# or the alliance arch. The fixed ring is only a fallback for models whose
	# meshes report no bounds.
	var radius := _building_footprint(root)
	if radius <= 0.0:
		return MICRO_DETAIL_SPOTS.duplicate()
	var spots: Array = []
	for i in 8:
		var angle := TAU * float(i) / 8.0 + PI / 8.0
		var ring := clampf(radius + 0.40, 1.25, 1.90)
		spots.append(Vector3(cos(angle) * ring, 0.0, sin(angle) * ring))
	return spots


static func navigation_rects(root: Node3D) -> Array:
	# Capture solid ground-level pieces before render batching joins roofs,
	# paving and walls. A single visual AABB would fill usable courtyards and
	# turn the level-10 barracks' parade pavement into a navigation wall.
	var result: Array = []
	for entry in root.find_children("*", "MeshInstance3D", true, false):
		var mi := entry as MeshInstance3D
		if mi.mesh == null:
			continue
		var bounds := _mesh_local_bounds(mi.mesh)
		var transform := root.transform * StaticBatcher.relative_transform(mi, root)
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for corner in 8:
			var p := transform * (bounds.position + bounds.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1))
			lo = lo.min(p)
			hi = hi.max(p)
		if not lo.is_finite() or not hi.is_finite() or lo.y > 1.65 or hi.y < 0.20 or hi.y - lo.y < 0.16:
			continue
		result.append(Rect2(Vector2(lo.x, lo.z), Vector2(hi.x - lo.x, hi.z - lo.z)))
	return result


static func _building_footprint(root: Node3D) -> float:
	# Half-width of geometry that touches the ground, capped to the plot. Models
	# are measured before entering the SceneTree, so PrimitiveMesh RIDs may not
	# exist yet in Godot's headless dummy renderer. Read their authored dimensions
	# directly instead of asking RenderingServer for surface bounds.
	var radius := 0.0
	for entry in root.find_children("*", "MeshInstance3D", true, false):
		var mi := entry as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var aabb := _mesh_local_bounds(mi.mesh)
		if aabb.size == Vector3.ZERO:
			continue
		var xf := mi.transform
		var ancestor := mi.get_parent()
		while ancestor != null and ancestor != root:
			xf = ancestor.transform * xf
			ancestor = ancestor.get_parent()
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for corner in 8:
			var local_point := aabb.position + Vector3(
					aabb.size.x * float(corner & 1),
					aabb.size.y * float((corner >> 1) & 1),
					aabb.size.z * float((corner >> 2) & 1))
			var point := xf * local_point
			lo = lo.min(point)
			hi = hi.max(point)
		var size := hi - lo
		if lo.y > 1.5:
			continue
		# Flat ground plates - the 3 m pad, courtyard slabs, crop patches - are
		# not part of the building footprint.
		if size.y < 0.10 and maxf(size.x, size.z) > 2.0:
			continue
		var centre := (lo + hi) * 0.5
		var extent := maxf(size.x, size.z) * 0.5
		radius = maxf(radius, Vector2(centre.x, centre.z).length() + extent)
	return minf(radius, 2.35)


static func _mesh_local_bounds(mesh: Mesh) -> AABB:
	# Explicit bounds for the procedural primitive types used by MeshFactory.
	# Imported ArrayMesh resources retain their authored AABB fallback.
	if mesh is BoxMesh:
		var size: Vector3 = (mesh as BoxMesh).size
		return AABB(-size * 0.5, size)
	if mesh is SphereMesh:
		var sphere := mesh as SphereMesh
		return AABB(Vector3(-sphere.radius, -sphere.height * 0.5, -sphere.radius),
				Vector3(sphere.radius * 2.0, sphere.height, sphere.radius * 2.0))
	if mesh is CapsuleMesh:
		var capsule := mesh as CapsuleMesh
		var diameter := capsule.radius * 2.0
		return AABB(Vector3(-capsule.radius, -capsule.height * 0.5, -capsule.radius),
				Vector3(diameter, capsule.height, diameter))
	if mesh is CylinderMesh:
		var cylinder := mesh as CylinderMesh
		var radius := maxf(cylinder.top_radius, cylinder.bottom_radius)
		return AABB(Vector3(-radius, -cylinder.height * 0.5, -radius),
				Vector3(radius * 2.0, cylinder.height, radius * 2.0))
	if mesh is PrismMesh:
		var prism_size: Vector3 = (mesh as PrismMesh).size
		return AABB(-prism_size * 0.5, prism_size)
	if mesh is PlaneMesh:
		var plane_size: Vector2 = (mesh as PlaneMesh).size
		return AABB(Vector3(-plane_size.x * 0.5, 0.0, -plane_size.y * 0.5),
				Vector3(plane_size.x, 0.0, plane_size.y))
	if mesh is QuadMesh:
		var quad_size: Vector2 = (mesh as QuadMesh).size
		return AABB(Vector3(-quad_size.x * 0.5, -quad_size.y * 0.5, 0.0),
				Vector3(quad_size.x, quad_size.y, 0.0))
	if mesh is TorusMesh:
		var torus := mesh as TorusMesh
		var tube := maxf(0.0, torus.outer_radius - torus.inner_radius)
		return AABB(Vector3(-torus.outer_radius, -tube, -torus.outer_radius),
				Vector3(torus.outer_radius * 2.0, tube * 2.0, torus.outer_radius * 2.0))
	# Imported ArrayMesh resources may not have a renderer RID until they are
	# attached to a live scene. The headless dummy backend has no surface store,
	# so asking it for an AABB floods CI with mesh_get_surface_count(null) errors.
	# A conservative unit bound is sufficient for headless placement contracts;
	# real Android/desktop renderers still use the authored mesh bounds.
	if DisplayServer.get_name() == "headless" or RenderingServer.get_video_adapter_name().to_lower().contains("dummy"):
		return AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	return mesh.get_aabb()


static func _free_micro_spot(root: Node3D, spots: Array) -> Vector3:
	# Props never overlap each other or an existing ground prop: walk a ring of
	# candidates and take the first one that is still empty.
	for spot in spots:
		var clear := true
		for child in root.get_children():
			if not child is Node3D:
				continue
			var other := child as Node3D
			if other.position.y > 1.2:
				continue
			if Vector2(other.position.x - spot.x, other.position.z - spot.z).length() < 0.52:
				clear = false
				break
		if clear:
			return spot
	return Vector3.INF


static func _micro_prop(kind: String, quality: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"crate":
			var crate := MeshFactory.make_crate()
			crate.scale = Vector3(0.52, 0.52, 0.52)
			root.add_child(crate)
		"barrel":
			var barrel := MeshFactory.make_barrel()
			barrel.scale = Vector3(0.58, 0.58, 0.58)
			root.add_child(barrel)
		"lantern":
			var post := MeshFactory.add_box(root, Vector3(0, 0.54, 0), Vector3(0.07, 1.08, 0.07), Color(0.28, 0.20, 0.12))
			post.material_override = _palette_material("timber", quality)
			var arm := MeshFactory.add_box(root, Vector3(0.10, 1.04, 0), Vector3(0.26, 0.05, 0.05), Color(0.28, 0.20, 0.12))
			arm.material_override = post.material_override
			var glass := MeshFactory.add_sphere(root, Vector3(0.20, 0.94, 0), 0.10, Color(1.0, 0.84, 0.52))
			glass.material_override = MeshFactory.mat(Color(1.0, 0.86, 0.58), 0.0, 0.30, Color(1.0, 0.72, 0.36))
			var cap := MeshFactory.add_cone(root, Vector3(0.20, 1.07, 0), 0.12, 0.09, Color(0.32, 0.28, 0.22))
			cap.material_override = _palette_material("metal", quality)
		"banner":
			var flag := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
			flag.scale = Vector3(0.62, 0.62, 0.62)
			root.add_child(flag)
		"planter":
			var pot := MeshFactory.add_cyl(root, Vector3(0, 0.20, 0), 0.23, 0.40, Color(0.60, 0.34, 0.22))
			pot.material_override = _palette_material("terracotta", quality)
			var leaves := MeshFactory.add_sphere(root, Vector3(0, 0.50, 0), 0.23, Color(0.24, 0.42, 0.18))
			leaves.material_override = _palette_material("grass", quality)
		"bush":
			var hedge := MeshFactory.make_hedge()
			hedge.scale = Vector3(0.60, 0.60, 0.60)
			root.add_child(hedge)
		"crest":
			var plinth := MeshFactory.add_box(root, Vector3(0, 0.21, 0), Vector3(0.46, 0.42, 0.24), Color(0.60, 0.57, 0.50))
			plinth.material_override = _palette_material("stone_pale", quality)
			var shield := MeshFactory.add_prism(root, Vector3(0, 0.52, 0), Vector3(0.34, 0.40, 0.10), Color(0.52, 0.16, 0.14), Vector3(0, 0, 90))
			shield.material_override = _palette_material("roof", quality)
			var trim := MeshFactory.add_box(root, Vector3(0, 0.72, 0), Vector3(0.30, 0.05, 0.12), Color(0.82, 0.64, 0.18), Vector3.ZERO, 0.7)
			trim.material_override = _palette_material("gold", quality)
		"pottery":
			var clay := _palette_material("terracotta", quality)
			for i in range(3):
				var jar := MeshFactory.add_sphere(root, Vector3(-0.20 + 0.20 * float(i), 0.15 + 0.04 * float(i % 2), 0.04 * float(i)), 0.13 + 0.02 * float(i), Color(0.64, 0.38, 0.24))
				jar.name = "micro_jar_%d" % i
				jar.material_override = clay
		"finial":
			var pole := MeshFactory.add_cyl(root, Vector3(0, 0.30, 0), 0.05, 0.60, Color(0.40, 0.32, 0.18))
			pole.material_override = _palette_material("timber", quality)
			var orb := MeshFactory.add_sphere(root, Vector3(0, 0.66, 0), 0.13, Color(0.92, 0.76, 0.30), 0.7)
			orb.material_override = _palette_material("gold", quality)
			var tip := MeshFactory.add_cone(root, Vector3(0, 0.85, 0), 0.07, 0.16, Color(0.92, 0.76, 0.30))
			tip.material_override = orb.material_override
	return root


static func _add_tier_architecture(root: Node3D, id: String, tier: int, level: int, quality: String) -> void:
	# Walls, training grounds, the alliance hall, the watchtower, the quarry and the
	# mines used to change only cosmetically between tiers (B8/B9). Each of them now
	# gains real mass: a foundation that grows out of the ground and one structural
	# addition per tier.
	if quality == "low" or tier < 2:
		return
	var stone := _palette_material("stone", quality)
	var timber := _palette_material("timber", quality)
	var iron := _palette_material("metal", quality)
	var cloth := _palette_material("cloth", quality)
	match id:
		"quarry":
			_add_quarry_foundation(root, tier, stone, timber, iron)
		"iron_mine", "gold_mine":
			_add_mine_foundation(root, id, tier, stone, timber, iron)
		"walls":
			for side in [-1.0, 1.0]:
				var footing := MeshFactory.add_box(root, Vector3(side * 1.30, 0.10, 0.58), Vector3(1.05, 0.20, 0.46), Color(0.58, 0.55, 0.48))
				footing.name = "walls_foundation_footing"
				footing.material_override = stone
				var buttress := MeshFactory.add_box(root, Vector3(side * 1.52, 0.56, -0.52), Vector3(0.24, 1.12, 0.58), Color(0.62, 0.58, 0.50), Vector3(0, 0.0, side * 4.0))
				buttress.name = "walls_buttress"
				buttress.material_override = stone
			if tier >= 3:
				for side in [-1.0, 1.0]:
					var banner := MeshFactory.add_box(root, Vector3(side * 1.60, 1.02, 0.0), Vector3(0.06, 1.45, 0.34), Color(0.10, 0.34, 0.32))
					banner.name = "walls_hanging_banner"
					banner.material_override = cloth
			if level >= 10:
				for side in [-1.0, 1.0]:
					var crown := MeshFactory.add_sphere(root, Vector3(side * 1.52, 1.14, -0.52), 0.09, Color(0.90, 0.74, 0.28), 0.7)
					crown.name = "walls_gilded_cap"
					crown.material_override = _palette_material("gold", quality)
		"training_grounds":
			if tier >= 2:
				var pell_post := MeshFactory.add_cyl(root, Vector3(-1.45, 0.62, 0.55), 0.08, 1.24, Color(0.38, 0.26, 0.15))
				pell_post.name = "training_pell_post"
				pell_post.material_override = timber
				var pell_arms := MeshFactory.add_box(root, Vector3(-1.45, 1.02, 0.55), Vector3(0.86, 0.08, 0.08), Color(0.38, 0.26, 0.15))
				pell_arms.name = "training_pell_arms"
				pell_arms.material_override = timber
				var pell_head := MeshFactory.add_sphere(root, Vector3(-1.45, 1.26, 0.55), 0.15, Color(0.72, 0.62, 0.38))
				pell_head.name = "training_pell_head"
				pell_head.material_override = _palette_material("straw", quality)
			if tier >= 3:
				# Targets stand in the open middle of the yard: the gate occupies
				# z = -1.3 and the side walls sit at z = +1.2.
				for i in range(3):
					var target := MeshFactory.add_cyl(root, Vector3(-0.62 + 0.62 * float(i), 0.62, -0.55), 0.27, 0.10, Color(0.74, 0.66, 0.44), Vector3(90, 0, 0))
					target.name = "training_archery_target"
					target.material_override = _palette_material("straw", quality)
					var bull := MeshFactory.add_sphere(root, Vector3(-0.62 + 0.62 * float(i), 0.62, -0.50), 0.09, Color(0.62, 0.16, 0.13))
					bull.name = "training_target_bullseye"
					bull.material_override = cloth
				var rack := MeshFactory.add_box(root, Vector3(1.42, 0.72, 0.55), Vector3(0.70, 0.10, 0.16), Color(0.34, 0.22, 0.13))
				rack.name = "training_weapon_rack"
				rack.material_override = timber
				for side in [-1.0, 1.0]:
					var rack_leg := MeshFactory.add_box(root, Vector3(1.42 + side * 0.32, 0.36, 0.55), Vector3(0.08, 0.72, 0.08), Color(0.34, 0.22, 0.13))
					rack_leg.name = "training_rack_leg"
					rack_leg.material_override = timber
		"alliance":
			var plinth := MeshFactory.add_cyl(root, Vector3(0, 0.07, 0), 1.28, 0.14, Color(0.62, 0.58, 0.50))
			plinth.name = "alliance_stone_plinth"
			plinth.material_override = stone
			for side in [-1.0, 1.0]:
				var urn := MeshFactory.add_cyl(root, Vector3(side * 1.28, 0.26, 1.10), 0.20, 0.46, Color(0.68, 0.62, 0.52))
				urn.name = "alliance_urn"
				urn.material_override = stone
				var urn_lip := MeshFactory.add_cyl(root, Vector3(side * 1.28, 0.50, 1.10), 0.24, 0.07, Color(0.72, 0.66, 0.56))
				urn_lip.name = "alliance_urn_lip"
				urn_lip.material_override = stone
			if tier >= 3:
				for side in [-1.0, 1.0]:
					var bowl := MeshFactory.add_cyl(root, Vector3(side * 1.34, 0.72, -1.05), 0.22, 0.16, Color(0.36, 0.33, 0.28))
					bowl.name = "alliance_brazier_bowl"
					bowl.material_override = iron
					var fire := MeshFactory.add_sphere(root, Vector3(side * 1.34, 0.86, -1.05), 0.15, Color(1.0, 0.66, 0.30))
					fire.name = "alliance_brazier_fire"
					fire.material_override = MeshFactory.mat(Color(1.0, 0.70, 0.34), 0.0, 0.32, Color(1.0, 0.54, 0.20))
					var stem := MeshFactory.add_cyl(root, Vector3(side * 1.34, 0.36, -1.05), 0.07, 0.72, Color(0.36, 0.33, 0.28))
					stem.name = "alliance_brazier_stem"
					stem.material_override = iron
		"watchtower":
			var skirt := MeshFactory.add_cyl(root, Vector3(0, 0.18, 0), 1.06, 0.36, Color(0.62, 0.58, 0.50))
			skirt.name = "watchtower_stone_skirt"
			skirt.material_override = stone
			var ladder := MeshFactory.make_ladder_watchtower()
			ladder.position = Vector3(0.95, 0, 1.05)
			ladder.rotation_degrees.y = -32.0
			ladder.name = "watchtower_ladder"
			root.add_child(ladder)
			if tier >= 3:
				for i in range(4):
					var angle := 45.0 + 90.0 * float(i)
					var bracket := MeshFactory.add_box(root, Vector3(cos(deg_to_rad(angle)) * 0.86, 1.55, sin(deg_to_rad(angle)) * 0.86), Vector3(0.46, 0.10, 0.12), Color(0.42, 0.30, 0.18), Vector3(0, -angle, 0))
					bracket.name = "watchtower_balcony_bracket"
					bracket.material_override = timber
				var lantern := MeshFactory.add_sphere(root, Vector3(-0.98, 1.78, 0.42), 0.12, Color(1.0, 0.84, 0.52))
				lantern.name = "watchtower_lantern"
				lantern.material_override = MeshFactory.mat(Color(1.0, 0.86, 0.58), 0.0, 0.30, Color(1.0, 0.72, 0.36))


static func _add_quarry_foundation(root: Node3D, tier: int, stone: Material, timber: Material, iron: Material) -> void:
	# The quarry pit was the same at level 1 and level 10 (B8): it now gets a kerb
	# at tier 2 and a retaining wall plus a winch at tier 3.
	for side in [-1.0, 1.0]:
		var kerb := MeshFactory.add_box(root, Vector3(side * 1.40, 0.14, 0.15), Vector3(0.20, 0.28, 2.45), Color(0.60, 0.57, 0.50))
		kerb.name = "quarry_kerb"
		kerb.material_override = stone
	var gravel := MeshFactory.add_sphere(root, Vector3(-1.05, 0.16, 1.28), 0.30, Color(0.56, 0.54, 0.50))
	gravel.name = "quarry_gravel_pile"
	gravel.material_override = stone
	if tier >= 3:
		for side in [-1.0, 1.0]:
			var wall := MeshFactory.add_box(root, Vector3(side * 1.42, 0.44, 1.35), Vector3(0.26, 0.88, 1.55), Color(0.58, 0.55, 0.48))
			wall.name = "quarry_retaining_wall"
			wall.material_override = stone
		var drum := MeshFactory.add_cyl(root, Vector3(1.05, 0.52, 1.30), 0.16, 0.72, Color(0.38, 0.26, 0.15), Vector3(90, 0, 0))
		drum.name = "quarry_winch_drum"
		drum.material_override = timber
		var cable := MeshFactory.add_cyl(root, Vector3(0.70, 0.52, 1.30), 0.03, 1.20, Color(0.34, 0.32, 0.30), Vector3(0, 0, 90))
		cable.name = "quarry_winch_cable"
		cable.material_override = iron


static func _add_mine_foundation(root: Node3D, id: String, tier: int, stone: Material, timber: Material, iron: Material) -> void:
	var ore_color := Color(0.48, 0.56, 0.64) if id == "iron_mine" else Color(0.92, 0.68, 0.22)
	var sill := MeshFactory.add_box(root, Vector3(0, 0.09, 1.32), Vector3(2.55, 0.18, 0.42), Color(0.36, 0.24, 0.14))
	sill.name = "mine_portal_sill"
	sill.material_override = timber
	var cart := MeshFactory.add_box(root, Vector3(1.30, 0.34, 1.28), Vector3(0.62, 0.34, 0.44), Color(0.42, 0.30, 0.18))
	cart.name = "mine_ore_cart"
	cart.material_override = timber
	for i in range(2):
		var chunk := MeshFactory.add_sphere(root, Vector3(1.18 + 0.24 * float(i), 0.50, 1.24 + 0.10 * float(i)), 0.11, ore_color, 0.34)
		chunk.name = "mine_cart_ore"
	if tier >= 3:
		for side in [-1.0, 1.0]:
			var plinth := MeshFactory.add_box(root, Vector3(side * 1.18, 0.11, 1.32), Vector3(0.34, 0.22, 0.40), Color(0.60, 0.57, 0.50))
			plinth.name = "mine_portal_plinth"
			plinth.material_override = stone
			var post := MeshFactory.add_box(root, Vector3(side * 1.18, 0.85, 1.32), Vector3(0.18, 1.70, 0.26), Color(0.32, 0.21, 0.12))
			post.name = "mine_portal_post"
			post.material_override = timber
		var lintel := MeshFactory.add_prism(root, Vector3(0, 1.78, 1.32), Vector3(2.62, 0.34, 0.34), Color(0.34, 0.22, 0.12))
		lintel.name = "mine_portal_lintel"
		lintel.material_override = timber
		for side in [-1.0, 1.0]:
			var rail := MeshFactory.add_box(root, Vector3(0, 0.10, 1.62 + 0.14 * side), Vector3(2.85, 0.06, 0.07), Color(0.44, 0.42, 0.40))
			rail.name = "mine_cart_rail"
			rail.material_override = iron
		var winch := MeshFactory.add_cyl(root, Vector3(-1.05, 0.42, 1.28), 0.15, 0.62, Color(0.34, 0.22, 0.13), Vector3(0, 0, 90))
		winch.name = "mine_winch"
		winch.material_override = timber


static func _palette_color(kind: String) -> Color:
	return PALETTE.get(kind, Color(0.66, 0.61, 0.52))


static func _palette_material(kind: String, quality: String) -> StandardMaterial3D:
	# Every building surface goes through ArtMaterials, so props share the texture
	# sets, roughness profiles and quality tiers of the structures they sit on.
	var tint := _palette_color(kind)
	var mat: StandardMaterial3D
	match kind:
		"timber":
			mat = ArtMaterials.wood(tint, quality)
		"roof":
			mat = ArtMaterials.roof(tint, quality)
		"cloth":
			mat = ArtMaterials.cloth(tint, quality)
		"metal", "gold":
			mat = ArtMaterials.metal(tint, quality)
		"grass":
			mat = ArtMaterials.grass(tint, quality)
		"dirt":
			mat = ArtMaterials.dirt(tint, quality)
		_:
			mat = ArtMaterials.stone(tint, quality)
	return mat


static func _add_wall_junction_ao(root: Node3D, id: String, tier: int, quality: String) -> void:
	# Where a wall meets the ground the corner reads as a hard seam without a
	# contact shadow. Four translucent strips plus four darker corner squares give
	# the base of the building an ambient-occlusion junction without an SSAO pass
	# (Compatibility has no screen-space AO here).
	if quality == "low" or tier < 1:
		return
	if id in ["castle", "walls", "training_grounds", "alliance"]:
		return
	var half := clampf(_building_footprint(root) + 0.05, 0.75, 1.62)
	var mat := _ao_material(quality)
	var strip := Color(0.06, 0.05, 0.04)
	var patch := Vector3(0.44, 0.014, 0.44)
	for side in [-1.0, 1.0]:
		var front := MeshFactory.add_box(
			root, Vector3(0, 0.045, side * half), Vector3(half * 2.0, 0.012, 0.30), strip
		)
		front.name = "building_wall_junction_ao"
		front.material_override = mat
		front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var flank := MeshFactory.add_box(
			root, Vector3(side * half, 0.045, 0), Vector3(0.30, 0.012, half * 2.0), strip
		)
		flank.name = "building_wall_junction_ao"
		flank.material_override = mat
		flank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for z_side in [-1.0, 1.0]:
			var corner := MeshFactory.add_box(
				root, Vector3(side * half, 0.046, z_side * half), patch, Color(0.05, 0.04, 0.03)
			)
			corner.name = "building_wall_junction_ao"
			corner.material_override = mat
			corner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ao_material(quality: String) -> StandardMaterial3D:
	var key := "ao_%s" % quality
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.05, 0.04, 0.30)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_receive_shadows = true
	_cache[key] = mat
	return mat


static func _tier_dress(root: Node3D, id: String, tier: int, dense: bool) -> void:
	# Silhouette extras that are not "one more identical floor".
	if id == "farm":
		if tier >= 3:
			var crate := MeshFactory.make_crate()
			crate.position = Vector3(1.35, 0, 1.15)
			root.add_child(crate)
	elif id == "lumber":
		if tier >= 2:
			add_piece(root, "tree-log", Vector3(-0.2, 0, 1.15), 15, 0.85)
		if tier >= 3:
			add_piece(root, "tree-trunk", Vector3(1.15, 0, -0.85), 40, 0.9)
			var pile := MeshFactory.make_crate()
			pile.position = Vector3(0.15, 0, 0.95)
			root.add_child(pile)
	elif id == "warehouse":
		if tier >= 2:
			var b1 := MeshFactory.make_barrel()
			b1.position = Vector3(-1.35, 0, 1.15)
			root.add_child(b1)
			var b2 := MeshFactory.make_barrel()
			b2.position = Vector3(-1.05, 0, 1.45)
			root.add_child(b2)
		if tier >= 3:
			var cart := MeshFactory.make_cart()
			cart.position = Vector3(1.45, 0, 1.25)
			cart.scale = Vector3(0.72, 0.72, 0.72)
			root.add_child(cart)
	elif id == "barracks":
		if tier >= 3:
			add_piece(root, "wall-narrow", Vector3(-1.6, 0, -1.15), 90)
			add_piece(root, "flag-pennant", Vector3(-1.6, 1.4, -1.15), 0, 0.7)
			var dummy := MeshFactory.make_builder()
			dummy.position = Vector3(0.35, 0, 1.35)
			root.add_child(dummy)
	elif id == "training_grounds":
		if tier >= 3:
			add_piece(root, "wall-narrow", Vector3(0, 0, -1.45), 0)
			add_piece(root, "flag", Vector3(1.4, 1.3, -1.2), 0, 0.8)
	elif id == "academy":
		if tier >= 3:
			add_piece(root, "flag-wide", Vector3(-0.85, 2.2, 0.4), 0, 0.85)
			var stall := MeshFactory.make_market_stall()
			stall.position = Vector3(1.45, 0, 1.25)
			stall.scale = Vector3(0.65, 0.65, 0.65)
			root.add_child(stall)
	elif id == "hospital":
		if tier >= 3:
			var supplies := MeshFactory.make_crate()
			supplies.position = Vector3(1.35, 0, 1.15)
			root.add_child(supplies)
			var barrel := MeshFactory.make_barrel()
			barrel.position = Vector3(1.55, 0, 0.75)
			root.add_child(barrel)
	elif id == "alliance":
		if tier >= 3:
			add_piece(root, "flag-banner-long", Vector3(-0.9, 2.1, 0.2), 0, 1.0)
			add_piece(root, "flag-banner-long", Vector3(0.9, 2.1, 0.2), 180, 1.0)
	elif id == "watchtower":
		if tier >= 3:
			add_piece(root, "flag-pennant", Vector3(0.55, 2.8, 0.2), 0, 0.7)
	elif id == "hero_hall":
		if tier >= 3:
			add_piece(root, "flag-wide", Vector3(0, 3.6, 0.3), 0, 1.0)
	if dense and id in ["farm", "lumber", "warehouse"] and tier >= 2:
		var hedge := MeshFactory.make_hedge()
		hedge.position = Vector3(1.65, 0, -1.35)
		root.add_child(hedge)



static func _add_resource_upgrade_silhouette(root: Node3D, id: String, tier: int, quality: String) -> void:
	# Resource buildings gain a distinct working silhouette at each major tier.
	# These are visual-only props: no economy, collision, or progression values change.
	var timber := ArtMaterials.wood(Color(0.34, 0.21, 0.12), quality)
	var stone := ArtMaterials.stone(Color(0.66, 0.62, 0.54), quality)
	var metal := ArtMaterials.metal(Color(0.52, 0.56, 0.60), quality)
	if id == "quarry":
		if tier >= 2:
			for side in [-1.0, 1.0]:
				var leg := MeshFactory.add_box(root, Vector3(1.25 * side, 1.05, -0.95), Vector3(0.13, 2.10, 0.13), Color(0.34, 0.22, 0.12))
				leg.name = "quarry_tier2_crane_leg"
				leg.material_override = timber
			var cross := MeshFactory.add_box(root, Vector3(0, 2.12, -0.95), Vector3(2.70, 0.14, 0.16), Color(0.34, 0.22, 0.12))
			cross.name = "quarry_tier2_crane_beam"
			cross.material_override = timber
			var pulley := MeshFactory.add_cyl(root, Vector3(0, 1.88, -0.95), 0.20, 0.18, Color(0.48, 0.38, 0.24), Vector3(90, 0, 0))
			pulley.name = "quarry_tier2_hoist_pulley"
			pulley.material_override = metal
		if tier >= 3:
			var platform := MeshFactory.add_box(root, Vector3(0, 0.62, -1.62), Vector3(2.95, 0.18, 0.62), Color(0.58, 0.56, 0.51))
			platform.name = "quarry_tier3_cutting_platform"
			platform.material_override = stone
			for i in range(3):
				var slab := MeshFactory.add_box(root, Vector3(-0.82 + float(i) * 0.82, 0.86, -1.62), Vector3(0.62, 0.24, 0.42), Color(0.72, 0.70, 0.64))
				slab.name = "quarry_tier3_finished_slab"
				slab.material_override = stone
	elif id in ["iron_mine", "gold_mine"]:
		var ore_color := Color(0.48, 0.56, 0.64) if id == "iron_mine" else Color(0.92, 0.68, 0.22)
		if tier >= 2:
			for side in [-1.0, 1.0]:
				var brace := MeshFactory.add_box(root, Vector3(side * 1.45, 1.15, -1.38), Vector3(0.12, 2.25, 0.12), Color(0.30, 0.19, 0.11), Vector3(0, 0, side * 9.0))
				brace.name = "mine_tier2_headframe_brace"
				brace.material_override = timber
			var cap := MeshFactory.add_prism(root, Vector3(0, 2.32, -1.38), Vector3(3.25, 0.38, 0.42), Color(0.34, 0.22, 0.12))
			cap.name = "mine_tier2_headframe_cap"
			cap.material_override = timber
		if tier >= 3:
			var furnace := MeshFactory.add_box(root, Vector3(-1.48, 0.62, -0.92), Vector3(0.72, 1.24, 0.72), Color(0.35, 0.30, 0.26))
			furnace.name = "mine_tier3_smelter"
			furnace.material_override = stone
			var chimney := MeshFactory.add_cyl(root, Vector3(-1.48, 1.72, -0.92), 0.20, 1.05, Color(0.38, 0.34, 0.30))
			chimney.name = "mine_tier3_smelter_chimney"
			chimney.material_override = stone
			for i in range(3):
				var ore := MeshFactory.add_sphere(root, Vector3(0.88 + float(i) * 0.28, 0.22, -1.52 + float(i % 2) * 0.22), 0.18, ore_color, 0.32)
				ore.name = "mine_tier3_refined_ore"
	elif id == "lumber":
		if tier >= 2:
			var canopy := MeshFactory.add_prism(root, Vector3(-1.20, 1.85, -1.20), Vector3(1.55, 0.62, 1.65), Color(0.40, 0.22, 0.13))
			canopy.name = "lumber_tier2_sawmill_canopy"
			canopy.material_override = ArtMaterials.roof(Color(0.42, 0.24, 0.14), quality)
			for side in [-1.0, 1.0]:
				var post := MeshFactory.add_box(root, Vector3(-1.20 + side * 0.62, 0.88, -1.20), Vector3(0.11, 1.75, 0.11), Color(0.34, 0.21, 0.12))
				post.name = "lumber_tier2_sawmill_post"
				post.material_override = timber
		if tier >= 3:
			for row in range(2):
				for i in range(3):
					var log := MeshFactory.add_cyl(root, Vector3(1.18 + float(i) * 0.20, 0.18 + float(row) * 0.22, -1.35), 0.13, 0.92, Color(0.43, 0.27, 0.14), Vector3(0, 0, 90))
					log.name = "lumber_tier3_stacked_timber"
					log.material_override = timber
	elif id == "farm":
		if tier >= 2:
			var silo := MeshFactory.add_cyl(root, Vector3(-1.35, 1.32, -1.30), 0.48, 2.64, Color(0.70, 0.58, 0.39))
			silo.name = "farm_tier2_grain_silo"
			silo.material_override = ArtMaterials.stone(Color(0.72, 0.62, 0.45), quality)
			var silo_roof := MeshFactory.add_cone(root, Vector3(-1.35, 2.78, -1.30), 0.58, 0.46, Color(0.48, 0.25, 0.14))
			silo_roof.name = "farm_tier2_silo_roof"
			silo_roof.material_override = ArtMaterials.roof(Color(0.48, 0.25, 0.14), quality)
		if tier >= 3:
			var mill_tower := MeshFactory.add_cyl(root, Vector3(1.32, 1.65, -1.22), 0.28, 3.30, Color(0.72, 0.65, 0.52))
			mill_tower.name = "farm_tier3_windmill_tower"
			mill_tower.material_override = stone
			var hub := MeshFactory.add_sphere(root, Vector3(1.32, 3.22, -0.88), 0.13, Color(0.42, 0.28, 0.16))
			hub.name = "farm_tier3_windmill_hub"
			for angle in [0.0, 90.0, 180.0, 270.0]:
				var radians := deg_to_rad(angle)
				var sail := MeshFactory.add_box(root, Vector3(1.32 + sin(radians) * 0.38, 3.22 + cos(radians) * 0.38, -0.88), Vector3(0.18, 0.82, 0.06), Color(0.78, 0.72, 0.60), Vector3(0, 0, -angle))
				sail.name = "farm_tier3_windmill_sail"
				sail.material_override = ArtMaterials.wood(Color(0.78, 0.72, 0.60), quality)



static func _add_advanced_architectural_details(root: Node3D, id: String, tier: int, level: int, quality: String) -> void:
	# A focused finishing pass adds construction logic and material transitions
	# to the signature structures without changing gameplay or collision.
	if quality == "low":
		return
	var stone := ArtMaterials.stone(Color(0.66, 0.61, 0.52), quality)
	var timber := ArtMaterials.wood(Color(0.34, 0.22, 0.13), quality)
	var iron := ArtMaterials.metal(Color(0.48, 0.52, 0.56), quality)
	match id:
		"farm":
			if tier >= 2:
				# Forged hoops and a stone footing make the grain silo read as a built structure.
				for y in [0.42, 1.18]:
					var hoop := MeshFactory.add_cyl(root, Vector3(-1.35, y, -1.30), 0.49, 0.055, Color(0.52, 0.48, 0.39))
					hoop.name = "farm_silo_iron_hoop"
					hoop.material_override = iron
				var footing := MeshFactory.add_cyl(root, Vector3(-1.35, 0.12, -1.30), 0.52, 0.18, Color(0.62, 0.58, 0.50))
				footing.name = "farm_silo_stone_footing"
				footing.material_override = stone
			if tier >= 3:
				for side in [-1.0, 1.0]:
					var mill_brace := MeshFactory.add_box(root, Vector3(1.32 + side * 0.18, 1.12, -1.22), Vector3(0.08, 1.55, 0.08), Color(0.38, 0.24, 0.13), Vector3(0, 0, side * 12.0))
					mill_brace.name = "farm_windmill_tower_brace"
					mill_brace.material_override = timber
		"quarry":
			if tier >= 2:
				var retaining := MeshFactory.add_box(root, Vector3(0, 0.36, -1.88), Vector3(3.10, 0.72, 0.22), Color(0.58, 0.54, 0.47))
				retaining.name = "quarry_tier2_retaining_wall"
				retaining.material_override = stone
				for i in range(5):
					var capstone := MeshFactory.add_box(root, Vector3(-1.22 + float(i) * 0.61, 0.77, -1.88), Vector3(0.54, 0.12, 0.30), Color(0.74, 0.69, 0.59))
					capstone.name = "quarry_retaining_wall_capstone"
					capstone.material_override = stone
			if tier >= 3:
				var cutter_base := MeshFactory.add_box(root, Vector3(1.30, 0.30, -0.35), Vector3(0.78, 0.60, 0.62), Color(0.40, 0.31, 0.21))
				cutter_base.name = "quarry_stone_cutter_base"
				cutter_base.material_override = timber
				var cutter_wheel := MeshFactory.add_cyl(root, Vector3(1.30, 0.82, -0.35), 0.42, 0.10, Color(0.54, 0.58, 0.62), Vector3(90, 0, 0))
				cutter_wheel.name = "quarry_stone_cutter_wheel"
				cutter_wheel.material_override = iron
		"iron_mine", "gold_mine":
			if tier >= 2:
				for side in [-1.0, 1.0]:
					var portal_pier := MeshFactory.add_box(root, Vector3(side * 1.48, 0.88, -1.34), Vector3(0.30, 1.76, 0.30), Color(0.55, 0.51, 0.45))
					portal_pier.name = "mine_tier2_stone_portal_pier"
					portal_pier.material_override = stone
				var portal_lintel := MeshFactory.add_box(root, Vector3(0, 1.78, -1.34), Vector3(3.20, 0.26, 0.34), Color(0.62, 0.57, 0.49))
				portal_lintel.name = "mine_tier2_stone_portal_lintel"
				portal_lintel.material_override = stone
			if tier >= 3:
				var furnace_door := MeshFactory.add_box(root, Vector3(-1.48, 0.62, -0.54), Vector3(0.42, 0.62, 0.08), Color(0.16, 0.12, 0.10))
				furnace_door.name = "mine_tier3_furnace_mouth"
				furnace_door.material_override = MeshFactory.mat(Color(0.16, 0.12, 0.10), 0.08, 0.9, Color(0.52, 0.12, 0.025))
				var chimney_band := MeshFactory.add_cyl(root, Vector3(-1.48, 1.48, -0.92), 0.22, 0.07, Color(0.48, 0.45, 0.41))
				chimney_band.name = "mine_tier3_chimney_iron_band"
				chimney_band.material_override = iron
		"lumber":
			if tier >= 2:
				var saw_table := MeshFactory.add_box(root, Vector3(1.22, 0.58, -1.30), Vector3(1.12, 0.16, 0.62), Color(0.40, 0.27, 0.16))
				saw_table.name = "lumber_tier2_sawmill_table"
				saw_table.material_override = timber
				for side in [-1.0, 1.0]:
					var table_leg := MeshFactory.add_box(root, Vector3(1.22 + side * 0.42, 0.28, -1.30), Vector3(0.10, 0.58, 0.10), Color(0.34, 0.21, 0.12))
					table_leg.name = "lumber_sawmill_table_leg"
					table_leg.material_override = timber
			if tier >= 3:
				var saw_blade := MeshFactory.add_cyl(root, Vector3(1.22, 0.88, -1.30), 0.34, 0.045, Color(0.62, 0.66, 0.70), Vector3(90, 0, 0))
				saw_blade.name = "lumber_tier3_circular_saw_blade"
				saw_blade.material_override = iron
		"barracks":
			if level >= 5:
				for side in [-1.0, 1.0]:
					var buttress := MeshFactory.add_box(root, Vector3(-0.45 + side * 1.38, 0.88, 0.52), Vector3(0.24, 1.76, 0.28), Color(0.62, 0.57, 0.49))
					buttress.name = "barracks_tier5_stone_buttress"
					buttress.material_override = stone
			if level >= 8:
				for i in range(5):
					var merlon := MeshFactory.add_box(root, Vector3(-1.55 + float(i) * 0.72, 2.02, -1.30), Vector3(0.36, 0.42, 0.30), Color(0.68, 0.63, 0.54))
					merlon.name = "barracks_tier8_roof_merlon"
					merlon.material_override = stone
		"warehouse":
			if tier >= 2:
				for i in range(4):
					var dock_paver := MeshFactory.add_box(root, Vector3(-1.12 + float(i) * 0.74, 0.08, 2.05), Vector3(0.66, 0.14, 0.48), Color(0.62, 0.58, 0.50))
					dock_paver.name = "warehouse_loading_dock_paver"
					dock_paver.material_override = stone
			if tier >= 3:
				for side in [-1.0, 1.0]:
					var iron_bracket := MeshFactory.add_box(root, Vector3(side * 1.36, 2.40, -1.05), Vector3(0.28, 0.10, 0.12), Color(0.50, 0.54, 0.58), Vector3(0, 0, side * 18.0), 0.55)
					iron_bracket.name = "warehouse_hoist_iron_bracket"
					iron_bracket.material_override = iron
		"academy":
			if tier >= 2:
				for i in range(4):
					var buttress := MeshFactory.add_box(root, Vector3(-1.30 + float(i) * 0.86, 0.82, -1.18), Vector3(0.18, 1.64, 0.18), Color(0.70, 0.65, 0.56))
					buttress.name = "academy_tower_buttress"
					buttress.material_override = stone
			if tier >= 3:
				var observatory_dial := MeshFactory.add_cyl(root, Vector3(0, 3.30, 0.0), 0.38, 0.06, Color(0.76, 0.65, 0.40))
				observatory_dial.name = "academy_observatory_dial"
				observatory_dial.material_override = iron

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


static func _castle(root: Node3D, tier: int, dense: bool, quality := "med", level := 1) -> void:
	# Ten visible architectural steps: the footprint, curtain height, keep mass,
	# tower count and defensive skyline all grow from the actual building level.
	var lv := clampi(level, 1, 10)
	var growth := float(lv - 1) / 9.0
	var half := 3.25 + 0.85 * growth
	var wall_h := 2.15 + 0.85 * growth
	var segment_len := (half * 2.0) / 7.0
	for i in range(7):
		var t := -half + (float(i) + 0.5) * segment_len
		if i == 3:
			_gatehouse(root, half, wall_h, quality)
		else:
			_stone_wall(root, Vector3(t, 0, half), 0.0, wall_h, segment_len, quality)
		_stone_wall(root, Vector3(t, 0, -half), 180.0, wall_h, segment_len, quality)
		_stone_wall(root, Vector3(half, 0, t), 90.0, wall_h, segment_len, quality)
		_stone_wall(root, Vector3(-half, 0, t), -90.0, wall_h, segment_len, quality)
	var roof_palette: Array[Color] = [Color(0.92, 0.22, 0.14), Color(0.10, 0.38, 0.62), Color(0.14, 0.48, 0.50), Color(0.85, 0.32, 0.14)]
	var front_corners: Array = [Vector3(half, 0, half), Vector3(-half, 0, half)]
	for i in front_corners.size():
		_castle_tower(root, front_corners[i], wall_h + 0.58 + 0.10 * float(lv - 1), dense, roof_palette[i], quality)
	if lv >= 3:
		for i in range(2):
			var rear := Vector3(half if i == 0 else -half, 0, -half)
			_castle_tower(root, rear, wall_h + 0.68 + 0.10 * float(lv - 1), dense, roof_palette[i + 2], quality)
	if lv >= 6:
		for side in [-1.0, 1.0]:
			_castle_tower(root, Vector3(side * half, 0, 0), wall_h * 0.86, dense, Color(0.72, 0.28, 0.16), quality)
	var keep_h := 1.55 + 0.14 * float(lv - 1)
	var keep_w := 2.45 + 0.10 * float(lv - 1)
	var keep_d := 2.05 + 0.085 * float(lv - 1)
	var keep := MeshFactory.add_box(root, Vector3(0, keep_h * 0.5, -0.55), Vector3(keep_w, keep_h, keep_d), Color(0.56, 0.49, 0.39))
	keep.name = "castle_keep_main_mass"
	keep.material_override = ArtMaterials.stone(Color(0.78, 0.70, 0.57), quality)
	var keep_trim := MeshFactory.add_box(root, Vector3(0, keep_h + 0.08, -0.55), Vector3(keep_w + 0.28, 0.16, keep_d + 0.28), Color(0.62, 0.51, 0.34))
	keep_trim.material_override = ArtMaterials.stone(Color(0.84, 0.73, 0.54), quality)
	var keep_roof := MeshFactory.add_prism(root, Vector3(0, keep_h + 0.70, -0.55), Vector3(keep_w + 0.48, 0.78 + 0.035 * float(lv - 1), keep_d + 0.38), Color(0.55, 0.12, 0.10))
	keep_roof.material_override = ArtMaterials.roof(Color(0.82, 0.20, 0.14), quality)
	_add_ashlar_facade_joints(root, keep_h, tier, quality)
	_add_keep_roof_tiles(root, keep_h, tier, quality)
	for side in [-1.0, 1.0]:
		for y in [0.38, keep_h * 0.48, keep_h - 0.24]:
			var facade_block := MeshFactory.add_box(root, Vector3(side * (keep_w * 0.51 + 0.04), y, 0.58), Vector3(0.18, 0.36, 0.14), Color(0.91, 0.84, 0.72))
			facade_block.name = "castle_keep_quoin"
			facade_block.material_override = ArtMaterials.stone(Color(0.88, 0.81, 0.69), quality)
	for y in [0.32, keep_h - 0.12]:
		var belt := MeshFactory.add_box(root, Vector3(0, y, 0.60), Vector3(keep_w + 0.12, 0.10, 0.16), Color(0.88, 0.81, 0.69))
		belt.name = "castle_keep_belt_course"
		belt.material_override = ArtMaterials.stone(Color(0.86, 0.79, 0.68), quality)
	if quality != "low":
		for side in [-1.0, 1.0]:
			for i in range(5):
				var ridge := MeshFactory.add_box(root, Vector3((float(i) - 2.0) * 0.50, keep_h + 0.76, side * 0.62), Vector3(0.035, 0.035, keep_d * 0.56), Color(0.72, 0.42, 0.22))
				ridge.name = "castle_keep_roof_seam"
				ridge.material_override = ArtMaterials.metal(Color(0.72, 0.42, 0.22), quality)
	if lv >= 4:
		var upper_h := 0.72 + 0.055 * float(lv - 4)
		var upper := MeshFactory.add_box(root, Vector3(0, keep_h + upper_h * 0.5 + 0.82, -0.55), Vector3(keep_w * 0.70, upper_h, keep_d * 0.72), Color(0.66, 0.60, 0.50))
		upper.name = "castle_keep_upper_storey"
		upper.material_override = ArtMaterials.stone(Color(0.88, 0.82, 0.71), quality)
		MeshFactory.add_prism(root, Vector3(0, keep_h + upper_h + 1.18, -0.55), Vector3(keep_w * 0.78, 0.64, keep_d * 0.78), Color(0.38, 0.12, 0.12))
	if lv >= 7:
		var annex := MeshFactory.add_box(root, Vector3(1.45, 0.88, -1.55), Vector3(1.12, 1.76, 1.42), Color(0.62, 0.55, 0.45))
		annex.name = "castle_keep_side_annex"
		annex.material_override = ArtMaterials.stone(Color(0.78, 0.71, 0.60), quality)
		MeshFactory.add_prism(root, Vector3(1.45, 1.92, -1.55), Vector3(1.32, 0.52, 1.62), Color(0.48, 0.14, 0.12))
	if lv >= 9:
		var spire := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
		spire.name = "castle_royal_standard"
		spire.position = Vector3(0, keep_h + 1.82, -0.55)
		root.add_child(spire)
	# The entrance is deliberately kept clear at every level.
	MeshFactory.add_box(root, Vector3(0, 0.76, 0.82), Vector3(0.82, 1.52, 0.16), Color(0.16, 0.085, 0.045))
	for side in [-1.0, 1.0]:
		var window := MeshFactory.add_box(root, Vector3(side * 0.72, keep_h * 0.66, 0.575), Vector3(0.30, 0.50, 0.075), Color(0.12, 0.25, 0.32))
		window.material_override = ArtMaterials.stone(Color(0.16, 0.30, 0.36), quality)
		var sill := MeshFactory.add_box(root, Vector3(side * 0.72, keep_h * 0.66 - 0.29, 0.64), Vector3(0.46, 0.10, 0.20), Color(0.76, 0.67, 0.52))
		sill.material_override = ArtMaterials.stone(Color(0.84, 0.75, 0.60), quality)
	var lintel := MeshFactory.add_box(root, Vector3(0, keep_h + 0.12, 0.68), Vector3(1.25, 0.16, 0.18), Color(0.68, 0.55, 0.38))
	lintel.material_override = ArtMaterials.wood(Color(0.48, 0.29, 0.15), quality)
	for side in [-1.0, 1.0]:
		MeshFactory.add_cyl(root, Vector3(side * 1.05, 1.15, 0.88), 0.16, 2.3, Color(0.78, 0.69, 0.52))
		MeshFactory.add_box(root, Vector3(side * 1.05, 2.35, 0.88), Vector3(0.42, 0.16, 0.42), MeshFactory.GOLD, Vector3.ZERO, 0.55)
	MeshFactory.add_box(root, Vector3(0, 3.58, -0.55), Vector3(0.12, 0.95, 0.12), MeshFactory.GOLD, Vector3.ZERO, 0.55)
	var stairs := MeshFactory.add_box(root, Vector3(0, 0.12, 1.38), Vector3(1.65, 0.24, 0.82), Color(0.62, 0.59, 0.52))
	stairs.material_override = ArtMaterials.stone(Color(0.92, 0.90, 0.82), quality)
	for x in [-1.18, 1.18]:
		var torch := MeshFactory.make_torch()
		torch.position = Vector3(x, 0, 1.05)
		root.add_child(torch)
	var foundation := MeshFactory.add_box(root, Vector3(0, -0.22, 0), Vector3(2.0 * half + 1.8, 0.48, 2.0 * half + 1.8), Color(0.38, 0.34, 0.29))
	foundation.name = "castle_raised_foundation"
	foundation.material_override = ArtMaterials.stone(Color(0.78, 0.73, 0.63), quality)
	var courtyard := MeshFactory.add_box(root, Vector3(0, 0.02, 0), Vector3(5.6 + 0.22 * float(lv - 1), 0.05, 5.6 + 0.22 * float(lv - 1)), Color(0.62, 0.56, 0.46))
	courtyard.name = "castle_courtyard"
	courtyard.material_override = ArtMaterials.stone(Color(0.74, 0.68, 0.56), quality)
	var chimney := MeshFactory.add_box(root, Vector3(0.85, keep_h + 1.15, -1.15), Vector3(0.32, 0.85, 0.32), Color(0.58, 0.50, 0.42))
	chimney.name = "castle_keep_chimney"
	chimney.material_override = ArtMaterials.stone(Color(0.62, 0.54, 0.46), quality)
	var chimney_cap := MeshFactory.add_box(root, Vector3(0.85, keep_h + 1.62, -1.15), Vector3(0.42, 0.10, 0.42), Color(0.48, 0.42, 0.36))
	chimney_cap.material_override = ArtMaterials.stone(Color(0.52, 0.46, 0.40), quality)
	if tier >= 4:
		for corner_pos in [Vector3(half + 1.2, 0, half + 1.2), Vector3(-half - 1.2, 0, half + 1.2), Vector3(half + 1.2, 0, -half - 1.2), Vector3(-half - 1.2, 0, -half - 1.2)]:
			var outer_tower := MeshFactory.add_cyl(root, corner_pos + Vector3(0, 1.8, 0), 0.55, 3.6, Color(0.72, 0.66, 0.55))
			outer_tower.name = "castle_outer_tower"
			outer_tower.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)
			var outer_cap := MeshFactory.add_cone(root, corner_pos + Vector3(0, 3.9, 0), 0.65, 0.95, Color(0.72, 0.20, 0.14))
			outer_cap.name = "castle_outer_tower_roof"
			outer_cap.material_override = ArtMaterials.roof(Color(0.78, 0.22, 0.14), quality)
		var royal_banner := MeshFactory.make_flag(Color(0.72, 0.16, 0.12))
		royal_banner.name = "castle_royal_banner"
		royal_banner.position = Vector3(0, keep_h + 1.0, -0.55)
		royal_banner.scale = Vector3.ONE * 1.4
		root.add_child(royal_banner)
	if tier >= 5:
		var dome := MeshFactory.add_sphere(root, Vector3(0, keep_h + 2.6, -0.55), 0.65, Color(0.90, 0.72, 0.22))
		dome.name = "castle_golden_dome"
		dome.material_override = ArtMaterials.metal(Color(0.92, 0.74, 0.24), quality)
		var crown := MeshFactory.add_box(root, Vector3(0, keep_h + 3.3, -0.55), Vector3(0.35, 0.45, 0.35), Color(0.88, 0.70, 0.22))
		crown.name = "castle_crown_statue"
		crown.material_override = ArtMaterials.metal(Color(0.90, 0.72, 0.24), quality)
		for side in [-1.0, 1.0]:
			var column := MeshFactory.add_cyl(root, Vector3(side * 1.45, 1.4, 1.15), 0.22, 2.8, Color(0.92, 0.88, 0.80))
			column.name = "castle_marble_column"
			column.material_override = ArtMaterials.stone(Color(0.94, 0.90, 0.82), quality)
			var capital := MeshFactory.add_cyl(root, Vector3(side * 1.45, 2.85, 1.15), 0.32, 0.18, Color(0.90, 0.72, 0.24))
			capital.name = "castle_column_capital"
			capital.material_override = ArtMaterials.metal(Color(0.92, 0.74, 0.24), quality)
	_add_castle_site_integration(root, half, quality)

static func _add_castle_site_integration(root: Node3D, half: float, quality: String) -> void:
	# Layered circular earthworks blend the keep into the terrain without the
	# conspicuous square platform corners that made the castle look like a kit.
	# The three shallow courses retain the original footprint and elevations.
	var apron_inner := MeshFactory.add_cyl(root, Vector3(0, -0.16, 0), 4.85, 0.12, Color(0.58, 0.52, 0.42))
	apron_inner.name = "castle_earth_apron"
	apron_inner.material_override = ArtMaterials.stone(Color(0.70, 0.64, 0.52), quality)
	var apron_mid := MeshFactory.add_cyl(root, Vector3(0, -0.28, 0), 5.70, 0.14, Color(0.46, 0.40, 0.30))
	apron_mid.name = "castle_earth_apron"
	apron_mid.material_override = ArtMaterials.dirt(Color(0.58, 0.48, 0.34), quality)
	var apron_outer := MeshFactory.add_cyl(root, Vector3(0, -0.40, 0), 6.60, 0.16, Color(0.36, 0.32, 0.22))
	apron_outer.name = "castle_earth_apron"
	apron_outer.material_override = ArtMaterials.dirt(Color(0.50, 0.42, 0.28), quality)
	var path := MeshFactory.add_box(root, Vector3(0, 0.045, 1.55), Vector3(1.55, 0.04, 2.6), Color(0.58, 0.50, 0.40))
	path.name = "castle_inner_path"
	path.material_override = ArtMaterials.dirt(Color(0.64, 0.54, 0.40), quality)
	var ramp := MeshFactory.add_box(root, Vector3(0, -0.02, half + 1.15), Vector3(2.4, 0.14, 1.85), Color(0.55, 0.48, 0.38))
	ramp.name = "castle_gate_ramp"
	ramp.material_override = ArtMaterials.stone(Color(0.70, 0.64, 0.52), quality)
	for i in range(3):
		var step := MeshFactory.add_box(root, Vector3(0, 0.04 + float(i) * 0.07, half + 0.55 + float(i) * 0.22), Vector3(2.05 - float(i) * 0.12, 0.10, 0.38), Color(0.72, 0.66, 0.56))
		step.name = "castle_gate_approach_step"
		step.material_override = ArtMaterials.stone(Color(0.78, 0.72, 0.60), quality)


static func _stone_wall(root: Node3D, pos: Vector3, yaw: float, height: float, length: float, quality := "med") -> void:
	var segment := MeshFactory.make_wall_segment(height, length)
	segment.position = pos
	segment.rotation_degrees.y = yaw
	var wall_shift := 0.035 * sin(pos.x * 1.7 + pos.z * 0.9)
	var wall_tint := Color(0.78 + wall_shift, 0.72, 0.62 - wall_shift * 0.4)
	for child in segment.get_children():
		if child is MeshInstance3D:
			child.material_override = ArtMaterials.stone(wall_tint, quality)
	root.add_child(segment)
	# Layered ashlar face: corner quoins, string courses and shadow joints.
	var wall_basis := Basis(Vector3.UP, deg_to_rad(yaw))
	for side in [-1.0, 1.0]:
		for face in [-1.0, 1.0]:
			var quoin := MeshFactory.add_box(root, pos + wall_basis * Vector3(side * length * 0.43, height * 0.48, face * 0.39), Vector3(0.16, height * 0.88, 0.12), Color(0.88, 0.82, 0.71))
			quoin.name = "castle_wall_quoin"
			quoin.rotation_degrees.y = yaw
			quoin.material_override = ArtMaterials.stone(Color(0.86, 0.80, 0.69), quality)
	for band_y in [height * 0.28, height * 0.72]:
		var course := MeshFactory.add_box(root, pos + Vector3(0, band_y, 0), Vector3(length * 0.96, 0.075, 0.86), Color(0.87, 0.81, 0.70))
		course.name = "castle_wall_string_course"
		course.rotation_degrees.y = yaw
		course.material_override = ArtMaterials.stone(Color(0.85, 0.79, 0.68), quality)
	# The opening is built into the segment core; the inset shadow lies deep
	# inside the wall rather than covering either outer face.
	var slit := MeshFactory.add_box(root, pos + Vector3(0.0, height * 0.57, 0.0), Vector3(0.075, 0.36, 0.015), Color(0.075, 0.105, 0.12))
	slit.name = "castle_wall_arrow_slit"
	slit.rotation_degrees.y = yaw
	slit.material_override = ArtMaterials.stone(Color(0.12, 0.16, 0.17), quality)
	# A narrow timber fighting walk runs along the inner face of the wall.
	# Its supports and deck are separate meshes so the parapet reads in profile.
	var deck := MeshFactory.add_box(root, pos + wall_basis * Vector3(0.0, height * 0.69, -0.56), Vector3(length * 0.88, 0.10, 0.72), Color(0.34, 0.22, 0.13))
	deck.name = "castle_wall_fighting_walk"
	deck.rotation_degrees.y = yaw
	deck.material_override = ArtMaterials.wood(Color(0.38, 0.25, 0.15), quality)
	for side in [-1.0, 1.0]:
		var bracket := MeshFactory.add_box(root, pos + wall_basis * Vector3(side * length * 0.31, height * 0.55, -0.48), Vector3(0.10, 0.38, 0.12), Color(0.40, 0.28, 0.17))
		bracket.name = "castle_wall_walk_bracket"
		bracket.rotation_degrees.y = yaw
		bracket.material_override = ArtMaterials.wood(Color(0.38, 0.25, 0.15), quality)
	if quality != "low":
		for side in [-1.0, 1.0]:
			var buttress := MeshFactory.add_box(root, pos + wall_basis * Vector3(side * length * 0.38, height * 0.38, 0.47), Vector3(0.24, height * 0.76, 0.22), Color(0.70, 0.65, 0.56))
			buttress.name = "castle_wall_buttress"
			buttress.rotation_degrees.y = yaw
			buttress.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)
	for mx in [-0.28, 0.28]:
		var merlon := MeshFactory.add_box(root, pos + wall_basis * Vector3(mx, height + 0.20, 0.02), Vector3(0.22, 0.38, 0.34), Color(0.78, 0.72, 0.62))
		merlon.name = "castle_wall_merlon"
		merlon.rotation_degrees.y = yaw
		merlon.material_override = ArtMaterials.stone(Color(0.80, 0.74, 0.64), quality)
		if quality != "low":
			var mach := MeshFactory.add_box(root, pos + wall_basis * Vector3(mx, height + 0.02, 0.22), Vector3(0.16, 0.10, 0.14), Color(0.68, 0.62, 0.52))
			mach.name = "castle_wall_machicolation"
			mach.rotation_degrees.y = yaw
			mach.material_override = ArtMaterials.stone(Color(0.70, 0.64, 0.54), quality)


static func _gatehouse(root: Node3D, half: float, height: float, quality := "med") -> void:
	var stone := Color(0.78, 0.72, 0.62)
	for x in [-1.15, 1.15]:
		var pillar := MeshFactory.add_box(root, Vector3(x, height * 0.5, half), Vector3(0.42, height, 0.72), stone)
		pillar.material_override = ArtMaterials.stone(stone, quality)
		for y in [0.45, 1.25, 2.05]:
			MeshFactory.add_box(root, Vector3(x, y, half + 0.38), Vector3(0.5, 0.12, 0.10), Color(0.96, 0.87, 0.68))
	var lintel := MeshFactory.add_box(root, Vector3(0, height + 0.05, half), Vector3(2.72, 0.42, 0.82), stone)
	lintel.material_override = ArtMaterials.stone(stone, quality)
	# Inner oak gate leaf: individual planks, forged straps and riveted bosses.
	for plank in range(8):
		var plank_x := -0.84 + float(plank) * 0.24
		var door_plank := MeshFactory.add_box(root, Vector3(plank_x, 1.02, half + 0.035), Vector3(0.225, 1.92, 0.055), Color(0.34, 0.21, 0.12))
		door_plank.name = "castle_gate_oak_plank"
		door_plank.material_override = ArtMaterials.wood(Color(0.36 + float(plank % 2) * 0.025, 0.22, 0.12), quality)
	for y in [0.48, 1.55]:
		var strap := MeshFactory.add_box(root, Vector3(0, y, half + 0.12), Vector3(2.02, 0.11, 0.07), MeshFactory.STEEL, Vector3.ZERO, 0.62)
		strap.name = "castle_gate_forged_strap"
	for x in [-0.72, -0.24, 0.24, 0.72]:
		for y in [0.48, 1.55]:
			var rivet := MeshFactory.add_sphere(root, Vector3(x, y, half + 0.17), 0.035, Color(0.20, 0.22, 0.24), 0.72)
			rivet.name = "castle_gate_rivet"
	# Closed timber portcullis with iron cross-bracing.
	for x in range(-4, 5):
		MeshFactory.add_box(root, Vector3(float(x) * 0.22, 1.05, half + 0.08), Vector3(0.075, 2.0, 0.10), Color(0.34, 0.22, 0.12))
	for y in [0.35, 1.0, 1.65]:
		MeshFactory.add_box(root, Vector3(0, y, half + 0.16), Vector3(2.0, 0.075, 0.12), MeshFactory.STEEL, Vector3.ZERO, 0.58)
	MeshFactory.add_box(root, Vector3(0, height + 0.42, half), Vector3(1.15, 0.12, 0.9), MeshFactory.GOLD, Vector3.ZERO, 0.52)
	# Wedge-shaped voussoirs frame the gate; the central keystone anchors the arch.
	for i in range(7):
		var angle := PI + float(i) * PI / 6.0
		var arch_pos := Vector3(cos(angle) * 1.08, 2.02 + sin(angle) * 0.72, half + 0.43)
		var voussoir := MeshFactory.add_box(root, arch_pos, Vector3(0.34, 0.22, 0.16), Color(0.91, 0.84, 0.72), Vector3(0, 0, rad_to_deg(angle) + 90.0))
		voussoir.name = "castle_gate_arch_stone"
		voussoir.material_override = ArtMaterials.stone(Color(0.88, 0.81, 0.69), quality)
	var keystone := MeshFactory.add_box(root, Vector3(0, 2.78, half + 0.44), Vector3(0.42, 0.34, 0.19), Color(0.94, 0.86, 0.70))
	keystone.name = "castle_gate_keystone"
	keystone.material_override = ArtMaterials.stone(Color(0.92, 0.84, 0.70), quality)
	for side in [-1.0, 1.0]:
		for y in [0.65, 1.45, 2.25]:
			var iron_boss := MeshFactory.add_sphere(root, Vector3(side * 1.15, y, half + 0.48), 0.075, MeshFactory.GOLD)
			iron_boss.name = "castle_gate_iron_boss"
	var gate_walk := MeshFactory.add_box(root, Vector3(0, height + 0.28, half), Vector3(2.85, 0.14, 1.05), Color(0.78, 0.72, 0.62))
	gate_walk.name = "castle_gatehouse_walk"
	gate_walk.material_override = ArtMaterials.stone(Color(0.80, 0.74, 0.64), quality)
	for mx in [-1.05, 0.0, 1.05]:
		var gate_merlon := MeshFactory.add_box(root, Vector3(mx, height + 0.52, half + 0.38), Vector3(0.32, 0.36, 0.22), Color(0.80, 0.74, 0.64))
		gate_merlon.name = "castle_gatehouse_merlon"
		gate_merlon.material_override = ArtMaterials.stone(Color(0.82, 0.76, 0.66), quality)
	var gate_banner := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
	gate_banner.name = "castle_gate_banner"
	gate_banner.position = Vector3(0.0, height + 0.15, half - 0.15)
	gate_banner.scale = Vector3(0.62, 0.62, 0.62)
	root.add_child(gate_banner)
	for x in [-0.85, 0.85]:
		var chain := MeshFactory.add_cyl(root, Vector3(x, height * 0.62, half + 0.22), 0.022, height * 0.78, Color(0.42, 0.44, 0.46))
		chain.name = "castle_gate_chain"
		chain.material_override = ArtMaterials.metal(Color(0.46, 0.48, 0.50), quality)
		for y in [0.55, 1.10, 1.65]:
			var link := MeshFactory.add_sphere(root, Vector3(x, y, half + 0.22), 0.038, Color(0.50, 0.52, 0.54), 0.62)
			link.name = "castle_gate_chain_link"


static func _castle_tower(root: Node3D, pos: Vector3, height: float, detailed: bool, roof_tint: Color = Color(0.78, 0.25, 0.18), quality := "med") -> void:
	var stone := Color(0.78, 0.72, 0.62)
	var plinth := MeshFactory.add_cyl(root, pos + Vector3(0, 0.18, 0), 1.08, 0.36, Color(0.70, 0.64, 0.54))
	plinth.name = "castle_tower_plinth"
	plinth.material_override = ArtMaterials.stone(Color(0.72, 0.66, 0.56), quality)
	var base := MeshFactory.add_cyl(root, pos + Vector3(0, height * 0.34, 0), 0.82, height * 0.68, stone)
	base.material_override = ArtMaterials.stone(stone, quality)
	var crown := MeshFactory.add_cyl(root, pos + Vector3(0, height * 0.70, 0), 0.98, 0.24, Color(0.82, 0.75, 0.64))
	crown.material_override = ArtMaterials.stone(Color(0.84, 0.77, 0.66), quality)
	# Two projecting stone string-courses catch side light and define tower storeys.
	for band_y in [height * 0.20, height * 0.55]:
		var band := MeshFactory.add_cyl(root, pos + Vector3(0, band_y, 0), 0.86, 0.085, Color(0.88, 0.81, 0.69))
		band.name = "castle_tower_stone_band"
		band.material_override = ArtMaterials.stone(Color(0.86, 0.79, 0.68), quality)
	# Recessed arrow slits on the exposed faces make towers read as defensive structures.
	for face in range(4):
		var angle := float(face) * PI * 0.5
		var slit_pos := pos + Vector3(sin(angle) * 0.835, height * 0.43, cos(angle) * 0.835)
		var slit := MeshFactory.add_box(root, slit_pos, Vector3(0.10, 0.42, 0.045), Color(0.10, 0.16, 0.18))
		slit.name = "castle_arrow_slit"
		slit.rotation_degrees.y = rad_to_deg(angle)
	var parapet := MeshFactory.add_cyl(root, pos + Vector3(0, height * 0.755, 0), 1.00, 0.16, Color(0.90, 0.84, 0.73))
	parapet.name = "castle_tower_parapet"
	parapet.material_override = ArtMaterials.stone(Color(0.88, 0.82, 0.71), quality)
	for i in range(10):
		var a := TAU * float(i) / 10.0
		var merlon := MeshFactory.add_box(root, pos + Vector3(cos(a) * 0.78, height * 0.78, sin(a) * 0.78), Vector3(0.30, 0.48, 0.30), stone)
		merlon.name = "castle_tower_merlon"
		merlon.material_override = ArtMaterials.stone(stone, quality)
		var merlon_cap := MeshFactory.add_box(root, pos + Vector3(cos(a) * 0.78, height * 0.91, sin(a) * 0.78), Vector3(0.34, 0.07, 0.34), Color(0.91, 0.84, 0.73))
		merlon_cap.name = "castle_tower_merlon_cap"
		merlon_cap.material_override = ArtMaterials.stone(Color(0.88, 0.82, 0.71), quality)
	var roof := MeshFactory.add_cone(root, pos + Vector3(0, height * 0.91, 0), 0.88, 1.05, roof_tint)
	roof.name = "castle_tower_roof_%02d_%02d" % [int(round(pos.x * 10.0)), int(round(pos.z * 10.0))]
	roof.material_override = ArtMaterials.roof(roof_tint, quality)
	if quality != "low":
		for course in range(3):
			var roof_ring := MeshFactory.add_cyl(root, pos + Vector3(0, height * 0.72 + float(course) * 0.19, 0), 0.91 - float(course) * 0.16, 0.055, roof_tint)
			roof_ring.name = "castle_tower_roof_tile_course"
			roof_ring.material_override = ArtMaterials.roof(roof_tint.darkened(0.06 * float(course)), quality)
	var pole := MeshFactory.add_cyl(root, pos + Vector3(0, height + 0.62, 0), 0.035, 1.25, MeshFactory.GOLD)
	pole.material_override = ArtMaterials.metal(MeshFactory.GOLD, quality)
	MeshFactory.add_box(root, pos + Vector3(0.28, height + 0.83, 0), Vector3(0.55, 0.34, 0.045), Color(0.10, 0.30, 0.34))
	if detailed:
		for y in [0.8, 1.5, 2.2]:
			MeshFactory.add_box(root, pos + Vector3(0, y, 0.79), Vector3(0.28, 0.34, 0.08), Color(0.20, 0.35, 0.42), Vector3.ZERO, 0.18)


static func _tower_at(root: Node3D, pos: Vector3, floors: int, _hex: bool) -> void:
	_castle_tower(root, pos, 2.8 + 0.62 * float(maxi(1, floors - 2)), true)


static func _barracks(root: Node3D, tier: int, dense: bool, level := 1, quality := "med") -> void:
	# Barracks grows from a field-side timber shelter into a fortified military
	# compound. Each stage adds a new functional-looking silhouette, not just trim.
	var lv := clampi(level, 1, 10)
	var growth := float(lv - 1) / 9.0
	var timber := ArtMaterials.wood(Color(0.50, 0.34, 0.18), quality)
	var stone := ArtMaterials.stone(Color(0.72, 0.66, 0.55), quality)
	var hall_w := 1.95 + 0.62 * growth
	var hall_h := 1.42 + 0.42 * growth
	var hall := MeshFactory.add_box(root, Vector3(-0.45, hall_h * 0.5, -0.35), Vector3(hall_w, hall_h, 1.62 + 0.28 * growth), Color(0.48, 0.32, 0.18))
	hall.name = "barracks_main_hall"
	hall.material_override = timber
	var roof := MeshFactory.add_prism(root, Vector3(-0.45, hall_h + 0.34, -0.35), Vector3(hall_w + 0.28, 0.68, 1.92 + 0.28 * growth), Color(0.48, 0.16, 0.12))
	roof.name = "barracks_main_roof"
	roof.material_override = ArtMaterials.roof(Color(0.52, 0.18, 0.12), quality)
	MeshFactory.add_box(root, Vector3(-0.45, 0.60, 0.49), Vector3(0.52, 1.08, 0.10), Color(0.22, 0.12, 0.06))
	add_piece(root, "stairs-stone", Vector3(-0.45, 0, 1.05), 0, 0.72)
	# The first two levels are intentionally a modest training camp.
	for side in [-1.0, 1.0]:
		var post := MeshFactory.add_cyl(root, Vector3(side * 1.45, 0.78, 1.52), 0.065, 1.56, MeshFactory.WOOD)
		post.name = "barracks_training_post"
		var target := MeshFactory.add_cyl(root, Vector3(side * 1.45, 1.38, 1.54), 0.34, 0.09, Color(0.72, 0.62, 0.46), Vector3(90, 0, 0))
		target.name = "barracks_training_target"
		MeshFactory.add_sphere(root, Vector3(side * 1.45, 1.38, 1.61), 0.11, Color(0.62, 0.16, 0.13))
	var rack := MeshFactory.add_box(root, Vector3(0.42, 0.72, -1.42), Vector3(1.18, 0.10, 0.12), MeshFactory.WOOD)
	rack.name = "barracks_weapon_rack"
	rack.material_override = timber
	for i in range(3):
		var spear := MeshFactory.add_cyl(root, Vector3(0.02 + float(i) * 0.38, 1.15, -1.42), 0.028, 0.82, Color(0.46, 0.32, 0.18), Vector3(0, 0, 3.0))
		spear.name = "barracks_training_spear"
	if lv >= 3:
		# A fenced drill yard appears before the building becomes a full fortress.
		for side in [-1.0, 1.0]:
			var fence := MeshFactory.add_box(root, Vector3(side * 2.18, 0.48, 0.72), Vector3(0.12, 0.96, 2.45), Color(0.40, 0.27, 0.15))
			fence.name = "barracks_training_yard_fence"
			fence.material_override = timber
		var yard_sign := MeshFactory.add_box(root, Vector3(0.15, 1.18, 2.05), Vector3(0.88, 0.34, 0.10), Color(0.30, 0.20, 0.12))
		yard_sign.name = "barracks_training_yard_sign"
		yard_sign.material_override = timber
	if lv >= 5:
		var armoury := MeshFactory.add_box(root, Vector3(1.62, 0.68, -0.72), Vector3(1.20, 1.28, 1.22), Color(0.52, 0.38, 0.23))
		armoury.name = "barracks_armoury_wing"
		armoury.material_override = timber
		var armoury_roof := MeshFactory.add_prism(root, Vector3(1.62, 1.42, -0.72), Vector3(1.42, 0.48, 1.44), Color(0.46, 0.16, 0.12))
		armoury_roof.name = "barracks_armoury_roof"
		armoury_roof.material_override = ArtMaterials.roof(Color(0.48, 0.17, 0.12), quality)
		for i in range(2):
			var shield := MeshFactory.add_box(root, Vector3(1.18 + float(i) * 0.78, 0.92, 0.04), Vector3(0.10, 0.52, 0.38), Color(0.12, 0.30, 0.48))
			shield.name = "barracks_armour_shield"
			shield.material_override = ArtMaterials.cloth(Color(0.12, 0.30, 0.48), quality)
	if lv >= 7 and tier < 5:
		var watch := MeshFactory.add_box(root, Vector3(-1.95, 1.42, -1.05), Vector3(0.72, 2.84, 0.72), Color(0.58, 0.52, 0.43))
		watch.name = "barracks_watch_post"
		watch.material_override = stone
		var watch_roof := MeshFactory.add_prism(root, Vector3(-1.95, 2.98, -1.05), Vector3(0.94, 0.58, 0.94), Color(0.50, 0.16, 0.12))
		watch_roof.name = "barracks_watch_post_roof"
		var standard := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
		standard.name = "barracks_watch_standard"
		standard.position = Vector3(-1.95, 3.25, -1.05)
		standard.scale = Vector3(0.66, 0.66, 0.66)
		root.add_child(standard)
	if lv >= 9 and dense:
		# Two low-cost static guards are readable at kingdom zoom and avoid
		# spawning animated full-skeleton units into every settlement building.
		for side in [-1.0, 1.0]:
			var guard := Node3D.new()
			guard.name = "barracks_guard"
			guard.position = Vector3(side * 2.05, 0, 1.62)
			root.add_child(guard)
			var body := MeshFactory.add_cyl(guard, Vector3(0, 0.86, 0), 0.20, 0.78, Color(0.34, 0.39, 0.48))
			body.name = "barracks_guard_armour"
			MeshFactory.add_sphere(guard, Vector3(0, 1.42, 0), 0.20, Color(0.72, 0.58, 0.42))
			var helm := MeshFactory.add_cone(guard, Vector3(0, 1.62, 0), 0.22, 0.34, Color(0.50, 0.54, 0.59))
			helm.name = "barracks_guard_helmet"
			var shield := MeshFactory.add_box(guard, Vector3(side * 0.25, 0.88, 0.12), Vector3(0.12, 0.62, 0.42), Color(0.12, 0.32, 0.50))
			shield.name = "barracks_guard_shield"
	if lv >= 10:
		var parade := MeshFactory.add_box(root, Vector3(0, 0.035, 2.28), Vector3(4.6, 0.07, 1.0), Color(0.58, 0.52, 0.43))
		parade.name = "barracks_parade_ground"
		parade.material_override = stone
		var crest := MeshFactory.add_box(root, Vector3(-0.45, hall_h + 1.10, -0.35), Vector3(0.72, 0.46, 0.08), MeshFactory.GOLD)
		crest.name = "barracks_elite_crest"
	if tier >= 2:
		add_piece(root, "flag-pennant", Vector3(1.52, 2.35, -0.72), 0, 0.72)
	if dense and lv >= 4:
		add_piece(root, "siege-ram", Vector3(1.68, 0, 1.12), -30, 0.58)
		add_piece(root, "siege-ballista", Vector3(0.42, 0, -1.45), 25, 0.50)

	if tier >= 4:
		var extension := MeshFactory.add_box(root, Vector3(1.8, 0.85, -0.5), Vector3(1.4, 1.7, 1.6), Color(0.72, 0.66, 0.56))
		extension.name = "barracks_stone_extension"
		extension.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)
		var extension_roof := MeshFactory.add_prism(root, Vector3(1.8, 1.95, -0.5), Vector3(1.6, 0.65, 1.8), Color(0.42, 0.18, 0.13))
		extension_roof.name = "barracks_extension_roof"
		extension_roof.material_override = ArtMaterials.roof(Color(0.48, 0.20, 0.14), quality)
		var dummy := MeshFactory.make_builder()
		dummy.name = "barracks_training_dummy"
		dummy.position = Vector3(-1.8, 0, 1.6)
		root.add_child(dummy)
	if tier >= 5:
		var post := MeshFactory.add_box(root, Vector3(-1.8, 1.4, -1.2), Vector3(1.2, 1.0, 1.2), Color(0.72, 0.66, 0.56))
		post.name = "barracks_elite_watch_post"
		post.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)
		var post_roof := MeshFactory.add_prism(root, Vector3(-1.8, 2.1, -1.2), Vector3(1.4, 0.55, 1.4), Color(0.42, 0.18, 0.13))
		post_roof.name = "barracks_watch_roof"
		post_roof.material_override = ArtMaterials.roof(Color(0.48, 0.20, 0.14), quality)
		var banner := MeshFactory.make_flag(Color(0.12, 0.28, 0.52))
		banner.name = "barracks_regiment_banner_large"
		banner.position = Vector3(0, 0, -1.8)
		banner.scale = Vector3(1.3, 1.6, 1.3)
		root.add_child(banner)


static func _granary(root: Node3D, level: int, quality: String) -> void:
	# A warehouse is a broad storehouse, with an upper grain loft and loading
	# dormer as it grows. All stages fit the existing saved building footprint.
	var height := 1.45 if level < 3 else (2.05 if level < 6 else 2.55)
	var stone := ArtMaterials.stone(Color(0.76, 0.71, 0.60), quality)
	var wood := ArtMaterials.wood(Color(0.67, 0.51, 0.33), quality)
	var body := MeshFactory.add_box(root, Vector3(0, height * 0.5, -0.15), Vector3(2.55, height, 2.0), Color(0.70, 0.62, 0.46))
	body.name = "warehouse_grain_hall"
	body.material_override = wood if level < 6 else stone
	var roof := MeshFactory.add_prism(root, Vector3(0, height + 0.48, -0.15), Vector3(2.88, 0.96, 2.35), Color(0.35, 0.40, 0.39))
	roof.name = "warehouse_gabled_roof"
	roof.material_override = ArtMaterials.roof(Color(0.42, 0.49, 0.47), quality)
	for x in [-1.16, 0.0, 1.16]:
		var post := MeshFactory.add_box(root, Vector3(x, height * 0.5, 0.88), Vector3(0.11, height, 0.12), Color(0.43, 0.31, 0.20))
		post.material_override = wood
	var doors := MeshFactory.add_box(root, Vector3(0, 0.66, 0.90), Vector3(1.10, 1.26, 0.10), Color(0.26, 0.19, 0.13))
	doors.name = "warehouse_loading_doors"
	if level >= 3:
		var loft := MeshFactory.add_box(root, Vector3(0, height - 0.35, 0.91), Vector3(0.64, 0.48, 0.10), Color(0.25, 0.20, 0.14))
		loft.name = "warehouse_grain_loft"
	if level >= 6:
		for x in [-1.25, 1.25]:
			var pier := MeshFactory.add_box(root, Vector3(x, 0.75, 0.72), Vector3(0.28, 1.5, 0.38), Color(0.68, 0.64, 0.53))
			pier.material_override = stone
	if level >= 10:
		var dormer := MeshFactory.add_box(root, Vector3(0, height + 0.48, 0.60), Vector3(0.82, 0.90, 0.72), Color(0.70, 0.65, 0.51))
		dormer.name = "warehouse_hoist_dormer"
		dormer.material_override = stone
		var cap := MeshFactory.add_prism(root, Vector3(0, height + 1.08, 0.60), Vector3(1.02, 0.38, 0.92), Color(0.35, 0.40, 0.39))
		cap.material_override = roof.material_override


static func _farm(root: Node3D, tier: int, dense: bool) -> void:
	# The front is the working field. Its low perimeter fence belongs to the
	# controller; a second wall here ran directly through the growing plants.
	add_piece(root, "tree-log", Vector3(-0.85, 0.06, 0.85), 90, 0.7)
	# Timber barn with a tiled roof, open door and loft window.
	var barn := MeshFactory.add_box(root, Vector3(-0.15, 0.78, -0.35), Vector3(2.15, 1.45, 1.65), Color(0.58, 0.40, 0.22))
	barn.material_override = ArtMaterials.wood(Color(0.58, 0.40, 0.22), "med")
	var barn_roof := MeshFactory.add_prism(root, Vector3(-0.15, 1.72, -0.35), Vector3(2.55, 0.78, 1.95), Color(0.52, 0.18, 0.12))
	barn_roof.material_override = ArtMaterials.roof(Color(0.55, 0.18, 0.12), "med")
	MeshFactory.add_box(root, Vector3(-0.15, 0.58, 0.48), Vector3(0.62, 1.05, 0.10), Color(0.24, 0.14, 0.07))
	var loft := MeshFactory.add_box(root, Vector3(-0.15, 1.28, 0.48), Vector3(0.38, 0.32, 0.08), Color(0.16, 0.28, 0.34))
	loft.material_override = ArtMaterials.stone(Color(0.18, 0.30, 0.36), "med")
	var trough := MeshFactory.add_box(root, Vector3(1.15, 0.22, 0.85), Vector3(0.95, 0.28, 0.42), Color(0.36, 0.24, 0.12))
	trough.material_override = ArtMaterials.wood(Color(0.36, 0.24, 0.12), "med")
	if dense:
		for i in 2:
			var sack := MeshFactory.add_sphere(root, Vector3(-1.35, 0.22, -0.65 + i * 0.4), 0.22, Color(0.67, 0.55, 0.35))
			sack.scale = Vector3(0.8, 1.2, 0.8)
		add_piece(root, "rocks-small", Vector3(-1.45, 0, 0.1), 25, 0.55)
	if tier >= 2:
		add_piece(root, "flag-pennant", Vector3(0.85, 2.05, -0.85), 0, 0.8)
		MeshFactory.add_cyl(root, Vector3(-1.15, 0.75, 0.55), 0.48, 1.35, Color(0.62, 0.5, 0.22))
		MeshFactory.add_cone(root, Vector3(-1.15, 1.58, 0.55), 0.58, 0.48, Color(0.5, 0.2, 0.12))


static func _lumber(root: Node3D, _tier: int, dense: bool) -> void:
	add_piece(root, "tree-large", Vector3(-0.7, 0, 0.2))
	add_piece(root, "tree-log", Vector3(0.8, 0, 0.4), 90)
	add_piece(root, "tree-log", Vector3(0.9, 0, -0.3), 70)
	add_piece(root, "wall-narrow-wood", Vector3(0, 0, -1.1), 0)
	add_piece(root, "tree-trunk", Vector3(-1.25, 0, -0.65), 90, 0.9)
	MeshFactory.add_box(root, Vector3(0.15, 0.55, -0.15), Vector3(1.35, 1.05, 1.05), MeshFactory.WOOD)
	MeshFactory.add_box(root, Vector3(0.15, 1.12, -0.15), Vector3(1.55, 0.12, 1.22), Color(0.32, 0.2, 0.1))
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
	var ore := MeshFactory.GOLD if gold else Color(0.55, 0.58, 0.64)
	for p in [Vector3(0.55, 0.18, 0.55), Vector3(0.85, 0.14, 0.15), Vector3(0.25, 0.12, 0.85)]:
		var nugget := MeshFactory.add_box(root, p, Vector3(0.22, 0.16, 0.22), ore, Vector3.ZERO, 0.45 if gold else 0.25)
		if gold:
			nugget.material_override = MeshFactory.mat(ore, 0.55, 0.32, Color(0.8, 0.55, 0.12))



static func _add_facade_joinery_and_roof_finish(root: Node3D, id: String, tier: int, level: int, quality: String) -> void:
	# Restrained, building-specific carpentry and roof finishing. All pieces are
	# static visual dressing and stay outside doors, windows and walkable areas.
	if quality == "low":
		return
	var timber := ArtMaterials.wood(Color(0.34, 0.22, 0.13), quality)
	var timber_light := ArtMaterials.wood(Color(0.48, 0.32, 0.19), quality)
	var roof_mat := ArtMaterials.roof(Color(0.48, 0.19, 0.13), quality)
	if id == "farm":
		# Barn front frame: corner posts and a lintel leave the central door clear.
		for post_index in range(2):
			var x: float = [-1.18, 0.88][post_index]
			var post := MeshFactory.add_box(root, Vector3(x, 0.78, 0.555), Vector3(0.105, 1.50, 0.105), Color(0.34, 0.22, 0.13))
			post.name = "farm_barn_front_timber_post_%s" % ("left" if post_index == 0 else "right")
			post.material_override = timber
		var header := MeshFactory.add_box(root, Vector3(-0.15, 1.48, 0.56), Vector3(1.98, 0.12, 0.12), Color(0.34, 0.22, 0.13))
		header.name = "farm_barn_front_timber_header"
		header.material_override = timber_light
		var door_lintel := MeshFactory.add_box(root, Vector3(-0.15, 1.18, 0.60), Vector3(0.82, 0.10, 0.12), Color(0.34, 0.22, 0.13))
		door_lintel.name = "farm_barn_door_lintel"
		door_lintel.material_override = timber
		for side in [-1.0, 1.0]:
			var eave := MeshFactory.add_box(root, Vector3(side * 1.40, 1.48, -0.35), Vector3(0.12, 0.10, 2.12), Color(0.34, 0.22, 0.13))
			eave.name = "farm_barn_roof_eave"
			eave.material_override = timber
		var ridge := MeshFactory.add_box(root, Vector3(-0.15, 2.08, -0.35), Vector3(0.12, 0.10, 1.88), Color(0.34, 0.22, 0.13))
		ridge.name = "farm_barn_roof_ridge"
		ridge.material_override = roof_mat
	elif id == "barracks":
		var hall_h := 1.42 + 0.42 * (float(clampi(level, 1, 10) - 1) / 9.0)
		for post_index in range(2):
			var x: float = [-1.72, 0.82][post_index]
			var post := MeshFactory.add_box(root, Vector3(x, hall_h * 0.5, 0.535), Vector3(0.12, hall_h, 0.12), Color(0.34, 0.22, 0.13))
			post.name = "barracks_hall_front_timber_post_%s" % ("left" if post_index == 0 else "right")
			post.material_override = timber
		var fascia := MeshFactory.add_box(root, Vector3(-0.45, hall_h + 0.12, 0.55), Vector3(2.62, 0.12, 0.14), Color(0.34, 0.22, 0.13))
		fascia.name = "barracks_hall_roof_fascia"
		fascia.material_override = timber_light
		var ridge := MeshFactory.add_box(root, Vector3(-0.45, hall_h + 0.70, -0.35), Vector3(0.12, 0.09, 1.82), Color(0.34, 0.22, 0.13))
		ridge.name = "barracks_hall_roof_ridge"
		ridge.material_override = roof_mat
		if tier >= 3:
			for x in [-1.55, 0.65]:
				var stone_quoin := MeshFactory.add_box(root, Vector3(x, 0.68, 0.575), Vector3(0.22, 1.30, 0.16), Color(0.70, 0.64, 0.54))
				stone_quoin.name = "barracks_stone_front_quoin"
				stone_quoin.material_override = ArtMaterials.stone(Color(0.72, 0.66, 0.56), quality)
	elif id in ["warehouse", "academy"]:
		# The tower-based civic buildings receive a readable stone plinth and
		# restrained corner blocks without obscuring the imported doors/windows.
		var plinth := MeshFactory.add_box(root, Vector3(0, 0.16, 0), Vector3(2.72, 0.22, 2.72), Color(0.62, 0.56, 0.46))
		plinth.name = "%s_stone_plinth" % id
		plinth.material_override = ArtMaterials.stone(Color(0.68, 0.62, 0.52), quality)
		for x in [-1.22, 1.22]:
			for z in [-1.22, 1.22]:
				var block := MeshFactory.add_box(root, Vector3(x, 0.42, z), Vector3(0.22, 0.42, 0.22), Color(0.74, 0.68, 0.58))
				block.name = "%s_corner_stone" % id
				block.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)


static func _character_mesh_instances(n: Node) -> Array:
	var result: Array = []
	if n is MeshInstance3D:
		result.append(n)
	result.append_array(n.find_children("*", "MeshInstance3D", true, false))
	return result


static func _fallback_character_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "fallback_character_surface"
	mat.albedo_color = Color.WHITE
	var albedo := load("res://assets/models/malek/shared_character_atlas.png") as Texture2D
	var normal := load("res://assets/models/malek/shared_character_normal_atlas.png") as Texture2D
	if albedo != null:
		mat.albedo_texture = albedo
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.28
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.0
	mat.roughness = 0.84
	return mat


static func _tune_imported_materials(n: Node) -> void:
	# Imported GLTF ArrayMesh resources are shared by PackedScene instances.
	# Per-instance overrides alone leave the shared base surface material/RID
	# attached to the imported resource. GLES3 can then query a stale/null RID
	# during instance teardown, so every runtime instance gets its own mesh.
	#
	# The materials themselves are NOT per instance any more: the tuned surface
	# materials are cached per source-material RID. Twenty identical soldiers
	# therefore share six material resources (one per glTF surface family)
	# instead of 120 duplicates, which is what made mass spawns hitch.
	if n == null:
		return
	for item in _character_mesh_instances(n):
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var source_mesh := mi.mesh
		var isolated_mesh := source_mesh.duplicate(true) as Mesh
		if isolated_mesh == null:
			push_error("ModelLibrary: failed to isolate imported mesh for " + str(mi.name))
			continue
		mi.mesh = isolated_mesh
		for surface_index in range(isolated_mesh.get_surface_count()):
			# Read the material from the *source* mesh: its RID is stable across
			# every instance of the same PackedScene, so the cache hits.
			var active: Material = source_mesh.surface_get_material(surface_index)
			if active == null:
				active = mi.get_active_material(surface_index)
			var mat := _tuned_surface_material(active, isolated_mesh, surface_index)
			isolated_mesh.surface_set_material(surface_index, mat)
			mi.set_surface_override_material(surface_index, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _tuned_surface_material(active: Material, mesh: Mesh, surface_index: int) -> StandardMaterial3D:
	var source := active as StandardMaterial3D
	var cache_key := 0
	var has_color := false
	if mesh != null:
		var arrays := mesh.surface_get_arrays(surface_index)
		has_color = arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] is PackedColorArray \
			and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
	if source != null:
		cache_key = source.get_rid().get_id()
		var full_key := "%d|%d" % [cache_key, 1 if has_color else 0]
		if _surface_mat_cache.has(full_key):
			return _surface_mat_cache[full_key]
		var mat := source.duplicate(true) as StandardMaterial3D
		_apply_surface_profile(mat, has_color)
		_surface_mat_cache[full_key] = mat
		return mat
	var fallback := _fallback_character_material()
	fallback.vertex_color_use_as_albedo = has_color
	return fallback


static func _keep_normal_scale(mat: StandardMaterial3D, low: float, high: float) -> void:
	# The generator bakes per-family normal strengths (fabric/leather run hot so
	# weave and grain survive the screen door at ~100 px, forged plates run cool
	# so highlights do not shimmer at distance). Only adjust when a normal map is
	# actually bound; otherwise the value would be inert noise.
	if mat.normal_texture == null:
		return
	mat.normal_scale = clampf(mat.normal_scale, low, high)


static func _apply_surface_profile(mat: StandardMaterial3D, has_color: bool) -> void:
	# Trust the generator calibration (malek_geom surface_profiles). The old code
	# pushed forged armour to metallic 0.72 / roughness 0.36 and gold to 0.78 /
	# 0.30, which clips plate highlights to featureless white under the single
	# GLES3 directional light. Clamp instead of overdriving.
	mat.vertex_color_use_as_albedo = has_color
	var key := mat.resource_name.to_lower()
	if "organic_surface" in key or "skin" in key or "flesh" in key:
		mat.metallic = 0.0
		mat.roughness = maxf(mat.roughness, 0.86)
		_keep_normal_scale(mat, 0.24, 0.30)
	elif "fabric_surface" in key or "cloth" in key or "fur" in key or "horse" in key:
		mat.metallic = 0.0
		mat.roughness = maxf(mat.roughness, 0.86)
		_keep_normal_scale(mat, 0.72, 0.82)
	elif "leather_surface" in key or "leather" in key:
		mat.metallic = minf(mat.metallic, 0.02)
		mat.roughness = maxf(mat.roughness, 0.78)
		_keep_normal_scale(mat, 0.58, 0.66)
	elif "gold_surface" in key or "gold" in key:
		mat.metallic = minf(mat.metallic, 0.66)
		mat.roughness = maxf(mat.roughness, 0.42)
		_keep_normal_scale(mat, 0.20, 0.26)
	elif "gem_surface" in key:
		mat.metallic = minf(mat.metallic, 0.12)
		mat.roughness = maxf(mat.roughness, 0.28)
		_keep_normal_scale(mat, 0.10, 0.16)
	elif "forged_surface" in key or "steel" in key or "mail" in key or "iron" in key or "bronze" in key or "scale" in key:
		mat.metallic = minf(mat.metallic, 0.62)
		mat.roughness = maxf(mat.roughness, 0.45)
		_keep_normal_scale(mat, 0.42, 0.50)
	else:
		mat.roughness = clampf(mat.roughness if mat.roughness > 0.05 else 0.55, 0.42, 0.84)
		mat.metallic = clampf(mat.metallic, 0.0, 0.62)
	# A tight rim keeps troops from merging into the ground without a second
	# light (GLES3 drops a second DirectionalLight3D).
	mat.rim_enabled = true
	mat.rim = 0.32
	mat.rim_tint = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR


static func apply_neutral_vertex_alpha(n: Node) -> void:
	# Compatibility guard for older GLBs whose COLOR_0 alpha was used as a
	# faction mask. Current assets keep opacity in COLOR_0.a and store dye in UV2.
	if n == null:
		return
	for item in _character_mesh_instances(n):
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.mesh is ArrayMesh):
			continue
		var source := mi.mesh as ArrayMesh
		var source_surfaces: Array = []
		var changed := false
		for surface_index in range(source.get_surface_count()):
			var arrays: Array = source.surface_get_arrays(surface_index)
			if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				for color_index in range(colors.size()):
					var color := colors[color_index]
					if color.a < 0.999:
						colors[color_index] = Color(color.r, color.g, color.b, 1.0)
						changed = true
				arrays[Mesh.ARRAY_COLOR] = colors
			source_surfaces.append(arrays)
		if not changed:
			continue
		var rebuilt := ArrayMesh.new()
		for surface_index in range(source_surfaces.size()):
			rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface_index), source_surfaces[surface_index])
			var active := mi.get_active_material(surface_index)
			if active != null:
				rebuilt.surface_set_material(surface_index, active)
		rebuilt.resource_name = source.resource_name + "_opaque"
		mi.mesh = rebuilt

static func _pristine_surface_materials(mi: MeshInstance3D) -> Array:
	# Remember the tuned per-surface overrides once so progressive grime always
	# derives from the clean material instead of stacking darkening on darkening.
	var count := mi.mesh.get_surface_count()
	var pristine: Array = mi.get_meta("pristine_mats", [])
	if pristine.size() == count:
		return pristine
	pristine = []
	for surface_index in range(count):
		var base := mi.get_surface_override_material(surface_index)
		if base == null:
			base = mi.mesh.surface_get_material(surface_index)
		pristine.append(base)
	mi.set_meta("pristine_mats", pristine)
	return pristine


static func apply_battle_grime(n: Node, ratio: float) -> void:
	# Progressive damage read: a squad at full strength is clean, a squad at a
	# third is bloodied, a squad about to break is battered. The step is cached
	# on the node, so this costs one integer compare in the common case and a
	# whole army shares at most four darkened variants per surface family.
	if n == null:
		return
	var step := clampi(3 - int(round(clampf(ratio, 0.0, 1.0) * 3.0)), 0, 3)
	if int(n.get_meta("grime_step", -1)) == step:
		return
	n.set_meta("grime_step", step)
	var tint: Color = GRIME_TINTS[step]
	for item in _character_mesh_instances(n):
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var pristine := _pristine_surface_materials(mi)
		for surface_index in range(mi.mesh.get_surface_count()):
			var base := pristine[surface_index] as StandardMaterial3D
			if base == null:
				continue
			# Never grime the unshaded/alpha props (blob shadow, team ring).
			if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
					or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if step == 0:
				mi.set_surface_override_material(surface_index, base)
				continue
			var key := "%d|%d" % [base.get_rid().get_id(), step]
			var cached: StandardMaterial3D = _grime_cache.get(key, null)
			if cached == null:
				cached = base.duplicate() as StandardMaterial3D
				cached.albedo_color = Color(tint.r, tint.g, tint.b, base.albedo_color.a)
				cached.roughness = clampf(base.roughness + 0.05 * float(step), 0.0, 0.99)
				_grime_cache[key] = cached
			mi.set_surface_override_material(surface_index, cached)


static func apply_hero_prestige(n: Node, team: int) -> void:
	# Limited gem emission only: glow stays off, no second directional light and
	# no dynamic lights are created, so this survives GLES3 forward rendering.
	if n == null:
		return
	var glow := Color(1.0, 0.80, 0.34) if team == 0 else Color(1.0, 0.34, 0.28)
	for item in _character_mesh_instances(n):
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var pristine := _pristine_surface_materials(mi)
		for surface_index in range(mi.mesh.get_surface_count()):
			var base := pristine[surface_index] as StandardMaterial3D
			if base == null or not ("gem" in base.resource_name.to_lower()):
				continue
			var key := "%d|%d" % [base.get_rid().get_id(), team]
			var cached: StandardMaterial3D = _prestige_cache.get(key, null)
			if cached == null:
				cached = base.duplicate() as StandardMaterial3D
				cached.emission_enabled = true
				cached.emission = glow
				cached.emission_energy_multiplier = 0.55
				_prestige_cache[key] = cached
			mi.set_surface_override_material(surface_index, cached)


static func apply_team_tint(n: Node, team: int) -> void:
	# Faction dye weights live in TEXCOORD_1.x. COLOR_0.a is reserved for
	# opacity by glTF, so it is always normalized to 1 and never doubles as a mask.
	# Rebuild full surface arrays to preserve UVs, normals, skin joints and weights.
	if n == null:
		return
	var team_col := Color(0.12, 0.34, 0.78) if team == 0 else Color(0.78, 0.12, 0.12)
	for item in n.find_children("*", "MeshInstance3D", true, false):
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.mesh is ArrayMesh):
			continue
		var src := mi.mesh
		if src.get_surface_count() < 1:
			continue
		# One dyed mesh per (source mesh, team) is shared by every unit of that
		# faction. Rebuilding the arrays per instance was the biggest per-spawn
		# stall in a 40-unit melee; a cache hit is now a single assignment.
		var mesh_key := "%d|%d" % [src.get_rid().get_id(), team]
		var cached_mesh: ArrayMesh = _dyed_cache.get(mesh_key, null)
		if cached_mesh != null:
			mi.mesh = cached_mesh
			continue
		var source_surfaces: Array = []
		var has_dye_mask := false
		for surface_index in range(src.get_surface_count()):
			var arrays: Array = src.surface_get_arrays(surface_index)
			if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				var source_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				var dye_weights := PackedVector2Array()
				if arrays.size() > Mesh.ARRAY_TEX_UV2 and arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
					dye_weights = arrays[Mesh.ARRAY_TEX_UV2]
				var dyed := PackedColorArray()
				dyed.resize(source_colors.size())
				for vertex_index in range(source_colors.size()):
					var c := source_colors[vertex_index]
					var weight := clampf(dye_weights[vertex_index].x, 0.0, 1.0) if dye_weights.size() == source_colors.size() else clampf(c.a, 0.0, 1.0)
					var rgb := Color(c.r, c.g, c.b)
					if weight > 0.001:
						rgb = rgb.lerp(team_col, weight * 0.90)
						has_dye_mask = true
					dyed[vertex_index] = Color(rgb.r, rgb.g, rgb.b, 1.0)
				arrays[Mesh.ARRAY_COLOR] = dyed
			source_surfaces.append(arrays)
		if not has_dye_mask:
			continue
		var rebuilt := ArrayMesh.new()
		rebuilt.resource_name = src.resource_name
		for surface_index in range(source_surfaces.size()):
			var surface_arrays: Array = source_surfaces[surface_index]
			# GLB-authored character surfaces are triangles. Avoid primitive-mesh APIs.
			rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
			var active := mi.get_active_material(surface_index)
			var surface_mat: StandardMaterial3D
			if active is StandardMaterial3D:
				surface_mat = (active as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				surface_mat = _fallback_character_material()
			surface_mat.vertex_color_use_as_albedo = true
			rebuilt.surface_set_material(surface_index, surface_mat)
		_dyed_cache[mesh_key] = rebuilt
		mi.mesh = rebuilt


static func _polish_kenney_piece(n: Node) -> void:
	if n == null:
		return
	var meshes := n.find_children("*", "MeshInstance3D", true, false)
	for item in meshes:
		var mi := item as MeshInstance3D
		if mi == null:
			continue
		var mat := mi.material_override as StandardMaterial3D
		if mat == null:
			var active := mi.get_active_material(0)
			if active is StandardMaterial3D:
				mat = (active as StandardMaterial3D).duplicate() as StandardMaterial3D
				mi.material_override = mat
		if mat == null:
			continue
		mat.roughness = 0.84
		mat.metallic = minf(mat.metallic, 0.08)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _texturize_building(root: Node3D, quality: String) -> void:
	if root == null:
		return
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for item in meshes:
		var mi := item as MeshInstance3D
		if mi == null:
			continue
		var mat := mi.material_override as StandardMaterial3D
		if mat == null:
			continue
		if mat.albedo_texture != null:
			continue
		# Emissive and translucent materials are deliberate (lantern glass, brazier
		# fire, the wall-junction AO strips): re-materialising them from a flat
		# colour would drop the glow and paint over the shadow.
		if mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		mi.material_override = ArtMaterials.from_color(mat.albedo_color, quality, mat.metallic)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality != "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _packed(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is PackedScene:
		_cache[path] = res
		return res
	return null


static func _clip_basename(clip: String) -> String:
	var normalized := str(clip).to_lower()
	var slash := normalized.get_slice("/", normalized.get_slice_count("/") - 1)
	return slash.get_slice("|", slash.get_slice_count("|") - 1)


static func idle_animation_name(ap: AnimationPlayer) -> String:
	if ap == null:
		return ""
	for clip in ap.get_animation_list():
		var base := _clip_basename(str(clip))
		if base == "idle" or base == "idle_a" or base == "malek/idle":
			return str(clip)
	return ""


static func walk_animation_name(ap: AnimationPlayer) -> String:
	if ap == null:
		return ""
	for clip in ap.get_animation_list():
		var base := _clip_basename(str(clip))
		if base == "walk" or base == "walking_a" or base == "trot" or base == "malek/walk":
			return str(clip)
	return ""


static func play_locomotion(n: Node, moving: bool) -> bool:
	var ap := find_anim(n)
	if ap == null:
		return false
	var clip := walk_animation_name(ap) if moving else idle_animation_name(ap)
	if clip == "":
		clip = idle_animation_name(ap)
	if clip != "" and ap.current_animation != clip:
		ap.play(clip)
	return true


static func run_animation_name(ap: AnimationPlayer) -> String:
	if ap != null:
		for clip in ap.get_animation_list():
			if _clip_basename(str(clip)) == "run":
				return str(clip)
	return walk_animation_name(ap)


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


static func _loop_clips(n: Node) -> void:
	var ap := find_anim(n)
	if ap == null:
		return
	for lib_name in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lib_name)
		if lib == null:
			continue
		for clip in lib.get_animation_list():
			var a := lib.get_animation(clip)
			if a == null:
				continue
			var lower := str(clip).to_lower()
			if lower.ends_with("idle") or lower.ends_with("walk") or lower.ends_with("run") or lower.ends_with("trot") or lower.ends_with("victory"):
				a.loop_mode = Animation.LOOP_LINEAR
			else:
				a.loop_mode = Animation.LOOP_NONE


static func _add_ashlar_facade_joints(root: Node3D, keep_h: float, tier: int, quality: String) -> void:
	var width := 2.7 if tier == 1 else 3.25
	var rows := 4 if quality == "low" else 5
	for row in range(1, rows):
		var y := keep_h * float(row) / float(rows)
		var horizontal := MeshFactory.add_box(root, Vector3(0, y, 0.674), Vector3(width - 0.12, 0.022, 0.018), Color(0.34, 0.31, 0.27))
		horizontal.name = "castle_keep_mortar_joint"
		for col in range(1, 5):
			if (row + col) % 2 == 0:
				var x := -width * 0.5 + width * float(col) / 5.0
				var vertical := MeshFactory.add_box(root, Vector3(x, y - keep_h / float(rows) * 0.48, 0.676), Vector3(0.018, keep_h / float(rows) * 0.92, 0.018), Color(0.36, 0.32, 0.28))
				vertical.name = "castle_keep_mortar_joint"
	if quality == "high":
		for i in range(8):
			var weather_mark := MeshFactory.add_box(root, Vector3(-width * 0.42 + float(i) * width * 0.12, 0.16 + float(i % 3) * 0.11, 0.681), Vector3(0.07, 0.018, 0.012), Color(0.53, 0.49, 0.42))
			weather_mark.name = "castle_keep_stone_weathering"


static func _add_keep_roof_tiles(root: Node3D, keep_h: float, tier: int, quality: String) -> void:
	if quality == "low":
		return
	var width := 3.2 if tier == 1 else 3.8
	for side in [-1.0, 1.0]:
		for row in range(3):
			var z_offset := 0.28 + float(row) * 0.34
			var z: float = -0.55 + side * z_offset
			var y := keep_h + 1.12 - z_offset * 0.34
			for col in range(5):
				var x := -width * 0.38 + float(col) * width * 0.19
				var tile := MeshFactory.add_box(root, Vector3(x, y, z), Vector3(width * 0.17, 0.055, 0.39), Color(0.62, 0.18, 0.13), Vector3(side * 27.0, 0, 0))
				tile.name = "castle_keep_roof_tile"
				tile.material_override = ArtMaterials.roof(Color(0.68 + float((row + col) % 2) * 0.035, 0.19, 0.14), quality)



static func _add_settlement_signature(root: Node3D, id: String, tier: int, level: int, quality: String) -> void:
	# Distinct, gameplay-readable silhouettes for the settlement's core services.
	# Details are deliberately placed around the footprint edges to avoid hiding doors.
	var timber := ArtMaterials.wood(Color(0.34, 0.21, 0.12), quality)
	var stone := ArtMaterials.stone(Color(0.58, 0.54, 0.46), quality)
	var metal := ArtMaterials.metal(Color(0.42, 0.45, 0.48), quality)
	match id:
		"barracks":
			var rack := MeshFactory.add_box(root, Vector3(0, 0.92, -1.48), Vector3(1.85, 0.10, 0.12), MeshFactory.WOOD)
			rack.name = "barracks_weapon_rack"
			rack.material_override = timber
			for i in range(3):
				var spear := MeshFactory.add_cyl(root, Vector3(-0.62 + float(i) * 0.62, 1.40, -1.48), 0.035, 0.92, Color(0.46, 0.32, 0.18), Vector3(0, 0, 4.0))
				spear.name = "barracks_training_spear"
				var tip := MeshFactory.add_cone(root, Vector3(-0.62 + float(i) * 0.62, 1.91, -1.48), 0.075, 0.22, Color(0.56, 0.59, 0.62))
				tip.name = "barracks_spear_tip"
				tip.material_override = metal
		"farm":
			var channel := MeshFactory.add_box(root, Vector3(1.42, 0.055, -0.30), Vector3(0.16, 0.07, 2.35), Color(0.24, 0.34, 0.24))
			channel.name = "farm_irrigation_channel"
			channel.material_override = ArtMaterials.from_color(Color(0.22, 0.42, 0.46), quality)
			for row in range(3):
				var furrow := MeshFactory.add_box(root, Vector3(-1.05 + float(row) * 0.48, 0.045, -1.62), Vector3(0.10, 0.035, 1.15), Color(0.32, 0.24, 0.14))
				furrow.name = "farm_crop_furrow"
		"lumber":
			for side in [-1.0, 1.0]:
				var leg := MeshFactory.add_box(root, Vector3(0.92 + side * 0.40, 0.48, -1.30), Vector3(0.10, 0.90, 0.10), MeshFactory.WOOD, Vector3(0, 0, side * 12.0))
				leg.name = "lumber_sawhorse_leg"
				leg.material_override = timber
			var beam := MeshFactory.add_box(root, Vector3(0.92, 0.92, -1.30), Vector3(1.10, 0.12, 0.14), MeshFactory.WOOD)
			beam.name = "lumber_sawhorse_beam"
			beam.material_override = timber
			var blade := MeshFactory.add_box(root, Vector3(0.92, 0.70, -1.37), Vector3(0.72, 0.025, 0.025), Color(0.58, 0.61, 0.64))
			blade.name = "lumber_saw_blade"
			blade.material_override = metal
		"quarry":
			for row in range(2):
				for col in range(2):
					var block := MeshFactory.add_box(root, Vector3(-1.18 + float(col) * 0.54, 0.20 + float(row) * 0.38, -1.42), Vector3(0.48, 0.34, 0.42), Color(0.55 + float(col) * 0.035, 0.56, 0.57), Vector3(0, float(row * 7 + col * 11), 0))
					block.name = "quarry_cut_stone_block"
					block.material_override = stone
			var chisel := MeshFactory.add_cyl(root, Vector3(1.35, 0.34, -1.30), 0.045, 0.72, Color(0.46, 0.48, 0.50), Vector3(0, 0, 18))
			chisel.name = "quarry_stone_chisel"
			chisel.material_override = metal
		"iron_mine", "gold_mine":
			var rail_color := Color(0.36, 0.38, 0.40) if id == "iron_mine" else Color(0.58, 0.43, 0.18)
			for side in [-1.0, 1.0]:
				var rail := MeshFactory.add_box(root, Vector3(side * 0.42, 0.09, 1.30), Vector3(0.055, 0.08, 1.45), rail_color)
				rail.name = "mine_rail"
				rail.material_override = metal
			for sleeper in range(4):
				var tie := MeshFactory.add_box(root, Vector3(0, 0.045, 0.72 + float(sleeper) * 0.38), Vector3(1.08, 0.07, 0.13), MeshFactory.WOOD)
				tie.name = "mine_track_sleeper"
				tie.material_override = timber
			var lintel := MeshFactory.add_box(root, Vector3(0, 2.05, -1.18), Vector3(2.80, 0.18, 0.18), MeshFactory.WOOD)
			lintel.name = "mine_timber_portal_lintel"
			lintel.material_override = timber
		"warehouse":
			var ramp := MeshFactory.add_prism(root, Vector3(0, 0.12, 2.03), Vector3(2.25, 0.20, 0.75), Color(0.48, 0.37, 0.25), Vector3(-8, 0, 0))
			ramp.name = "warehouse_loading_ramp"
			ramp.material_override = timber
			var sign := MeshFactory.add_box(root, Vector3(0, 2.08, 1.93), Vector3(1.15, 0.46, 0.08), Color(0.30, 0.19, 0.11))
			sign.name = "warehouse_trade_sign"
			sign.material_override = timber
			MeshFactory.add_box(root, Vector3(0, 2.08, 1.985), Vector3(0.70, 0.08, 0.025), MeshFactory.GOLD)
		"academy":
			var support := MeshFactory.add_cyl(root, Vector3(-1.28, 1.05, -1.25), 0.045, 1.75, MeshFactory.WOOD, Vector3(0, 0, -18))
			support.name = "academy_observatory_support"
			support.material_override = timber
			var tube := MeshFactory.add_cyl(root, Vector3(-1.28, 1.82, -1.25), 0.12, 0.82, Color(0.55, 0.43, 0.24), Vector3(0, 0, 70))
			tube.name = "academy_brass_telescope"
			tube.material_override = metal
			MeshFactory.add_sphere(root, Vector3(-1.55, 2.16, -1.25), 0.12, Color(0.30, 0.58, 0.72), 0.25).name = "academy_lens"
		"hospital":
			var canopy := MeshFactory.add_box(root, Vector3(-1.32, 1.62, 1.55), Vector3(1.10, 0.10, 0.70), Color(0.78, 0.78, 0.68))
			canopy.name = "hospital_entry_canopy"
			canopy.material_override = ArtMaterials.cloth(Color(0.80, 0.80, 0.72), quality)
			for side in [-1.0, 1.0]:
				var support := MeshFactory.add_cyl(root, Vector3(-1.32 + side * 0.48, 0.78, 1.78), 0.045, 1.55, MeshFactory.WOOD)
				support.name = "hospital_canopy_support"
				support.material_override = timber
		"workshop":
			var bench := MeshFactory.add_box(root, Vector3(-1.25, 0.55, -1.28), Vector3(1.05, 0.16, 0.58), MeshFactory.WOOD)
			bench.name = "workshop_workbench"
			bench.material_override = timber
			for i in range(3):
				var tool := MeshFactory.add_cyl(root, Vector3(-1.55 + float(i) * 0.30, 0.92, -1.28), 0.035, 0.58, Color(0.48, 0.51, 0.54), Vector3(0, 0, 90))
				tool.name = "workshop_hanging_tool"
				tool.material_override = metal
		"hero_hall":
			var plinth := MeshFactory.add_box(root, Vector3(0, 0.22, -1.58), Vector3(1.25, 0.40, 0.45), Color(0.65, 0.55, 0.34))
			plinth.name = "hero_hall_hero_pedestal"
			plinth.material_override = ArtMaterials.stone(Color(0.68, 0.58, 0.40), quality)
			MeshFactory.add_sphere(root, Vector3(0, 0.72, -1.58), 0.22, MeshFactory.GOLD, 0.45).name = "hero_hall_royal_emblem"


	# Upgrade tiers must be visible in the world, not only in the building scale.
	# Tier 2 adds dressed stone cornerwork; tier 3 finishes the roofline with
	# forged finials. The pieces stay close to the footprint and clear entrances.
	if tier >= 2 and id not in ["walls", "training_grounds", "castle"]:
		for side_x in [-1.0, 1.0]:
			for side_z in [-1.0, 1.0]:
				var quoin := MeshFactory.add_box(root, Vector3(side_x * 1.52, 0.28, side_z * 1.52), Vector3(0.30, 0.42, 0.30), Color(0.78, 0.72, 0.61))
				quoin.name = "building_tier2_stone_quoin"
				quoin.material_override = ArtMaterials.stone(Color(0.80, 0.74, 0.63), quality)
	if tier >= 3 and id not in ["walls", "training_grounds", "castle"]:
		for side_x in [-1.0, 1.0]:
			for side_z in [-1.0, 1.0]:
				var finial := MeshFactory.add_cone(root, Vector3(side_x * 1.48, 2.18, side_z * 1.34), 0.12, 0.30, MeshFactory.GOLD)
				finial.name = "building_tier3_roof_finial"
				finial.material_override = ArtMaterials.metal(MeshFactory.GOLD, quality)


	# Higher upgrades gain recognizable heraldic identity as the settlement grows.
	if level >= 4 and id not in ["walls", "training_grounds", "castle"]:
		for side_x in [-1.0, 1.0]:
			var shield := MeshFactory.add_box(root, Vector3(side_x * 1.68, 1.34, -0.22), Vector3(0.10, 0.52, 0.42), Color(0.10, 0.30, 0.52))
			shield.name = "building_tier4_heraldic_shield"
			shield.material_override = ArtMaterials.cloth(Color(0.12, 0.34, 0.54), quality)
			var boss := MeshFactory.add_sphere(root, Vector3(side_x * 1.75, 1.34, -0.22), 0.085, MeshFactory.GOLD, 0.35)
			boss.name = "building_tier4_shield_boss"
			boss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if level >= 7 and id not in ["walls", "training_grounds", "castle"]:
		for side_x in [-1.0, 1.0]:
			var banner := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
			banner.name = "building_tier7_upgrade_banner"
			banner.position = Vector3(side_x * 1.22, 2.42, -1.18)
			banner.scale = Vector3(0.58, 0.58, 0.58)
			root.add_child(banner)


static func _add_architectural_finish(root: Node3D, id: String, tier: int, quality: String) -> void:
	# Shared architectural language across the settlement: raised stone plinths,
	# timber framing, window surrounds, and proper roof-edge trim.

	# Raised ashlar footing: a believable load-bearing base around each small structure.
	if id not in ["walls", "training_grounds", "castle"]:
		var footing := ArtMaterials.stone(Color(0.48, 0.46, 0.42), quality)
		for side in [-1.0, 1.0]:
			var front_back := MeshFactory.add_box(root, Vector3(0, 0.16, side * 1.68), Vector3(3.62, 0.22, 0.22), Color(0.53, 0.51, 0.46))
			front_back.name = "building_foundation_course"
			front_back.material_override = footing
			var left_right := MeshFactory.add_box(root, Vector3(side * 1.68, 0.16, 0), Vector3(0.22, 0.22, 3.38), Color(0.53, 0.51, 0.46))
			left_right.name = "building_foundation_course"
			left_right.material_override = footing
		for side_x in [-1.0, 1.0]:
			for side_z in [-1.0, 1.0]:
				var corner := MeshFactory.add_box(root, Vector3(side_x * 1.58, 0.31, side_z * 1.58), Vector3(0.34, 0.30, 0.34), Color(0.68, 0.64, 0.56))
				corner.name = "building_foundation_corner_block"
				corner.material_override = footing
	# Timber-framed service buildings receive diagonal braces and visible joints.
	if id in ["farm", "lumber", "warehouse", "workshop"]:
		var brace_mat := ArtMaterials.wood(Color(0.30, 0.19, 0.11), quality)
		for side in [-1.0, 1.0]:
			var brace := MeshFactory.add_box(root, Vector3(side * 1.10, 0.88, 1.055), Vector3(0.105, 0.92, 0.105), Color(0.34, 0.22, 0.13), Vector3(0, 0, side * 34.0))
			brace.name = "building_timber_brace"
			brace.material_override = brace_mat
			var joint := MeshFactory.add_sphere(root, Vector3(side * 1.10, 1.27, 1.12), 0.045, MeshFactory.STEEL, 0.72)
			joint.name = "building_timber_brace_bolt"

	if id in ["barracks", "warehouse", "academy", "hospital", "workshop", "hero_hall", "watchtower", "alliance"]:
		for side in [-1.0, 1.0]:
			var pilaster := MeshFactory.add_box(root, Vector3(side * 1.48, 0.92, 0.82), Vector3(0.16, 1.84, 0.14), Color(0.83, 0.77, 0.66))
			pilaster.name = "building_stone_pilaster"
			pilaster.material_override = ArtMaterials.stone(Color(0.82, 0.76, 0.65), quality)
			var sill := MeshFactory.add_box(root, Vector3(side * 0.78, 0.82, 0.91), Vector3(0.58, 0.12, 0.16), Color(0.88, 0.81, 0.69))
			sill.name = "building_window_sill"
			sill.material_override = ArtMaterials.stone(Color(0.86, 0.79, 0.68), quality)
		if id in ["academy", "hospital", "hero_hall", "watchtower"]:
			for side in [-1.0, 1.0]:
				var window := MeshFactory.add_box(root, Vector3(side * 0.78, 1.30, 0.88), Vector3(0.34, 0.48, 0.07), Color(0.12, 0.27, 0.34))
				window.name = "building_recessed_window"
				window.material_override = ArtMaterials.stone(Color(0.18, 0.31, 0.36), quality)
				var lintel := MeshFactory.add_box(root, Vector3(side * 0.78, 1.57, 0.91), Vector3(0.48, 0.10, 0.12), Color(0.90, 0.83, 0.71))
				lintel.name = "building_window_lintel"
				lintel.material_override = ArtMaterials.stone(Color(0.88, 0.81, 0.69), quality)
				var mullion := MeshFactory.add_box(root, Vector3(side * 0.78, 1.30, 0.925), Vector3(0.045, 0.42, 0.035), Color(0.36, 0.23, 0.13))
				mullion.name = "building_window_mullion"
				mullion.material_override = ArtMaterials.wood(Color(0.36, 0.23, 0.13), quality)
				var crossbar := MeshFactory.add_box(root, Vector3(side * 0.78, 1.30, 0.928), Vector3(0.30, 0.04, 0.035), Color(0.36, 0.23, 0.13))
				crossbar.name = "building_window_crossbar"
				crossbar.material_override = ArtMaterials.wood(Color(0.36, 0.23, 0.13), quality)
		# Edge trim, not a solid slab cutting through the pitched roof.
		if id not in ["barracks", "warehouse"]:
			for side in [-1.0, 1.0]:
				var cornice := MeshFactory.add_box(root, Vector3(0, 1.94, side * 1.1), Vector3(3.35, 0.13, 0.12), Color(0.82, 0.75, 0.64))
				cornice.name = "building_roof_cornice"
				cornice.material_override = ArtMaterials.stone(Color(0.84, 0.77, 0.66), quality)
	# Visible door construction: narrow oak boards, iron straps and a forged handle.
	if id in ["barracks", "farm", "workshop"]:
		var door_x := 0.55 if id == "barracks" else -0.15
		var door_y := 0.62 if id == "barracks" else 0.58
		var door_z := 1.045 if id == "barracks" else 0.545
		for plank in range(4):
			var board := MeshFactory.add_box(root, Vector3(door_x - 0.21 + float(plank) * 0.14, door_y, door_z), Vector3(0.13, 0.96, 0.035), Color(0.31 + float(plank % 2) * 0.035, 0.19, 0.10))
			board.name = "building_oak_door_plank"
			board.material_override = ArtMaterials.wood(Color(0.34 + float(plank % 2) * 0.035, 0.20, 0.11), quality)
		for y in [door_y - 0.32, door_y + 0.30]:
			var hinge := MeshFactory.add_box(root, Vector3(door_x, y, door_z + 0.035), Vector3(0.58, 0.07, 0.035), MeshFactory.STEEL, Vector3.ZERO, 0.58)
			hinge.name = "building_door_iron_strap"
		var handle := MeshFactory.add_sphere(root, Vector3(door_x + 0.17, door_y, door_z + 0.065), 0.045, MeshFactory.GOLD, 0.65)
		handle.name = "building_door_handle"
	if id in ["farm", "lumber", "warehouse", "workshop"]:
		for side in [-1.0, 1.0]:
			var timber_post := MeshFactory.add_box(root, Vector3(side * 1.30, 0.78, 0.98), Vector3(0.12, 1.55, 0.12), Color(0.34, 0.21, 0.11))
			timber_post.name = "building_timber_post"
			timber_post.material_override = ArtMaterials.wood(Color(0.38, 0.24, 0.13), quality)
		var crossbeam := MeshFactory.add_box(root, Vector3(0, 1.48, 1.00), Vector3(2.75, 0.12, 0.14), Color(0.40, 0.25, 0.13))
		crossbeam.name = "building_timber_crossbeam"
		crossbeam.material_override = ArtMaterials.wood(Color(0.40, 0.25, 0.13), quality)
	if id in ["barracks", "academy", "hospital", "hero_hall", "watchtower"]:
		var stair_count := 3 if quality == "high" else 2
		for step in stair_count:
			var stair := MeshFactory.add_box(root, Vector3(0, 0.08 + float(step) * 0.10, 1.45 + float(step) * 0.22), Vector3(1.48, 0.16, 0.34), Color(0.70, 0.65, 0.56))
			stair.name = "building_entry_step"
			stair.material_override = ArtMaterials.stone(Color(0.76, 0.70, 0.60), quality)
	if tier >= 2 and quality == "high" and id in ["academy", "hero_hall", "watchtower"]:
		for side in [-1.0, 1.0]:
			var finial := MeshFactory.add_cone(root, Vector3(side * 1.42, 2.18, -0.82), 0.18, 0.42, MeshFactory.GOLD)
			finial.name = "building_roof_finial"
			finial.material_override = ArtMaterials.metal(MeshFactory.GOLD, quality)


static func _add_kingdom_building_art(root: Node3D, id: String, tier: int, quality: String) -> void:
	# A second, identity-focused art pass: distinctive roofline and readable
	# military/civic props, rather than repeating the same tower-kit silhouette.
	var stone := ArtMaterials.stone(Color(0.78, 0.72, 0.61), quality)
	var timber := ArtMaterials.wood(Color(0.34, 0.21, 0.12), quality)
	var gold := ArtMaterials.metal(Color(0.88, 0.68, 0.27), quality)
	if id == "barracks":
		# Crossed weapon display, shield plaques and a proper regiment banner.
		for side in [-1.0, 1.0]:
			var plaque := MeshFactory.add_box(root, Vector3(side * 1.12, 1.34, 1.16), Vector3(0.42, 0.48, 0.075), Color(0.18, 0.30, 0.38), Vector3(0, 0, side * 8.0))
			plaque.name = "barracks_regiment_shield"
			plaque.material_override = ArtMaterials.metal(Color(0.22, 0.34, 0.42), quality)
			var boss := MeshFactory.add_sphere(root, Vector3(side * 1.12, 1.34, 1.215), 0.075, MeshFactory.GOLD, 0.72)
			boss.name = "barracks_shield_boss"
		for i in range(2):
			var blade := MeshFactory.add_box(root, Vector3(-0.18 + float(i) * 0.36, 1.55, 1.19), Vector3(0.055, 0.78, 0.045), Color(0.62, 0.66, 0.70), Vector3(0, 0, -18.0 if i == 0 else 18.0))
			blade.name = "barracks_crossed_sword"
			blade.material_override = gold
		var banner := MeshFactory.make_flag(Color(0.12, 0.28, 0.42))
		banner.name = "barracks_regimental_banner"
		banner.position = Vector3(-1.72, 0, -1.35)
		banner.scale = Vector3(0.9, 1.15, 0.9)
		root.add_child(banner)
	elif id == "hero_hall":
		# A ceremonial entrance, heraldic roundel and paired royal standards.
		for side in [-1.0, 1.0]:
			var column := MeshFactory.add_cyl(root, Vector3(side * 1.28, 1.10, 1.20), 0.13, 2.20, Color(0.82, 0.76, 0.65))
			column.name = "hero_hall_royal_column"
			column.material_override = stone
			var capital := MeshFactory.add_cyl(root, Vector3(side * 1.28, 2.20, 1.20), 0.22, 0.16, Color(0.88, 0.76, 0.48))
			capital.name = "hero_hall_column_capital"
			capital.material_override = gold
			var standard := MeshFactory.make_flag(Color(0.10, 0.24, 0.48))
			standard.name = "hero_hall_royal_standard"
			standard.position = Vector3(side * 1.72, 0, -0.75)
			standard.scale = Vector3(0.88, 1.45, 0.88)
			root.add_child(standard)
		var crest := MeshFactory.add_cyl(root, Vector3(0, 2.05, 1.22), 0.32, 0.10, Color(0.90, 0.70, 0.24), Vector3(90, 0, 0))
		crest.name = "hero_hall_royal_crest"
		crest.material_override = gold
		var jewel := MeshFactory.add_sphere(root, Vector3(0, 2.05, 1.30), 0.105, Color(0.18, 0.48, 0.66), 0.62)
		jewel.name = "hero_hall_crest_jewel"
	elif id == "academy":
		# Observatory braces and a ringed roof crown distinguish the scholars' tower.
		for side in [-1.0, 1.0]:
			var brace := MeshFactory.add_box(root, Vector3(side * 1.12, 2.15, 0.0), Vector3(0.10, 0.72, 0.10), Color(0.38, 0.25, 0.15), Vector3(0, 0, side * 28.0))
			brace.name = "academy_observatory_brace"
			brace.material_override = timber
		for band in range(2):
			var ring := MeshFactory.add_cyl(root, Vector3(0, 2.75 + float(band) * 0.22, 0), 0.70 - float(band) * 0.08, 0.055, Color(0.82, 0.68, 0.34))
			ring.name = "academy_roof_orbital_ring"
			ring.material_override = gold
		var finial := MeshFactory.add_cone(root, Vector3(0, 3.62, 0), 0.16, 0.48, Color(0.88, 0.70, 0.30))
		finial.name = "academy_roof_finial"
		finial.material_override = gold
	elif id == "warehouse":
		# A loading hoist makes the trade building legible from a distant camera.
		for side in [-1.0, 1.0]:
			var post := MeshFactory.add_box(root, Vector3(side * 1.38, 1.28, -1.05), Vector3(0.14, 2.55, 0.14), Color(0.34, 0.21, 0.12))
			post.name = "warehouse_hoist_post"
			post.material_override = timber
		var beam := MeshFactory.add_box(root, Vector3(0, 2.50, -1.05), Vector3(2.95, 0.16, 0.16), Color(0.34, 0.21, 0.12))
		beam.name = "warehouse_hoist_beam"
		beam.material_override = timber
		var axle := MeshFactory.add_cyl(root, Vector3(0, 2.25, -1.05), 0.13, 0.36, Color(0.46, 0.31, 0.17), Vector3(0, 0, 90))
		axle.name = "warehouse_hoist_axle"
		axle.material_override = timber
		var rope := MeshFactory.add_cyl(root, Vector3(0, 1.72, -1.05), 0.018, 1.05, Color(0.72, 0.62, 0.44))
		rope.name = "warehouse_hoist_rope"
	elif id == "watchtower":
		# Roof beacon gets a stone fire-bowl and visible metal crown.
		var bowl := MeshFactory.add_cyl(root, Vector3(0, 3.62, 0), 0.30, 0.12, Color(0.38, 0.32, 0.25))
		bowl.name = "watchtower_brazier_bowl"
		bowl.material_override = stone
		for side in [-1.0, 1.0]:
			var support := MeshFactory.add_box(root, Vector3(side * 0.22, 3.48, 0), Vector3(0.07, 0.38, 0.07), Color(0.42, 0.30, 0.18))
			support.name = "watchtower_brazier_support"
			support.material_override = timber
	elif id == "hospital":
		# Raised medical emblem and a covered receiving porch.
		var sign := MeshFactory.add_box(root, Vector3(0, 2.05, 1.20), Vector3(0.66, 0.52, 0.08), Color(0.86, 0.82, 0.72))
		sign.name = "hospital_entrance_sign"
		sign.material_override = stone
		MeshFactory.add_box(root, Vector3(0, 2.05, 1.255), Vector3(0.12, 0.38, 0.035), Color(0.72, 0.12, 0.12))
		MeshFactory.add_box(root, Vector3(0, 2.05, 1.258), Vector3(0.38, 0.12, 0.035), Color(0.72, 0.12, 0.12))


static func _add_building_identity_details(root: Node3D, id: String, tier: int, quality: String) -> void:
	# Readable, low-poly silhouettes identify each economic/military building at gameplay zoom.
	match id:
		"barracks":
			for side in [-1.0, 1.0]:
				var post := MeshFactory.add_cyl(root, Vector3(side * 1.55, 0.92, 1.48), 0.07, 1.84, MeshFactory.WOOD)
				post.name = "barracks_training_post"
				var target := MeshFactory.add_cyl(root, Vector3(side * 1.55, 1.45, 1.49), 0.42, 0.10, Color(0.72, 0.62, 0.46), Vector3(90, 0, 0))
				target.name = "barracks_training_target"
				MeshFactory.add_sphere(root, Vector3(side * 1.55, 1.45, 1.56), 0.13, Color(0.62, 0.16, 0.13))
		"farm":
			for i in 3:
				var bale := MeshFactory.add_box(root, Vector3(-1.48 + float(i) * 0.48, 0.28, -1.42), Vector3(0.40, 0.48, 0.38), Color(0.72, 0.57, 0.28))
				bale.name = "farm_hay_bale"
			MeshFactory.add_box(root, Vector3(1.42, 0.20, 1.38), Vector3(0.78, 0.28, 0.34), Color(0.36, 0.25, 0.15))
		"lumber":
			for i in 3:
				var log := MeshFactory.add_cyl(root, Vector3(1.35, 0.18 + float(i) * 0.18, 1.05), 0.14, 1.05, Color(0.42, 0.27, 0.14), Vector3(0, 0, 90))
				log.name = "lumber_log_stack"
			MeshFactory.add_box(root, Vector3(-1.5, 0.48, -1.25), Vector3(0.72, 0.12, 0.52), Color(0.34, 0.22, 0.12))
			var wheel := MeshFactory.add_cyl(root, Vector3(-1.55, 0.72, 0.15), 0.62, 0.14, Color(0.38, 0.24, 0.14), Vector3(0, 0, 90))
			wheel.name = "lumber_waterwheel"
			wheel.material_override = ArtMaterials.wood(Color(0.40, 0.26, 0.14), quality)
			for spoke in range(4):
				var ang := float(spoke) * 45.0
				MeshFactory.add_box(root, Vector3(-1.55, 0.72, 0.15), Vector3(1.15, 0.06, 0.08), Color(0.34, 0.22, 0.12), Vector3(0, 0, ang))
		"quarry":
			for i in 3:
				var ore := MeshFactory.add_box(root, Vector3(-1.35 + float(i) * 0.48, 0.22, -1.28), Vector3(0.28, 0.32, 0.28), Color(0.55, 0.60, 0.66), Vector3(0, float(i) * 23.0, 0), 0.28)
				ore.name = "quarry_ore_crate"
			MeshFactory.add_box(root, Vector3(1.42, 0.35, 1.35), Vector3(0.78, 0.12, 0.12), Color(0.34, 0.23, 0.13))
			var derrick := MeshFactory.add_cyl(root, Vector3(1.15, 1.15, -0.85), 0.06, 2.2, Color(0.34, 0.22, 0.12))
			derrick.name = "quarry_derrick"
			MeshFactory.add_box(root, Vector3(1.15, 2.15, -0.35), Vector3(0.12, 0.10, 1.05), Color(0.34, 0.22, 0.12))
			MeshFactory.add_cyl(root, Vector3(1.15, 1.35, 0.15), 0.03, 1.4, Color(0.28, 0.28, 0.30))
		"iron_mine", "gold_mine":
			var timber := Color(0.36, 0.23, 0.13)
			for side in [-1.0, 1.0]:
				MeshFactory.add_cyl(root, Vector3(side * 1.28, 1.0, -1.15), 0.08, 2.0, timber)
			MeshFactory.add_box(root, Vector3(0, 1.92, -1.15), Vector3(2.72, 0.14, 0.16), timber)
			var cart := MeshFactory.make_cart()
			cart.name = "mine_ore_cart"
			cart.position = Vector3(0.95, 0, 1.35)
			cart.scale = Vector3(0.48, 0.48, 0.48)
			root.add_child(cart)
		"warehouse":
			for i in 3:
				var crate := MeshFactory.make_crate()
				crate.name = "warehouse_crate"
				crate.position = Vector3(-1.25 + float(i) * 0.82, 0, 1.35)
				crate.scale = Vector3.ONE * (0.72 + float(i % 2) * 0.12)
				root.add_child(crate)
			var barrel := MeshFactory.make_barrel()
			barrel.name = "warehouse_barrel"
			barrel.position = Vector3(1.35, 0, -1.25)
			root.add_child(barrel)
			var awning := MeshFactory.add_box(root, Vector3(0.0, 1.55, 1.55), Vector3(2.4, 0.08, 0.95), Color(0.42, 0.28, 0.16))
			awning.name = "warehouse_loading_awning"
			awning.material_override = ArtMaterials.wood(Color(0.44, 0.28, 0.16), quality)
			for side in [-1.0, 1.0]:
				var post := MeshFactory.add_cyl(root, Vector3(side * 1.05, 0.78, 1.72), 0.06, 1.55, Color(0.34, 0.22, 0.12))
				post.name = "warehouse_dock_post"
		"academy":
			var plinth := MeshFactory.add_box(root, Vector3(1.38, 0.22, 1.25), Vector3(0.86, 0.44, 0.72), Color(0.48, 0.38, 0.26))
			plinth.name = "academy_lectern"
			MeshFactory.add_box(root, Vector3(1.38, 0.48, 1.25), Vector3(0.62, 0.08, 0.52), Color(0.22, 0.14, 0.08))
			MeshFactory.add_box(root, Vector3(1.38, 0.60, 1.25), Vector3(0.46, 0.06, 0.36), Color(0.62, 0.18, 0.14))
			var dome := MeshFactory.add_sphere(root, Vector3(0.0, 3.05, 0.0), 0.62, Color(0.72, 0.58, 0.28))
			dome.name = "academy_observatory_dome"
			dome.material_override = ArtMaterials.metal(Color(0.78, 0.62, 0.28), quality)
			var dome_ring := MeshFactory.add_cyl(root, Vector3(0.0, 2.72, 0.0), 0.68, 0.10, Color(0.82, 0.76, 0.64))
			dome_ring.material_override = ArtMaterials.stone(Color(0.84, 0.78, 0.66), quality)
		"hospital":
			var cot := MeshFactory.add_box(root, Vector3(1.35, 0.42, 1.12), Vector3(1.10, 0.16, 0.58), Color(0.76, 0.70, 0.58))
			cot.name = "hospital_cot"
			MeshFactory.add_box(root, Vector3(1.35, 0.58, 1.12), Vector3(0.82, 0.12, 0.46), Color(0.72, 0.78, 0.72))
			MeshFactory.add_box(root, Vector3(1.35, 0.92, 1.42), Vector3(0.16, 0.58, 0.08), Color(0.72, 0.12, 0.12))
			MeshFactory.add_box(root, Vector3(1.35, 0.92, 1.42), Vector3(0.46, 0.16, 0.08), Color(0.72, 0.12, 0.12))
			var canvas := MeshFactory.add_box(root, Vector3(-1.15, 1.28, 1.35), Vector3(1.35, 0.06, 1.05), Color(0.86, 0.82, 0.72))
			canvas.name = "hospital_canvas_awning"
			canvas.material_override = ArtMaterials.cloth(Color(0.88, 0.84, 0.74), quality)
			var pole_a := MeshFactory.add_cyl(root, Vector3(-1.55, 0.64, 1.55), 0.045, 1.28, Color(0.34, 0.22, 0.12))
			pole_a.name = "hospital_tent_pole"
		"workshop":
			var anvil := MeshFactory.add_box(root, Vector3(-1.25, 0.72, 1.28), Vector3(0.72, 0.20, 0.38), Color(0.34, 0.37, 0.40), Vector3.ZERO, 0.62)
			anvil.name = "workshop_anvil"
			MeshFactory.add_box(root, Vector3(-1.25, 0.42, 1.28), Vector3(0.34, 0.48, 0.34), Color(0.30, 0.20, 0.12))
			MeshFactory.add_cyl(root, Vector3(-0.65, 0.72, 1.3), 0.045, 0.82, Color(0.30, 0.20, 0.12), Vector3(0, 0, -25))
		"training_grounds":
			for side in [-1.0, 1.0]:
				var target := MeshFactory.add_cyl(root, Vector3(side * 1.2, 1.1, -0.35), 0.48, 0.08, Color(0.72, 0.62, 0.46), Vector3(90, 0, 0))
				target.name = "training_ground_target"
				MeshFactory.add_sphere(root, Vector3(side * 1.2, 1.1, -0.42), 0.14, Color(0.62, 0.16, 0.13))
		"watchtower":
			var brazier := MeshFactory.add_cyl(root, Vector3(0.0, 3.55, 0.0), 0.22, 0.18, Color(0.42, 0.32, 0.22))
			brazier.name = "watchtower_beacon"
			var flame := MeshFactory.add_sphere(root, Vector3(0.0, 3.78, 0.0), 0.16, Color(1.0, 0.45, 0.12))
			flame.name = "watchtower_beacon_flame"
	if quality == "high" and tier >= 2 and id in ["barracks", "farm", "lumber", "quarry", "iron_mine", "gold_mine", "warehouse", "workshop"]:
		var marker := MeshFactory.make_barrel()
		marker.name = "building_supply_barrel"
		marker.position = Vector3(-1.55, 0, 1.45)
		marker.scale = Vector3.ONE * 0.72
		root.add_child(marker)


static func starter_camp_dressing(parent: Node3D, quality := "med") -> void:
	# Small practical details make the first camp feel inhabited without
	# implying that the player has already built a village or fortifications.
	var wood := ArtMaterials.wood(Color(0.38, 0.24, 0.13), quality)
	var dark_wood := ArtMaterials.wood(Color(0.24, 0.15, 0.09), quality)
	var stone := ArtMaterials.stone(Color(0.58, 0.52, 0.42), quality)
	# Workbench and tool rack, kept to the western edge of the camp.
	var bench := Node3D.new()
	bench.name = "starter_workbench"
	bench.position = Vector3(-6.0, 0.0, -2.2)
	parent.add_child(bench)
	for x in [-0.62, 0.62]:
		for z in [-0.22, 0.22]:
			var leg := MeshFactory.add_box(bench, Vector3(x, 0.38, z), Vector3(0.11, 0.72, 0.11), Color(0.3, 0.2, 0.12))
			leg.material_override = dark_wood
	var top := MeshFactory.add_box(bench, Vector3(0, 0.78, 0), Vector3(1.55, 0.16, 0.68), Color(0.42, 0.28, 0.16))
	top.material_override = wood
	var shelf := MeshFactory.add_box(bench, Vector3(0, 0.34, -0.30), Vector3(1.25, 0.09, 0.12), Color(0.3, 0.2, 0.12))
	shelf.material_override = dark_wood
	# Two neatly stacked bundles of firewood; these are supplies, not a firepit.
	for bundle in range(2):
		for log_index in range(3):
			var log := MeshFactory.add_cyl(parent, Vector3(-7.1 + float(log_index) * 0.30, 0.17 + float(bundle) * 0.25, -0.2), 0.13, 0.62, Color(0.34, 0.22, 0.13))
			log.name = "starter_firewood_log"
			log.rotation_degrees.z = 90.0
			log.material_override = wood
	# A low stone-edged wash basin beside the well.
	var basin := MeshFactory.add_cyl(parent, Vector3(4.6, 0.12, 3.1), 0.62, 0.24, Color(0.55, 0.50, 0.42))
	basin.name = "starter_stone_basin"
	basin.material_override = stone
	var water := MeshFactory.add_cyl(parent, Vector3(4.6, 0.245, 3.1), 0.48, 0.025, Color(0.20, 0.39, 0.43))
	water.name = "starter_basin_water"
	water.material_override = MeshFactory.mat(Color(0.24, 0.45, 0.49), 0.0, 0.18)
	# A simple royal field standard identifies the camp without looking like a castle banner.
	var pole := MeshFactory.add_cyl(parent, Vector3(-5.4, 1.55, -5.2), 0.055, 3.1, Color(0.30, 0.20, 0.12))
	pole.name = "starter_royal_standard_pole"
	pole.material_override = dark_wood
	var banner := MeshFactory.add_box(parent, Vector3(-5.05, 2.35, -5.2), Vector3(0.72, 0.82, 0.055), Color(0.43, 0.12, 0.10))
	banner.name = "starter_royal_standard"
	banner.material_override = ArtMaterials.cloth(Color(0.48, 0.12, 0.10), quality)
	var emblem := MeshFactory.add_sphere(parent, Vector3(-5.05, 2.38, -5.16), 0.16, Color(0.82, 0.66, 0.34))
	emblem.name = "starter_standard_emblem"
	# A compact tool chest beside the workbench.
	var chest := MeshFactory.add_box(parent, Vector3(-4.85, 0.34, -1.95), Vector3(0.72, 0.58, 0.55), Color(0.34, 0.22, 0.12))
	chest.name = "starter_tool_chest"
	chest.material_override = wood
	var chest_band := MeshFactory.add_box(parent, Vector3(-4.85, 0.35, -1.66), Vector3(0.76, 0.10, 0.045), Color(0.58, 0.43, 0.22))
	chest_band.material_override = ArtMaterials.metal(Color(0.62, 0.48, 0.26), quality)
