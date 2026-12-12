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
	if not ResourceLoader.exists(path):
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
	var m := make(METAL_TEX, tint, 0.55, 0.38, 1.6, quality).duplicate() as StandardMaterial3D
	m.uv1_offset = Vector3(0.07, 0.13, 0.0)
	return m


static func cloth(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(CLOTH_TEX, tint, 0.0, 0.78, 1.8, quality)


static func leather(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(LEATHER_TEX, tint, 0.02, 0.86, 2.0, quality)


static func from_color(c: Color, quality := "med", metallic := 0.05) -> StandardMaterial3D:
	# Map untextured procedural parts onto the authored albedo set.
	if metallic >= 0.28 or (c.r > 0.72 and c.g > 0.55 and c.b < 0.38):
		return metal(c, quality)
	if c.r > c.g + 0.12 and c.r > c.b + 0.14 and c.g < 0.48:
		return roof(c, quality)
	if c.g > c.r + 0.06 and c.g > c.b:
		return grass(c, quality)
	if c.r > 0.28 and c.b < 0.24 and c.g > 0.12 and c.r >= c.g * 0.92:
		return wood(c, quality)
	return stone(c, quality)


static func ground_splat(quality := "med") -> Material:
	# Mix grass/dirt albedos from vertex colour (r > g => dirt). GLES3 Compatibility.
	var key := "ground_splat_%s" % quality
	if _cache.has(key):
		return _cache[key]
	var grass_tex := texture(GRASS_TEX)
	var dirt_tex := texture(DIRT_TEX)
	if grass_tex == null or dirt_tex == null:
		var fallback := grass(Color(0.88, 0.92, 0.82), quality).duplicate() as StandardMaterial3D
		fallback.vertex_color_use_as_albedo = true
		_cache[key] = fallback
		return fallback
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode specular_schlick_ggx, cull_back;\nuniform sampler2D grass_tex : source_color;\nuniform sampler2D dirt_tex : source_color;\nuniform vec3 grass_tint : source_color = vec3(0.86, 0.92, 0.78);\nvoid fragment() {\n\tvec3 g = texture(grass_tex, UV).rgb * grass_tint;\n\tvec3 d = texture(dirt_tex, UV * 1.35).rgb;\n\tfloat dirt_w = clamp((COLOR.r - COLOR.g) * 6.5, 0.0, 1.0);\n\tALBEDO = mix(g, d, dirt_w) * mix(vec3(1.0), COLOR.rgb, 0.28);\n\tROUGHNESS = mix(0.96, 0.88, dirt_w);\n}\n"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("grass_tex", grass_tex)
	sm.set_shader_parameter("dirt_tex", dirt_tex)
	_cache[key] = sm
	return sm


static func all_texture_paths() -> PackedStringArray:
	return PackedStringArray([STONE_TEX, ROOF_TEX, WOOD_TEX, GRASS_TEX, DIRT_TEX, METAL_TEX, CLOTH_TEX, LEATHER_TEX])
