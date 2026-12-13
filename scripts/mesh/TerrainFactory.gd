class_name TerrainFactory
extends RefCounted


static var _macro_noise_cache: Dictionary = {}
static var _detail_noise_cache: FastNoiseLite
static var _micro_noise_cache: FastNoiseLite


static func _macro_noise(biome: String) -> FastNoiseLite:
	if _macro_noise_cache.has(biome):
		return _macro_noise_cache[biome]
	var macro_noise := FastNoiseLite.new()
	macro_noise.seed = 7319 if biome == "kingdom" else 1847
	macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	macro_noise.frequency = 0.018
	macro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	macro_noise.fractal_octaves = 4
	macro_noise.fractal_lacunarity = 2.05
	macro_noise.fractal_gain = 0.48
	_macro_noise_cache[biome] = macro_noise
	return macro_noise


static func _detail_noise() -> FastNoiseLite:
	if _detail_noise_cache != null:
		return _detail_noise_cache
	var detail_noise := FastNoiseLite.new()
	detail_noise.seed = 2917
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.095
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 3
	detail_noise.fractal_gain = 0.42
	_detail_noise_cache = detail_noise
	return detail_noise


static func _micro_noise() -> FastNoiseLite:
	if _micro_noise_cache != null:
		return _micro_noise_cache
	var micro_noise := FastNoiseLite.new()
	micro_noise.seed = 8841
	micro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	micro_noise.frequency = 0.24
	micro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	micro_noise.fractal_octaves = 2
	micro_noise.fractal_gain = 0.38
	_micro_noise_cache = micro_noise
	return micro_noise


static func kingdom_river_x(pz: float) -> float:
	return 27.0 + sin(pz * 0.075) * 3.8 + sin(pz * 0.19 + 0.7) * 0.75


static func height_at(px: float, pz: float, biome: String, _size: Vector2 = Vector2(64, 56)) -> float:
	var macro_noise := _macro_noise(biome)
	var detail_noise := _detail_noise()
	var macro := macro_noise.get_noise_2d(px, pz)
	var detail := detail_noise.get_noise_2d(px, pz)
	var micro := _micro_noise().get_noise_2d(px, pz)
	var ridge_field := 1.0 - absf(macro_noise.get_noise_2d(px * 1.35 + 83.0, pz * 1.35 - 41.0))
	var dist := Vector2(px, pz).length()
	var h := 0.0
	if biome == "kingdom":
		# Walkable bowl around the keep, then a rising rim and far ridges.
		var bowl := clampf((dist - 15.0) / 7.0, 0.0, 1.0)
		var far := clampf((dist - 22.0) / 16.0, 0.0, 1.0)
		h = detail * 0.05 * (1.0 - clampf(1.0 - dist / 15.5, 0.0, 1.0) * 0.85)
		# Fine erosion ripples are strongest on outer slopes and fade around the keep.
		h += micro * (0.035 + 0.105 * bowl)
		h += detail * 0.045 * far
		h += 1.45 * bowl + 3.2 * far
		h += macro * 0.55 * bowl + maxf(0.0, macro) * 2.8 * far
		h += pow(ridge_field, 2.15) * (0.9 * bowl + 1.6 * far)
		# South approach stays a valley so the gate road does not climb a wall.
		var gate := clampf(1.0 - absf(px) / 3.4, 0.0, 1.0) * clampf((pz - 7.0) / 20.0, 0.0, 1.0)
		h *= (1.0 - gate * 0.78)
		var pond := Vector2(px - 12.8, pz + 8.6).length()
		if pond < 5.2:
			h -= (1.0 - pond / 5.2) * 0.62
		# A meandering eastern stream cuts a shallow valley through the outer slopes.
		# The broad shoulders rise gently, while the narrow channel sits below grade.
		var river_distance := absf(px - kingdom_river_x(pz))
		var river_channel := exp(-pow(river_distance / 2.15, 2.0))
		var river_bank := exp(-pow((river_distance - 3.15) / 1.25, 2.0))
		h += river_bank * 0.22
		h -= river_channel * 1.05
		return h
	h = macro * 2.15 + detail * 0.24 + micro * 0.095 + pow(ridge_field, 3.0) * 0.34
	if dist < 9.0:
		h *= dist / 9.0
	return h


