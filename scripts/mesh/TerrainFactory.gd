class_name TerrainFactory
extends RefCounted


static func make_hills(size: Vector2, quality: String, biome: String, rng: RandomNumberGenerator) -> MeshInstance3D:
	# Denser terrain sampling removes the broad flat facets visible at gameplay zoom.
	# Keep mobile cost bounded while giving high quality a much smoother silhouette.
	var res := 18
	if quality == "med":
		res = 34
	elif quality == "high":
		res = 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array = []
	var pts: Array = []
	var grass := Color(0.30, 0.52, 0.22)
	var dirt := Color(0.48, 0.38, 0.24)
	# Seeded multi-scale noise replaces repeating sine-wave hills with broad landforms.
	var macro_noise := FastNoiseLite.new()
	macro_noise.seed = 7319 if biome == "kingdom" else 1847
	macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	macro_noise.frequency = 0.018
	macro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	macro_noise.fractal_octaves = 4
	macro_noise.fractal_lacunarity = 2.05
	macro_noise.fractal_gain = 0.48
	var detail_noise := FastNoiseLite.new()
	detail_noise.seed = 2917
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.095
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 3
	detail_noise.fractal_gain = 0.42
	match biome:
		"desert":
			grass = Color(0.72, 0.58, 0.32)
		"snow":
			grass = Color(0.82, 0.86, 0.88)
		"forest":
			grass = Color(0.14, 0.32, 0.14)
		"cave":
			grass = Color(0.18, 0.16, 0.2)
	for z in range(res + 1):
		for x in range(res + 1):
			var u := float(x) / float(res)
			var v := float(z) / float(res)
			var px := (u - 0.5) * size.x
			var pz := (v - 0.5) * size.y
			var macro := macro_noise.get_noise_2d(px, pz)
			var detail := detail_noise.get_noise_2d(px, pz)
			var ridge_field := 1.0 - absf(macro_noise.get_noise_2d(px * 1.35 + 83.0, pz * 1.35 - 41.0))
			var h := macro * 2.15 + detail * 0.24 + pow(ridge_field, 3.0) * 0.34
			var dist := Vector2(px, pz).length()
			if biome == "kingdom":
				# Flatten the full buildable town footprint, then blend into hills
				# beyond the outer wall instead of placing a giant plane over them.
				var relief := clampf((dist - 17.5) / 8.0, 0.0, 1.0)
				h *= relief
				if dist > 17.5:
					var rim_noise := detail_noise.get_noise_2d(px * 1.7, pz * 1.7) * 0.22
					h += rim_noise * relief
			elif dist < 9.0:
				h *= dist / 9.0
			if biome == "kingdom" and absf(px) < 2.2:
				h *= 0.12
			pts.append(Vector3(px, h, pz))
			var c := grass
			var mottling := detail_noise.get_noise_2d(px * 1.8, pz * 1.8) * 0.055 + macro_noise.get_noise_2d(px * 0.55, pz * 0.55) * 0.035
			c = Color(clampf(grass.r + mottling, 0.0, 1.0), clampf(grass.g + mottling, 0.0, 1.0), clampf(grass.b + mottling * 0.6, 0.0, 1.0))
			if biome in ["kingdom", "meadow", "forest"]:
				var straight := absf(px) < 2.4
				# Curved noise-driven road from the gate (south) toward the world edge.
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
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ArtMaterials.grass(Color(0.88, 0.92, 0.82), quality)
	(mi.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _tri(st: SurfaceTool, pts: Array, cols: Array, a: int, b: int, c: int) -> void:
	st.set_color(cols[a])
	st.set_uv(Vector2(pts[a].x * 0.12, pts[a].z * 0.12))
	st.add_vertex(pts[a])
	st.set_color(cols[b])
	st.set_uv(Vector2(pts[b].x * 0.12, pts[b].z * 0.12))
	st.add_vertex(pts[b])
	st.set_color(cols[c])
	st.set_uv(Vector2(pts[c].x * 0.12, pts[c].z * 0.12))
	st.add_vertex(pts[c])


static func make_water(size: Vector2, quality: String) -> MeshInstance3D:
	var root_mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	p.subdivide_width = 3 if quality == "low" else 8
	p.subdivide_depth = 3 if quality == "low" else 8
	root_mi.mesh = p
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
uniform vec4 water_color : source_color = vec4(0.08, 0.46, 0.82, 0.82);
void vertex() {
	VERTEX.y += sin(TIME * 1.4 + VERTEX.x * 2.2) * 0.04 + sin(TIME * 0.9 + VERTEX.z * 1.7) * 0.03;
}
void fragment() {
	ALBEDO = water_color.rgb;
	ALPHA = water_color.a;
	ROUGHNESS = 0.12;
	METALLIC = 0.22;
	EMISSION = water_color.rgb * 0.18;
}
"""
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


static func scatter_grass(parent: Node3D, half: Vector2, quality: String, rng: RandomNumberGenerator, tint: Color) -> void:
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
	while placed < n and guard < n * 8:
		guard += 1
		var gx := rng.randf_range(-half.x + 3.0, half.x - 3.0)
		var gz := rng.randf_range(-half.y + 3.0, half.y - 3.0)
		if Vector2(gx, gz).length() < 7.5:
			continue
		var xf := Transform3D.IDENTITY
		xf.origin = Vector3(gx, 0.12, gz)
		xf.basis = Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(0.8 + rng.randf() * 0.5, 0.7 + rng.randf() * 0.7, 0.8))
		mm.set_instance_transform(placed, xf)
		placed += 1
	if placed <= 0:
		return
	mm.instance_count = placed
	parent.add_child(inst)
