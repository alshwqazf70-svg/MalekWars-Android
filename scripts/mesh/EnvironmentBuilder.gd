class_name EnvironmentBuilder
extends RefCounted


# Phase-one kingdom palette is tuned independently from the calibrated daylight exposure.
static func build(parent: Node3D, biome: String, half: Vector2, quality: String, rng: RandomNumberGenerator, starter_mode := false, settlement_stage := false) -> void:
	MeshFactory.set_quality(quality)
	MeshFactory.reset_torch_budget(8)
	var ground_col := Color(0.27, 0.42, 0.22)
	var sky_top := Color(0.45, 0.62, 0.78)
	match biome:
		"forest":
			ground_col = Color(0.16, 0.32, 0.16)
			sky_top = Color(0.32, 0.42, 0.38)
		"desert":
			ground_col = Color(0.72, 0.58, 0.32)
			sky_top = Color(0.78, 0.7, 0.48)
		"snow":
			ground_col = Color(0.82, 0.86, 0.88)
			sky_top = Color(0.7, 0.78, 0.85)
		"fortress":
			ground_col = Color(0.38, 0.36, 0.32)
			sky_top = Color(0.4, 0.42, 0.45)
		"cave":
			ground_col = Color(0.18, 0.16, 0.2)
			sky_top = Color(0.12, 0.1, 0.16)
		"kingdom":
			ground_col = Color(0.45, 0.70, 0.29)
			sky_top = Color(0.48, 0.72, 0.96)
		_:
			pass
	_add_sky_and_lights(parent, biome, quality, sky_top, ground_col)
	# The terrain mesh carries the hills. Keep the broad ground sheet below it,
	# otherwise a coplanar plane hides most of the relief and makes the world flat.
	var hills_size := half * 3.4 if biome == "kingdom" else half * 2.0
	var hills := TerrainFactory.make_hills(hills_size, quality, biome, rng)
	parent.add_child(hills)
	var ground := MeshFactory.make_ground(half * 2.0, ground_col)
	ground.position.y = -1.15 if biome == "kingdom" else -0.28
	parent.add_child(ground)
	if biome == "kingdom":
		# Dirt-toned underlay, not neon grass, fills any gap under the far ridges.
		var skirt := MeshFactory.make_ground(half * 6.0, Color(0.27, 0.23, 0.16))
		skirt.name = "kingdom_skirt"
		skirt.position.y = -1.65
		parent.add_child(skirt)
		_add_kingdom_horizon(parent, quality, rng, starter_mode)
		_add_kingdom_rocky_outcrops(parent, quality, rng)
		_add_kingdom_scree_fields(parent, quality, rng)
		if not starter_mode:
			_add_kingdom_gate_approach(parent, quality, rng)
		_add_kingdom_river(parent, quality, rng, starter_mode)
		if not starter_mode:
			_add_kingdom_river_details(parent, quality, rng)
		_add_kingdom_forest_floor(parent, quality, rng)
		_add_kingdom_groves(parent, quality, rng, starter_mode)
	if biome == "kingdom" and not starter_mode:
		# Keep only the central stone plaza as a separate surface. Large grass
		# planes here used to cover the height mesh and erase the surrounding hills.
		var plaza := MeshFactory.make_stone_ground(Vector2(11, 11), Color(0.82, 0.76, 0.64))
		plaza.name = "plaza"
		plaza.position = Vector3(0, 0.024, 0)
		parent.add_child(plaza)
		var inner := MeshFactory.make_stone_ground(Vector2(5.2, 5.2), Color(0.88, 0.80, 0.66))
		inner.name = "plaza_inner"
		inner.position = Vector3(0, 0.036, 0)
		parent.add_child(inner)
		# Grass variation lives in the continuous terrain splat, not rectangular
		# coplanar sheets that obscure planted crops and create z-fighting.
	# Roads live in the height-mesh dirt splat, so no flat road or water sheet is
	# laid over the hills: floating planes were the main "floating plate" defect.
	if biome == "fortress":
		for x in [-18, 18]:
			var wall := MeshFactory.make_building("walls", 3)
			wall.position = Vector3(x, TerrainFactory.height_at(x, 0.0, biome, hills_size), 0)
			wall.rotation_degrees.y = 90 if x > 0 else -90
			parent.add_child(wall)
	var tree_n := 14
	if quality == "low":
		tree_n = 6
	elif quality == "high":
		tree_n = 26
	if biome == "forest":
		tree_n *= 2
	if biome == "kingdom":
		tree_n = 4 if starter_mode else (10 if quality == "low" else (36 if quality == "med" else 48))
	if biome in ["desert", "cave", "fortress"]:
		tree_n = mini(tree_n, 6)
	var unique := 4 if biome == "kingdom" and starter_mode else (2 if quality == "low" else 4)
	var placed := 0
	var mm_xforms: Array = []
	for i in tree_n:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(21.0, 36.0) if biome == "kingdom" else 8.0 + rng.randf() * (mini(half.x, half.y) - 10.0)
		var pos := Vector3(cos(ang) * rad, 0, sin(ang) * rad)
		pos.y = TerrainFactory.height_at(pos.x, pos.z, biome, hills_size)
		if biome == "kingdom" and _kingdom_prop_blocked(pos.x, pos.z):
			continue
		if biome != "kingdom" and pos.length() < 7.0:
			continue
		var tree_scale := rng.randf_range(0.74, 1.42)
		if rng.randf() < 0.14:
			tree_scale *= rng.randf_range(1.12, 1.28)
		if placed < unique:
			var t: Node3D = MeshFactory.make_tree(biome if biome != "kingdom" else ("forest" if rng.randf() < 0.35 else "meadow"), rng)
			if biome == "kingdom" and starter_mode:
				t.name = "starter_tree_%d" % placed
			t.position = pos
			t.scale *= tree_scale
			t.rotation_degrees.y = rng.randf_range(0.0, 360.0)
			parent.add_child(t)
		else:
			var xf := Transform3D.IDENTITY
			xf.origin = pos
			xf.basis = Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * tree_scale)
			mm_xforms.append(xf)
		placed += 1
	if mm_xforms.size() > 0:
		MeshFactory.scatter_tree_multimesh(parent, mm_xforms, biome if biome != "kingdom" else "meadow", "scattered_trees", true)
	var rocks := 4 if quality == "low" else (12 if quality == "med" else 16)
	var rock_placed := 0
	var rock_tries := rocks * 4
	while rock_placed < rocks and rock_tries > 0:
		rock_tries -= 1
		var rx := rng.randf_range(-half.x + 4, half.x - 4)
		var rz := rng.randf_range(-half.y + 4, half.y - 4)
		if biome == "kingdom" and _kingdom_prop_blocked(rx, rz):
			continue
		var hx := TerrainFactory.height_at(rx + 0.9, rz, biome, hills_size) - TerrainFactory.height_at(rx - 0.9, rz, biome, hills_size)
		var hz := TerrainFactory.height_at(rx, rz + 0.9, biome, hills_size) - TerrainFactory.height_at(rx, rz - 0.9, biome, hills_size)
		var slope := sqrt(hx * hx + hz * hz)
		if biome == "kingdom" and slope < 0.28 and rng.randf() > 0.22:
			continue
		var r := _make_kingdom_rock(rng, quality)
		r.position = Vector3(rx, TerrainFactory.height_at(rx, rz, biome, hills_size), rz)
		r.scale *= Vector3(rng.randf_range(0.72, 1.28), rng.randf_range(0.78, 1.22), rng.randf_range(0.72, 1.28))
		r.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		parent.add_child(r)
		rock_placed += 1
	# Keep a few unique tufts, then instance the rest (draw-call friendly).
	var grass_n := 8 if quality == "low" else (14 if quality == "high" else 10)
	for i in grass_n:
		var gx := rng.randf_range(-half.x + 3.0, half.x - 3.0)
		var gz := rng.randf_range(-half.y + 3.0, half.y - 3.0)
		if Vector2(gx, gz).length() < 7.5:
			continue
		if biome in ["meadow", "forest"] and absf(gx) < 3.0:
			continue
		if biome == "kingdom" and (_kingdom_prop_blocked(gx, gz) or Vector2(gx - 12.8, gz + 8.6).length() < 5.2):
			continue
		var tuft_tint := Color(0.38, 0.66, 0.22) if biome == "kingdom" else ground_col.darkened(0.12)
		var tuft := MeshFactory.make_grass_tuft(tuft_tint)
		tuft.position = Vector3(gx, TerrainFactory.height_at(gx, gz, biome, hills_size) + 0.02, gz)
		tuft.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		parent.add_child(tuft)
	var grass_holes: Array = []
	if biome == "kingdom":
		grass_holes.append(Vector3(12.8, 5.2, -8.6))
		# A brighter meadow-green carpet makes the playable kingdom read as lush
		# grass instead of a muted olive field, while the terrain splat remains varied.
		TerrainFactory.scatter_grass(parent, half, quality, rng, Color(0.42, 0.72, 0.24), grass_holes, biome, hills_size)
	_add_biome_ground_cover(parent, biome, half, quality, rng, ground_col)
	# Distant shrub clusters and stone road edging break up the single-colour ground plane.
	var shrub_count := 8 if quality == "low" else (18 if quality == "med" else 30)
	if biome == "kingdom":
		shrub_count = (10 if quality == "low" else (18 if quality == "med" else 26)) if starter_mode else (12 if quality == "low" else (32 if quality == "med" else 44))
	# Distant shrub clusters are static scenery: batch them into two MultiMeshes
	# rather than instantiating dozens of imported tree scenes and their scripts.
	# This preserves the varied silhouettes while reducing node count and draw calls.
	var shrub_xforms: Array = []
	for i in shrub_count:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(minf(half.x, half.y) * 0.48, minf(half.x, half.y) * 0.88)
		var sx := cos(ang) * rad
		var sz := sin(ang) * rad
		if biome == "kingdom" and _kingdom_prop_blocked(sx, sz):
			continue
		var shrub_s := rng.randf_range(0.22, 0.58)
		var shrub_scale := Vector3(shrub_s * rng.randf_range(0.88, 1.12), shrub_s * rng.randf_range(0.78, 1.18), shrub_s * rng.randf_range(0.88, 1.12))
		var shrub_xf := Transform3D.IDENTITY
		shrub_xf.origin = Vector3(sx, TerrainFactory.height_at(sx, sz, biome, hills_size), sz)
		shrub_xf.basis = Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(shrub_scale)
		shrub_xforms.append(shrub_xf)
	if not shrub_xforms.is_empty():
		MeshFactory.scatter_tree_multimesh(parent, shrub_xforms, "meadow", "distant_shrub_multimesh", true)
	if biome in ["kingdom", "meadow", "forest"] and not (biome == "kingdom" and starter_mode):
		for side in [-1.0, 1.0]:
			for i in range(12):
				var z: float = -half.y + 4.0 + float(i) * (half.y * 2.0 - 8.0) / 11.0
				var curb_x: float = side * 1.85
				var curb_y := TerrainFactory.height_at(curb_x, z, biome, hills_size) + 0.055
				var curb := MeshFactory.add_box(parent, Vector3(curb_x, curb_y, z), Vector3(0.16, 0.11, 0.52), Color(0.48, 0.44, 0.36))
				curb.rotation_degrees.y = rng.randf_range(-4.0, 4.0)
	if biome == "kingdom" and not starter_mode:
		for z in [-14.0, -7.0, 7.0, 14.0]:
			for x in [-2.7, 2.7]:
				var banner := MeshFactory.make_flag(Color(0.10, 0.34, 0.32))
				banner.position = Vector3(x, 0, z)
				banner.scale = Vector3(0.85, 0.85, 0.85)
				parent.add_child(banner)
		for p in [Vector3(5.2, 0, 5.2), Vector3(-5.2, 0, 5.2), Vector3(5.2, 0, -5.2), Vector3(-5.2, 0, -5.2)]:
			var torch := MeshFactory.make_torch()
			torch.position = p
			parent.add_child(torch)
		if quality != "low":
			for i in 6:
				var hedge := MeshFactory.make_hedge()
				var ang := float(i) * TAU / 6.0
				var hx: float = cos(ang) * 16.5
				var hz: float = sin(ang) * 14.5
				hedge.position = Vector3(hx, TerrainFactory.height_at(hx, hz, "kingdom", hills_size), hz)
				hedge.rotation_degrees.y = rad_to_deg(ang) + 90.0
				parent.add_child(hedge)
		# The hamlet is a late expansion reward, not part of the opening kingdom.
		if settlement_stage:
			_dress_kingdom_life(parent, quality, rng)
			_build_village_hamlets(parent, quality, rng)
			_add_kingdom_village_paths(parent, quality, rng)
			_dress_kingdom_orchard(parent, quality, rng)

	# Developed kingdoms retain water on all quality levels; the starter camp has none.
	if (biome == "kingdom" and not starter_mode) or (biome in ["meadow", "forest"] and quality != "low"):
		var pond_size := Vector2(9.6, 7.2) if biome == "kingdom" else Vector2(5.5, 3.6)
		var pond := TerrainFactory.make_water(pond_size, quality)
		if biome == "kingdom":
			pond.name = "kingdom_pond"
			# The carved basin is 0.68 m deep, so the level sits well above the bed
			# and the shoreline lands near a 4 m radius instead of a 0.4 m puddle.
			# Level chosen from the terrace rim so the shoreline closes all round.
			pond.position = Vector3(12.8, TerrainFactory.kingdom_pond_water_y(), -8.6)
		else:
			var water_x: float = half.x * 0.42
			var water_z: float = -half.y * 0.28
			pond.position = Vector3(water_x, TerrainFactory.height_at(water_x, water_z, biome, hills_size) + 0.06, water_z)
		parent.add_child(pond)


