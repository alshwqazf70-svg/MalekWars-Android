extends Node3D
## Builds the 3D arena for a level (ground, props, gates, obstacles, towers,
## turrets) and animates it from the simulation state. All art is procedural.

const Meshes := preload("res://src/units/mesh_library.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const Models := preload("res://src/units/model_library.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")

## Bright toy-like worlds. "land" decides what lies beside the road:
## solid ground, or water far below a bridge.
const THEMES := {
	"oasis": {"sky": Color(0.62, 0.84, 1.0), "road": Color(0.42, 0.44, 0.50), "ground": Color(0.38, 0.64, 0.24), "ground2": Color(0.30, 0.55, 0.21), "fence": Color(0.66, 0.42, 0.20), "rock": Color(0.62, 0.66, 0.72), "leaf": Color(0.30, 0.66, 0.16), "land": "ground", "props": ["tree", "bush", "bush", "rock", "flowers", "tree"]},
	"beach": {"sky": Color(0.62, 0.86, 1.0), "road": Color(0.45, 0.45, 0.49), "ground": Color(1.0, 0.86, 0.55), "ground2": Color(0.96, 0.78, 0.46), "fence": Color(0.62, 0.36, 0.17), "rock": Color(0.84, 0.66, 0.48), "leaf": Color(0.20, 0.68, 0.24), "water": Color(0.05, 0.66, 0.82), "land": "coast", "props": ["palm", "rock", "palm", "bush", "flowers"]},
	"night": {"sky": Color(0.68, 0.84, 1.0), "road": Color(0.45, 0.50, 0.60), "ground": Color(0.76, 0.83, 0.95), "ground2": Color(0.60, 0.70, 0.89), "fence": Color(0.42, 0.45, 0.55), "rock": Color(0.55, 0.62, 0.76), "leaf": Color(0.10, 0.45, 0.36), "land": "ground", "snow": true, "props": ["pine", "pine", "rock", "pine", "bush"]},
	"dunes": {"sky": Color(1.0, 0.86, 0.62), "road": Color(0.45, 0.41, 0.43), "ground": Color(0.83, 0.60, 0.35), "ground2": Color(0.72, 0.49, 0.27), "fence": Color(0.55, 0.30, 0.14), "rock": Color(0.84, 0.48, 0.24), "leaf": Color(0.28, 0.60, 0.22), "land": "ground", "props": ["cactus", "cliff", "rock", "cactus", "cliff"]},
	"canyon": {"sky": Color(0.70, 0.88, 1.0), "road": Color(0.44, 0.47, 0.54), "ground": Color(0.74, 0.72, 0.70), "ground2": Color(0.62, 0.60, 0.62), "fence": Color(0.82, 0.84, 0.90), "rock": Color(0.72, 0.72, 0.76), "leaf": Color(0.3, 0.6, 0.2), "water": Color(0.03, 0.58, 0.76), "land": "bridge", "props": ["pillar"]},
	"volcano": {"sky": Color(0.30, 0.08, 0.10), "road": Color(0.34, 0.28, 0.32), "ground": Color(0.30, 0.16, 0.16), "ground2": Color(0.22, 0.12, 0.13), "fence": Color(0.20, 0.14, 0.16), "rock": Color(0.34, 0.22, 0.24), "leaf": Color(0.3, 0.2, 0.2), "water": Color(1.0, 0.36, 0.02), "land": "coast", "lava": true, "crystal": Color(1.0, 0.45, 0.08), "props": ["cliff", "rock", "crystals", "cliff"]},
	"crystal": {"sky": Color(0.22, 0.10, 0.46), "road": Color(0.38, 0.35, 0.53), "ground": Color(0.32, 0.21, 0.52), "ground2": Color(0.34, 0.20, 0.56), "fence": Color(0.66, 0.56, 0.92), "rock": Color(0.52, 0.40, 0.80), "leaf": Color(0.5, 0.3, 0.8), "water": Color(0.45, 0.12, 0.85), "land": "coast", "crystal": Color(0.3, 0.95, 1.0), "props": ["crystals", "rock", "crystals", "cliff"]},
}

## Drifting motes of each world: [colour, upward drift, per second, size].
const AIR := {
	"oasis": [Color(1.0, 0.95, 0.55, 0.8), 0.25, 9.0, 0.16],
	"beach": [Color(1.0, 1.0, 1.0, 0.6), 0.2, 7.0, 0.13],
	"dunes": [Color(1.0, 0.82, 0.45, 0.6), 0.1, 14.0, 0.14],
	"canyon": [Color(1.0, 0.55, 0.65, 0.7), -0.15, 14.0, 0.18],
	"night": [Color(1.0, 1.0, 1.0, 0.9), -0.7, 30.0, 0.12],
	"volcano": [Color(1.0, 0.45, 0.08, 1.0), 1.1, 34.0, 0.2],
	"crystal": [Color(0.55, 0.85, 1.0, 1.0), 0.45, 26.0, 0.22],
}

## Smooth asphalt with a faint grain, so soldiers stand out crisply on it.
const ROAD_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 base : source_color;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}
void fragment() {
	float grain = hash(floor(world.xz * 14.0)) * 0.06 - 0.03;
	float patchy = sin(world.x * 0.7 + 1.3) * sin(world.z * 0.45) * 0.025;
	ALBEDO = base * (1.0 + grain + patchy);
}
"""

## How far the road continues behind the enemy keep.
const FAR := 18.0

const LAVA_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform vec3 deep : source_color;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	p += vec2(sin(p.y * 0.9 + TIME * 0.5), cos(p.x * 1.1 - TIME * 0.4)) * 0.6;
	float a = sin(p.x * 2.1 + TIME * 0.8) * sin(p.y * 1.7 - TIME * 0.6);
	float b = sin(p.x * 4.3 - TIME * 1.1) * sin(p.y * 3.7 + TIME * 0.9);
	float hot = smoothstep(-0.1, 0.9, a + b * 0.5);
	ALBEDO = mix(deep * 0.45, vec3(1.0, 0.85, 0.25), hot * hot) + deep * 0.35;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float a = sin(p.x * 1.7 + TIME * 1.3) + sin(p.y * 2.3 - TIME * 1.7) + sin((p.x + p.y) * 1.1 + TIME * 0.9);
	float b = sin(p.x * 3.9 - TIME * 2.1) * sin(p.y * 3.1 + TIME * 1.6);
	float foam = smoothstep(1.9, 2.8, a + b);
	ALBEDO = mix(deep * (0.85 + 0.06 * a), vec3(0.85, 0.95, 1.0), foam * 0.6);
	NORMAL = normalize(NORMAL + vec3(cos(p.x * 1.7 + TIME * 1.3), 0.0, cos(p.y * 2.3 - TIME * 1.7)) * 0.09);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
"""

