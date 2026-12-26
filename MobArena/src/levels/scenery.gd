extends Node3D
## Everything beside the road: painted ground, dense procedural vegetation and
## rocks, and a few big animated landmarks. All art is built in code; repeated
## props are drawn with one MultiMesh per kind.

const Meshes := preload("res://src/units/mesh_library.gd")
const LevelData := preload("res://src/levels/level_data.gd")

## Painted ground: large colour patches, fine speckle, and per-world features.
const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 base : source_color;
uniform vec3 alt : source_color;
uniform vec3 fleck : source_color;
uniform vec3 glow : source_color;
uniform vec3 rune : source_color;
uniform int style = 0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = world.xz;
	float big = noise(p * 0.55) * 0.65 + noise(p * 1.7) * 0.35;
	vec3 col = mix(base, alt, smoothstep(0.46, 0.56, big));
	// Small round flecks: grass clumps, pebbles, snow glints.
	vec2 cell = floor(p * 5.0);
	vec2 local = fract(p * 5.0) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.5;
	float dot_ = 1.0 - smoothstep(0.1, 0.2, length(local));
	col = mix(col, fleck, dot_ * step(0.68, hash(cell)));
	col *= 0.94 + 0.12 * noise(p * 6.0);
	vec3 emit = vec3(0.0);
	if (style == 1) { // wind ripples in the sand
		float r = sin((p.y + noise(p * 0.8) * 1.6) * 7.0);
		col *= 1.0 + 0.07 * smoothstep(0.4, 1.0, r) - 0.05 * smoothstep(0.4, 1.0, -r);
	} else if (style == 2) { // glowing cracks
		float crack = abs(noise(p * 1.1) - 0.5) + abs(noise(p * 2.7) - 0.5) * 0.35;
		emit = glow * (1.0 - smoothstep(0.02, 0.07, crack)) * (0.8 + 0.2 * sin(TIME * 2.0 + p.y));
	}
	// Sparse ley sigils make the surrounding terrain feel ancient without
	// competing with the battle lane or requiring extra meshes.
	vec2 rune_grid = p * 0.22;
	vec2 rune_cell = floor(rune_grid);
	vec2 rune_uv = fract(rune_grid) - 0.5;
	float rune_seed = hash(rune_cell + vec2(23.0, 7.0));
	float rune_radius = mix(0.16, 0.23, hash(rune_cell + vec2(5.0, 11.0)));
	float ring_mark = 1.0 - smoothstep(0.012, 0.03, abs(length(rune_uv) - rune_radius));
	float cross_x = 1.0 - smoothstep(0.012, 0.028, abs(rune_uv.x));
	float cross_y = 1.0 - smoothstep(0.012, 0.028, abs(rune_uv.y));
	float glyph = max(ring_mark, min(cross_x, cross_y) * step(0.78, rune_seed));
	float rune_glow = glyph * step(0.82, hash(rune_cell + vec2(17.0, 31.0)));
	emit += rune * rune_glow * (0.26 + 0.08 * sin(TIME * 1.8 + rune_seed * 6.28));
	ALBEDO = col;
	EMISSION = emit;
}
"""

## Shallow sea with rolling foam lines along the shore.
const SEA_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color;
uniform float shore = 7.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float d = p.x - shore - sin(p.y * 0.9 + TIME * 0.7) * 0.18 - sin(p.y * 2.3) * 0.07;
	vec3 col = mix(vec3(0.25, 0.86, 0.82), deep, smoothstep(0.0, 3.5, d));
	float waves = sin(d * 5.0 + TIME * 2.2 + sin(p.y * 1.4) * 0.8);
	float foam = smoothstep(0.82, 0.98, waves) * (1.0 - smoothstep(0.6, 2.2, d));
	foam = max(foam, 1.0 - smoothstep(0.08, 0.24, d));
	float spark = sin(p.x * 3.1 + TIME * 1.4) * sin(p.y * 2.7 - TIME * 1.1);
	col += vec3(0.12) * smoothstep(0.75, 1.0, spark);
	ALBEDO = mix(col, vec3(0.96, 0.99, 1.0), foam);
	ROUGHNESS = 0.18;
}
"""

## The sky is a painted dome rather than a flat clear colour: two colours and a
## soft sun disc, all of it unlit and cheap enough for GL Compatibility.
const SKY_SHADER := """shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 top : source_color;
uniform vec3 bottom : source_color;
uniform vec3 sun_dir = vec3(0.25, 0.35, -1.0);
uniform vec3 sun_color : source_color;
uniform float sun_power = 0.55;
varying float height;
varying vec3 dir;
void vertex() {
	height = normalize(VERTEX).y;
	dir = normalize(VERTEX);
}
void fragment() {
	float t = smoothstep(-0.18, 0.75, height);
	vec3 col = mix(bottom, top, t);
	vec3 sd = normalize(sun_dir);
	float d = max(dot(normalize(dir), sd), 0.0);
	col += sun_color * pow(d, 22.0) * sun_power;
	col += sun_color * pow(d, 3.0) * sun_power * 0.12;
	ALBEDO = col;
}
"""