static func add_battle_features(parent: Node3D, features: Array, quality: String, rng: RandomNumberGenerator, biome := "meadow") -> void:
	# Each tactical area is dressed to match the rule TerrainRules.kind_at
	# reports for it: a hill gets a bare rocky rise, a forest gets closed
	# canopy, a marsh gets standing water and reeds. Nothing here changes the
	# rules; it only makes the rule readable on screen.
	if parent == null or features.is_empty():
		return
	var root := Node3D.new()
	root.name = "battle_features"
	parent.add_child(root)
	for f in features:
		var kind := int(f["kind"])
		var center: Vector2 = f["center"]
		var radius := float(f["radius"])
		match kind:
			TerrainRules.Kind.HILL:
				_dress_battle_hill(root, center, radius, quality, rng, biome)
			TerrainRules.Kind.FOREST:
				_dress_battle_forest(root, center, radius, quality, rng)
			TerrainRules.Kind.MARSH:
				_dress_battle_marsh(root, center, radius, quality, rng, biome)
			_:
				pass


static func _dress_battle_hill(root: Node3D, center: Vector2, radius: float, quality: String, rng: RandomNumberGenerator, biome: String) -> void:
	var hill := Node3D.new()
	hill.name = "battle_feature_hill"
	hill.position = Vector3(center.x, TerrainFactory.height_at(center.x, center.y, biome), center.y)
	root.add_child(hill)
	var stone_count := 2 if quality == "low" else (3 if quality == "med" else 5)
	for i in stone_count:
		var a := TAU * float(i) / float(stone_count) + 0.4
		var rad := radius * rng.randf_range(0.30, 0.72)
		var rx := center.x + cos(a) * rad
		var rz := center.y + sin(a) * rad
		var rock := _make_kingdom_rock(rng, quality)
		rock.scale *= Vector3(rng.randf_range(0.42, 0.72), rng.randf_range(0.34, 0.6), rng.randf_range(0.42, 0.72))
		rock.position = Vector3(rx, TerrainFactory.height_at(rx, rz, biome) - hill.position.y - 0.05, rz)
		rock.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		hill.add_child(rock)


static func _dress_battle_forest(root: Node3D, center: Vector2, radius: float, quality: String, rng: RandomNumberGenerator) -> void:
	# Closed canopy reads as cover: the trees are the visual contract for the
	# concealment and damage reduction applied by TerrainRules.
	var forest := Node3D.new()
	forest.name = "battle_feature_forest"
	root.add_child(forest)
	var tree_count := 4 if quality == "low" else (7 if quality == "med" else 10)
	var xforms: Array = []
	for i in tree_count:
		var a := TAU * float(i) / float(tree_count) + rng.randf_range(-0.5, 0.5)
		var rad := radius * rng.randf_range(0.15, 0.86)
		var tx := center.x + cos(a) * rad
		var tz := center.y + sin(a) * rad
		var xf := Transform3D.IDENTITY
		xf.origin = Vector3(tx, TerrainFactory.height_at(tx, tz, "meadow"), tz)
		var s := rng.randf_range(0.82, 1.24)
		xf.basis = Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.92, 1.12), s))
		xforms.append(xf)
	if not xforms.is_empty():
		# Distant instanced trees never cast real shadows on mobile; blob shadows
		# are baked under each canopy instead.
		MeshFactory.scatter_tree_multimesh(forest, xforms, "forest", "battle_forest_multimesh")
		var shadow_mm := MultiMesh.new()
		shadow_mm.transform_format = MultiMesh.TRANSFORM_3D
		var disc := CylinderMesh.new()
		disc.top_radius = 0.9
		disc.bottom_radius = 0.9
		disc.height = 0.02
		disc.radial_segments = 8
		shadow_mm.mesh = disc
		shadow_mm.instance_count = xforms.size()
		for i in xforms.size():
			var shadow_xf: Transform3D = xforms[i]
			shadow_xf.origin.y += 0.03
			shadow_xf.basis = Basis.from_scale(Vector3.ONE * shadow_xf.basis.get_scale().x)
			shadow_mm.set_instance_transform(i, shadow_xf)
		var shadows := MultiMeshInstance3D.new()
		shadows.name = "battle_forest_blob_shadows"
		shadows.multimesh = shadow_mm
		var shadow_mat := StandardMaterial3D.new()
		shadow_mat.albedo_color = Color(0.05, 0.06, 0.08, 0.34)
		shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc.material = shadow_mat
		shadows.material_override = shadow_mat
		shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		forest.add_child(shadows)