var theme: Dictionary
var theme_name := "oasis"
var font: Font
var gate_words: Dictionary = {}
var _gate_nodes: Array = []
var _obstacle_nodes: Array = []
var _tower_nodes: Array = []
var _turret_nodes: Array = []
var _crate_nodes: Array = []
var _prop_material: StandardMaterial3D
var _glow_material: StandardMaterial3D
var _rng := RandomNumberGenerator.new()

func build(level: Dictionary, sim, p_font: Font, shadows: bool) -> void:
	font = p_font
	theme_name = str(level.get("theme", "oasis"))
	if not THEMES.has(theme_name):
		theme_name = "oasis"
	theme = THEMES[theme_name]
	_rng.seed = int(level.get("id", 1)) * 7919
	_prop_material = StandardMaterial3D.new()
	_prop_material.vertex_color_use_as_albedo = true
	_prop_material.vertex_color_is_srgb = true
	_prop_material.roughness = 0.85
	_glow_material = StandardMaterial3D.new()
	_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_material.vertex_color_use_as_albedo = true
	_glow_material.vertex_color_is_srgb = true
	_build_environment(shadows)
	_build_ground(sim.lane, sim.length)
	_build_decor(sim.lane, sim.length)
	_build_player_line(sim.lane)
	for g in sim.gates:
		_gate_nodes.append(_make_gate(g))
	for o in sim.obstacles:
		_obstacle_nodes.append(_make_obstacle(o))
	for t in sim.towers:
		_tower_nodes.append(_make_tower(t, level.get("mode", "siege") == "bonus", sim.towers.size() == 1))
	for t in sim.turrets:
		_turret_nodes.append(_make_turret(t))
	for c in sim.crates:
		_crate_nodes.append(_make_crate(c))

func ambient() -> Dictionary:
	var a: Array = AIR[theme_name]
	return {"color": a[0], "drift": Vector3(0, a[1], 0), "rate": a[2], "size": a[3]}

func _build_environment(shadows: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = theme["sky"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 1.0)
	env.ambient_light_energy = 0.48
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	# Fire and magic bloom on capable phones.
	env.glow_enabled = shadows
	env.glow_intensity = 0.45
	env.glow_strength = 0.85
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 55.0
	env.fog_depth_end = 100.0
	env.fog_light_color = theme["sky"]
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -32, 0)
	var dark := theme_name == "volcano" or theme_name == "crystal"
	sun.light_color = Color(1.0, 0.82, 0.68) if dark else Color(1.0, 0.96, 0.9)
	sun.light_energy = 0.7 if dark else 0.76
	sun.shadow_enabled = shadows
	sun.shadow_opacity = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)

