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
	# Weathered limestone should read as porous stone, not chalk-white plastic.
	# A restrained warm absorption keeps sunlit facades from clipping to white.
	var weathered_tint := tint * Color(0.86, 0.83, 0.77, 1.0)
	# A slightly tighter texel scale keeps ashlar seams legible on tall facades;
	# the restrained tint variation avoids the flat chalk-white look in sun.
	return make(STONE_TEX, weathered_tint, 0.015, 0.91, 2.8, quality)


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
	var key := "metal_offset_%s_%s" % [tint, quality]
	if _cache.has(key):
		return _cache[key]
	var m := make(METAL_TEX, tint, 0.55, 0.38, 1.6, quality).duplicate() as StandardMaterial3D
	m.uv1_offset = Vector3(0.07, 0.13, 0.0)
	_cache[key] = m
	return m


static func cloth(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(CLOTH_TEX, tint, 0.0, 0.86, 1.8, quality)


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
	# COLOR.rgb = dirt / grass / rock weights. Dual UVs reduce tiling on GLES3.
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
	var stone_tex := texture(STONE_TEX)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode specular_schlick_ggx, cull_back;
uniform sampler2D grass_tex : source_color;
uniform sampler2D dirt_tex : source_color;
uniform sampler2D rock_tex : source_color;
uniform vec3 grass_tint : source_color = vec3(0.52, 0.62, 0.40);
vec3 sample_land(sampler2D tex, vec2 uv) {
	vec3 a = texture(tex, uv).rgb;
	vec3 b = texture(tex, uv * 0.41 + vec2(0.19, 0.33)).rgb;
	return mix(a, b, 0.42);
}
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec3 w = max(COLOR.rgb, vec3(0.0));
	float sum = max(w.r + w.g + w.b, 0.001);
	w /= sum;
	vec3 g = sample_land(grass_tex, UV) * grass_tint;
	vec3 d = sample_land(dirt_tex, UV * 1.12) * vec3(0.78, 0.66, 0.49);
	vec3 rk = sample_land(rock_tex, UV * 0.78) * vec3(0.70, 0.68, 0.62);
	vec3 land = g * w.g + d * w.r + rk * w.b;
	// Broad, irregular albedo drift avoids the repeated sine bands of the old ground.
	float macro_noise = noise21(UV * 0.22);
	float micro_noise = noise21(UV * 1.7 + vec2(17.0, 9.0));
	float variation = (macro_noise - 0.5) * 0.11 + (micro_noise - 0.5) * 0.045;
	land *= 1.0 + variation;
	// Keep bright daylight readable without bleaching the grass, dirt or stone.
	land *= vec3(0.90, 0.91, 0.86);
	land = clamp(land, vec3(0.035), vec3(0.82, 0.80, 0.72));
	ALBEDO = land;
	ROUGHNESS = mix(0.96, 0.74, w.b);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("grass_tex", grass_tex)
	sm.set_shader_parameter("dirt_tex", dirt_tex)
	sm.set_shader_parameter("rock_tex", stone_tex if stone_tex else dirt_tex)
	_cache[key] = sm
	return sm


static func all_texture_paths() -> PackedStringArray:
	return PackedStringArray([STONE_TEX, ROOF_TEX, WOOD_TEX, GRASS_TEX, DIRT_TEX, METAL_TEX, CLOTH_TEX, LEATHER_TEX])
