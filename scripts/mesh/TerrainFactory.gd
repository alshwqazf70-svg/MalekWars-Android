class_name TerrainFactory
extends RefCounted


static func make_hills(size: Vector2, quality: String, biome: String, rng: RandomNumberGenerator) -> MeshInstance3D:
	var res := 12
	if quality == "med":
		res = 18
	elif quality == "high":
		res = 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	var grass := Color(0.30, 0.52, 0.22)
	var dirt := Color(0.48, 0.38, 0.24)
	var rock := Color(0.50, 0.48, 0.42)
	match biome:
		"desert":
			grass = Color(0.72, 0.58, 0.32)
			dirt = Color(0.78, 0.62, 0.36)
		"snow":
			grass = Color(0.82, 0.86, 0.88)
			dirt = Color(0.7, 0.74, 0.78)
		"forest":
			grass = Color(0.14, 0.32, 0.14)
		"cave":
			grass = Color(0.18, 0.16, 0.2)
	for z in res + 1:
		for x in res + 1:
			var u := float(x) / float(res)
			var v := float(z) / float(res)
			var px := (u - 0.5) * size.x
			var pz := (v - 0.5) * size.y
			var h := 0.0
			h += sin(px * 0.18 + rng.randf() * 0.01) * 0.55
			h += cos(pz * 0.15) * 0.4
			h += sin((px + pz) * 0.08) * 0.7
			var dist := Vector2(px, pz).length()
			if dist < 9.0:
				h *= dist / 9.0
			if biome == "kingdom" and absf(px) < 2.2:
				h *= 0.15
			verts.append(Vector3(px, h, pz))
			var c := grass
			if absf(px) < 2.4 and biome in ["kingdom", "meadow", "forest"]:
				c = dirt
			elif h > 0.85:
				c = rock.lerp(grass, 0.3)
			cols.append(c)
	for z in res:
		for x in res:
			var i := z * (res + 1) + x
			_tri(st, verts, cols, i, i + 1, i + res + 1)
			_tri(st, verts, cols, i + 1, i + res + 2, i + res + 1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := ArtMaterials.grass(Color(0.85, 0.9, 0.8), quality)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _tri(st: SurfaceTool, verts: Array[Vector3], cols: Array[Color], a: int, b: int, c: int) -> void:
	st.set_color(cols[a])
	st.set_uv(Vector2(verts[a].x * 0.12, verts[a].z * 0.12))
	st.add_vertex(verts[a])
	st.set_color(cols[b])
	st.set_uv(Vector2(verts[b].x * 0.12, verts[b].z * 0.12))
	st.add_vertex(verts[b])
	st.set_color(cols[c])
	st.set_uv(Vector2(verts[c].x * 0.12, verts[c].z * 0.12))
	st.add_vertex(verts[c])


static func make_water(size: Vector2, quality: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = size
	mi.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.18, 0.38, 0.52, 0.72)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.35
	m.roughness = 0.18
	if quality == "low":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mi.material_override = m
	return mi


static func scatter_grass(parent: Node3D, half: Vector2, quality: String, rng: RandomNumberGenerator, tint: Color) -> void:
	var n := 24
	if quality == "med":
		n = 48
	elif quality == "high":
		n = 72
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
		var xf := Transform3D()
		xf = xf.scaled(Vector3(0.8 + rng.randf() * 0.6, 0.7 + rng.randf() * 0.8, 0.8))
		xf.origin = Vector3(gx, 0.12, gz)
		xf.basis = xf.basis.rotated(Vector3.UP, rng.randf() * TAU)
		mm.set_instance_transform(placed, xf)
		placed += 1
	mm.instance_count = placed
	parent.add_child(inst)