static func _dress_battle_marsh(root: Node3D, center: Vector2, radius: float, quality: String, rng: RandomNumberGenerator, biome: String) -> void:
	var marsh := Node3D.new()
	marsh.name = "battle_feature_marsh"
	root.add_child(marsh)
	# The water level is sampled just outside the dip so the pool stays visible
	# instead of draining into the carved basin.
	var level := 0.0
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		level += TerrainFactory.height_at(center.x + cos(a) * radius * 1.35, center.y + sin(a) * radius * 1.35, biome)
	level = level / 4.0 - 0.06
	var pool := TerrainFactory.make_water(Vector2(radius * 1.9, radius * 1.7), quality)
	pool.name = "marsh_water"
	pool.position = Vector3(center.x, level, center.y)
	marsh.add_child(pool)
	var reeds := 3 if quality == "low" else (5 if quality == "med" else 7)
	for i in reeds:
		var a := TAU * float(i) / float(reeds) + rng.randf_range(-0.4, 0.4)
		var rad := radius * rng.randf_range(0.55, 0.95)
		var rx := center.x + cos(a) * rad
		var rz := center.y + sin(a) * rad
		var reed := MeshFactory.make_grass_tuft(Color(0.20, 0.34, 0.18))
		reed.position = Vector3(rx, TerrainFactory.height_at(rx, rz, biome) + 0.02, rz)
		reed.scale = Vector3.ONE * rng.randf_range(0.8, 1.15)
		marsh.add_child(reed)


static func _make_kingdom_rock(rng: RandomNumberGenerator, quality: String) -> Node3D:
	# Imported low-poly rock packs can render saturated blue under the kingdom
	# palette. Reuse their silhouettes but unify their surface with local earth/stone.
	var rock := MeshFactory.make_rock(rng)
	_tint_kingdom_rock(rock, quality)
	return rock


static func _tint_kingdom_rock(node: Node, quality: String) -> void:
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.material_override = ArtMaterials.stone(Color(0.48, 0.44, 0.37), quality)
	for child in node.get_children():
		_tint_kingdom_rock(child, quality)


static func _kingdom_prop_blocked(x: float, z: float) -> bool:
	if Vector2(x, z).length() < 18.5:
		return true
	if absf(x) < 2.7 and z > 6.0:
		return true
	if Vector2(x - 12.8, z + 8.6).length() < 5.2:
		return true
	if absf(x - TerrainFactory.kingdom_river_x(z)) < 4.2:
		return true
	return false


static func _add_sky_and_lights(parent: Node3D, biome: String, quality: String, sky_top: Color, ground_col: Color) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52, 38, 0)
	light.light_color = Color(1.0, 0.97, 0.90) if biome == "kingdom" else Color(1.0, 0.95, 0.88)
	# A restrained sun keeps limestone highlights textured instead of clipping to cream-white.
	light.light_energy = (0.72 if biome == "kingdom" else (0.98 if biome != "cave" else 0.62))
	light.shadow_enabled = quality != "low"
	if light.shadow_enabled:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality == "high" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		# Tight bias/blur keep contact shadows attached to walls and feet;
		# the old 0.055 bias detached them (classic peter-panning).
		light.directional_shadow_max_distance = 70.0 if biome == "kingdom" else 70.0
		light.shadow_bias = 0.03
		light.shadow_normal_bias = 1.0
		light.shadow_blur = 1.2
		light.shadow_opacity = 0.62 if biome == "kingdom" else 0.72
	parent.add_child(light)

	# A single soft fill near the keep lifts shadowed facades. The old wide
	# "bounce" omni lit the whole map for no visual gain and cost a light pass.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 9, 6)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 0.20
	fill.omni_range = 26.0
	fill.shadow_enabled = false
	parent.add_child(fill)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = sky_top
	var horizon := sky_top.lightened(0.22)
	ps.sky_horizon_color = horizon
	if biome == "kingdom":
		ps.ground_bottom_color = Color(0.23, 0.29, 0.19)
		ps.ground_horizon_color = Color(0.52, 0.64, 0.43)
	else:
		ps.ground_bottom_color = ground_col.darkened(0.28)
		ps.ground_horizon_color = sky_top.lightened(0.12)
	ps.sun_angle_max = 22.0
	ps.sun_curve = 0.08
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_color = sky_top.lightened(0.12)
	# Keep the sky fill below the direct sun so facades retain readable shadow shape.
	e.ambient_light_energy = 0.38 if biome == "kingdom" else 0.48
	# One filmic response for every biome: linear tonemapping on the other
	# biomes made them look like a different game next to the kingdom.
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	# Slightly lower exposure restores stone, cloth and grass midtone detail on mobile GLES3.
	e.tonemap_exposure = 0.82 if biome == "kingdom" else 0.9
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.0
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.0 if biome == "kingdom" else 1.05
	e.fog_enabled = true
	e.fog_light_color = horizon
	# Biome-specific aerial depth. GLES3 supports height fog, so the kingdom
	# valley haze is layered instead of a uniform screen tint.
	e.fog_density = _fog_density(biome)
	if biome == "kingdom":
		e.fog_height = -0.4
		# Keep atmospheric depth at the far ridges without veiling the playable basin.
		e.fog_height_density = 0.006
	e.glow_enabled = false
	env.environment = e
	parent.add_child(env)


static func _fog_density(biome: String) -> float:
	match biome:
		"kingdom":
			return 0.00065
		"forest":
			return 0.012
		"desert":
			return 0.003
		"snow":
			return 0.006
		"cave":
			return 0.02
		"fortress":
			return 0.004
		_:
			return 0.005


static func _set_geometry_visibility_range(node: Node, begin: float, end: float, end_margin: float) -> void:
	# Visibility ranges belong to GeometryInstance3D, not their Node3D grouping roots.
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.visibility_range_begin = begin
		geometry.visibility_range_end = end
		geometry.visibility_range_end_margin = end_margin
	for child in node.get_children():
		_set_geometry_visibility_range(child, begin, end, end_margin)


static func _add_kingdom_horizon(parent: Node3D, quality: String, rng: RandomNumberGenerator, starter_mode := false) -> void:
	var n := 5 if quality == "low" else (7 if quality == "med" else 9)
	for i in n:
		var ang := float(i) * TAU / float(n) + 0.21
		var rad := 44.0 + rng.randf() * 7.0
		var pos := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		pos.y = TerrainFactory.height_at(pos.x, pos.z, "kingdom")
		var ridge := Node3D.new()
		ridge.name = "kingdom_ridge_%02d" % i
		ridge.position = pos
		ridge.rotation_degrees.y = rad_to_deg(ang) + 90.0
		parent.add_child(ridge)
		# Build a broken, layered mountain shoulder from irregular rock masses.
		# Avoid the old grass box + stone cap silhouette, which read as a wall.
		var w := rng.randf_range(11.0, 17.0)
		var d := rng.randf_range(5.5, 9.5)
		var rock_count := 4 if quality == "low" else (6 if quality == "med" else 8)
		for rock_index in rock_count:
			var mass := _make_kingdom_rock(rng, quality)
			mass.name = "kingdom_ridge_spur_%02d_%02d" % [i, rock_index]
			var along := -0.5 + float(rock_index) / float(maxi(rock_count - 1, 1))
			mass.position = Vector3(along * w * 0.78 + rng.randf_range(-0.8, 0.8), rng.randf_range(0.05, 0.55), rng.randf_range(-d * 0.28, d * 0.28))
			var sx := rng.randf_range(1.7, 3.2)
			var sy := rng.randf_range(2.4, 4.8)
			var sz := rng.randf_range(1.5, 3.0)
			mass.scale *= Vector3(sx, sy, sz)
			mass.rotation_degrees = Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(0.0, 360.0), rng.randf_range(-8.0, 8.0))
			ridge.add_child(mass)
		# Smaller talus stones feather the foot of each rocky shoulder into soil.
		for boulder_index in (2 if quality == "low" else 4):
			var boulder := _make_kingdom_rock(rng, quality)
			boulder.name = "kingdom_ridge_boulder"
			boulder.position = Vector3(rng.randf_range(-w * 0.48, w * 0.48), -0.10, rng.randf_range(-d * 0.55, d * 0.55))
			boulder.scale *= rng.randf_range(0.38, 0.68)
			ridge.add_child(boulder)
		# Apply distance culling to renderable descendants, never the Node3D container.
		_set_geometry_visibility_range(ridge, 16.0, 96.0, 10.0)
		# A sparse treeline gives the mountain ring scale without obscuring the skyline.
		var tree_count := 0 if starter_mode else (1 if quality == "low" else 2)
		for tree_index in tree_count:
			var tree_angle := ang + (float(tree_index) - float(tree_count - 1) * 0.5) * 0.12
			var tree_radius := rad - 5.0 - rng.randf_range(0.0, 2.0)
			var tx := cos(tree_angle) * tree_radius
			var tz := sin(tree_angle) * tree_radius
			if absf(tx - TerrainFactory.kingdom_river_x(tz)) < 5.0:
				tree_angle += 0.42
				tx = cos(tree_angle) * tree_radius
				tz = sin(tree_angle) * tree_radius
			var mountain_tree := MeshFactory.make_tree("forest", rng)
			mountain_tree.name = "kingdom_ridge_tree_%02d" % i
			mountain_tree.position = Vector3(tx, TerrainFactory.height_at(tx, tz, "kingdom"), tz)
			mountain_tree.scale *= rng.randf_range(0.86, 1.16)
			_set_geometry_visibility_range(mountain_tree, 16.0, 96.0, 10.0)
			parent.add_child(mountain_tree)
	# A second, muted silhouette layer pushes the horizon beyond the playable ridge ring.
	var far_count := 3 if quality == "low" else (5 if quality == "med" else 7)
	for i in far_count:
		var far_angle := TAU * (float(i) + 0.35) / float(far_count)
		var far_radius := 57.0 + rng.randf_range(-2.0, 3.0)
		var far_x := cos(far_angle) * far_radius
		var far_z := sin(far_angle) * far_radius
		var peak := Node3D.new()
		peak.name = "kingdom_far_peak_%02d" % i
		peak.position = Vector3(far_x, TerrainFactory.height_at(far_x, far_z, "kingdom"), far_z)
		peak.rotation_degrees.y = rad_to_deg(far_angle) + 90.0
		parent.add_child(peak)
		var peak_width := rng.randf_range(8.0, 13.0)
		var peak_height := rng.randf_range(7.0, 11.0)
		var peak_mesh := MeshFactory.add_prism(peak, Vector3(0, peak_height * 0.55, 0), Vector3(peak_width, peak_height, rng.randf_range(5.0, 8.0)), Color(0.34, 0.36, 0.34))
		peak_mesh.name = "kingdom_far_peak_rock"
		peak_mesh.visibility_range_begin = 24.0
		peak_mesh.visibility_range_end = 120.0
		peak_mesh.visibility_range_end_margin = 12.0
		peak_mesh.material_override = ArtMaterials.stone(Color(0.40, 0.42, 0.40), quality)


