extends RefCounted
## Loads the baked CC0 models (see tools/bake_models.py): animated crowd units
## stored as vertex-animation textures, and static vertex-coloured props.

const DIR := "res://assets/models/"
const TEX_W := 1024

static var _units := {}
const Chibi := preload("res://src/units/chibi_mesh.gd")
static var _props := {}
static var _prop_material: StandardMaterial3D

## {mesh, pos, nrm, rows, run_frames, attack_frames, run_seconds, attack_seconds}
static func unit(name: String, detail := 1.0, tier := 0) -> Dictionary:
	if Chibi.KINDS.has(name) and not Chibi.BIG.has(name):
		var key := "%s@%.2f#%d" % [name, detail, tier]
		if not _units.has(key):
			_units[key] = Chibi.build(name, detail, tier)
		return _units[key]
	if _units.has(name):
		return _units[name]
	# BIG kinds (champions, giants, golems, the warlord) keep their baked
	# models: the chibi tiers are for the rank and file. BIG kinds without
	# a baked file still fall back to the procedural build below.
	if Chibi.KINDS.has(name) and not (Chibi.BIG.has(name) and FileAccess.file_exists(DIR + name + ".vat")):
		_units[name] = Chibi.build(name)
		return _units[name]
	var bytes := FileAccess.get_file_as_bytes(DIR + name + ".vat")
	if bytes.size() < 28 or bytes.slice(0, 4).get_string_from_ascii() != "VAT1":
		push_error("Bad model: " + name)
		return {}
	var verts := bytes.decode_u32(4)
	var indices := bytes.decode_u32(8)
	var run := bytes.decode_u32(12)
	var attack := bytes.decode_u32(16)
	var at := 28
	var colours := PackedColorArray()
	colours.resize(verts)
	for i in verts:
		colours[i] = Color8(bytes[at + i * 4], bytes[at + i * 4 + 1], bytes[at + i * 4 + 2], bytes[at + i * 4 + 3])
	at += verts * 4
	var index := bytes.slice(at, at + indices * 4).to_int32_array()
	at += indices * 4
	var frames := run + attack
	var rows := ceili(float(verts) / TEX_W)
	var textures: Array = []
	var first := PackedVector3Array()
	var normals := PackedVector3Array()
	first.resize(verts)
	normals.resize(verts)
	for set_index in 2:
		var data := PackedByteArray()
		for f in frames:
			var start := at + f * verts * 6
			data.append_array(bytes.slice(start, start + verts * 6))
			var pad := PackedByteArray()
			pad.resize((rows * TEX_W - verts) * 6)
			data.append_array(pad)
		var out := first if set_index == 0 else normals
		for i in verts:
			var o := at + i * 6
			out[i] = Vector3(bytes.decode_half(o), bytes.decode_half(o + 2), bytes.decode_half(o + 4))
		if set_index == 0:
			first = out
		else:
			normals = out
		textures.append(ImageTexture.create_from_image(
			Image.create_from_data(TEX_W, rows * frames, false, Image.FORMAT_RGBH, data)))
		at += frames * verts * 6
	var ids := PackedVector2Array()
	ids.resize(verts)
	for i in verts:
		ids[i] = Vector2(i, 0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = first
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV2] = ids
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_units[name] = {
		"mesh": mesh, "pos": textures[0], "nrm": textures[1], "rows": rows,
		"run_frames": run, "attack_frames": attack,
		"run_seconds": bytes.decode_float(20), "attack_seconds": bytes.decode_float(24),
	}
	return _units[name]

static func prop_material() -> StandardMaterial3D:
	if _prop_material == null:
		_prop_material = StandardMaterial3D.new()
		_prop_material.vertex_color_use_as_albedo = true
		_prop_material.vertex_color_is_srgb = true
		_prop_material.roughness = 0.8
	return _prop_material

static func prop(name: String) -> ArrayMesh:
	if _props.has(name):
		return _props[name]
	var bytes := FileAccess.get_file_as_bytes(DIR + name + ".msh")
	if bytes.size() < 8 or bytes.slice(0, 4).get_string_from_ascii() != "MSH1":
		push_error("Bad prop: " + name)
		return ArrayMesh.new()
	var n := bytes.decode_u32(4)
	var f := bytes.slice(8).to_float32_array()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	verts.resize(n)
	normals.resize(n)
	colours.resize(n)
	for i in n:
		verts[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
		var j := (n + i) * 3
		normals[i] = Vector3(f[j], f[j + 1], f[j + 2])
		var k := (n * 2 + i) * 3
		colours[i] = Color(f[k], f[k + 1], f[k + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_props[name] = mesh
	return mesh
