class_name ArtMaterials
extends RefCounted

const STONE_TEX := "res://assets/materials/stone_wall.jpg"
const ROOF_TEX := "res://assets/materials/roof_tiles.jpg"
const WOOD_TEX := "res://assets/materials/wood_planks.jpg"
const GRASS_TEX := "res://assets/materials/grass_ground.jpg"
const DIRT_TEX := "res://assets/materials/dirt_path.jpg"
const METAL_TEX := "res://assets/materials/metal_armor.jpg"
const CLOTH_TEX := "res://assets/materials/cloth_teal.jpg"
const LEATHER_TEX := "res://assets/materials/leather.jpg"

static var _cache: Dictionary = {}


static func texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var res = load(path)
	if res is Texture2D:
		return res
	return null


static func make(path: String, albedo: Color, metallic := 0.04, roughness := 0.82, uv := 3.0, quality := "med") -> StandardMaterial3D:
	var key := "%s_%s_%.2f_%.2f_%.1f_%s" % [path, albedo, metallic, roughness, uv, quality]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var tex := texture(path)
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(uv, uv, uv)
	if quality == "low":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_cache[key] = m
	return m


static func stone(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(STONE_TEX, tint, 0.02, 0.88, 2.4, quality)


static func roof(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(ROOF_TEX, tint, 0.04, 0.62, 2.8, quality)


static func wood(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(WOOD_TEX, tint, 0.0, 0.9, 2.2, quality)


static func grass(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(GRASS_TEX, tint, 0.0, 1.0, 8.0, quality)


static func dirt(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(DIRT_TEX, tint, 0.0, 0.95, 4.0, quality)


static func metal(tint: Color, quality := "med") -> StandardMaterial3D:
	# metal_armor.jpg supplies brushed breakup without a normal map (stdlib/GLES3 safe).
	var m := make(METAL_TEX, tint, 0.55, 0.42, 1.6, quality)
	m.uv1_offset = Vector3(0.07, 0.13, 0.0)
	m.roughness = 0.38
	return m


static func cloth(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(CLOTH_TEX, tint, 0.0, 0.78, 1.8, quality)


static func leather(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(LEATHER_TEX, tint, 0.02, 0.86, 2.0, quality)


static func all_texture_paths() -> PackedStringArray:
	return PackedStringArray([STONE_TEX, ROOF_TEX, WOOD_TEX, GRASS_TEX, DIRT_TEX, METAL_TEX, CLOTH_TEX, LEATHER_TEX])