## Broad shafts of light leaning out of the sun: two quads, additive.
const RAY_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform vec3 tint : source_color;
uniform float power = 0.13;
varying vec2 uv;
void vertex() {
	uv = UV;
}
void fragment() {
	float across = smoothstep(0.0, 0.45, uv.x) * smoothstep(1.0, 0.55, uv.x);
	float along = smoothstep(0.0, 0.25, uv.y) * smoothstep(1.0, 0.35, uv.y);
	ALBEDO = tint * across * along * power;
}
"""

const RUNE_COLORS := {
	"oasis": Color(1.0, 0.72, 0.24), "beach": Color(0.25, 0.88, 1.0),
	"night": Color(0.65, 0.82, 1.0), "dunes": Color(1.0, 0.58, 0.2),
	"canyon": Color(0.38, 0.88, 1.0), "volcano": Color(1.0, 0.32, 0.08),
	"crystal": Color(0.32, 0.92, 1.0), "sakura": Color(1.0, 0.48, 0.72),
	"jungle": Color(0.36, 1.0, 0.52), "sunset": Color(1.0, 0.58, 0.24),
}

var theme: Dictionary
var theme_name := "oasis"
var _material: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _spin: Array[Node3D] = []
var _bob: Array[Node3D] = []
var _clouds: Array[Node3D] = []
var _time := 0.0

# ------------------------------------------------------------------- colours

## A sphere whose colour fades from dark at the bottom to light at the top.
func _blob(b, center: Vector3, radius: float, col: Color, squash := 1.0, segments := 9, rings := 6) -> void:
	var prof := []
	for i in rings + 1:
		var a := -PI / 2 + PI * i / rings
		prof.append(Vector2(cos(a) * radius, sin(a) * radius * squash))
	for i in rings:
		var k := (float(i) + 0.5) / rings
		b.style(col.darkened(0.28).lerp(col.lightened(0.22), k))
		b.lathe([prof[i], prof[i + 1]], segments, Transform3D(Basis.IDENTITY, center))

func _leaf_blade(b, from: Vector3, to: Vector3, width: float) -> void:
	var across := (to - from).cross(Vector3.UP).normalized() * width
	var mid := from.lerp(to, 0.5) + Vector3(0, width * 0.5, 0)
	var up := Vector3.UP
	for tri: Array in [[from, mid + across, to], [from, to, mid - across]]:
		b.tri(tri[0], tri[1], tri[2], up, up, up)
		b.tri(tri[0], tri[2], tri[1], up, up, up)

# -------------------------------------------------------------------- props

func _prop_mesh(kind: String) -> ArrayMesh:
	var b := Meshes.Builder.new()
	var leaf: Color = theme["leaf"]
	var rock: Color = theme["rock"]
	var snow: bool = theme.has("snow")
	var wood := Color(0.52, 0.30, 0.14)
	var white := Color(0.95, 0.97, 1.0)
	match kind:
		"tree", "tree2":
			var tone := leaf if kind == "tree" else leaf.lerp(Color(0.62, 0.78, 0.12), 0.45)
			b.style(wood)
			b.lathe([Vector2(0.2, 0), Vector2(0.11, 0.3), Vector2(0.1, 0.9), Vector2(0, 0.92)], 7)
			_blob(b, Vector3(0, 1.25, 0), 0.66, tone)
			_blob(b, Vector3(-0.45, 1.0, 0.15), 0.42, tone.darkened(0.08))
			_blob(b, Vector3(0.45, 1.08, -0.1), 0.45, tone.darkened(0.04))
			_blob(b, Vector3(0.05, 1.78, 0.02), 0.42, tone.lightened(0.1))
			_blob(b, Vector3(0.1, 1.08, 0.46), 0.36, tone.lightened(0.04))
		"bush":
			_blob(b, Vector3(0, 0.24, 0), 0.4, leaf, 0.85)
			_blob(b, Vector3(0.34, 0.16, 0.12), 0.28, leaf.lightened(0.1), 0.85, 8, 5)
			_blob(b, Vector3(-0.32, 0.15, -0.05), 0.27, leaf.darkened(0.08), 0.85, 8, 5)
			if snow:
				b.style(white)
				b.sphere(Vector3(0, 0.46, 0), 0.3, 8, 4, Vector3(1, 0.55, 1))
			else:
				b.style(Color(0.95, 0.2, 0.3))
				for p: Vector3 in [Vector3(0.1, 0.5, 0.25), Vector3(-0.2, 0.42, 0.22), Vector3(0.3, 0.36, 0.3)]:
					b.sphere(p, 0.06, 6, 4)
		"pine":
			b.style(wood.darkened(0.2))
			b.lathe([Vector2(0.15, 0), Vector2(0.1, 0.45), Vector2(0, 0.46)], 6)
			for k in 4:
				var y := 0.3 + k * 0.42
				var r := 0.78 - k * 0.15
				b.style(leaf.darkened(0.12).lerp(leaf.lightened(0.18), k / 3.0))
				b.lathe([Vector2(0, y), Vector2(r, y), Vector2(0, y + 0.7)], 9)
				b.style(white)
				b.lathe([Vector2(r * 0.62, y + 0.28), Vector2(r * 0.34, y + 0.48), Vector2(0, y + 0.74)], 9)
		"palm":
			var at := Vector3.ZERO
			for k in 6:
				var next := at + Vector3(0.04 + k * 0.035, 0.34, 0)
				b.style(Color(0.62, 0.40, 0.20) if k % 2 == 0 else Color(0.74, 0.52, 0.28))
				b.capsule(at, next, 0.13 - k * 0.009, 7)
				at = next
			for k in 9:
				var ang := TAU * k / 9.0 + 0.2
				var dir := Vector3(cos(ang), 0, sin(ang))
				var mid := at + dir * 0.6 + Vector3(0, 0.22, 0)
				b.style(leaf if k % 2 == 0 else leaf.lightened(0.18))
				_leaf_blade(b, at, mid, 0.2)
				_leaf_blade(b, mid, at + dir * 1.25 + Vector3(0, -0.25, 0), 0.17)
			b.style(Color(0.45, 0.27, 0.12))
			for p: Vector3 in [Vector3(0.11, -0.12, 0.06), Vector3(-0.1, -0.12, -0.05), Vector3(0.0, -0.14, 0.13)]:
				b.sphere(at + p, 0.12, 7, 4)
		"tuft":
			var g: Color = leaf.lightened(0.16) if not theme.has("snow") else Color(0.75, 0.85, 0.95)
			for k in 7:
				var ang := k * 2.4
				var base := Vector3(cos(ang), 0, sin(ang)) * 0.09
				b.style(g.darkened(0.15 * float(k % 2)))
				_leaf_blade(b, base, base * 2.4 + Vector3(0, 0.26 + 0.05 * (k % 3), 0), 0.04)
		"flowers":
			var cols := [Color(1.0, 1.0, 1.0), Color(1.0, 0.82, 0.1), Color(1.0, 0.35, 0.55), Color(0.55, 0.45, 1.0)]
			var pick: int = _rng.randi() % cols.size()
			for k in 6:
				var p := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * 0.07 * k
				b.style(cols[(pick + k / 3) % cols.size()])
				for petal in 4:
					var a := TAU * petal / 4.0
					b.sphere(p + Vector3(cos(a) * 0.055, 0.13, sin(a) * 0.055), 0.045, 6, 3, Vector3(1, 0.5, 1))
				b.style(Color(1.0, 0.75, 0.05))
				b.sphere(p + Vector3(0, 0.15, 0), 0.032, 6, 3)
				b.style(Color(0.25, 0.55, 0.15))
				b.sphere(p + Vector3(0.05, 0.03, 0.02), 0.07, 5, 3, Vector3(1, 0.4, 1))
		"rock":
			_blob(b, Vector3(0, 0.18, 0), 0.46, rock, 0.75, 6, 4)
			_blob(b, Vector3(0.4, 0.09, 0.2), 0.26, rock.lightened(0.08), 0.8, 5, 3)
			_blob(b, Vector3(-0.32, 0.07, 0.28), 0.18, rock.darkened(0.05), 0.8, 5, 3)
			if snow:
				b.style(white)
				b.sphere(Vector3(0, 0.44, 0), 0.31, 6, 3, Vector3(1.1, 0.45, 0.9))
		"pebbles":
			for k in 5:
				var p := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * 0.1 * k
				b.style(rock.lightened(0.05 * (k % 3)))
				b.sphere(p + Vector3(0, 0.03, 0), 0.1 - k * 0.012, 6, 3, Vector3(1.2, 0.6, 1))
		"mesa":
			# Layered sandstone with a lighter cap.
			var y := 0.0
			for k in 5:
				var r := 1.15 - k * 0.13 + 0.06 * (k % 2)
				b.style(rock.darkened(0.2) if k % 2 == 0 else rock.lightened(0.06))
				b.lathe([Vector2(r, y), Vector2(r * 0.94, y + 0.36), Vector2(0, y + 0.37)], 7)
				y += 0.36
			b.style(rock.lightened(0.28))
			b.lathe([Vector2(0.58, y), Vector2(0.52, y + 0.1), Vector2(0, y + 0.12)], 7)
			b.style(rock.darkened(0.1))
			b.lathe([Vector2(0.45, 0), Vector2(0.3, 1.0), Vector2(0, 1.05)], 6, Transform3D(Basis.IDENTITY, Vector3(1.05, 0, 0.4)))
		"cactus":
			var green := Color(0.22, 0.56, 0.24)
			b.style(green)
			b.capsule(Vector3(0, 0, 0), Vector3(0, 1.1, 0), 0.19, 9)
			b.capsule(Vector3(0, 0.55, 0), Vector3(0.38, 0.58, 0), 0.11, 8)
			b.style(green.lightened(0.14))
			b.capsule(Vector3(0.38, 0.58, 0), Vector3(0.38, 0.98, 0), 0.11, 8)
			b.capsule(Vector3(0, 0.36, 0), Vector3(-0.34, 0.38, 0), 0.1, 8)
			b.capsule(Vector3(-0.34, 0.38, 0), Vector3(-0.34, 0.7, 0), 0.1, 8)
			b.style(Color(1.0, 0.4, 0.58))
			b.sphere(Vector3(0, 1.32, 0), 0.1, 7, 4)
			b.sphere(Vector3(0.38, 1.12, 0), 0.07, 7, 4)
		"lantern":
			b.style(rock.lightened(0.1))
			b.lathe([Vector2(0.3, 0), Vector2(0.18, 0.12), Vector2(0.1, 0.2), Vector2(0.09, 0.62), Vector2(0.22, 0.7), Vector2(0, 0.72)], 8)
			b.style(Color(1.0, 0.82, 0.4))
			b.rbox(Vector3(0, 0.86, 0), Vector3(0.3, 0.26, 0.3), 0.05)
			b.style(rock.darkened(0.15))
			b.lathe([Vector2(0.36, 0.99), Vector2(0.1, 1.16), Vector2(0.07, 1.24), Vector2(0, 1.26)], 8)
		"ruin":
			# A broken temple column beside its fallen drum.
			b.style(rock.lightened(0.12))
			b.rbox(Vector3(0, 0.1, 0), Vector3(0.7, 0.2, 0.7), 0.05)
			b.lathe([Vector2(0.24, 0.2), Vector2(0.21, 1.3), Vector2(0.28, 1.36), Vector2(0, 1.38)], 10)
			b.style(rock.darkened(0.08))
			b.lathe([Vector2(0.22, 0), Vector2(0.22, 0.4), Vector2(0, 0.41)], 10, Transform3D(Basis.IDENTITY, Vector3(0.55, 0, 0.3)))
			b.style(leaf)
			b.sphere(Vector3(-0.15, 1.38, 0.05), 0.17, 8, 5, Vector3(1.2, 0.6, 1.1))
		"bones":
			b.style(Color(0.93, 0.88, 0.74))
			b.sphere(Vector3(0, 0.14, 0), 0.17, 8, 5)
			for k in 4:
				var x := 0.28 + k * 0.14
				b.capsule(Vector3(x, 0, -0.14), Vector3(x, 0.2 - k * 0.025, 0), 0.028, 5)
				b.capsule(Vector3(x, 0.2 - k * 0.025, 0), Vector3(x, 0, 0.14), 0.028, 5)
			b.style(Color(0.2, 0.12, 0.1))
			b.sphere(Vector3(-0.06, 0.16, 0.14), 0.045, 6, 4)
			b.sphere(Vector3(0.06, 0.16, 0.14), 0.045, 6, 4)
		"umbrella":
			b.style(Color(0.95, 0.95, 0.92))
			b.capsule(Vector3.ZERO, Vector3(0, 0.95, 0), 0.035, 6)
			for k in 8:
				var a0 := TAU * k / 8.0
				var a1 := TAU * (k + 1) / 8.0
				b.style(Color(0.96, 0.22, 0.2) if k % 2 == 0 else Color(1.0, 0.96, 0.9))
				var top := Vector3(0, 1.2, 0)
				var p0 := Vector3(cos(a0) * 0.65, 0.86, sin(a0) * 0.65)
				var p1 := Vector3(cos(a1) * 0.65, 0.86, sin(a1) * 0.65)
				b.tri(top, p0, p1, Vector3.UP, Vector3.UP, Vector3.UP)
				b.tri(top, p1, p0, Vector3.UP, Vector3.UP, Vector3.UP)
			b.style(Color(0.1, 0.6, 0.95))
			b.rbox(Vector3(0.5, 0.05, 0.35), Vector3(0.45, 0.05, 0.8), 0.02)
		"starfish":
			b.style(Color(1.0, 0.5, 0.2))
			for k in 5:
				var a := TAU * k / 5.0
				b.capsule(Vector3(0, 0.03, 0), Vector3(cos(a) * 0.2, 0.02, sin(a) * 0.2), 0.045, 6)
		"snowman":
			_blob(b, Vector3(0, 0.3, 0), 0.34, white)
			_blob(b, Vector3(0, 0.76, 0), 0.24, white)
			_blob(b, Vector3(0, 1.1, 0), 0.17, white)
			b.style(Color(0.1, 0.1, 0.14))
			b.sphere(Vector3(-0.06, 1.14, 0.15), 0.03, 6, 4)
			b.sphere(Vector3(0.06, 1.14, 0.15), 0.03, 6, 4)
			b.lathe([Vector2(0.16, 1.22), Vector2(0.15, 1.25), Vector2(0.1, 1.26), Vector2(0.1, 1.44), Vector2(0, 1.45)], 10)
			b.style(Color(1.0, 0.5, 0.1))
			b.capsule(Vector3(0, 1.08, 0.16), Vector3(0, 1.07, 0.32), 0.028, 6)
			b.style(Color(0.9, 0.16, 0.2))
			b.lathe([Vector2(0.19, 0.93), Vector2(0.2, 0.98), Vector2(0.17, 1.01)], 10)
		"mushroom":
			for p: Array in [[Vector3(0, 0, 0), 1.0], [Vector3(0.3, 0, 0.14), 0.65]]:
				var at: Vector3 = p[0]
				var s: float = p[1]
				b.style(Color(0.96, 0.92, 0.82))
				b.capsule(at, at + Vector3(0, 0.2 * s, 0), 0.07 * s, 7)
				b.style(Color(0.95, 0.18, 0.14))
				b.sphere(at + Vector3(0, 0.27 * s, 0), 0.19 * s, 10, 5, Vector3(1, 0.65, 1))
				b.style(white)
				for k in 4:
					var a := k * TAU / 4.0 + 0.5
					b.sphere(at + Vector3(cos(a) * 0.11 * s, 0.36 * s, sin(a) * 0.11 * s), 0.035 * s, 6, 3)
		"house":
			b.style(Color(0.96, 0.90, 0.74))
			b.rbox(Vector3(0, 0.5, 0), Vector3(1.3, 1.0, 1.1), 0.05)
			var roof := Color(0.82, 0.22, 0.14) if not snow else Color(0.45, 0.2, 0.16)
			b.style(roof)
			b.lathe([Vector2(1.12, 0.95), Vector2(0.0, 1.85)], 4, Transform3D(Basis(Vector3.UP, PI / 4), Vector3.ZERO))
			if snow:
				b.style(white)
				b.lathe([Vector2(0.62, 1.45), Vector2(0.0, 1.9)], 4, Transform3D(Basis(Vector3.UP, PI / 4), Vector3.ZERO))
			b.style(wood)
			b.rbox(Vector3(0, 0.32, 0.56), Vector3(0.32, 0.62, 0.06), 0.02)
			for x: float in [-0.42, 0.42]:
				b.style(wood.darkened(0.2))
				b.rbox(Vector3(x, 0.62, 0.56), Vector3(0.3, 0.3, 0.04), 0.01)
				b.style(Color(1.0, 0.86, 0.35))
				b.rbox(Vector3(x, 0.62, 0.585), Vector3(0.22, 0.22, 0.02), 0.005)
			b.style(rock.darkened(0.1))
			b.rbox(Vector3(0.36, 1.5, -0.2), Vector3(0.18, 0.55, 0.18), 0.03)
		"obelisk":
			# Ancient standing stone with an inlaid, world-coloured rune.
			var rune: Color = RUNE_COLORS.get(theme_name, Color(0.35, 0.85, 1.0))
			b.style(rock.darkened(0.28))
			b.lathe([Vector2(0.58, 0), Vector2(0.68, 0.12), Vector2(0.48, 0.22)], 8)
			b.style(rock.darkened(0.08))
			b.lathe([Vector2(0.38, 0.18), Vector2(0.3, 0.34), Vector2(0.25, 1.55), Vector2(0.36, 1.68), Vector2(0, 2.08)], 7)
			b.style(rune.darkened(0.1))
			b.rbox(Vector3(0, 0.93, 0.255), Vector3(0.07, 0.92, 0.025), 0.012)
			b.rbox(Vector3(0, 1.27, 0.27), Vector3(0.32, 0.045, 0.025), 0.01)
			b.style(rune.lightened(0.2))
			b.sphere(Vector3(0, 2.0, 0.04), 0.12, 8, 5)
		"spike":
			# Obsidian shard cluster with ember tips.
			for k in 4:
				var h := 1.5 - k * 0.27
				var p := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * 0.2 * k
				var lean := Basis(Vector3(sin(k * 1.7), 0, cos(k * 1.7)).normalized(), 0.14 * k)
				b.style(Color(0.16, 0.08, 0.12))
				b.lathe([Vector2(0.26, 0), Vector2(0.14, h * 0.6), Vector2(0, h)], 5, Transform3D(lean, p))
				b.style(Color(1.0, 0.42, 0.06))
				b.lathe([Vector2(0.27, 0), Vector2(0.2, h * 0.16)], 5, Transform3D(lean, p))
		"crystals":
			var tint: Color = theme.get("crystal", Color(0.4, 0.9, 1.0))
			for k in 5:
				var h := 1.4 if k == 0 else 0.55 + 0.12 * k
				var p := Vector3(cos(k * 2.4), 0, sin(k * 2.4)) * (0.0 if k == 0 else 0.3)
				var lean := Basis(Vector3(sin(k * 2.4), 0, -cos(k * 2.4)).normalized(), 0.0 if k == 0 else 0.42)
				b.style(tint.lightened(0.45) if k % 2 == 0 else tint)
				b.lathe([Vector2(0, 0), Vector2(0.17, 0.0), Vector2(0.22, h * 0.72), Vector2(0, h)], 6, Transform3D(lean, p))
	return b.commit()

# ----------------------------------------------------------------- landmarks

func _node_at(pos: Vector3, scale_by: float, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.scale = Vector3.ONE * scale_by
	n.rotation.y = yaw
	add_child(n)
	return n

func _mesh(b, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = _material
	mi.position = pos
	parent.add_child(mi)
	return mi

## A colossal skeleton climbing out beside the road, a burning rock in its fist.
func _skeleton(pos: Vector3, side: float) -> void:
	var root := _node_at(pos, 1.6, -side * 0.45)
	var bone := Color(0.95, 0.88, 0.70)
	var dark := Color(0.14, 0.07, 0.06)
	var hole := Meshes.Builder.new()
	hole.style(dark)
	hole.lathe([Vector2(1.35, 0.0), Vector2(1.0, 0.03), Vector2(0, 0.035)], 18)
	_mesh(hole, root)
	var body := Node3D.new()
	root.add_child(body)
	var b := Meshes.Builder.new()
	b.style(bone.darkened(0.15))
	b.capsule(Vector3(0, -0.3, -0.1), Vector3(0, 1.5, 0), 0.14, 8)
	b.style(bone)
	for k in 4:
		var y := 0.55 + k * 0.26
		var r := 0.62 - absf(k - 2) * 0.08
		for s: float in [-1.0, 1.0]:
			var last := Vector3(0, y, -0.12)
			for j in range(1, 6):
				var a := PI * j / 5.5
				var next := Vector3(s * sin(a) * r, y - 0.05 * j, -cos(a) * r * 0.62)
				b.capsule(last, next, 0.065, 6)
				last = next
	for s: float in [-1.0, 1.0]:
		b.capsule(Vector3(0, 1.55, 0), Vector3(s * 0.75, 1.5, 0), 0.11, 8)
		b.sphere(Vector3(s * 0.78, 1.5, 0), 0.19, 10, 6)
	# Skull.
	_blob(b, Vector3(0, 2.2, 0.05), 0.52, bone, 1.0, 14, 9)
	b.style(bone.darkened(0.06))
	b.rbox(Vector3(0, 1.8, 0.2), Vector3(0.5, 0.24, 0.4), 0.09)
	b.style(dark)
	for s: float in [-1.0, 1.0]:
		b.sphere(Vector3(s * 0.19, 2.2, 0.48), 0.14, 10, 6)
	b.sphere(Vector3(0, 2.0, 0.55), 0.06, 8, 5)
	for k in 5:
		b.rbox(Vector3(-0.16 + k * 0.08, 1.82, 0.41), Vector3(0.015, 0.14, 0.02), 0.004)
	b.style(Color(1.0, 0.45, 0.05))
	for s: float in [-1.0, 1.0]:
		b.sphere(Vector3(s * 0.19, 2.2, 0.57), 0.055, 8, 5)
	# Free arm resting on the ground.
	b.style(bone)
	var off := -side
	b.capsule(Vector3(-off * 0.78, 1.5, 0), Vector3(-off * 1.25, 0.8, 0.3), 0.1, 8)
	b.capsule(Vector3(-off * 1.25, 0.8, 0.3), Vector3(-off * 1.3, 0.12, 0.9), 0.085, 8)
	for k in 4:
		b.capsule(Vector3(-off * 1.3, 0.12, 0.9), Vector3(-off * (1.1 + k * 0.14), 0.06, 1.3), 0.045, 6)
	_mesh(b, body)
	_bob.append(body)
	var arm := Node3D.new()
	arm.position = Vector3(off * 0.78, 1.5, 0)
	body.add_child(arm)
	var a := Meshes.Builder.new()
	a.style(bone)
	a.capsule(Vector3.ZERO, Vector3(off * 0.6, 0.15, 0.45), 0.1, 8)
	a.capsule(Vector3(off * 0.6, 0.15, 0.45), Vector3(off * 0.55, 0.95, 0.75), 0.085, 8)
	_blob(a, Vector3(off * 0.55, 1.3, 0.75), 0.42, Color(0.75, 0.16, 0.05), 0.9, 7, 5)
	a.style(Color(1.0, 0.62, 0.05))
	for k in 6:
		var an := k * 2.1
		a.lathe([Vector2(0.14, 0), Vector2(0, 0.45 + 0.1 * (k % 3))], 5,
			Transform3D(Basis.IDENTITY, Vector3(off * 0.55 + cos(an) * 0.28, 1.5, 0.75 + sin(an) * 0.28)))
	_mesh(a, arm)
	_bob.append(arm)

func _windmill(pos: Vector3, side: float) -> void:
	var root := _node_at(pos, 1.55, -side * 0.5)
	var b := Meshes.Builder.new()
	b.style(Color(0.93, 0.86, 0.68))
	b.lathe([Vector2(0.75, 0), Vector2(0.48, 2.1), Vector2(0, 2.12)], 10)
	b.style(Color(0.82, 0.22, 0.14))
	b.lathe([Vector2(0.66, 2.05), Vector2(0, 2.85)], 10)
	b.style(Color(0.45, 0.26, 0.12))
	b.rbox(Vector3(0, 0.35, 0.68), Vector3(0.36, 0.7, 0.1), 0.02)
	b.rbox(Vector3(0, 1.3, 0.55), Vector3(0.24, 0.28, 0.1), 0.02)
	_mesh(b, root)
	var hub := Node3D.new()
	hub.position = Vector3(0, 2.0, 0.72)
	root.add_child(hub)
	var h := Meshes.Builder.new()
	for k in 4:
		var turn := Basis(Vector3.BACK, k * PI / 2)
		h.style(Color(0.45, 0.26, 0.12))
		h.rbox(Vector3(0, 0.75, 0), Vector3(0.08, 1.5, 0.06), 0.02, Transform3D(turn, Vector3.ZERO))
		h.style(Color(0.97, 0.94, 0.86))
		h.rbox(Vector3(0.2, 0.9, 0), Vector3(0.34, 1.05, 0.03), 0.01, Transform3D(turn, Vector3.ZERO))
	h.style(Color(0.95, 0.72, 0.2))
	h.sphere(Vector3.ZERO, 0.14, 10, 6)
	_mesh(h, hub)
	_spin.append(hub)

func _lighthouse(pos: Vector3) -> void:
	var root := _node_at(pos, 1.45)
	var b := Meshes.Builder.new()
	_blob(b, Vector3(0, 0.1, 0), 0.95, theme["rock"], 0.5, 8, 5)
	for k in 5:
		b.style(Color(0.95, 0.2, 0.18) if k % 2 == 0 else Color(0.98, 0.97, 0.95))
		var r := 0.55 - k * 0.055
		b.lathe([Vector2(r, 0.3 + k * 0.45), Vector2(r - 0.055, 0.75 + k * 0.45)], 12)
	b.style(Color(0.2, 0.22, 0.3))
	b.lathe([Vector2(0.42, 2.55), Vector2(0.42, 2.66), Vector2(0, 2.67)], 12)
	b.style(Color(1.0, 0.92, 0.4))
	b.lathe([Vector2(0.24, 2.65), Vector2(0.24, 3.05)], 10)
	b.style(Color(0.95, 0.2, 0.18))
	b.lathe([Vector2(0.36, 3.03), Vector2(0, 3.45)], 10)
	_mesh(b, root)

# ------------------------------------------------------------------- ground

func _ground_material(base: Color, alt: Color, fleck: Color, style: int) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("alt", alt)
	m.set_shader_parameter("fleck", fleck)
	m.set_shader_parameter("glow", theme.get("crystal", Color(1.0, 0.4, 0.05)))
	m.set_shader_parameter("rune", RUNE_COLORS.get(theme_name, Color(0.35, 0.85, 1.0)))
	m.set_shader_parameter("style", style)
	return m

## Ground material of this world (the albedo is kept down: sun plus ambient
## brighten flat surfaces considerably).
func ground_material() -> ShaderMaterial:
	var base: Color = theme["ground"]
	var alt: Color = theme["ground2"]
	if not theme.has("snow"):
		base = base.darkened(0.2)
		alt = alt.darkened(0.2)
	# Calmer than the lane: less saturated, a step darker, softer flecks.
	base = Color.from_hsv(base.h, base.s * 0.72, base.v * 0.84)
	alt = base.lerp(Color.from_hsv(alt.h, alt.s * 0.72, alt.v * 0.84), 0.65)
	var fleck := base.lightened(0.18)
	var style := 0
	match theme_name:
		"beach", "dunes":
			style = 1
			fleck = base.darkened(0.2)
		"volcano", "crystal":
			style = 2
			fleck = base.lightened(0.1)
		"night":
			fleck = Color(1.0, 1.0, 1.0)
		"canyon":
			fleck = base.darkened(0.18)
		"sakura":
			fleck = Color(1.0, 0.72, 0.82)
		"sunset":
			style = 1
			fleck = base.darkened(0.2)
	return _ground_material(base, alt, base.lerp(fleck, 0.55), style)

func sea_material(shore: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = SEA_SHADER
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("deep", theme["water"])
	m.set_shader_parameter("shore", shore)
	return m

# ------------------------------------------------------------------- scatter

## What grows where: big props behind, small details against the fence.
const SETS := {
	"oasis": {"big": ["tree", "tree", "tree2"], "mid": ["bush", "bush", "rock", "tree2", "mushroom"], "small": ["tuft", "tuft", "tuft", "flowers", "flowers", "pebbles"]},
	"beach": {"big": ["palm", "palm", "palm", "rock"], "mid": ["bush", "rock", "umbrella", "palm"], "small": ["starfish", "pebbles", "tuft", "starfish", "flowers"]},
	"night": {"big": ["pine"], "mid": ["pine", "bush", "rock", "snowman"], "small": ["tuft", "pebbles", "pebbles"]},
	"dunes": {"big": ["mesa", "mesa", "cactus"], "mid": ["cactus", "rock", "cactus", "bones"], "small": ["tuft", "pebbles", "pebbles", "bones"]},
	"canyon": {"big": ["mesa"], "mid": ["pine", "rock", "bush"], "small": ["tuft", "pebbles", "flowers"]},
	"volcano": {"big": ["spike", "spike", "mesa"], "mid": ["spike", "rock", "bones"], "small": ["pebbles", "pebbles", "bones"]},
	"crystal": {"big": ["crystals", "mesa", "crystals"], "mid": ["crystals", "rock", "mushroom"], "small": ["pebbles", "crystals"]},
	"sakura": {"big": ["tree", "tree", "house"], "mid": ["lantern", "bush", "tree", "rock"], "small": ["tuft", "flowers", "flowers", "pebbles"]},
	"jungle": {"big": ["palm", "tree2", "palm", "tree"], "mid": ["mushroom", "bush", "palm", "ruin"], "small": ["tuft", "tuft", "tuft", "flowers", "mushroom"]},
	"sunset": {"big": ["mesa", "cactus", "spike"], "mid": ["cactus", "rock", "ruin", "bones"], "small": ["tuft", "pebbles", "bones"]},
}

func _place(out: Dictionary, kind: String, pos: Vector3, scale_by: float) -> void:
	if not out.has(kind):
		out[kind] = []
	var yaw := _rng.randf() * TAU
	if kind == "umbrella" or kind == "snowman":
		yaw = _rng.randf_range(-0.6, 0.6)
	out[kind].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_by), pos))

func _scatter(kind: String, xforms: Array, casts: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _prop_mesh(kind)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _material
	if not casts:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _pick(list: Array) -> String:
	return list[_rng.randi() % list.size()]

## `open` tells, per side (-1 / +1), whether there is solid ground there.
func build(p_theme_name: String, p_theme: Dictionary, material: StandardMaterial3D, lane: Array,
		length: float, far: float, seed_value: int, open: Dictionary) -> void:
	theme_name = p_theme_name
	theme = p_theme
	_material = material
	_rng.seed = seed_value
	var sets: Dictionary = SETS[theme_name]
	var big := {}
	var small := {}
	var detail := {}
	# Landmarks first, so the scatter leaves room around them.
	var taken: Array[Vector3] = []
	# Landmark sides and depths turn with the stage seed: the windmill,
	# lighthouse or ruin is not in the same place every siege.
	var marks := [[-1.0, length * _rng.randf_range(0.34, 0.5)], [1.0, length * _rng.randf_range(0.62, 0.8)]]
	if _rng.randf() < 0.5:
		marks = [[1.0, marks[0][1]], [-1.0, marks[1][1]]]
	for m: Array in marks:
		var s: float = m[0]
		var z: float = m[1]
		if not open[s]:
			continue
		var w := LevelData.half_width(lane, clampf(z, 0.0, length))
		var at := Vector3(LevelData.center(lane, clampf(z, 0.0, length)) + s * (w + 1.9), -0.04, -z)
		match theme_name:
			"oasis":
				if s < 0.0:
					_windmill(at, s)
				else:
					_skeleton_or_house(at, s)
			"beach":
				_lighthouse(at)
			"dunes", "volcano":
				_skeleton(at, s)
			"sakura":
				_place(big, "house", at, 1.9)
				_place(small, "lantern", at + Vector3(-s * 1.0, 0, 1.4), 1.2)
			"jungle":
				_place(big, "ruin", at, 2.0)
			"sunset":
				_skeleton(at, s)
			"night":
				_place(big, "house", at, 1.7)
				_place(small, "snowman", at + Vector3(-s * 1.0, 0, 1.3), 1.0)
			_:
				_place(big, "crystals" if theme_name == "crystal" else "mesa", at, 1.6)
		taken.append(at)
	var stepv := _rng.randf_range(1.85, 2.45)
	for s: float in [-1.0, 1.0]:
		var z := -4.0
		while z < length + far:
			var w := LevelData.half_width(lane, clampf(z, 0.0, length))
			# On a bend the roadside moves with the road.
			w += s * LevelData.center(lane, clampf(z, 0.0, length))
			if not open[s]:
				_over_the_edge(big, s, w, z)
				z += stepv * 1.05
				continue
			# Small details hug the fence.
			for k in 2:
				_place(detail, _pick(sets["small"]),
					Vector3(s * (w + _rng.randf_range(0.66, 2.4)), -0.04, -z + _rng.randf_range(-0.8, 0.8)),
					_rng.randf_range(0.9, 1.4))
			# One well-sized prop beside the fence, with bare ground between.
			var mid := Vector3(s * (w + _rng.randf_range(1.3, 2.1)), -0.05, -z + _rng.randf_range(-0.4, 0.4))
			if _free(taken, mid):
				_place(small, _pick(sets["mid"]), mid, _rng.randf_range(1.05, 1.45))
			for row: float in [3.7, 6.2]:
				var at := Vector3(s * (w + row + _rng.randf_range(-0.6, 0.8)), -0.06, -z + _rng.randf_range(-0.8, 0.8))
				if _free(taken, at):
					var kind := "obelisk" if _rng.randf() < 0.12 else _pick(sets["big"])
					_place(big, kind, at, _rng.randf_range(1.2, 1.8))
			z += stepv
	_build_horizon(length, far)
	if theme.get("land", "") == "bridge":
		# A viaduct: piers under the deck, dropping into the fog. The simulation
		# still walks a flat road; only the eye sees the height.
		_build_piers(lane, length)
	for kind in small:
		_scatter(kind, small[kind], true)
	for kind in big:
		_scatter(kind, big[kind], false)
	for kind in detail:
		_scatter(kind, detail[kind], false)

func _skeleton_or_house(at: Vector3, s: float) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _prop_mesh("house")
	mesh.material_override = _material
	mesh.position = at
	mesh.scale = Vector3.ONE * 1.7
	mesh.rotation.y = -s * 0.5
	add_child(mesh)

func _free(taken: Array[Vector3], at: Vector3) -> bool:
	for p in taken:
		if Vector2(at.x - p.x, at.z - p.z).length() < 2.6:
			return false
	return true

## Beside a bridge or a shore: things standing far below the road.
func _over_the_edge(out: Dictionary, s: float, w: float, z: float) -> void:
	if theme_name == "beach":
		if _rng.randf() < 0.5:
			_place(out, "rock", Vector3(s * (w + _rng.randf_range(4.0, 7.5)), -0.3, -z), _rng.randf_range(0.8, 1.6))
		return
	var kind := "mesa"
	if theme_name == "crystal":
		kind = "crystals" if _rng.randf() < 0.5 else "mesa"
	elif theme_name == "volcano":
		kind = "spike" if _rng.randf() < 0.5 else "mesa"
	for row: float in [2.4, 4.8]:
		var at := Vector3(s * (w + row + _rng.randf_range(-0.4, 1.0)), -2.1, -z + _rng.randf_range(-0.7, 0.7))
		_place(out, kind, at, _rng.randf_range(0.8, 1.35))
		if theme_name == "canyon" and _rng.randf() < 0.6:
			_place(out, "pine", at + Vector3(0, 1.95 * 1.0, 0), 0.6)

func _process(delta: float) -> void:
	_time += delta
	for c in _clouds:
		c.position.x += delta * 0.18
		if c.position.x > 15.0:
			c.position.x = -15.0
	for n in _spin:
		n.rotation.z = _time * 0.9
	for i in _bob.size():
		var n := _bob[i]
		n.rotation.x = sin(_time * 1.6 + i) * 0.07

# ------------------------------------------------------------------ horizon

## The enemy's side of the world: a fortress gate across the road, a mountain
## range behind it and clouds drifting over the peaks.
## Sun colours per world, for the sky dome and the shafts (the lighting itself
## lives in the level view; this is only paint).
const SUN_PAINT := {
	"oasis": Color(1.0, 0.93, 0.80), "beach": Color(1.0, 0.95, 0.84),
	"night": Color(0.90, 0.94, 1.0), "dunes": Color(1.0, 0.90, 0.70),
	"canyon": Color(1.0, 0.92, 0.84), "volcano": Color(1.0, 0.74, 0.60),
	"crystal": Color(0.80, 0.82, 1.0), "sakura": Color(1.0, 0.90, 0.90),
	"jungle": Color(1.0, 0.95, 0.72), "sunset": Color(1.0, 0.66, 0.40),
}

## Weather for this world: one emitter, never more than 200 particles.
const WEATHER := {
	"oasis": {"amount": 110, "size": 0.05, "speed": 0.5, "gravity": 0.05, "spread": 22.0, "lift": 5.0, "streak": 1.0, "color": Color(1.0, 0.95, 0.78)},
	"beach": {"amount": 150, "size": 0.07, "speed": 2.2, "gravity": -0.6, "spread": 20.0, "lift": 6.0, "streak": 2.2, "color": Color(0.92, 0.98, 1.0)},
	"night": {"amount": 190, "size": 0.06, "speed": 2.8, "gravity": -3.2, "spread": 18.0, "lift": 9.0, "streak": 1.6, "color": Color(0.9, 0.95, 1.0)},
	"dunes": {"amount": 170, "size": 0.05, "speed": 3.4, "gravity": 0.1, "spread": 24.0, "lift": 3.0, "streak": 1.4, "color": Color(1.0, 0.86, 0.6)},
	"canyon": {"amount": 120, "size": 0.05, "speed": 1.6, "gravity": 0.02, "spread": 22.0, "lift": 4.0, "streak": 1.0, "color": Color(1.0, 0.78, 0.55)},
	"volcano": {"amount": 180, "size": 0.06, "speed": 1.1, "gravity": 1.1, "spread": 20.0, "lift": 10.0, "streak": 1.0, "color": Color(1.0, 0.45, 0.18)},
	"crystal": {"amount": 160, "size": 0.06, "speed": 0.9, "gravity": 0.08, "spread": 20.0, "lift": 7.0, "streak": 1.0, "color": Color(0.6, 1.0, 1.0)},
	"sakura": {"amount": 200, "size": 0.09, "speed": 1.3, "gravity": -0.7, "spread": 22.0, "lift": 9.0, "streak": 1.0, "color": Color(1.0, 0.62, 0.82)},
	"jungle": {"amount": 150, "size": 0.08, "speed": 1.2, "gravity": -0.5, "spread": 22.0, "lift": 8.0, "streak": 1.0, "color": Color(0.72, 1.0, 0.6)},
	"sunset": {"amount": 120, "size": 0.05, "speed": 0.8, "gravity": 0.06, "spread": 22.0, "lift": 6.0, "streak": 1.0, "color": Color(1.0, 0.7, 0.42)},
}

## One weather emitter per world. The particle count is capped at 200 so the
## air never costs more than a couple of draw calls on a weak phone.
func weather(length: float, far: float) -> void:
	var w: Dictionary = WEATHER.get(theme_name, WEATHER["oasis"])
	var p := CPUParticles3D.new()
	p.amount = mini(200, int(w["amount"]))
	p.lifetime = 7.0
	p.preprocess = 6.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var span := length + far
	p.emission_box_extents = Vector3(13.0, float(w["lift"]), span * 0.5)
	p.position = Vector3(0, float(w["lift"]) * 0.6, -span * 0.45)
	p.direction = Vector3(0.15, -1.0, 0.1)
	p.spread = float(w["spread"])
	p.gravity = Vector3(0.35, float(w["gravity"]), 0)
	p.initial_velocity_min = float(w["speed"]) * 0.5
	p.initial_velocity_max = float(w["speed"]) * 1.5
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var quad := QuadMesh.new()
	quad.size = Vector2(float(w["size"]) * 0.6, float(w["size"]) * float(w["streak"]))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = false
	m.albedo_color = Color(w["color"].r, w["color"].g, w["color"].b, 0.75)
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)

## A dome of sky, a sun disc and the shafts that fall out of it.
func _build_sky(length: float, far: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 120.0
	sphere.height = 240.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	mat.shader = sh
	var sun_col: Color = SUN_PAINT.get(theme_name, SUN_PAINT["oasis"])
	mat.set_shader_parameter("top", (theme["sky"] as Color).darkened(0.35))
	mat.set_shader_parameter("bottom", (theme["sky"] as Color).lightened(0.22))
	mat.set_shader_parameter("sun_dir", Vector3(0.22, 0.42, -1.0))
	mat.set_shader_parameter("sun_color", sun_col)
	var dome := MeshInstance3D.new()
	dome.mesh = sphere
	dome.material_override = mat
	dome.position = Vector3(0, -10.0, -length * 0.5)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(dome)
	# Shafts: three additive quads leaning from the sun towards the road.
	var ray := ShaderMaterial.new()
	var rs := Shader.new()
	rs.code = RAY_SHADER
	ray.shader = rs
	ray.set_shader_parameter("tint", sun_col)
	ray.set_shader_parameter("power", 0.16)
	for k in 3:
		var q := QuadMesh.new()
		q.size = Vector2(9.0 + k * 5.0, 26.0 + k * 9.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = ray
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-9.0 + k * 8.0, 11.0 + k * 2.0, -length * 0.55 - k * 6.0)
		mi.rotation_degrees = Vector3(-24.0, 0.0, -18.0 + k * 12.0)
		add_child(mi)

func _build_horizon(length: float, far: float) -> void:
	var rock: Color = theme["rock"]
	var sky: Color = theme["sky"]
	var snow: bool = theme.has("snow")
	var b := Meshes.Builder.new()
	for row in 3:
		var z := length + 9.0 + row * 9.0
		var x := -19.0 + row * 1.7
		while x < 19.0:
			var h := _rng.randf_range(2.4, 4.6) + row * 1.4
			# The pass the road runs through stays low.
			if absf(x) < 6.0:
				h *= 0.45
			var r := h * _rng.randf_range(0.65, 0.9)
			var col := rock.lerp(sky, 0.18 + row * 0.24)
			var at := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(x, -0.3, -z - _rng.randf() * 2.0))
			b.style(col.darkened(0.1))
			b.lathe([Vector2(r, 0), Vector2(r * 0.62, h * 0.45), Vector2(r * 0.55, h * 0.5)], 7, at)
			b.style(col.lightened(0.06))
			b.lathe([Vector2(r * 0.55, h * 0.5), Vector2(r * 0.28, h * 0.78)], 7, at)
			var cap := col.lightened(0.14)
			if snow or theme_name in ["oasis", "sakura", "beach"]:
				cap = Color(0.96, 0.97, 1.0)
			elif theme.has("lava"):
				cap = Color(1.0, 0.42, 0.06)
			elif theme.has("crystal"):
				cap = theme["crystal"]
			b.style(cap)
			b.lathe([Vector2(r * 0.28, h * 0.78), Vector2(r * 0.1, h), Vector2(0, h * 1.02)], 7, at)
			x += r * 1.35
	var mountains := MeshInstance3D.new()
	mountains.mesh = b.commit()
	mountains.material_override = _material
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mountains)
	_build_sky(length, far)
	_build_gatehouse(length + 3.5)
	_build_clouds(length + far - 6.0)

## Piers under a raised road. Purely visual: no collision, no navigation.
func _build_piers(lane: Array, length: float) -> void:
	var b := Meshes.Builder.new()
	var stone: Color = (theme["rock"] as Color).darkened(0.18)
	var z := 3.0
	var k := 0
	while z < length:
		var w := LevelData.half_width(lane, z)
		var cx := LevelData.center(lane, z)
		var depth := 26.0 + float(k % 3) * 5.0
		b.style(stone)
		for s: float in [-1.0, 1.0]:
			var at := Transform3D(Basis.IDENTITY, Vector3(cx + s * (w - 0.4), -depth * 0.5, -z))
			b.lathe([Vector2(0.55, 0), Vector2(0.42, depth * 0.35), Vector2(0.38, depth * 0.72), Vector2(0.7, depth)], 8, at)
		# The arch between the piers.
		b.style(stone.lightened(0.05))
		b.rbox(Vector3(cx, -0.55, -z), Vector3(w * 2.0 - 0.2, 0.9, 1.1), 0.12)
		z += 7.5
		k += 1
	var piers := MeshInstance3D.new()
	piers.mesh = b.commit()
	piers.material_override = _material
	piers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piers)

func _build_gatehouse(z: float) -> void:
	var stone: Color = (theme["rock"] as Color).lerp(Color(0.5, 0.5, 0.6), 0.35)
	var banner := Color(0.85, 0.08, 0.1)
	var roof: Color = {"night": Color(0.95, 0.97, 1.0), "sakura": Color(0.8, 0.14, 0.18), "jungle": Color(0.62, 0.48, 0.12),
		"volcano": Color(0.16, 0.08, 0.1), "crystal": Color(0.3, 0.9, 1.0)}.get(theme_name, Color(0.74, 0.16, 0.18))
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		var at := Transform3D(Basis.IDENTITY, Vector3(s * 3.4, 0, -z))
		b.style(stone)
		b.lathe([Vector2(1.05, 0), Vector2(0.86, 0.3), Vector2(0.8, 2.5), Vector2(1.0, 2.62), Vector2(1.0, 2.95), Vector2(0, 2.96)], 10, at)
		b.style(stone.darkened(0.2))
		for k in 7:
			var a := TAU * k / 7.0
			b.rbox(Vector3(s * 3.4 + cos(a) * 0.84, 3.1, -z + sin(a) * 0.84), Vector3(0.3, 0.32, 0.3), 0.04)
		b.style(roof)
		b.lathe([Vector2(0.82, 3.0), Vector2(0.35, 3.8), Vector2(0.05, 4.4), Vector2(0, 4.42)], 10, at)
		b.style(banner)
		b.rbox(Vector3(s * 3.4, 1.7, -z + 0.86), Vector3(0.55, 1.1, 0.06), 0.02)
		b.style(Color(1.0, 0.8, 0.2))
		b.sphere(Vector3(s * 3.4, 1.85, -z + 0.92), 0.16, 9, 6, Vector3(1, 1, 0.4))
		b.sphere(Vector3(s * 3.4, 4.5, -z), 0.13, 9, 6)
		# Side walls run off into the hills.
		b.style(stone.darkened(0.06))
		b.rbox(Vector3(s * 7.4, 0.75, -z - 0.2), Vector3(7.0, 1.5, 0.7), 0.08)
		for k in 7:
			b.rbox(Vector3(s * (4.6 + k), 1.68, -z - 0.2), Vector3(0.5, 0.36, 0.7), 0.05)
	# The arch over the road.
	b.style(stone.lightened(0.08))
	b.rbox(Vector3(0, 2.55, -z), Vector3(5.6, 0.6, 0.7), 0.12)
	b.style(stone.darkened(0.2))
	for k in 6:
		b.rbox(Vector3(-2.25 + k * 0.9, 3.0, -z), Vector3(0.45, 0.35, 0.7), 0.05)
	b.style(Color(1.0, 0.8, 0.2))
	b.sphere(Vector3(0, 2.6, -z + 0.4), 0.34, 12, 8, Vector3(1, 1, 0.5))
	b.style(Color(0.15, 0.02, 0.04))
	for s: float in [-1.0, 1.0]:
		b.sphere(Vector3(s * 0.11, 2.65, -z + 0.58), 0.07, 8, 5)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = _material
	add_child(mi)

func _build_clouds(z: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	var tint := Color(1.0, 1.0, 1.0, 0.82)
	if theme.has("lava"):
		tint = Color(0.28, 0.2, 0.22, 0.75)
	elif theme_name == "sunset":
		tint = Color(1.0, 0.76, 0.62, 0.82)
	elif theme_name == "sakura":
		tint = Color(1.0, 0.9, 0.95, 0.85)
	mat.albedo_color = tint
	var b := Meshes.Builder.new()
	b.style(Color.WHITE)
	for p: Array in [[0.0, 0.0, 1.0], [0.9, -0.15, 0.7], [-0.95, -0.2, 0.65], [0.35, 0.35, 0.6]]:
		b.sphere(Vector3(p[0], p[1], 0), p[2], 10, 7, Vector3(1.0, 0.62, 0.8))
	var mesh := b.commit()
	for k in 7:
		var c := MeshInstance3D.new()
		c.mesh = mesh
		c.material_override = mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.position = Vector3(-12.0 + k * 4.1 + _rng.randf_range(-1.0, 1.0), _rng.randf_range(3.6, 5.6), -z - _rng.randf_range(0.0, 4.0))
		c.scale = Vector3.ONE * _rng.randf_range(0.6, 1.15)
		add_child(c)
		_clouds.append(c)