static func _add_kingdom_rocky_outcrops(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Layered natural rock groups break the smooth, artificial edge of the kingdom bowl.
	var count := 2 if quality == "low" else (4 if quality == "med" else 6)
	for i in count:
		var angle := TAU * float(i) / float(count) + 0.24
		var radius := 31.0 + rng.randf_range(-2.5, 3.5)
		var px := cos(angle) * radius
		var pz := sin(angle) * radius
		var outcrop := Node3D.new()
		outcrop.name = "kingdom_rock_outcrop_%02d" % i
		outcrop.position = Vector3(px, TerrainFactory.height_at(px, pz, "kingdom") - 0.08, pz)
		outcrop.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		parent.add_child(outcrop)
		var rocks := 3 if quality == "low" else (4 if quality == "med" else 5)
		for j in rocks:
			var rock := _make_kingdom_rock(rng, quality)
			var side := -1.0 if j % 2 == 0 else 1.0
			rock.position = Vector3(side * rng.randf_range(0.35, 1.15), 0.0, rng.randf_range(-0.9, 0.9))
			rock.scale *= Vector3(rng.randf_range(0.85, 1.35), rng.randf_range(0.95, 1.45), rng.randf_range(0.82, 1.25))
			outcrop.add_child(rock)
		if quality != "low":
			var ledge := MeshFactory.add_prism(outcrop, Vector3(0.0, 0.20, 0.0), Vector3(2.5, 0.42, 1.65), Color(0.40, 0.38, 0.34))
			ledge.name = "rock_strata_ledge"
			ledge.material_override = ArtMaterials.stone(Color(0.48, 0.45, 0.40), quality)


static func _add_kingdom_scree_fields(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Broken talus fans and loose stones accumulate below exposed slopes.
	# Keep clusters on the outer bowl so the starter camp and village remain walkable.
	var scree_root := Node3D.new()
	scree_root.name = "kingdom_scree_root"
	parent.add_child(scree_root)
	var fields := 5 if quality == "low" else (10 if quality == "med" else 16)
	for i in fields:
		var angle := TAU * (float(i) + rng.randf_range(-0.22, 0.22)) / float(fields) + 0.13
		var radius := rng.randf_range(24.0, 34.0)
		var cx := cos(angle) * radius
		var cz := sin(angle) * radius
		if _kingdom_prop_blocked(cx, cz) or absf(cx - TerrainFactory.kingdom_river_x(cz)) < 5.2:
			continue
		var fan := Node3D.new()
		fan.name = "kingdom_scree_fan_%02d" % i
		fan.position = Vector3(cx, TerrainFactory.height_at(cx, cz, "kingdom"), cz)
		fan.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		scree_root.add_child(fan)
		var stone_count := 3 if quality == "low" else (5 if quality == "med" else 7)
		for j in stone_count:
			var rock := _make_kingdom_rock(rng, quality)
			rock.name = "kingdom_scree_stone"
			var spread := rng.randf_range(0.35, 2.0)
			var local_x := rng.randf_range(-spread, spread)
			var local_z := rng.randf_range(-1.65, 1.65)
			var world_x := cx + local_x
			var world_z := cz + local_z
			rock.position = Vector3(local_x, TerrainFactory.height_at(world_x, world_z, "kingdom") - fan.position.y - 0.06, local_z)
			rock.scale *= Vector3(rng.randf_range(0.24, 0.62), rng.randf_range(0.20, 0.46), rng.randf_range(0.28, 0.68))
			rock.rotation_degrees = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 360.0), rng.randf_range(-10.0, 10.0))
			fan.add_child(rock)
		if quality != "low":
			for shelf_index in 2:
				var shelf := MeshFactory.add_prism(fan, Vector3(rng.randf_range(-1.2, 1.2), -0.08, rng.randf_range(-1.1, 1.1)), Vector3(rng.randf_range(0.75, 1.35), 0.18, rng.randf_range(0.65, 1.1)), Color(0.39, 0.37, 0.33))
				shelf.name = "kingdom_scree_shelf"
				shelf.material_override = ArtMaterials.stone(Color(0.46, 0.43, 0.38), quality)
	# Loose stones are invisible from a distance and share one stone material:
	# merge them into a few draw calls. Fan roots keep their names and positions
	# so the art contract still finds every fan.
	StaticBatcher.batch_static(scree_root)


