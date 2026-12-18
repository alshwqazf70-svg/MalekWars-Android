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

const GROUND_SPLAT_SHADER := """shader_type spatial;
render_mode specular_schlick_ggx, cull_back;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 grass_tint : source_color = vec3(0.52, 0.62, 0.40);
uniform vec3 dirt_tint : source_color = vec3(0.78, 0.66, 0.49);
uniform vec3 rock_tint : source_color = vec3(0.70, 0.68, 0.62);
uniform vec3 override_color : source_color = vec3(1.0);
uniform float override_mix = 0.0;
uniform float meadow_variation = 0.0;
varying vec3 w_pos;
varying vec3 w_norm;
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
void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 w = max(COLOR.rgb, vec3(0.0));
	float sum = max(w.r + w.g + w.b, 0.001);
	w /= sum;
	// Break up interpolated biome borders only where two or more ground layers meet.
	// Low-frequency world-space variation avoids visible grid-aligned splat edges
	// without adding geometry, texture samples, or per-pixel loops.
	float transition = 1.0 - max(max(w.r, w.g), w.b);
	float border_noise = (noise21(w_pos.xz * 0.24 + vec2(13.0, 37.0)) - 0.5) * 0.12;
	float border_mix = border_noise * clamp(transition * 2.8, 0.0, 1.0);
	w.g = max(w.g + border_mix, 0.0);
	w.r = max(w.r - border_mix * 0.65, 0.0);
	w.b = max(w.b - border_mix * 0.35, 0.0);
	float varied_sum = max(w.r + w.g + w.b, 0.001);
	w /= varied_sum;
	vec3 g = sample_land(grass_tex, UV) * grass_tint;
	// Keep the original texture grain with less contrast at phone resolution.
	vec3 grass_mean = vec3(0.22, 0.34, 0.13) * grass_tint;
	g = mix(g, grass_mean, 0.42 * meadow_variation);
	vec3 d = sample_land(dirt_tex, UV * 1.12) * dirt_tint;
	vec3 rk = sample_land(rock_tex, UV * 0.78) * rock_tint;
	vec3 land = g * w.g + d * w.r + rk * w.b;
	// Broad, irregular albedo drift avoids the repeated sine bands of the old ground.
	float macro_noise = noise21(UV * 0.14);
	float micro_noise = noise21(UV * 2.35 + vec2(17.0, 9.0));
	float ground_grain = noise21(w_pos.xz * 1.35 + vec2(31.0, 7.0));
	float meadow = noise21(w_pos.xz * 0.17 + vec2(4.0, 19.0));
	land *= mix(vec3(1.0), mix(vec3(0.91, 0.97, 0.87), vec3(1.10, 1.04, 0.91), meadow * w.g), meadow_variation);
	land *= 1.0 + (macro_noise - 0.5) * 0.14 + (micro_noise - 0.5) * 0.055
		+ (ground_grain - 0.5) * 0.035;
	// Steep faces get real triplanar rock instead of stretched top-down grass.
	float steep = 1.0 - clamp(w_norm.y, 0.0, 1.0);
	vec3 tri = texture(rock_tex, w_pos.zy * 0.35).rgb * abs(w_norm.x)
		+ texture(rock_tex, w_pos.xz * 0.35).rgb * abs(w_norm.y)
		+ texture(rock_tex, w_pos.xy * 0.35).rgb * abs(w_norm.z);
	land = mix(land, tri * rock_tint, smoothstep(0.35, 0.75, steep));
	land = mix(land, override_color, override_mix);
	land *= vec3(0.96, 0.97, 0.91);
	land = clamp(land, vec3(0.035), mix(vec3(0.82, 0.80, 0.72), vec3(0.96), override_mix));
	ALBEDO = land;
	ROUGHNESS = mix(0.96, 0.74, w.b);
	// Baked per-vertex ambient occlusion (Color.a) keeps ravines readable.
	AO = mix(0.72, 1.0, COLOR.a);
	AO_LIGHT_AFFECT = 0.35;
}
"""