static func make_hills(size: Vector2, quality: String, biome: String, rng: RandomNumberGenerator) -> MeshInstance3D:
	# Denser terrain sampling removes the broad flat facets visible at gameplay zoom.
	# Keep mobile cost bounded while giving high quality a much smoother silhouette.
	var res := 18
	if quality == "med":
		res = 34
	elif quality == "high":
		res = 48
	if biome == "kingdom":
		# Higher sampling keeps ridgelines and eroded slopes smooth at strategic camera distance.
		res = 28 if quality == "low" else (54 if quality == "med" else 72)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array = []
	var pts: Array = []
	var grass := Color(0.34, 0.48, 0.26) if biome == "kingdom" else Color(0.36, 0.72, 0.28)
	var dirt := Color(0.72, 0.58, 0.38) if biome == "kingdom" else Color(0.93, 0.80, 0.50)
	var rock := Color(0.46, 0.42, 0.36)
	var macro_noise := _macro_noise(biome)
	var detail_noise := _detail_noise()
	var micro_noise := _micro_noise()
	match biome:
		"desert":
			grass = Color(0.93, 0.80, 0.50)
		"snow":
			grass = Color(0.82, 0.86, 0.88)
		"forest":
			grass = Color(0.22, 0.52, 0.20)
		"cave":
			grass = Color(0.18, 0.16, 0.2)
	for z in range(res + 1):
		for x in range(res + 1):
			var u := float(x) / float(res)
			var v := float(z) / float(res)
			var px := (u - 0.5) * size.x
			var pz := (v - 0.5) * size.y
			var h := height_at(px, pz, biome, size)
			pts.append(Vector3(px, h, pz))
			var c := grass
			var detail := detail_noise.get_noise_2d(px, pz)
			var micro := micro_noise.get_noise_2d(px, pz)
			var mottling := detail_noise.get_noise_2d(px * 1.8, pz * 1.8) * 0.055 + macro_noise.get_noise_2d(px * 0.55, pz * 0.55) * 0.035 + micro * 0.022
			# Fine mineral variation breaks up broad, uniform colour fields on slopes.
			var mineral := detail_noise.get_noise_2d(px * 0.42 + 31.0, pz * 0.42 - 17.0)
			var soil_fleck := micro_noise.get_noise_2d(px * 0.72 - 9.0, pz * 0.72 + 23.0)
			c = Color(
				clampf(grass.r + mottling + mineral * 0.018 + soil_fleck * 0.010, 0.0, 1.0),
				clampf(grass.g + mottling + mineral * 0.014 + soil_fleck * 0.006, 0.0, 1.0),
				clampf(grass.b + mottling * 0.6 + mineral * 0.010, 0.0, 1.0)
			)
			var hx := height_at(px + 0.9, pz, biome, size) - height_at(px - 0.9, pz, biome, size)
			var hz := height_at(px, pz + 0.9, biome, size) - height_at(px, pz - 0.9, biome, size)
			var slope := sqrt(hx * hx + hz * hz)
			if biome == "kingdom":
				if h < -0.12:
					c = Color(0.22, 0.34, 0.22)
				elif slope > 0.55 or h > 3.4:
					c = rock.lerp(dirt, clampf(slope, 0.0, 1.0))
				elif h > 1.6:
					c = c.lerp(dirt, 0.35)
			elif slope > 0.78:
				c = rock.lerp(dirt, clampf((slope - 0.78) * 1.8, 0.0, 0.72))
			elif slope > 0.42:
				c = c.lerp(dirt, clampf((slope - 0.42) * 0.48, 0.0, 0.24))
			if biome in ["kingdom", "meadow", "forest"]:
				var radial := Vector2(px, pz).length()
				var allow_road := biome != "kingdom" or radial < 20.0
				if allow_road:
					var straight := absf(px) < 2.4
					var bend := sin(pz * 0.085) * 2.8 + detail * 1.35
					var curved := absf(px - bend) < 2.0 and pz > -2.0
					if straight or curved:
						c = dirt
			cols.append(c)
	var stride := res + 1
	for z in range(res):
		for x in range(res):
			var i: int = z * stride + x
			_tri(st, pts, cols, i, i + 1, i + stride)
			_tri(st, pts, cols, i + 1, i + stride + 1, i + stride)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "hills"
	mi.mesh = st.commit()
	mi.material_override = ArtMaterials.ground_splat(quality)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _tri(st: SurfaceTool, pts: Array, cols: Array, a: int, b: int, c: int) -> void:
	st.set_color(cols[a])
	st.set_uv(Vector2(pts[a].x * 0.22, pts[a].z * 0.22))
	st.add_vertex(pts[a])
	st.set_color(cols[b])
	st.set_uv(Vector2(pts[b].x * 0.22, pts[b].z * 0.22))
	st.add_vertex(pts[b])
	st.set_color(cols[c])
	st.set_uv(Vector2(pts[c].x * 0.22, pts[c].z * 0.22))
	st.add_vertex(pts[c])