static func _add_kingdom_gate_approach(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Irregular inset cobbles make the south approach read as a travelled road.
	var count := 8 if quality == "low" else (14 if quality == "med" else 20)
	for i in count:
		var z: float = 9.0 + float(i / 2) * 1.55
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * rng.randf_range(1.35, 2.15)
		var stone := MeshFactory.add_box(parent, Vector3(x, TerrainFactory.height_at(x, z, "kingdom") + 0.045, z), Vector3(rng.randf_range(0.42, 0.68), 0.09, rng.randf_range(0.32, 0.48)), Color(0.55, 0.51, 0.44), Vector3(0, rng.randf_range(-12.0, 12.0), 0))
		stone.name = "kingdom_path_cobble"
		stone.material_override = ArtMaterials.stone(Color(0.68 + rng.randf_range(-0.06, 0.05), 0.63 + rng.randf_range(-0.05, 0.05), 0.54 + rng.randf_range(-0.04, 0.04)), quality)


static func _add_kingdom_river(parent: Node3D, quality: String, rng: RandomNumberGenerator, starter_mode := false) -> void:
	if starter_mode:
		return
	# A single continuous ribbon follows the carved valley instead of a flat pond plane.
	# Match the water ribbon's longitudinal sampling more closely to the terrain grid.
	# The medium preset is the common Android target; extra segments reduce visible
	# kinks where the stream bends around the eastern foothills.
	var segments := 72 if quality == "low" else (128 if quality == "med" else 160)
	# Vertex alpha is the shore mask consumed by the water shader (mode 1):
	# opaque mid-channel, feathered at both banks, so the ribbon edge never
	# reads as a hard polygon line against the terrain.
	var edge_alpha := 0.025
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var z0 := lerpf(-43.0, 43.0, float(i) / float(segments))
		var z1 := lerpf(-43.0, 43.0, float(i + 1) / float(segments))
		var x0 := TerrainFactory.kingdom_river_x(z0)
		var x1 := TerrainFactory.kingdom_river_x(z1)
		# One level water line per cross-section: a ribbon that follows the carved
		# channel bed looks like a dry trench and loses the stream silhouette.
		var y0 := TerrainFactory.river_water_y(z0)
		var y1 := TerrainFactory.river_water_y(z1)
		var left0 := Vector3(_river_edge_x(z0, -1.0, y0, quality), y0, z0)
		var center0 := Vector3(x0, y0, z0)
		var right0 := Vector3(_river_edge_x(z0, 1.0, y0, quality), y0, z0)
		var left1 := Vector3(_river_edge_x(z1, -1.0, y1, quality), y1, z1)
		var center1 := Vector3(x1, y1, z1)
		var right1 := Vector3(_river_edge_x(z1, 1.0, y1, quality), y1, z1)
		var v0 := float(i) / float(segments)
		var v1 := float(i + 1) / float(segments)
		# Left half-channel quad.
		_water_vertex(st, left0, Vector2(0.0, v0), edge_alpha)
		_water_vertex(st, center0, Vector2(0.5, v0), 1.0)
		_water_vertex(st, center1, Vector2(0.5, v1), 1.0)
		_water_vertex(st, left0, Vector2(0.0, v0), edge_alpha)
		_water_vertex(st, center1, Vector2(0.5, v1), 1.0)
		_water_vertex(st, left1, Vector2(0.0, v1), edge_alpha)
		# Right half-channel quad.
		_water_vertex(st, center0, Vector2(0.5, v0), 1.0)
		_water_vertex(st, right0, Vector2(1.0, v0), edge_alpha)
		_water_vertex(st, right1, Vector2(1.0, v1), edge_alpha)
		_water_vertex(st, center0, Vector2(0.5, v0), 1.0)
		_water_vertex(st, right1, Vector2(1.0, v1), edge_alpha)
		_water_vertex(st, center1, Vector2(0.5, v1), 1.0)
	st.generate_normals()
	var river := MeshInstance3D.new()
	river.name = "kingdom_river"
	var water_mesh := st.commit()
	var water := ArtMaterials.water_material(1, quality)
	if water_mesh.get_surface_count() > 0:
		water_mesh.surface_set_material(0, water)
	river.mesh = water_mesh
	river.material_override = water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(river)
	# Bank stones and reeds sit outside the water edge, grounded against the new slope.
	var bank_count := 10 if quality == "low" else (18 if quality == "med" else 26)
	for i in bank_count:
		var z: float = lerpf(-39.0, 39.0, rng.randf())
		var side := -1.0 if i % 2 == 0 else 1.0
		var bx := TerrainFactory.kingdom_river_x(z) + side * rng.randf_range(1.9, 3.1)
		var by := TerrainFactory.height_at(bx, z, "kingdom")
		var stone := _make_kingdom_rock(rng, quality)
		stone.name = "kingdom_riverbank_stone_%02d" % i
		stone.position = Vector3(bx, by - 0.05, z)
		stone.scale *= rng.randf_range(0.30, 0.62)
		parent.add_child(stone)
	# Feathered earth ribbons follow the actual bank triangles instead of floating
	# flattened spheres. Keep the seeded random draws stable for later scenery.
	var damp_count := 4 if quality == "low" else (8 if quality == "med" else 12)
	for i in damp_count:
		var z: float = rng.randf_range(-36.0, 36.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := TerrainFactory.kingdom_river_x(z) + side * rng.randf_range(2.05, 2.85)
		var patch_width := rng.randf_range(0.95, 1.65)
		var patch_length := rng.randf_range(0.65, 1.25)
		var patch := TerrainFactory.make_land_path(Vector3(x, 0, z - patch_length), Vector3(x + side * 0.2, 0, z + patch_length), 0.65 * patch_width, quality, 0.15)
		patch.name = "kingdom_river_damp_patch_%02d" % i
		patch.material_override = ArtMaterials.damp_bank_material()
		parent.add_child(patch)
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A few short grass accents sit farther back from the water than the reeds.
	var bank_grass_count := 3 if quality == "low" else (5 if quality == "med" else 8)
	for i in bank_grass_count:
		var z: float = rng.randf_range(-35.0, 35.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := TerrainFactory.kingdom_river_x(z) + side * rng.randf_range(2.75, 3.55)
		var tuft := MeshFactory.make_grass_tuft(Color(0.30, 0.52, 0.22))
		tuft.name = "kingdom_riverbank_grass_%02d" % i
		tuft.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom") + 0.018, z)
		tuft.scale = Vector3.ONE * rng.randf_range(0.48, 0.76)
		tuft.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		parent.add_child(tuft)
	if quality != "low":
		var reeds := 5 if quality == "med" else 9
		for i in reeds:
			var z: float = lerpf(-37.0, 37.0, float(i) / float(maxi(reeds - 1, 1)))
			for side in [-1.0, 1.0]:
				var rx: float = TerrainFactory.kingdom_river_x(z) + side * rng.randf_range(1.55, 2.15)
				var reed := MeshFactory.make_grass_tuft(Color(0.22, 0.40, 0.19))
				reed.name = "kingdom_river_reeds_%02d_%s" % [i, "left" if side < 0.0 else "right"]
				reed.position = Vector3(rx, TerrainFactory.height_at(rx, z, "kingdom") + 0.015, z)
				reed.scale = Vector3.ONE * rng.randf_range(0.72, 1.08)
				parent.add_child(reed)



static func _river_edge_x(z: float, side: float, level: float, quality: String) -> float:
	# Fit both shores to the actual preset's rendered terrain triangles.
	var center := TerrainFactory.kingdom_river_x(z)
	var wet := 0.0
	# Keep water inside its existing corridor, clear of saved building plots.
	var dry := 1.75
	for iteration in 9:
		var distance := (wet + dry) * 0.5
		var height := TerrainFactory.rendered_mesh_height_at(center + side * distance, z, Vector2(108.8, 95.2), quality, "kingdom")
		if height < level:
			wet = distance
		else:
			dry = distance
	return center + side * (wet + 0.045)


static func _water_vertex(st: SurfaceTool, point: Vector3, uv: Vector2, alpha: float) -> void:
	st.set_uv(uv)
	st.set_color(Color(1.0, 1.0, 1.0, alpha))
	st.add_vertex(point)


static func _add_kingdom_river_details(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Small pale-water streaks catch the light at bends and make the river read
	# as moving water without a costly full-screen shader.
	var streak_count := 3 if quality == "low" else (7 if quality == "med" else 12)
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color(0.48, 0.70, 0.72, 0.62)
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.roughness = 0.32
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in streak_count:
		var z: float = rng.randf_range(-34.0, 34.0)
		var x := TerrainFactory.kingdom_river_x(z)
		var length := rng.randf_range(0.38, 1.10)
		var width := rng.randf_range(0.025, 0.055)
		var y := TerrainFactory.river_water_y(z) + 0.026
		var streak := MeshFactory.add_box(parent, Vector3(x + rng.randf_range(-0.48, 0.48), y, z), Vector3(width, 0.009, length), Color(0.48, 0.70, 0.72, 0.62))
		streak.name = "kingdom_river_foam"
		# Slightly skew each glint with the local current so highlights do not form
		# repeated axis-aligned bars at strategic camera distance.
		streak.rotation_degrees.y = rng.randf_range(-24.0, 24.0)
		streak.material_override = foam
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Rounded stones placed near, but not across, the stream edge break the
	# repetitive spacing of the bank dressing.
	var pebble_count := 6 if quality == "low" else (12 if quality == "med" else 18)
	for i in pebble_count:
		var z: float = rng.randf_range(-38.0, 38.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := TerrainFactory.kingdom_river_x(z) + side * rng.randf_range(1.35, 2.0)
		var pebble := _make_kingdom_rock(rng, quality)
		pebble.name = "kingdom_river_pebble_%02d" % i
		pebble.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom") - 0.015, z)
		var pebble_size := rng.randf_range(0.16, 0.30)
		pebble.scale *= Vector3(pebble_size * rng.randf_range(0.85, 1.35), pebble_size * 0.62, pebble_size * rng.randf_range(0.75, 1.25))
		pebble.rotation_degrees = Vector3(rng.randf_range(-12.0, 12.0), rng.randf_range(0.0, 360.0), rng.randf_range(-10.0, 10.0))
		parent.add_child(pebble)



static func _add_kingdom_forest_floor(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Fallen timber, fern-like tufts and weathered stones give the outer slopes
	# a natural forest-floor scale instead of a uniformly decorated lawn.
	var log_count := 2 if quality == "low" else (4 if quality == "med" else 7)
	# Anchor fallen timber on the western slopes, away from the eastern river
	# corridor. Purely random samples could all land in the river exclusion band,
	# leaving an entire forest-floor layer missing on a seeded kingdom.
	var log_spots: Array[Vector2] = [
		Vector2(-27.0, -23.0), Vector2(-33.0, -7.0),
		Vector2(-28.0, 20.0), Vector2(-35.0, 11.0),
		Vector2(-23.0, -31.0), Vector2(-31.0, 28.0),
		Vector2(-38.0, -18.0)
	]
	for i in log_count:
		var spot: Vector2 = log_spots[i % log_spots.size()]
		var x := spot.x + rng.randf_range(-1.1, 1.1)
		var z := spot.y + rng.randf_range(-1.1, 1.1)
		var log_length := rng.randf_range(1.1, 2.1)
		var log := MeshFactory.add_cyl(parent, Vector3(x, TerrainFactory.height_at(x, z, "kingdom") + 0.20, z), rng.randf_range(0.13, 0.19), log_length, Color(0.30, 0.19, 0.11))
		log.name = "kingdom_fallen_log_%02d" % i
		log.rotation_degrees = Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(0.0, 360.0), rng.randf_range(72.0, 88.0))
		log.material_override = ArtMaterials.wood(Color(0.34, 0.22, 0.13), quality)
		log.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fern_count := 5 if quality == "low" else (12 if quality == "med" else 20)
	for i in fern_count:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(20.0, 37.0)
		var x := cos(angle) * radius
		var z: float = sin(angle) * radius
		if Vector2(x, z).length() < 20.0 or absf(x - TerrainFactory.kingdom_river_x(z)) < 4.2:
			continue
		var fern := MeshFactory.make_grass_tuft(Color(0.12, 0.31, 0.15))
		fern.name = "kingdom_fern_clump_%02d" % i
		fern.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom") + 0.02, z)
		fern.scale = Vector3.ONE * rng.randf_range(0.65, 1.15)
		fern.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		parent.add_child(fern)


static func _add_kingdom_groves(parent: Node3D, quality: String, rng: RandomNumberGenerator, starter_mode := false) -> void:
	# Build readable woodland pockets rather than scattering every tree uniformly.
	# Starter groves stay on the far perimeter and frame the camp without
	# implying a settled village or obstructing the first building plots.
	var grove_root := Node3D.new()
	grove_root.name = "kingdom_groves"
	parent.add_child(grove_root)
	if starter_mode:
		var starter_anchors: Array[Vector2] = [Vector2(-27.0, -18.0), Vector2(-28.0, 17.0), Vector2(27.0, -19.0), Vector2(28.0, 17.0)]
		var group_count := 3 if quality == "low" else 4
		for group_index in group_count:
			var anchor: Vector2 = starter_anchors[group_index]
			var members := 3 if quality == "low" else (4 if quality == "med" else 5)
			for member_index in members:
				var angle := rng.randf() * TAU
				var radius := rng.randf_range(0.8, 3.4)
				var x := anchor.x + cos(angle) * radius
				var z := anchor.y + sin(angle) * radius
				if _kingdom_prop_blocked(x, z):
					continue
				var tree := MeshFactory.make_tree("forest", rng)
				tree.name = "starter_grove_tree_%02d_%02d" % [group_index, member_index]
				tree.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom"), z)
				var scale_factor := rng.randf_range(0.82, 1.18)
				tree.scale = Vector3(scale_factor, scale_factor * rng.randf_range(0.94, 1.2), scale_factor)
				tree.rotation_degrees.y = rng.randf_range(0.0, 360.0)
				grove_root.add_child(tree)
			for plant_index in range(4 if quality == "low" else (6 if quality == "med" else 8)):
				var plant_angle := rng.randf() * TAU
				var plant_radius := rng.randf_range(2.2, 4.2)
				var px := anchor.x + cos(plant_angle) * plant_radius
				var pz := anchor.y + sin(plant_angle) * plant_radius
				if _kingdom_prop_blocked(px, pz):
					continue
				var plant := MeshFactory.make_grass_tuft(Color(0.12, 0.30, 0.14))
				plant.name = "starter_grove_floor_plant"
				plant.position = Vector3(px, TerrainFactory.height_at(px, pz, "kingdom") + 0.025, pz)
				plant.scale = Vector3.ONE * rng.randf_range(0.75, 1.2)
				grove_root.add_child(plant)
		return
	var anchors: Array[Vector2] = [
		Vector2(-23.0, -18.0),
		Vector2(-25.0, 13.0),
		Vector2(8.0, 29.0),
		Vector2(-7.0, 31.0),
		Vector2(23.0, -2.0),
		Vector2(-22.0, -1.0)
	]
	var tree_count := 16 if quality == "low" else (48 if quality == "med" else 64)
	for i in tree_count:
		var grove_index := i % anchors.size()
		var anchor_pos: Vector2 = anchors[grove_index]
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(1.2, 5.4)
		var x := anchor_pos.x + cos(angle) * radius
		var z := anchor_pos.y + sin(angle) * radius
		if _kingdom_prop_blocked(x, z):
			continue
		var species: String = ["kingdom_oak", "forest", "kingdom_birch", "kingdom_oak", "meadow"][i % 5]
		var tree := MeshFactory.make_tree(species, rng)
		tree.name = "kingdom_grove_tree_%02d" % i
		tree.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom"), z)
		var scale_factor := rng.randf_range(0.88, 1.34)
		tree.scale = Vector3(scale_factor * rng.randf_range(0.88, 1.12), scale_factor * rng.randf_range(0.92, 1.22), scale_factor * rng.randf_range(0.88, 1.12))
		tree.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		grove_root.add_child(tree)
	# Low vegetation and leaf litter visually blend each grove into the sloping
	# terrain; these remain simple meshes and never cast expensive mobile shadows.
	var floor_count := 12 if quality == "low" else (30 if quality == "med" else 44)
	for i in floor_count:
		var anchor_pos: Vector2 = anchors[i % anchors.size()]
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(2.0, 6.2)
		var x := anchor_pos.x + cos(angle) * radius
		var z := anchor_pos.y + sin(angle) * radius
		if _kingdom_prop_blocked(x, z):
			continue
		var plant := MeshFactory.make_grass_tuft(Color(0.13, 0.30, 0.13) if i % 3 != 0 else Color(0.25, 0.34, 0.15))
		plant.name = "kingdom_grove_floor_plant_%02d" % i
		plant.position = Vector3(x, TerrainFactory.height_at(x, z, "kingdom") + 0.025, z)
		plant.scale = Vector3.ONE * rng.randf_range(0.72, 1.28)
		plant.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		grove_root.add_child(plant)
	# Low shrubs and saplings form irregular woodland margins. A separate seed
	# avoids moving existing scenery when this extra detail changes with quality.
	var understory_rng := RandomNumberGenerator.new()
	understory_rng.seed = hash("kingdom_woodland_margins")
	var understory: Array = []
	for i in (12 if quality == "low" else (24 if quality == "med" else 36)):
		var anchor: Vector2 = anchors[i % anchors.size()]
		var angle := understory_rng.randf() * TAU
		var radius := understory_rng.randf_range(4.0, 6.5)
		var x := anchor.x + cos(angle) * radius
		var z := anchor.y + sin(angle) * radius
		if _kingdom_prop_blocked(x, z):
			continue
		var scale_factor := understory_rng.randf_range(0.22, 0.42)
		var basis := Basis.from_euler(Vector3(0, angle, 0)).scaled(Vector3(scale_factor * 1.25, scale_factor * 0.8, scale_factor))
		var y := TerrainFactory.rendered_mesh_height_at(x, z, Vector2(108.8, 95.2), quality, "kingdom")
		understory.append(Transform3D(basis, Vector3(x, y, z)))
	MeshFactory.scatter_tree_multimesh(grove_root, understory, "forest", "kingdom_understory", true)


static func add_kingdom_settlement_dressing(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	_dress_kingdom_life(parent, quality, rng)
	_build_village_hamlets(parent, quality, rng)
	_add_kingdom_village_paths(parent, quality, rng)
	_dress_kingdom_orchard(parent, quality, rng)


static func _add_frontier_camp_details(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# A lived-in frontier camp: practical supplies, a guarded fire and a weathered field tent.
	# Keep the props outside the keep footprint and away from the well, cart and market stalls.
	var fire := Node3D.new()
	fire.name = "frontier_camp_firepit"
	fire.position = Vector3(-8.2, TerrainFactory.height_at(-8.2, 7.8, "kingdom") + 0.02, 7.8)
	parent.add_child(fire)
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var stone := MeshFactory.add_cyl(fire, Vector3(cos(angle) * 0.48, 0.08, sin(angle) * 0.48), 0.15, 0.16, Color(0.42, 0.39, 0.33))
		stone.name = "frontier_firepit_stone"
		stone.material_override = ArtMaterials.stone(Color(0.52, 0.48, 0.40), quality)
	var coal := MeshFactory.add_cyl(fire, Vector3(0, 0.08, 0), 0.34, 0.07, Color(0.18, 0.12, 0.09))
	coal.name = "frontier_firepit_coal"
	for i in range(3):
		var log := MeshFactory.add_cyl(fire, Vector3(0, 0.18 + float(i % 2) * 0.025, 0), 0.075, 0.78, Color(0.34, 0.20, 0.11), Vector3(0, 0, 90))
		log.name = "frontier_firewood"
		log.rotation_degrees.y = float(i) * 58.0
		log.material_override = ArtMaterials.wood(Color(0.40, 0.25, 0.14), quality)
	var ember := MeshFactory.add_sphere(fire, Vector3(0, 0.20, 0), 0.12, Color(0.95, 0.30, 0.06))
	ember.name = "frontier_fire_ember"
	ember.material_override = MeshFactory.mat(Color(0.95, 0.22, 0.035), 0.0, 0.42, Color(0.95, 0.12, 0.015))

	var wood := MeshFactory.make_resource_pile("wood", 5)
	wood.name = "frontier_supply_wood"
	wood.position = Vector3(-10.2, TerrainFactory.height_at(-10.2, 3.8, "kingdom"), 3.8)
	parent.add_child(wood)
	var food := MeshFactory.make_resource_pile("food", 5)
	food.name = "frontier_supply_food"
	food.position = Vector3(9.2, TerrainFactory.height_at(9.2, 8.6, "kingdom"), 8.6)
	parent.add_child(food)
	var tent := MeshFactory.make_tent()
	tent.name = "frontier_field_tent"
	tent.position = Vector3(9.0, TerrainFactory.height_at(9.0, -4.6, "kingdom"), -4.6)
	tent.rotation_degrees.y = -24.0
	tent.scale = Vector3(1.08, 1.0, 1.08)
	parent.add_child(tent)
	var water_barrel := MeshFactory.make_barrel()
	water_barrel.name = "frontier_water_barrel"
	water_barrel.position = Vector3(-9.4, TerrainFactory.height_at(-9.4, -3.2, "kingdom"), -3.2)
	parent.add_child(water_barrel)


static func _add_biome_ground_cover(parent: Node3D, biome: String, half: Vector2, quality: String, rng: RandomNumberGenerator, ground_col: Color) -> void:
	var cover_root := Node3D.new()
	cover_root.name = "ground_cover_root"
	parent.add_child(cover_root)
	var clumps := 18 if quality == "low" else (42 if quality == "med" else 68)
	if biome == "kingdom":
		clumps = 30 if quality == "low" else (54 if quality == "med" else 72)
	for i in clumps:
		var center := Vector3(rng.randf_range(-half.x + 3.0, half.x - 3.0), 0, rng.randf_range(-half.y + 3.0, half.y - 3.0))
		center.y = TerrainFactory.height_at(center.x, center.z, biome, half * 2.0)
		if biome == "kingdom":
			# Ground-cover clumps belong on the natural slopes, not on the keep
			# approach, stream surface or reserved construction footprint.
			if _kingdom_prop_blocked(center.x, center.z):
				continue
			if absf(center.x - TerrainFactory.kingdom_river_x(center.z)) < 4.8:
				continue
		if biome != "kingdom" and Vector2(center.x, center.z).length() < 6.5:
			continue
		var cluster := Node3D.new()
		cluster.position = center
		cluster.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		var leaf := Color(0.18, 0.42, 0.16)
		var flower := Color(0.88, 0.72, 0.28)
		if biome == "forest":
			leaf = Color(0.08, 0.29, 0.12)
			flower = Color(0.78, 0.78, 0.42)
		elif biome == "desert":
			leaf = Color(0.30, 0.42, 0.16)
			flower = Color(0.82, 0.56, 0.24)
		elif biome == "snow":
			leaf = Color(0.58, 0.68, 0.72)
			flower = Color(0.92, 0.94, 0.96)
		elif biome == "cave":
			leaf = Color(0.20, 0.32, 0.24)
			flower = Color(0.42, 0.55, 0.70)
		for j in range(3):
			var offset := Vector3(rng.randf_range(-0.42, 0.42), 0, rng.randf_range(-0.42, 0.42))
			var blade := MeshFactory.add_box(cluster, offset + Vector3(0, 0.16, 0), Vector3(0.055, rng.randf_range(0.18, 0.34), 0.045), leaf.lightened(rng.randf_range(0.0, 0.12)), Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-18, 18)))
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if j == 0 and biome not in ["desert", "cave"]:
				var bloom := MeshFactory.add_sphere(cluster, offset + Vector3(0, 0.30, 0), 0.045, flower)
				bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cover_root.add_child(cluster)
	# Larger rock groupings have varied silhouettes rather than isolated identical props.
	var rock_groups := 6 if quality == "low" else (14 if quality == "med" else 22)
	for i in rock_groups:
		var center := Vector3(rng.randf_range(-half.x + 4.0, half.x - 4.0), 0, rng.randf_range(-half.y + 4.0, half.y - 4.0))
		center.y = TerrainFactory.height_at(center.x, center.z, biome, half * 2.0)
		if biome == "kingdom":
			# Keep loose rock clusters off the playable core and out of the river.
			if _kingdom_prop_blocked(center.x, center.z):
				continue
			if absf(center.x - TerrainFactory.kingdom_river_x(center.z)) < 4.8:
				continue
		var group := Node3D.new()
		group.position = center
		for j in range(2 + (1 if quality == "high" else 0)):
			var rock := _make_kingdom_rock(rng, quality)
			rock.position = Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.65, 0.65))
			rock.scale *= rng.randf_range(0.45, 0.82)
			group.add_child(rock)
		cover_root.add_child(group)
	# Hundreds of tiny blades and pebbles are pure fill: batch them per material.
	StaticBatcher.batch_static(cover_root)


static func _dress_kingdom_life(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	for i in (3 if quality == "low" else 7):
		var reed := MeshFactory.make_grass_tuft(Color(0.16, 0.38, 0.22))
		var a := float(i) * 0.9
		var rx := 12.8 + cos(a) * 4.6
		var rz := -8.6 + sin(a) * 3.4
		reed.position = Vector3(rx, TerrainFactory.height_at(rx, rz, "kingdom") + 0.02, rz)
		parent.add_child(reed)
	var well := MeshFactory.make_well()
	well.position = Vector3(2.4, 0, 3.1)
	parent.add_child(well)
	var cart := MeshFactory.make_cart()
	cart.position = Vector3(1.1, 0, 11.2)
	cart.rotation_degrees.y = 12.0
	parent.add_child(cart)
	var stall_spots := [Vector3(-5.6, 0, 2.4), Vector3(6.2, 0, 2.8), Vector3(-3.2, 0, -4.4)]
	if quality == "low":
		stall_spots = stall_spots.slice(0, 1)
	for i in stall_spots.size():
		var stall := MeshFactory.make_market_stall()
		stall.position = stall_spots[i]
		stall.rotation_degrees.y = rng.randf_range(-18.0, 18.0)
		parent.add_child(stall)
	var crate_spots := [Vector3(-4.6, 0, 6.4), Vector3(-3.8, 0, 6.8), Vector3(4.4, 0, 6.2), Vector3(12.2, 0, 3.6)]
	if quality == "low":
		crate_spots = crate_spots.slice(0, 2)
	for i in crate_spots.size():
		var crate: Node3D = MeshFactory.make_crate() if i % 2 == 0 else MeshFactory.make_barrel()
		crate.position = crate_spots[i]
		crate.rotation_degrees.y = rng.randf_range(0.0, 50.0)
		parent.add_child(crate)


static func _build_village_hamlets(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Small homes sit just beyond the palisade, giving the kingdom a lived-in
	# settlement silhouette without crowding the central building slots.
	var homes: Array[Vector3] = [
		Vector3(-20.0, 0, -8.5),
		Vector3(-20.0, 0, 5.5),
		Vector3(20.0, 0, -8.5),
		Vector3(20.0, 0, 5.5),
		Vector3(-9.5, 0, -19.0),
		Vector3(9.5, 0, -19.0),
		Vector3(-15.0, 0, 22.0),
		Vector3(15.0, 0, 22.0),
	]
	var count := 2 if quality == "low" else (6 if quality == "med" else 8)
	var wall_colors: Array[Color] = [
		Color(0.72, 0.56, 0.38), Color(0.66, 0.49, 0.34),
		Color(0.76, 0.66, 0.48), Color(0.60, 0.48, 0.36),
		Color(0.73, 0.59, 0.43), Color(0.68, 0.54, 0.40),
		Color(0.78, 0.62, 0.44), Color(0.64, 0.52, 0.40),
	]
	var roof_colors: Array[Color] = [
		Color(0.48, 0.17, 0.13), Color(0.12, 0.32, 0.38),
		Color(0.52, 0.27, 0.16), Color(0.18, 0.30, 0.42),
		Color(0.46, 0.18, 0.16), Color(0.14, 0.37, 0.34),
		Color(0.56, 0.30, 0.16), Color(0.20, 0.36, 0.30),
	]
	for i in count:
		var home := Node3D.new()
		home.name = "village_house_%02d" % (i + 1)
		home.position = homes[i]
		home.position.y = TerrainFactory.height_at(home.position.x, home.position.z, "kingdom")
		home.rotation_degrees.y = [90.0, -90.0, 90.0, -90.0, 180.0, 180.0, 0.0, 0.0][i]
		parent.add_child(home)
		var wall := MeshFactory.add_box(home, Vector3(0, 0.88, 0), Vector3(2.25, 1.72, 2.05), wall_colors[i])
		wall.material_override = ArtMaterials.stone(wall_colors[i], quality)
		var foundation := MeshFactory.add_box(home, Vector3(0, 0.16, 0), Vector3(2.48, 0.30, 2.28), Color(0.48, 0.44, 0.37))
		foundation.material_override = ArtMaterials.stone(Color(0.58, 0.53, 0.44), quality)
		var roof := MeshFactory.add_prism(home, Vector3(0, 1.92, -0.02), Vector3(2.65, 0.82, 2.38), roof_colors[i])
		roof.material_override = ArtMaterials.roof(roof_colors[i], quality)
		# Exposed timber framing, carved corner stones and a capped ridge make each facade less box-like.
		var timber := ArtMaterials.wood(Color(0.34, 0.21, 0.12), quality)
		for side in [-1.0, 1.0]:
			for depth in [-1.0, 1.0]:
				var post := MeshFactory.add_box(home, Vector3(side * 1.02, 0.90, depth * 0.94), Vector3(0.11, 1.58, 0.12), Color(0.38, 0.24, 0.14))
				post.name = "village_timber_post"
				post.material_override = timber
			var cross := MeshFactory.add_box(home, Vector3(0, 1.48, side * 1.045), Vector3(2.08, 0.10, 0.075), Color(0.38, 0.24, 0.14))
			cross.material_override = timber
		var ridge := MeshFactory.add_box(home, Vector3(0, 2.36, -0.02), Vector3(2.78, 0.10, 0.12), Color(0.42, 0.25, 0.15))
		ridge.material_override = timber
		for side in [-1.0, 1.0]:
			var eave := MeshFactory.add_box(home, Vector3(0, 1.70, side * 1.10), Vector3(2.78, 0.12, 0.12), Color(0.40, 0.24, 0.14))
			eave.material_override = timber
		if quality == "high":
			for row in 2:
				for col in 5:
					var tile := MeshFactory.add_box(home, Vector3(-0.98 + float(col) * 0.48, 2.16 - float(row) * 0.10, -0.72 + float(row) * 0.72), Vector3(0.40, 0.045, 0.34), roof_colors[i].darkened(0.08 + float((row + col) % 2) * 0.05))
					tile.rotation_degrees.x = -18.0 if row == 0 else 18.0
					tile.material_override = ArtMaterials.roof(roof_colors[i].darkened(0.06), quality)
		MeshFactory.add_box(home, Vector3(0, 0.72, 1.04), Vector3(0.52, 1.18, 0.06), Color(0.20, 0.12, 0.075))
		for side in [-1.0, 1.0]:
			var window := MeshFactory.add_box(home, Vector3(side * 0.72, 1.12, 1.055), Vector3(0.36, 0.42, 0.055), Color(1.0, 0.66, 0.28))
			window.material_override = MeshFactory.mat(Color(1.0, 0.66, 0.28), 0.0, 0.38, Color(0.75, 0.34, 0.10))
			MeshFactory.add_box(home, Vector3(side * 0.72, 1.36, 1.08), Vector3(0.48, 0.09, 0.12), Color(0.78, 0.69, 0.54))
			for shutter_side in [-1.0, 1.0]:
				var shutter := MeshFactory.add_box(home, Vector3(side * 0.72 + shutter_side * 0.24, 1.10, 1.10), Vector3(0.10, 0.48, 0.08), Color(0.34, 0.21, 0.12))
				shutter.material_override = timber
		MeshFactory.add_box(home, Vector3(0, 0.13, 1.42), Vector3(1.48, 0.16, 0.72), Color(0.46, 0.31, 0.17))
		MeshFactory.add_box(home, Vector3(-0.72, 2.05, -0.48), Vector3(0.38, 0.82, 0.40), Color(0.48, 0.43, 0.36))
		MeshFactory.add_box(home, Vector3(-0.72, 2.49, -0.48), Vector3(0.48, 0.12, 0.48), Color(0.34, 0.30, 0.26))
		# Fenced yard with a gate opening and compact kitchen garden.
		for z in [-2.15, 2.15]:
			for x in [-1.45, -0.5, 0.5, 1.45]:
				if is_equal_approx(z, 2.15) and absf(x) < 0.6:
					continue
				var post := MeshFactory.add_box(home, Vector3(x, 0.38, z), Vector3(0.12, 0.76, 0.12), Color(0.34, 0.22, 0.12))
				post.name = "village_fence_post"
			if is_equal_approx(z, 2.15):
				var left_rail := MeshFactory.add_box(home, Vector3(-1.05, 0.28, z), Vector3(0.95, 0.12, 0.10), Color(0.48, 0.32, 0.17))
				left_rail.name = "village_fence"
				var right_rail := MeshFactory.add_box(home, Vector3(1.05, 0.28, z), Vector3(0.95, 0.12, 0.10), Color(0.48, 0.32, 0.17))
				right_rail.name = "village_fence"
			else:
				var fence := MeshFactory.add_box(home, Vector3(0, 0.28, z), Vector3(2.95, 0.12, 0.10), Color(0.48, 0.32, 0.17))
				fence.name = "village_fence"
		for x in [-1.48, 1.48]:
			var side_fence := MeshFactory.add_box(home, Vector3(x, 0.28, 0), Vector3(0.10, 0.12, 4.30), Color(0.48, 0.32, 0.17))
			side_fence.name = "village_fence"
		var garden := Node3D.new()
		garden.name = "village_garden"
		garden.position = Vector3(0.95, 0.02, -1.0)
		home.add_child(garden)
		MeshFactory.add_box(garden, Vector3.ZERO, Vector3(0.86, 0.07, 0.72), Color(0.34, 0.24, 0.13))
		for row in 3:
			for col in 3:
				MeshFactory.add_box(garden, Vector3(-0.28 + float(col) * 0.28, 0.15, -0.22 + float(row) * 0.22), Vector3(0.12, 0.25, 0.12), Color(0.20 + rng.randf() * 0.08, 0.42 + rng.randf() * 0.12, 0.14))
		if quality != "low":
			var woodpile := MeshFactory.add_box(home, Vector3(-1.75, 0.20, -0.95), Vector3(0.82, 0.24, 0.28), Color(0.42, 0.27, 0.14))
			woodpile.rotation_degrees.y = 18.0
			MeshFactory.add_cyl(home, Vector3(1.72, 0.28, 1.45), 0.20, 0.55, Color(0.48, 0.30, 0.16))
		for step in range(4):
			var stone := MeshFactory.add_box(home, Vector3(0.0, 0.045, 2.75 + float(step) * 0.48), Vector3(0.52, 0.09, 0.34), Color(0.52, 0.49, 0.42))
			stone.rotation_degrees.y = rng.randf_range(-8.0, 8.0)


static func _add_kingdom_village_paths(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# Narrow, irregular stone tracks connect the outer cottages to the packed
	# central road. Each paver follows the sampled terrain height independently.
	# End at each cottage's actual front step (matching its authored facing),
	# rather than running the stones through the house footprint.
	var homes: Array[Vector3] = [
		Vector3(-18.5, 0, -8.5), Vector3(-21.5, 0, 5.5),
		Vector3(21.5, 0, -8.5), Vector3(18.5, 0, 5.5),
		Vector3(-9.5, 0, -20.5), Vector3(9.5, 0, -20.5),
		Vector3(-15.0, 0, 22.0), Vector3(15.0, 0, 22.0)
	]
	var roadheads: Array[Vector3] = [
		Vector3(-3.4, 0, -4.0), Vector3(-3.4, 0, 6.0),
		Vector3(5.0, 0, -14.0), Vector3(3.4, 0, 6.0),
		Vector3(-1.8, 0, -11.0), Vector3(1.8, 0, -11.0),
		Vector3(-5.5, 0, 12.0), Vector3(5.5, 0, 12.0)
	]
	var paths_root := Node3D.new()
	paths_root.name = "kingdom_hamlet_paths"
	parent.add_child(paths_root)
	for route_index in homes.size():
		var path := TerrainFactory.make_land_path(roadheads[route_index], homes[route_index], 1.10, quality, rng.randf_range(-1.1, 1.1))
		path.name = "kingdom_hamlet_worn_path_%02d" % route_index
		paths_root.add_child(path)


static func _dress_kingdom_orchard(parent: Node3D, quality: String, rng: RandomNumberGenerator) -> void:
	# A compact orchard and flower verge give the outer grassland a second
	# visual layer beyond the town walls without expensive foliage systems.
	var count := 1 if quality == "low" else (2 if quality == "med" else 3)
	var orchard_center := Vector3(26.0, 0, 14.0)
	for i in count:
		var tree := MeshFactory.make_tree("meadow", rng)
		tree.name = "kingdom_orchard_tree"
		tree.scale = Vector3.ONE * (0.82 + float(i) * 0.08)
		tree.position = orchard_center + Vector3(float(i % 2) * 2.8 - 1.4, 0, float(i / 2) * 2.8 - 1.0)
		tree.position.y = TerrainFactory.height_at(tree.position.x, tree.position.z, "kingdom")
		parent.add_child(tree)
	for i in (2 if quality == "low" else 5):
		var bed := Node3D.new()
		bed.name = "village_flower_bed_%02d" % i
		var bx := -25.0 + float(i) * 1.3
		var bz := 13.5 + float(i % 2) * 1.1
		bed.position = Vector3(bx, TerrainFactory.height_at(bx, bz, "kingdom") + 0.02, bz)
		parent.add_child(bed)
		MeshFactory.add_box(bed, Vector3.ZERO, Vector3(0.92, 0.08, 0.62), Color(0.34, 0.25, 0.16))
		for j in 4:
			var bloom := MeshFactory.add_sphere(bed, Vector3(-0.30 + float(j) * 0.20, 0.18, 0.0), 0.09, [Color(0.82, 0.32, 0.28), Color(0.92, 0.72, 0.30), Color(0.78, 0.72, 0.84), Color(0.94, 0.84, 0.62)][(i + j) % 4])
			bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