# Per-biome splat tints: snow, desert, cave and fortress ground no longer use
# the meadow palette.
const BIOME_SPLAT := {
	"kingdom": {"g": Vector3(0.57, 0.72, 0.45), "d": Vector3(0.83, 0.72, 0.53), "r": Vector3(0.74, 0.69, 0.58), "ov": Vector3(1, 1, 1), "om": 0.0},
	"meadow": {"g": Vector3(0.52, 0.62, 0.40), "d": Vector3(0.78, 0.66, 0.49), "r": Vector3(0.70, 0.68, 0.62), "ov": Vector3(1, 1, 1), "om": 0.0},
	"forest": {"g": Vector3(0.30, 0.44, 0.26), "d": Vector3(0.55, 0.45, 0.32), "r": Vector3(0.55, 0.55, 0.52), "ov": Vector3(1, 1, 1), "om": 0.0},
	"desert": {"g": Vector3(0.80, 0.70, 0.46), "d": Vector3(0.85, 0.72, 0.48), "r": Vector3(0.72, 0.62, 0.48), "ov": Vector3(0.86, 0.74, 0.50), "om": 0.45},
	"snow": {"g": Vector3(0.90, 0.93, 0.97), "d": Vector3(0.72, 0.74, 0.78), "r": Vector3(0.62, 0.66, 0.72), "ov": Vector3(0.93, 0.95, 0.99), "om": 0.70},
	"cave": {"g": Vector3(0.25, 0.28, 0.26), "d": Vector3(0.30, 0.26, 0.24), "r": Vector3(0.34, 0.32, 0.36), "ov": Vector3(0.22, 0.20, 0.26), "om": 0.50},
	"fortress": {"g": Vector3(0.45, 0.44, 0.38), "d": Vector3(0.55, 0.50, 0.42), "r": Vector3(0.55, 0.53, 0.50), "ov": Vector3(1, 1, 1), "om": 0.0},
}

const GRASS_SHADER := """shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec4 grass_color : source_color = vec4(0.20, 0.42, 0.14, 1.0);
uniform float sway_strength = 1.0;
varying float grass_variation;
varying float grass_height;
void vertex() {
	// INSTANCE_CUSTOM is available in the vertex stage: carry its per-instance
	// hue variation to fragment while keeping wind work in the same draw call.
	float phase = INSTANCE_CUSTOM.x * 6.283;
	float amp = INSTANCE_CUSTOM.y * sway_strength;
	grass_variation = INSTANCE_CUSTOM.z;
	grass_height = clamp(VERTEX.y / 0.36, 0.0, 1.0);
	VERTEX.x += sin(TIME * 1.7 + phase) * amp * VERTEX.y;
	VERTEX.z += cos(TIME * 1.3 + phase) * amp * 0.6 * VERTEX.y;
}
void fragment() {
	float variation = (grass_variation - 0.5) * 0.10;
	float blade_light = mix(0.48, 0.82, smoothstep(0.0, 1.0, grass_height));
	ALBEDO = clamp(grass_color.rgb * blade_light * (1.0 + variation), vec3(0.02), vec3(1.0));
}
"""

const WATER_SHADER := """shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
uniform vec4 shallow_color : source_color = vec4(0.10, 0.56, 0.72, 0.78);
uniform vec4 deep_color : source_color = vec4(0.025, 0.30, 0.48, 0.94);
uniform vec4 foam_color : source_color = vec4(0.78, 0.94, 0.96, 1.0);
uniform vec3 sun_dir = vec3(-0.5, 0.8, 0.3);
uniform float flow_speed = 0.55;
uniform int mode = 0;
varying vec3 w_pos;
varying vec3 w_norm;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	float t = TIME;
	float a1 = 0.042;
	float a2 = 0.028;
	float h = sin(t * 1.3 + VERTEX.x * 2.1) * a1 + sin(t * 0.9 + VERTEX.z * 1.7 + VERTEX.x * 0.6) * a2;
	float dx = cos(t * 1.3 + VERTEX.x * 2.1) * a1 * 2.1 + cos(t * 0.9 + VERTEX.z * 1.7 + VERTEX.x * 0.6) * a2 * 0.6;
	float dz = cos(t * 0.9 + VERTEX.z * 1.7 + VERTEX.x * 0.6) * a2 * 1.7;
	// Pin shoreline vertices so waves cannot repeatedly flood the shallow rim.
	float edge = (mode == 1) ? COLOR.a : 1.0 - smoothstep(0.30, 0.50, length(UV - vec2(0.5)));
	float wave_mask = smoothstep(0.0, 0.55, edge);
	h *= wave_mask;
	dx *= wave_mask;
	dz *= wave_mask;
	VERTEX.y += h;
	NORMAL = normalize(vec3(-dx, 1.0, -dz));
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float shore = (mode == 1) ? COLOR.a : 1.0 - smoothstep(0.30, 0.50, length(UV - vec2(0.5)));
	if (shore <= 0.01) {
		discard;
	}
	vec2 flow = vec2(0.0, TIME * flow_speed);
	float n1 = vnoise(w_pos.xz * 2.2 + flow);
	float n2 = vnoise(w_pos.xz * 4.8 - flow * 1.55);
	vec3 n = normalize(w_norm + vec3((n1 - 0.5) * 0.42, 0.0, (n2 - 0.5) * 0.42));
	vec3 view_w = normalize(CAMERA_POSITION_WORLD - w_pos);
	float fres = pow(1.0 - clamp(dot(n, view_w), 0.0, 1.0), 3.0);
	float depth = clamp(shore * 0.78 + vnoise(w_pos.xz * 0.34) * 0.22, 0.0, 1.0);
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, depth);
	col = mix(col, vec3(0.42, 0.57, 0.64), fres * 0.32);
	float foam_band = (mode == 1) ? 1.0 - smoothstep(0.05, 0.30, shore) : 1.0 - smoothstep(0.02, 0.16, shore);
	// Soft thresholding gives the shoreline foam broken, rounded flecks instead of hard pixel-like specks.
	float foam_noise = smoothstep(0.63, 0.82, vnoise(w_pos.xz * 3.0 + flow * 1.2));
	col = mix(col, foam_color.rgb, foam_band * foam_noise * 0.24);
	float glint = pow(max(dot(reflect(-normalize(sun_dir), n), view_w), 0.0), 90.0);
	ALBEDO = col;
	ROUGHNESS = mix(0.30, 0.48, fres);
	SPECULAR = 0.22;
	EMISSION = col * 0.02 + vec3(glint) * 0.18;
	ALPHA = mix(shallow_color.a, deep_color.a, shore) * smoothstep(0.0, 0.08, shore);
}
"""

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
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tex := texture(path)
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(uv, uv, uv)
	# Keep diffuse sky response consistent on large flat walls at every preset.
	# Low still reduces geometry, shadows, vegetation and animation work.
	_cache[key] = m
	return m


