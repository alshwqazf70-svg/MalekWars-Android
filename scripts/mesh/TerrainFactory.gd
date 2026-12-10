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
			# Multi-frequency fields break the obvious repeated wave pattern in the old terrain.
			var continental := sin(px * 0.071 + sin(pz * 0.043) * 2.1) * 0.46 + cos(pz * 0.093 + sin(px * 0.057) * 1.7) * 0.38
			var rolling := sin((px + pz * 0.63) * 0.19 + cos(px * 0.11 - pz * 0.17)) * 0.18
			var detail := sin(px * 0.43 + pz * 0.17) * 0.085 + cos(pz * 0.37 - px * 0.11) * 0.065
			var fine := sin(px * 0.91 + pz * 0.37) * 0.028 + cos(pz * 0.83 - px * 0.41) * 0.022
			var ridge := pow(absf(sin(px * 0.075 + cos(pz * 0.08) * 1.4)), 3.0) * 0.20
			var micro := sin(px * 1.73 + pz * 0.63) * 0.014 + cos(pz * 1.51 - px * 0.72) * 0.012
			var h := continental + rolling + detail + fine + ridge + micro
			var dist := Vector2(px, pz).length()
			if biome == "kingdom":
				# Flatten the full buildable town footprint, then blend into hills
				# beyond the outer wall instead of placing a giant plane over them.
				var relief := clampf((dist - 17.5) / 8.0, 0.0, 1.0)
				h *= relief
				if dist > 17.5:
					h += sin(dist * 0.42 + atan2(pz, px) * 2.0) * 0.18 * relief
			elif dist < 9.0:
				h *= dist / 9.0
			if biome == "kingdom" and absf(px) < 2.2:
				h *= 0.12
			pts.append(Vector3(px, h, pz))
			var c := grass
			var mottling := sin(px * 0.34 + pz * 0.17) * 0.035 + cos(pz * 0.29 - px * 0.21) * 0.025
			c = Color(clampf(grass.r + mottling, 0.0, 1.0), clampf(grass.g + mottling, 0.0, 1.0), clampf(grass.b + mottling * 0.6, 0.0, 1.0))
			if absf(px) < 2.4 and biome in ["kingdom", "meadow", "forest"]:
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
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	mi.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.46, 0.82, 0.88)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.18
	m.roughness = 0.12
	if quality == "low":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mi.material_override = m
	return mi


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