static func make_water(size: Vector2, quality: String) -> MeshInstance3D:
	var root_mi := MeshInstance3D.new()
	root_mi.name = "water_surface"
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 4 if quality == "low" else 10
	p.subdivide_depth = 4 if quality == "low" else 10
	root_mi.mesh = p
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;\nuniform vec4 water_color : source_color = vec4(0.20, 0.62, 0.85, 0.84);\nvoid vertex() {\n\tVERTEX.y += sin(TIME * 1.35 + VERTEX.x * 2.4) * 0.045 + sin(TIME * 0.85 + VERTEX.z * 1.9) * 0.032;\n}\nvoid fragment() {\n\tALBEDO = water_color.rgb;\n\tALPHA = water_color.a;\n\tROUGHNESS = 0.08;\n\tMETALLIC = 0.16;\n\tEMISSION = water_color.rgb * 0.20;\n}\n"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	root_mi.material_override = sm
	# Soft foam ring as a child torus-ish scaled torus of quads.
	var foam := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = minf(size.x, size.y) * 0.42
	ring.outer_radius = minf(size.x, size.y) * 0.50
	ring.rings = 10 if quality == "low" else 16
	ring.ring_segments = 6
	foam.mesh = ring
	foam.rotation_degrees = Vector3(90, 0, 0)
	foam.position = Vector3(0, 0.02, 0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.85, 0.92, 0.95, 0.35)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam.material_override = fm
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_mi.add_child(foam)
	return root_mi


static func scatter_grass(parent: Node3D, half: Vector2, quality: String, rng: RandomNumberGenerator, tint: Color, skip_disks = null, biome := "meadow") -> void:
	var n := 22
	if quality == "med":
		n = 52
	elif quality == "high":
		n = 78
	if tint.g > 0.5 and tint.r < 0.5:
		# The kingdom uses a fuller grass carpet; MultiMesh keeps this inexpensive.
		n = 36 if quality == "low" else (144 if quality == "med" else 220)
	var blade := PrismMesh.new()
	blade.size = Vector3(0.12, 0.42, 0.08)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = blade
	mm.instance_count = n
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1.0
	if quality == "low":
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var placed := 0
	var guard := 0
	var holes: Array = []
	if skip_disks != null:
		holes = skip_disks
	while placed < n and guard < n * 8:
		guard += 1
		var gx := rng.randf_range(-half.x + 3.0, half.x - 3.0)
		var gz := rng.randf_range(-half.y + 3.0, half.y - 3.0)
		if Vector2(gx, gz).length() < 7.5:
			continue
		var blocked := false
		for disk in holes:
			var hole: Vector3 = disk
			if Vector2(gx, gz).distance_to(Vector2(hole.x, hole.z)) < hole.y:
				blocked = true
				break
		if blocked:
			continue
		if biome == "kingdom" and absf(gx - kingdom_river_x(gz)) < 3.1:
			continue
		var xf := Transform3D.IDENTITY
		xf.origin = Vector3(gx, height_at(gx, gz, biome, half * 2.0) + 0.12, gz)
		xf.basis = Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(0.8 + rng.randf() * 0.5, 0.7 + rng.randf() * 0.7, 0.8))
		mm.set_instance_transform(placed, xf)
		placed += 1
	if placed <= 0:
		return
	mm.instance_count = placed
	parent.add_child(inst)