static func stone(tint: Color, quality := "med") -> StandardMaterial3D:
	# Weathered limestone should read as porous stone, not chalk-white plastic.
	# A restrained warm absorption keeps sunlit facades from clipping to white.
	var weathered_tint := tint * Color(0.84, 0.81, 0.75, 1.0)
	# A slightly tighter texel scale keeps ashlar seams legible on tall facades;
	# the restrained tint variation avoids the flat chalk-white look in sun.
	return make(STONE_TEX, weathered_tint, 0.015, 0.89, 3.0, quality)


static func roof(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(ROOF_TEX, tint, 0.04, 0.62, 3.0, quality)


static func wood(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(WOOD_TEX, tint, 0.0, 0.88, 2.5, quality)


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


static func skin(tint: Color, quality := "med") -> StandardMaterial3D:
	# Flesh is matte, warm and never metallic. The substrate is the dirt sheet on
	# purpose: cloth_teal.jpg has a mean colour of (18, 65, 70), so tinting skin
	# with it turned every fallback face green-black. dirt_path.jpg averages
	# (157, 125, 87) and multiplies to a believable tan under the same tint.
	var m := make(DIRT_TEX, tint, 0.0, 0.74, 2.4, quality)
	m.resource_name = "character_skin"
	return m


static func cloth(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(CLOTH_TEX, tint, 0.0, 0.86, 1.8, quality)


static func leather(tint: Color, quality := "med") -> StandardMaterial3D:
	return make(LEATHER_TEX, tint, 0.02, 0.86, 2.0, quality)


static func from_color(c: Color, quality := "med", metallic := 0.05) -> StandardMaterial3D:
	# Map untextured procedural parts onto the authored albedo set. Flesh and
	# dark leather now have their own branches: routing skin through stone() and
	# leather through wood() made the procedural fallback kit look like carved
	# statues wearing timber.
	if metallic >= 0.28 or (c.r > 0.72 and c.g > 0.55 and c.b < 0.38):
		return metal(c, quality)
	# Dark, warm, low-saturation browns are leather. Wood is lighter and yellower
	# (higher green), roofs are far more red (lower green).
	if c.r <= 0.45 and c.g >= c.r * 0.55 and c.g < 0.26 and c.b < 0.20 and c.g > c.b:
		return leather(c, quality)
	# Roof tiles are strongly red; requiring a low green keeps warm brown wood
	# from being tiled over with terracotta.
	if c.r > c.g + 0.12 and c.r > c.b + 0.14 and c.g < 0.48 and c.g < c.r * 0.55:
		return roof(c, quality)
	if c.g > c.r + 0.06 and c.g > c.b:
		return grass(c, quality)
	# Warm, bright reds with a mid green and a real blue channel are skin.
	if c.r > 0.62 and c.g > 0.42 and c.g < 0.76 and c.b >= 0.24 and c.r > c.g and c.g > c.b:
		return skin(c, quality)
	if c.r > 0.28 and c.b < 0.24 and c.g > 0.12 and c.r >= c.g * 0.92:
		return wood(c, quality)
	return stone(c, quality)


static func ground_splat(quality := "med", biome := "meadow") -> Material:
	# COLOR.rgb = dirt / grass / rock weights, COLOR.a = baked ambient occlusion.
	var key := "ground_splat_%s_%s" % [quality, biome]
	if _cache.has(key):
		return _cache[key]
	var grass_tex := texture(GRASS_TEX)
	var dirt_tex := texture(DIRT_TEX)
	if grass_tex == null or dirt_tex == null:
		var fallback := grass(Color(0.88, 0.92, 0.82), quality).duplicate() as StandardMaterial3D
		fallback.vertex_color_use_as_albedo = true
		_cache[key] = fallback
		return fallback
	# Natural slopes must not inherit the masonry joints of the facade sheet.
	# Neutral soil grain supplies non-directional weathering; tint supplies stone.
	var stone_tex := texture(DIRT_TEX)
	var sh := Shader.new()
	sh.code = GROUND_SPLAT_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("grass_tex", grass_tex)
	sm.set_shader_parameter("dirt_tex", dirt_tex)
	sm.set_shader_parameter("rock_tex", stone_tex if stone_tex else dirt_tex)
	var palette: Dictionary = BIOME_SPLAT.get(biome, BIOME_SPLAT["meadow"])
	sm.set_shader_parameter("grass_tint", palette["g"])
	sm.set_shader_parameter("dirt_tint", palette["d"])
	sm.set_shader_parameter("rock_tint", palette["r"])
	sm.set_shader_parameter("override_color", palette["ov"])
	sm.set_shader_parameter("override_mix", float(palette["om"]))
	sm.set_shader_parameter("meadow_variation", 1.0 if biome == "kingdom" else 0.0)
	_cache[key] = sm
	return sm


static func path_material() -> ShaderMaterial:
	if _cache.has("land_path"):
		return _cache["land_path"]
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D soil : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
	vec3 grain = texture(soil, UV * vec2(1.0, 8.0)).rgb;
	float wear = sin(UV.y * 83.0 + sin(UV.x * 17.0)) * 0.018;
	float ruts = exp(-pow((abs(UV.x - 0.5) - 0.25) * 20.0, 2.0));
	ALBEDO = grain * vec3(0.64, 0.58, 0.45) * (1.0 - ruts * 0.13);
	ROUGHNESS = 1.0;
	ALPHA = smoothstep(0.0, 0.19, UV.x + wear) * smoothstep(0.0, 0.19, 1.0 - UV.x + wear)
		* smoothstep(0.0, 0.08, UV.y) * smoothstep(0.0, 0.08, 1.0 - UV.y) * 0.66;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("soil", texture(DIRT_TEX))
	_cache["land_path"] = material
	return material


static func damp_bank_material() -> ShaderMaterial:
	if _cache.has("damp_bank"):
		return _cache["damp_bank"]
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D soil : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
	vec3 grain = texture(soil, UV * vec2(1.7, 2.3)).rgb;
	float ragged = sin(UV.y * 31.0 + sin(UV.x * 19.0)) * 0.045;
	ALBEDO = grain * vec3(0.39, 0.41, 0.30);
	ROUGHNESS = 0.95;
	ALPHA = smoothstep(0.0, 0.35, UV.x + ragged) * smoothstep(0.0, 0.35, 1.0 - UV.x + ragged)
		* smoothstep(0.0, 0.30, UV.y) * smoothstep(0.0, 0.30, 1.0 - UV.y) * 0.30;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("soil", texture(DIRT_TEX))
	_cache["damp_bank"] = material
	return material


static func grass_clump_material(tint: Color, quality := "med") -> ShaderMaterial:
	# Tinted per call (grass tufts and the instanced carpet share one shader).
	var key := "grass_clump_%s_%s" % [tint, quality]
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = GRASS_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("grass_color", tint)
	sm.set_shader_parameter("sway_strength", 0.12 if quality == "low" else 1.0)
	_cache[key] = sm
	return sm


static func water_material(mode: int, quality: String) -> ShaderMaterial:
	# One GLES3-safe water shader for ponds (mode 0) and the river (mode 1).
	# The vertex pass rebuilds NORMAL so the wave animation shades correctly;
	# the old material moved VERTEX.y while leaving the normals flat.
	var key := "water_%d_%s" % [mode, quality]
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("mode", mode)
	sm.set_shader_parameter("flow_speed", 0.35 if quality == "low" else 0.55)
	# Clear, saturated fantasy-blue water with restrained opacity so the shoreline
	# remains readable over the carved riverbed on GLES3 mobile devices.
	sm.set_shader_parameter("shallow_color", Color(0.22, 0.42, 0.36, 0.84))
	sm.set_shader_parameter("deep_color", Color(0.07, 0.23, 0.26, 0.96))
	sm.set_shader_parameter("foam_color", Color(0.72, 0.84, 0.79, 1.0))
	_cache[key] = sm
	return sm


static func all_texture_paths() -> PackedStringArray:
	return PackedStringArray([STONE_TEX, ROOF_TEX, WOOD_TEX, GRASS_TEX, DIRT_TEX, METAL_TEX, CLOTH_TEX, LEATHER_TEX])