func _mesh_node(mesh: Mesh, mat: Material, pos := Vector3.ZERO, parent: Node = null, casts := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if not casts:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(mi)
	return mi

## Flat strip between lateral offsets from the lane edges, following its shape.
func _strip(lane: Array, length: float, y: float, inner: float, outer: float, side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := -6.0
	while z < length + FAR:
		var z1 := minf(z + 1.0, length + FAR)
		var w0 := LevelData.half_width(lane, clampf(z, 0.0, length))
		var w1 := LevelData.half_width(lane, clampf(z1, 0.0, length))
		var a := Vector3(side * (w0 + inner) if side != 0.0 else -w0 - outer, y, -z)
		var b := Vector3(side * (w0 + outer) if side != 0.0 else w0 + outer, y, -z)
		var c := Vector3(side * (w1 + outer) if side != 0.0 else w1 + outer, y, -z1)
		var d := Vector3(side * (w1 + inner) if side != 0.0 else -w1 - outer, y, -z1)
		if side < 0.0:
			var swap := a
			a = b
			b = swap
			swap = d
			d = c
			c = swap
		for v: Vector3 in [a, d, c, a, c, b]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
		z = z1
	return st.commit()

func _flat(col: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic_specular = 0.1
	return m

func _build_ground(lane: Array, length: float) -> void:
	var road := ShaderMaterial.new()
	var road_shader := Shader.new()
	road_shader.code = ROAD_SHADER
	road.shader = road_shader
	road.set_shader_parameter("base", theme["road"])
	_mesh_node(_strip(lane, length, 0.0, 0.0, 0.3, 0.0), road, Vector3.ZERO, null, false)
	var paint := _flat(Color(0.93, 0.94, 0.96))
	for side: float in [-1.0, 1.0]:
		_mesh_node(_strip(lane, length, 0.006, -0.34, -0.22, side), paint, Vector3.ZERO, null, false)
	var kind: String = theme["land"]
	# Sun plus ambient brighten flat ground, so its albedo is kept down.
	var land := _flat((theme["ground"] as Color).darkened(0.0 if theme.get("snow", false) else 0.2))
	var land2 := _flat((theme["ground2"] as Color).darkened(0.0 if theme.get("snow", false) else 0.22))
	for side: float in [-1.0, 1.0]:
		var bridge := kind == "bridge" or (kind == "coast" and side > 0.0)
		if bridge:
			_mesh_node(_strip(lane, length, -0.04, 0.3, 0.85, side), land, Vector3.ZERO, null, false)
		else:
			_mesh_node(_strip(lane, length, -0.04, 0.3, 30.0, side), land, Vector3.ZERO, null, false)
			# A darker verge and soft patches break up the flat colour.
			_mesh_node(_strip(lane, length, -0.03, 0.3, 0.9, side), land2, Vector3.ZERO, null, false)
	if theme.has("water"):
		var water := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = LAVA_SHADER if theme.has("lava") else WATER_SHADER
		water.shader = shader
		water.set_shader_parameter("deep", theme["water"])
		var plane := PlaneMesh.new()
		plane.size = Vector2(140, 160)
		_mesh_node(plane, water, Vector3(0, -1.6, -30), null, false)
	var b := Meshes.Builder.new()
	# Dashed centre line.
	b.style(Color(0.95, 0.96, 0.98))
	var z := 1.0
	while z < length + FAR - 1.0:
		b.rbox(Vector3(0, 0.0, -z), Vector3(0.14, 0.02, 0.8), 0.005)
		z += 2.0
	# Fences (or stone parapets over water) and the walls of the raised road.
	var fence: Color = theme["fence"]
	z = -3.0
	var n := 0
	while z < length + FAR - 1.0:
		var w0 := LevelData.half_width(lane, clampf(z, 0.0, length))
		var w1 := LevelData.half_width(lane, clampf(z + 1.0, 0.0, length))
		for s: float in [-1.0, 1.0]:
			var p0 := Vector3(s * (w0 + 0.36), 0, -z)
			var p1 := Vector3(s * (w1 + 0.36), 0, -(z + 1.0))
			b.style(fence.lightened(0.08) if n % 2 == 0 else fence)
			b.lathe([Vector2(0.13, 0), Vector2(0.12, 0.46), Vector2(0.15, 0.48), Vector2(0.1, 0.6), Vector2(0, 0.62)], 7,
				Transform3D(Basis.IDENTITY, p0))
			b.style(fence.darkened(0.12))
			b.capsule(p0 + Vector3(0, 0.36, 0), p1 + Vector3(0, 0.36, 0), 0.055, 5)
			b.capsule(p0 + Vector3(0, 0.17, 0), p1 + Vector3(0, 0.17, 0), 0.045, 5)
			if kind == "bridge" or (kind == "coast" and s > 0.0):
				b.style((theme["rock"] as Color).darkened(0.12 + 0.08 * float(n % 2)))
				b.rbox(Vector3(s * ((w0 + w1) * 0.5 + 0.62), -0.85, -(z + 0.5)), Vector3(0.45, 1.62, 1.02), 0.07)
		z += 1.0
		n += 1
	_mesh_node(b.commit(), _prop_material)

func _prop(name: String, pos: Vector3, scale := 1.0, yaw := 0.0, parent: Node = null, casts := true) -> MeshInstance3D:
	var mi := _mesh_node(Models.prop(name), Models.prop_material(), pos, parent, casts)
	mi.scale = Vector3.ONE * scale
	mi.rotation.y = yaw
	return mi

## Low-poly scenery built in code; one mesh per kind, drawn with MultiMesh.
func _scenery(kind: String) -> ArrayMesh:
	var b := Meshes.Builder.new()
	var leaf: Color = theme["leaf"]
	var rock: Color = theme["rock"]
	var snow: bool = theme.has("snow")
	var wood := Color(0.55, 0.33, 0.16)
	match kind:
		"tree":
			b.style(wood)
			b.lathe([Vector2(0.17, 0), Vector2(0.11, 0.7), Vector2(0, 0.72)], 7)
			b.style(leaf)
			b.sphere(Vector3(0, 1.15, 0), 0.62, 9, 6)
			b.style(leaf.lightened(0.14))
			b.sphere(Vector3(-0.22, 1.5, 0.12), 0.4, 8, 5)
			b.sphere(Vector3(0.36, 1.05, 0.22), 0.34, 8, 5)
		"bush":
			b.style(leaf.lightened(0.1))
			b.sphere(Vector3(0, 0.22, 0), 0.4, 9, 5, Vector3(1, 0.85, 1))
			b.style(leaf)
			b.sphere(Vector3(0.34, 0.14, 0.1), 0.28, 8, 5)
			b.sphere(Vector3(-0.3, 0.13, -0.08), 0.26, 8, 5)
			if snow:
				b.style(Color(0.97, 0.99, 1.0))
				b.sphere(Vector3(0, 0.44, 0), 0.28, 8, 4, Vector3(1, 0.6, 1))
		"pine":
			b.style(wood.darkened(0.2))
			b.lathe([Vector2(0.14, 0), Vector2(0.1, 0.45), Vector2(0, 0.46)], 6)
			for k in 3:
				var y := 0.35 + k * 0.45
				var r := 0.68 - k * 0.16
				b.style(leaf.lightened(k * 0.07))
				b.lathe([Vector2(0, y), Vector2(r, y), Vector2(0, y + 0.72)], 8)
				b.style(Color(0.96, 0.98, 1.0))
				b.lathe([Vector2(r * 0.52, y + 0.37), Vector2(0, y + 0.75)], 8)
		"palm":
			var at := Vector3.ZERO
			b.style(Color(0.66, 0.44, 0.22))
			for k in 5:
				var nx := at + Vector3(0.06 + k * 0.035, 0.34, 0)
				b.capsule(at, nx, 0.11 - k * 0.008, 7)
				at = nx
			for k in 6:
				var ang := TAU * k / 6.0 + 0.3
				var dir := Vector3(cos(ang), 0, sin(ang))
				var mid := at + dir * 0.45 + Vector3(0, 0.12, 0)
				var tip := at + dir * 0.95 + Vector3(0, -0.28, 0)
				b.style(leaf if k % 2 == 0 else leaf.lightened(0.12))
				for seg in [[at, mid, 0.34], [mid, tip, 0.26]]:
					var from: Vector3 = seg[0]
					var to: Vector3 = seg[1]
					var across := dir.cross(Vector3.UP).normalized() * float(seg[2]) * 0.6
					var half := from.lerp(to, 0.5)
					var up := Vector3.UP
					b.tri(from, half + across, to, up, up, up)
					b.tri(from, to, half - across, up, up, up)
					b.tri(from, to, half + across, up, up, up)
					b.tri(from, half - across, to, up, up, up)
			b.style(Color(0.45, 0.27, 0.12))
			b.sphere(at + Vector3(0.1, -0.1, 0.06), 0.11, 7, 4)
			b.sphere(at + Vector3(-0.09, -0.1, -0.05), 0.11, 7, 4)
		"cactus":
			b.style(leaf)
			b.capsule(Vector3(0, 0, 0), Vector3(0, 1.05, 0), 0.18, 9)
			b.capsule(Vector3(0, 0.5, 0), Vector3(0.36, 0.52, 0), 0.1, 7)
			b.capsule(Vector3(0.36, 0.52, 0), Vector3(0.36, 0.9, 0), 0.1, 7)
			b.capsule(Vector3(0, 0.34, 0), Vector3(-0.32, 0.36, 0), 0.09, 7)
			b.capsule(Vector3(-0.32, 0.36, 0), Vector3(-0.32, 0.64, 0), 0.09, 7)
			b.style(Color(1.0, 0.45, 0.6))
			b.sphere(Vector3(0, 1.24, 0), 0.08, 7, 4)
		"rock":
			b.style(rock)
			b.sphere(Vector3(0, 0.16, 0), 0.46, 6, 4, Vector3(1.1, 0.75, 0.9))
			b.style(rock.lightened(0.14))
			b.sphere(Vector3(0.34, 0.08, 0.22), 0.24, 5, 3)
			if snow:
				b.style(Color(0.97, 0.99, 1.0))
				b.sphere(Vector3(0, 0.42, 0), 0.3, 6, 3, Vector3(1.1, 0.5, 0.9))
		"cliff":
			for k in 3:
				var r := 0.95 - k * 0.2
				b.style(rock.darkened(0.14) if k % 2 == 0 else rock.lightened(0.08))
				b.lathe([Vector2(r * 1.08, k * 0.55), Vector2(r, k * 0.55 + 0.55), Vector2(0, k * 0.55 + 0.6)], 6)
			b.style(rock.lightened(0.2))
			b.lathe([Vector2(0.45, 0), Vector2(0.34, 1.0), Vector2(0, 1.05)], 5, Transform3D(Basis.IDENTITY, Vector3(0.85, 0, 0.35)))
		"flowers":
			var cols := [Color(1.0, 1.0, 1.0), Color(1.0, 0.85, 0.2), Color(1.0, 0.4, 0.5)]
			for k in 7:
				var p := Vector3(cos(k * 2.4) * 0.12 * k * 0.6, 0.08, sin(k * 2.4) * 0.12 * k * 0.6)
				b.style(cols[k % 3])
				b.sphere(p, 0.075, 6, 3, Vector3(1, 0.55, 1))
				b.style(leaf.darkened(0.1))
				b.sphere(p + Vector3(0.06, -0.05, 0.03), 0.07, 5, 3, Vector3(1, 0.4, 1))
		"pillar":
			b.style(rock)
			b.lathe([Vector2(0.55, -1.7), Vector2(0.5, 0.35), Vector2(0.68, 0.42), Vector2(0.68, 0.7), Vector2(0, 0.74)], 8)
			b.style(Color(0.2, 0.55, 0.95))
			b.lathe([Vector2(0.69, 0.48), Vector2(0.69, 0.62)], 8)
		"crystals":
			var tint: Color = theme.get("crystal", Color(0.4, 0.9, 1.0))
			for k in 4:
				var h := 1.2 if k == 0 else 0.65
				var lean := Basis(Vector3.FORWARD, (k - 1.5) * 0.35 if k > 0 else 0.0)
				b.style(tint.lightened(0.35) if k % 2 == 0 else tint)
				b.lathe([Vector2(0, 0), Vector2(0.19, 0.0), Vector2(0.23, h * 0.72), Vector2(0, h)], 6,
					Transform3D(lean, Vector3((k - 1.5) * 0.2, 0, (k % 2) * 0.2)))
	return b.commit()

func _scatter(mesh: Mesh, xforms: Array, casts: bool) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _prop_material
	if not casts:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _place(out: Dictionary, kind: String, pos: Vector3, scale: float) -> void:
	if not out.has(kind):
		out[kind] = []
	var yaw := 0.0 if kind == "pillar" else _rng.randf() * TAU
	out[kind].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos))

func _build_decor(lane: Array, length: float) -> void:
	var kinds: Array = theme["props"]
	var land: String = theme["land"]
	var near := {}
	var far := {}
	for s: float in [-1.0, 1.0]:
		var bridge := land == "bridge" or (land == "coast" and s > 0.0)
		var z := -3.0
		while z < length + FAR:
			var w := LevelData.half_width(lane, clampf(z, 0.0, length))
			if bridge:
				if land == "bridge":
					_place(near, "pillar", Vector3(s * (w + 1.0), -0.1, -z), 0.9)
					z += 4.0
					continue
				# Rocks and spires standing in the sea or lava.
				_place(far, "rock", Vector3(s * (w + _rng.randf_range(2.2, 7.0)), -1.6, -z), _rng.randf_range(1.6, 3.2))
				if theme.has("crystal"):
					_place(far, "crystals", Vector3(s * (w + _rng.randf_range(1.8, 4.5)), -1.5, -z - 1.0), _rng.randf_range(1.3, 2.4))
				z += 2.6
				continue
			var kind: String = kinds[_rng.randi() % kinds.size()]
			var big := kind == "cliff" or kind == "tree" or kind == "pine" or kind == "palm"
			var off := _rng.randf_range(1.5, 2.2) if big else _rng.randf_range(0.85, 1.7)
			_place(near, kind, Vector3(s * (w + off), -0.05, -z + _rng.randf_range(-0.4, 0.4)), _rng.randf_range(0.75, 1.15))
			# A denser second and third row further out.
			for row: float in [3.0, 4.9]:
				var k2: String = kinds[_rng.randi() % kinds.size()]
				_place(far, k2, Vector3(s * (w + row + _rng.randf_range(-0.5, 0.7)), -0.05, -z + _rng.randf_range(-0.7, 0.7)),
					_rng.randf_range(1.0, 1.55))
			if _rng.randf() < 0.5:
				_place(near, "flowers" if kinds.has("flowers") else "rock",
					Vector3(s * (w + _rng.randf_range(0.8, 1.3)), -0.05, -z - 0.8), _rng.randf_range(0.5, 0.8))
			z += 1.55
	for kind in near:
		_scatter(_scenery(kind), near[kind], true)
	for kind in far:
		_scatter(_scenery(kind), far[kind], false)

func _build_player_line(lane: Array) -> void:
	var w := LevelData.half_width(lane, 0.7)
	var b := Meshes.Builder.new()
	b.style(Color(0.2, 0.72, 1.0, 1.0))
	b.rbox(Vector3(0, 0.012, -0.55), Vector3(w * 2.0, 0.02, 0.14), 0.005)
	_mesh_node(b.commit(), _glow_material, Vector3.ZERO, null, false)
	for s: float in [-1.0, 1.0]:
		_prop("building_tower_A_blue", Vector3(s * (w + 1.15), -0.05, -0.2), 1.1, -s * 0.4)

# ------------------------------------------------------------------- gates

func _gate_color(effects: Array) -> Color:
	if GateEffects.is_negative(effects):
		return Color(1.0, 0.16, 0.2)
	for e in effects:
		if e["type"] in ["fire", "shield", "haste", "transform"]:
			return Color(1.0, 0.45, 0.05)
	# Blue adds, purple multiplies, gold for the huge ones.
	for e in effects:
		if e["type"] == "multiply" and int(e["value"]) >= 4:
			return Color(1.0, 0.66, 0.04)
		if e["type"] == "multiply":
			return Color(0.66, 0.18, 0.96)
	return Color(0.08, 0.52, 1.0)

func _make_gate(g: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(g["x"], 0, -g["z"])
	add_child(node)
	var w: float = g["half_w"] * 2.0
	var col: Color = _gate_color(g["effects"])
	if g["team"] == 1:
		col = Color(1.0, 0.35, 0.1)
	if w < 1.6:
		return _make_tile(node, g, w, col)
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		var x := s * (w * 0.5 + 0.02)
		b.style(col.darkened(0.35))
		b.lathe([Vector2(0.2, 0), Vector2(0.2, 0.14), Vector2(0.14, 0.18), Vector2(0.13, 1.66), Vector2(0, 1.68)], 10,
			Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
		b.style(Color(0.96, 0.97, 1.0))
		b.lathe([Vector2(0.2, 1.66), Vector2(0.2, 1.82), Vector2(0, 1.92)], 10, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
	b.style(col.lightened(0.45))
	b.rbox(Vector3(0, 1.6, 0), Vector3(w - 0.2, 0.18, 0.26), 0.06)
	b.style(col.darkened(0.2))
	b.rbox(Vector3(0, 0.17, 0), Vector3(w - 0.22, 0.09, 0.2), 0.035)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	var slab := BoxMesh.new()
	slab.size = Vector3(w - 0.24, 1.34, 0.14)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_BACK
	pm.albedo_color = Color(col.r, col.g, col.b, 0.84)
	_mesh_node(slab, pm, Vector3(0, 0.88, 0), node, false)
	# A light band across the top half gives the banner some depth.
	var shine := BoxMesh.new()
	shine.size = Vector3(w - 0.34, 0.4, 0.02)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 1.0, 1.0, 0.24)
	_mesh_node(shine, sm, Vector3(0, 1.3, 0.09), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 196
	label.outline_size = 40
	label.outline_modulate = col.darkened(0.75)
	label.pixel_size = 0.0088
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.position = Vector3(0, 0.98, 0.2)
	node.add_child(label)
	return {"node": node, "label": label, "panel": pm, "color": col, "pulse": 0.0}

## A rung of a side ladder: a flat, low tile so a stack of them reads as steps.
func _make_tile(node: Node3D, g: Dictionary, w: float, col: Color) -> Dictionary:
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		b.style(col.darkened(0.4))
		b.rbox(Vector3(s * w * 0.5, 0.2, 0), Vector3(0.16, 0.4, 0.8), 0.05)
	b.style(col.lightened(0.45))
	b.rbox(Vector3(0, 0.04, 0.46), Vector3(w, 0.08, 0.1), 0.03)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	var slab := BoxMesh.new()
	slab.size = Vector3(w - 0.14, 0.1, 0.86)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(col.r, col.g, col.b, 0.9)
	_mesh_node(slab, pm, Vector3(0, 0.08, 0), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 92
	label.outline_size = 26
	label.outline_modulate = col.darkened(0.75)
	label.pixel_size = 0.0088
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.position = Vector3(0, 0.3, 0.1)
	node.add_child(label)
	return {"node": node, "label": label, "panel": pm, "color": col, "pulse": 0.0}

func add_runtime_gate(g: Dictionary) -> void:
	var id: int = g["id"]
	if id < _gate_nodes.size():
		_gate_nodes[id]["node"].queue_free()
		_gate_nodes[id] = _make_gate(g)
	else:
		_gate_nodes.append(_make_gate(g))

func pulse_gate(id: int) -> void:
	if id < _gate_nodes.size():
		_gate_nodes[id]["pulse"] = 0.18

# ---------------------------------------------------------------- obstacles

func _make_obstacle(o: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3(o["x"], 0, -o["z"])
	add_child(node)
	var b := Meshes.Builder.new()
	var stone: Color = (theme["rock"] as Color).lerp(Color(0.24, 0.26, 0.4), 0.55)
	match o["kind"]:
		"wall":
			var w: float = o.get("w", 1.0)
			var d: float = o.get("d", 0.6)
			b.style(stone)
			b.rbox(Vector3(0, 0.35, 0), Vector3(w, 0.7, d), 0.12)
			b.style(Color(1.0, 0.78, 0.2) if o.has("move") else stone.lightened(0.3))
			b.rbox(Vector3(0, 0.74, 0), Vector3(w * 0.92, 0.1, d * 0.92), 0.04)
		"post":
			var r: float = o.get("r", 0.5)
			b.style(stone)
			b.lathe([Vector2(r, 0), Vector2(r * 0.92, 0.5), Vector2(r, 0.62), Vector2(r * 0.7, 0.8), Vector2(0, 0.85)], 12)
			b.style(Color(0.4, 0.95, 1.0, 1.0))
			b.sphere(Vector3(0, 0.9, 0), r * 0.25, 8, 5)
		"rotor":
			var L: float = o.get("len", 1.5)
			var arms := int(o.get("arms", 2))
			var lethal: bool = o.get("lethal", false)
			b.style(stone)
			b.lathe([Vector2(0.45, 0), Vector2(0.35, 0.55), Vector2(0, 0.65)], 12)
			for a in arms:
				var ang := a * PI / arms
				var dir := Vector3(cos(ang), 0, -sin(ang))
				b.style(Color(0.85, 0.2, 0.25) if lethal else stone.lightened(0.15))
				b.capsule(-dir * L + Vector3(0, 0.34, 0), dir * L + Vector3(0, 0.34, 0), 0.14, 7)
				if lethal:
					b.style(Color(0.93, 0.94, 0.98))
					for k: float in [-1.0, -0.66, 0.66, 1.0]:
						b.lathe([Vector2(0.1, 0), Vector2(0, 0.34)], 4, Transform3D(Basis.IDENTITY, dir * L * k + Vector3(0, 0.42, 0)))
		"spikes":
			var w: float = o.get("w", 1.0)
			var d: float = o.get("d", 1.0)
			b.style(Color(0.35, 0.14, 0.16))
			b.rbox(Vector3(0, 0.015, 0), Vector3(w, 0.03, d), 0.01)
			b.style(Color(0.82, 0.8, 0.86))
			var nx := int(w / 0.45)
			var nz := int(d / 0.45)
			for i in nx:
				for j in nz:
					var p := Vector3((i + 0.5) * w / nx - w * 0.5, 0, (j + 0.5) * d / nz - d * 0.5)
					b.lathe([Vector2(0.09, 0), Vector2(0, 0.28)], 5, Transform3D(Basis.IDENTITY, p))
		"pipe":
			var w: float = o.get("w", 1.4)
			var exit := Vector3(float(o["to_x"]) - float(o["x"]), 0.0, -(float(o["to_z"]) - float(o["z"])))
			var glass := Color(0.2, 1.0, 0.65, 1.0)
			# Two gilded rings joined by a high crystal arc.
			for end: Vector3 in [Vector3.ZERO, exit]:
				b.style(Color(1.0, 0.8, 0.2))
				for k in 14:
					var a0 := TAU * k / 14.0
					var a1 := TAU * (k + 1) / 14.0
					b.capsule(end + Vector3(cos(a0) * w * 0.55, 0.12, sin(a0) * w * 0.3),
						end + Vector3(cos(a1) * w * 0.55, 0.12, sin(a1) * w * 0.3), 0.11, 6)
				b.style(glass)
				b.sphere(end + Vector3(0, 0.04, 0), w * 0.3, 10, 4)
			b.style(glass)
			var last := Vector3(0, 0.3, 0)
			for k in range(1, 17):
				var f := k / 16.0
				var at := Vector3(0, 0.3, 0).lerp(exit + Vector3(0, 0.3, 0), f) + Vector3(0, sin(f * PI) * 3.2, 0)
				b.capsule(last, at, 0.16, 7)
				last = at
		"speed":
			var w: float = o.get("w", 1.5)
			var d: float = o.get("d", 1.2)
			b.style(Color(0.15, 0.8, 0.9, 0.5))
			b.rbox(Vector3(0, 0.01, 0), Vector3(w, 0.02, d), 0.005)
			b.style(Color(1, 1, 1, 1.0))
			for k in 3:
				var zz := d * 0.3 - k * d * 0.3
				for s: float in [-1.0, 1.0]:
					b.capsule(Vector3(s * w * 0.35, 0.04, zz + 0.18), Vector3(0, 0.04, zz - 0.12), 0.04, 4)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	return node

# ------------------------------------------------------------------- towers

## Keep model for a damage stage: whole, cracked, ruined.
func _tower_mesh(stage: int, chest: bool, big: bool) -> ArrayMesh:
	if stage >= 3:
		return Models.prop("building_destroyed")
	if chest:
		return Models.prop("crate_A_big")
	if stage == 2:
		return Models.prop("building_tower_catapult_red")
	return Models.prop("building_castle_red" if big else "building_tower_B_red")

func _tower_scale(stage: int, chest: bool, big: bool) -> float:
	if chest:
		return 9.0
	if stage >= 3:
		return 1.5
	if stage == 2:
		return 1.45
	return (1.45 if big else 1.7) * (0.93 if stage == 1 else 1.0)

func _make_tower(t: Dictionary, chest: bool, big: bool) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(t["x"], 0, -t["z"])
	add_child(node)
	var mi := _mesh_node(_tower_mesh(0, chest, big), Models.prop_material(), Vector3.ZERO, node)
	mi.scale = Vector3.ONE * _tower_scale(0, chest, big)
	var label := Label3D.new()
	label.font = font
	label.font_size = 80
	label.outline_size = 22
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 1.3, 2.2)
	node.add_child(label)
	var bar_bg := _bar(node, Color(0.08, 0.05, 0.08), 1.5, Vector3(0, 0.75, 2.2), 0)
	var bar := _bar(node, Color(1.0, 0.3, 0.22), 1.44, Vector3(0, 0.75, 2.2), 1)
	return {"node": node, "mesh": mi, "label": label, "bar": bar, "bar_bg": bar_bg, "stage": 0, "shake": 0.0, "chest": chest, "big": big}

func _bar(parent: Node3D, col: Color, width: float, pos: Vector3, priority: int) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(width, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = true
	m.render_priority = priority
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _mesh_node(q, m, pos, parent, false)

func shake_tower(k: int) -> void:
	_tower_nodes[k]["shake"] = 0.16

func _make_turret(t: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3(t["x"], 0, -t["z"])
	add_child(node)
	_prop("building_tower_catapult_red", Vector3.ZERO, 1.0, PI, node)
	return node

# ------------------------------------------------------------------- crates

const CRATE_COLORS := {"soldiers": Color(0.2, 0.6, 1.0), "charge": Color(0.7, 0.4, 1.0), "heal": Color(0.25, 0.8, 0.4), "fever": Color(1.0, 0.5, 0.1)}

func _make_crate(c: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(c["x"], 0, -c["z"])
	add_child(node)
	var col: Color = CRATE_COLORS.get(c["reward"], Color.WHITE)
	var mi := Node3D.new()
	node.add_child(mi)
	var b := Meshes.Builder.new()
	# Stone plinth, golden rim and a coloured top: a pad to shoot open.
	b.style(Color(0.62, 0.64, 0.70))
	b.rbox(Vector3(0, 0.16, 0), Vector3(1.45, 0.32, 1.1), 0.08)
	b.style(Color(1.0, 0.76, 0.16))
	b.rbox(Vector3(0, 0.38, 0), Vector3(1.2, 0.16, 0.9), 0.06)
	b.style(col)
	b.rbox(Vector3(0, 0.49, 0), Vector3(0.95, 0.1, 0.68), 0.04)
	match str(c["reward"]):
		"soldiers": # a golden recruit waiting to be freed
			b.style(col.lightened(0.15))
			b.capsule(Vector3(0, 0.68, 0), Vector3(0, 0.95, 0), 0.2, 10)
			b.sphere(Vector3(0, 1.3, 0), 0.19, 10, 7)
		"charge": # champion trophy with a crown
			b.style(Color(1.0, 0.76, 0.12))
			b.capsule(Vector3(0, 0.66, 0), Vector3(0, 1.0, 0), 0.22, 10)
			b.sphere(Vector3(0, 1.34, 0), 0.2, 10, 7)
			for x: float in [-0.14, 0.0, 0.14]:
				b.capsule(Vector3(x, 1.5, 0), Vector3(x * 1.3, 1.68, 0), 0.04, 6)
		"heal":
			b.style(col)
			b.rbox(Vector3(0, 0.98, 0), Vector3(0.22, 0.75, 0.22), 0.05)
			b.rbox(Vector3(0, 1.02, 0), Vector3(0.7, 0.22, 0.22), 0.05)
		_: # fever: a little cannon
			b.style(Color(0.16, 0.22, 0.36))
			b.capsule(Vector3(0, 0.82, 0.15), Vector3(0, 1.12, -0.35), 0.2, 10)
			b.style(col)
			for x: float in [-0.3, 0.3]:
				b.sphere(Vector3(x, 0.74, 0.1), 0.18, 10, 7)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, mi)
	var label := Label3D.new()
	label.font = font
	label.font_size = 96
	label.outline_size = 30
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 0.3, 0.62)
	node.add_child(label)
	return {"node": node, "mesh": mi, "label": label, "hp": c["hp"], "shake": 0.0}

# ------------------------------------------------------------------- update

func sync(sim, delta: float) -> void:
	for i in mini(_gate_nodes.size(), sim.gates.size()):
		var g: Dictionary = sim.gates[i]
		var v: Dictionary = _gate_nodes[i]
		var node: Node3D = v["node"]
		node.position.x = g["x"]
		node.visible = not g["broken"]
		if v["pulse"] > 0.0:
			v["pulse"] -= delta
		var s := 1.0 + maxf(0.0, v["pulse"]) * 0.7
		node.scale = Vector3(1.0, s, 1.0)
		var col: Color = v["color"]
		var pm: StandardMaterial3D = v["panel"]
		var cooling: bool = g.has("ready_at") and sim.time < g["ready_at"]
		pm.albedo_color = Color(0.5, 0.5, 0.55, 0.3) if cooling else Color(col.r, col.g, col.b, 0.84).lightened(maxf(0.0, v["pulse"]) * 2.5)
		if g.has("pool"):
			v["label"].text = "\u200e-%d" % g["pool"]
	for i in mini(_obstacle_nodes.size(), sim.obstacles.size()):
		var o: Dictionary = sim.obstacles[i]
		var node: Node3D = _obstacle_nodes[i]
		node.position.x = o["x"]
		if o["kind"] == "rotor":
			node.rotation.y = o["angle"]
	for k in mini(_tower_nodes.size(), sim.towers.size()):
		var t: Dictionary = sim.towers[k]
		var v: Dictionary = _tower_nodes[k]
		var f: float = t["hp"] / t["max_hp"]
		var stage := 3 if t["destroyed"] else (2 if f < 0.34 else (1 if f < 0.67 else 0))
		if stage != v["stage"] and not v["chest"]:
			v["stage"] = stage
			v["mesh"].mesh = _tower_mesh(stage, false, v["big"])
		var label: Label3D = v["label"]
		label.text = str(sim.bonus_score) if v["chest"] else str(int(ceil(t["hp"])))
		label.visible = not t["destroyed"]
		v["bar"].visible = not t["destroyed"] and not v["chest"]
		v["bar_bg"].visible = v["bar"].visible
		v["bar"].scale.x = maxf(0.001, f)
		if v["shake"] > 0.0:
			v["shake"] -= delta
			v["mesh"].position = Vector3(sin(v["shake"] * 140.0) * 0.07, 0, 0)
			v["mesh"].scale = Vector3.ONE * _tower_scale(v["stage"], v["chest"], v["big"]) * (1.0 + maxf(0.0, v["shake"]) * 0.2)
		else:
			v["mesh"].position = Vector3.ZERO
			v["mesh"].scale = Vector3.ONE * _tower_scale(v["stage"], v["chest"], v["big"])
	for i in mini(_crate_nodes.size(), sim.crates.size()):
		var c: Dictionary = sim.crates[i]
		var v: Dictionary = _crate_nodes[i]
		v["node"].visible = c["hp"] > 0.0
		v["label"].text = str(int(ceil(c["hp"])))
		if c["hp"] < v["hp"]:
			v["shake"] = 0.14
		v["hp"] = c["hp"]
		v["shake"] = maxf(0.0, v["shake"] - delta)
		v["mesh"].scale = Vector3.ONE * (1.0 + v["shake"])
	for i in _turret_nodes.size():
		var tr: Dictionary = sim.turrets[i]
		_turret_nodes[i].visible = tr["hp"] > 0.0
