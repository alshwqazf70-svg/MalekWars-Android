extends Node3D
## Builds the 3D arena for a level (ground, props, gates, obstacles, towers,
## turrets) and animates it from the simulation state. All art is procedural.

const Scenery := preload("res://src/levels/scenery.gd")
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
	"canyon": {"sky": Color(0.70, 0.88, 1.0), "road": Color(0.44, 0.47, 0.54), "ground": Color(0.74, 0.72, 0.70), "ground2": Color(0.62, 0.60, 0.62), "fence": Color(0.70, 0.46, 0.24), "rock": Color(0.82, 0.56, 0.34), "leaf": Color(0.3, 0.6, 0.2), "water": Color(0.03, 0.58, 0.76), "land": "bridge", "props": ["pillar"]},
	"volcano": {"sky": Color(0.30, 0.08, 0.10), "road": Color(0.34, 0.28, 0.32), "ground": Color(0.30, 0.16, 0.16), "ground2": Color(0.22, 0.12, 0.13), "fence": Color(0.20, 0.14, 0.16), "rock": Color(0.34, 0.22, 0.24), "leaf": Color(0.3, 0.2, 0.2), "water": Color(1.0, 0.36, 0.02), "land": "coast", "lava": true, "crystal": Color(1.0, 0.45, 0.08), "props": ["cliff", "rock", "crystals", "cliff"]},
	"crystal": {"sky": Color(0.22, 0.10, 0.46), "road": Color(0.38, 0.35, 0.53), "ground": Color(0.32, 0.21, 0.52), "ground2": Color(0.34, 0.20, 0.56), "fence": Color(0.66, 0.56, 0.92), "rock": Color(0.52, 0.40, 0.80), "leaf": Color(0.5, 0.3, 0.8), "water": Color(0.45, 0.12, 0.85), "land": "coast", "crystal": Color(0.3, 0.95, 1.0), "props": ["crystals", "rock", "crystals", "cliff"]},
	"sakura": {"sky": Color(1.0, 0.80, 0.88), "road": Color(0.52, 0.47, 0.54), "ground": Color(0.56, 0.76, 0.36), "ground2": Color(0.95, 0.66, 0.76), "fence": Color(0.80, 0.16, 0.16), "rock": Color(0.66, 0.62, 0.72), "leaf": Color(1.0, 0.56, 0.74), "land": "ground", "props": ["tree"]},
	"jungle": {"sky": Color(0.55, 0.82, 0.72), "road": Color(0.55, 0.43, 0.31), "ground": Color(0.16, 0.48, 0.18), "ground2": Color(0.10, 0.34, 0.14), "fence": Color(0.45, 0.30, 0.12), "rock": Color(0.45, 0.54, 0.42), "leaf": Color(0.08, 0.52, 0.16), "water": Color(0.06, 0.46, 0.36), "land": "coast", "props": ["palm"]},
	"sunset": {"sky": Color(1.0, 0.52, 0.34), "road": Color(0.40, 0.33, 0.44), "ground": Color(0.78, 0.36, 0.26), "ground2": Color(0.62, 0.24, 0.28), "fence": Color(0.36, 0.18, 0.22), "rock": Color(0.56, 0.26, 0.40), "leaf": Color(0.45, 0.50, 0.14), "land": "ground", "props": ["cactus"]},
}

## Sunlight of each world: [colour, energy, direction in degrees].
const SUN := {
	"oasis": [Color(1.0, 0.93, 0.80), 0.68, Vector3(-55, -32, 0)],
	"beach": [Color(1.0, 0.95, 0.84), 0.72, Vector3(-60, 30, 0)],
	"night": [Color(0.90, 0.94, 1.0), 0.62, Vector3(-48, -40, 0)],
	"dunes": [Color(1.0, 0.90, 0.70), 0.70, Vector3(-52, -38, 0)],
	"canyon": [Color(1.0, 0.92, 0.84), 0.70, Vector3(-55, 34, 0)],
	"volcano": [Color(1.0, 0.74, 0.60), 0.68, Vector3(-55, -32, 0)],
	"crystal": [Color(0.80, 0.82, 1.0), 0.70, Vector3(-58, 28, 0)],
	"sakura": [Color(1.0, 0.90, 0.90), 0.66, Vector3(-50, -36, 0)],
	"jungle": [Color(1.0, 0.95, 0.72), 0.72, Vector3(-62, -20, 0)],
	"sunset": [Color(1.0, 0.66, 0.40), 0.82, Vector3(-38, -52, 0)],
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
	"sakura": [Color(1.0, 0.62, 0.78, 0.9), -0.45, 30.0, 0.17],
	"jungle": [Color(0.75, 1.0, 0.35, 0.9), 0.15, 16.0, 0.15],
	"sunset": [Color(1.0, 0.72, 0.30, 0.7), 0.3, 14.0, 0.16],
}

## Smooth asphalt with a faint grain, so soldiers stand out crisply on it.
const ROAD_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 base : source_color;
uniform float half_width = 4.8;
uniform float phase = 0.0;
uniform float mode = 0.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}
void fragment() {
	float grain = hash(floor(world.xz * 14.0)) * 0.06 - 0.03;
	float wear = grain;
	if (mode < 0.5) {
		wear += sin(world.x * 0.7 + 1.3 + phase) * sin(world.z * 0.45 + phase * 1.7) * 0.025;
	} else if (mode < 1.5) {
		wear += (hash(floor(world.xz * 1.7)) - 0.5) * 0.1 + sin(world.x * 2.1 + phase) * sin(world.z * 1.9) * 0.03;
	} else {
		wear += sin(world.z * 2.4 + phase * 2.0) * 0.04;
	}
	// The lane sinks into shade towards its edges, so the middle reads first.
	float edge = smoothstep(half_width - 1.3, half_width, abs(world.x));
	ALBEDO = base * (1.0 + wear) * (1.0 - 0.2 * edge);
}
"""

## Time of day turning over the stages: [tint, light gain] per phase.
## Dawn gold, noon glare, ember dusk, violet night — the same world
## under four skies, so back-to-back stages never share the light.
const TOD := [
	[Color(1.0, 0.78, 0.58), 0.92],
	[Color(0.98, 0.97, 0.92), 1.06],
	[Color(1.0, 0.58, 0.36), 0.9],
	[Color(0.5, 0.58, 0.88), 0.72],
]

## How far the road continues behind the enemy keep.
const FAR := 18.0

## How far behind its defence line the enemy keep stands, per stage. The
## fight is at the towers; the castle looms beyond them as the far goal of
## the lane, never as a neighbour of the front rank. Visual only: gameplay
## tower positions, spawns and the lane end stay where the data puts them.
static func castle_push(level_id: int) -> float:
	return 4.5 + 1.25 * float(absi(level_id * 7) % 3)

## Fork road colours: [left, right] per fork kind, matched by the HUD chip.
const FORK_COLORS := {
	"road": [Color(0.4, 0.85, 0.45), Color(0.95, 0.5, 0.22)],
	"treasure": [Color(0.95, 0.8, 0.3), Color(0.75, 0.4, 0.95)],
	"sacrifice": [Color(0.45, 0.7, 1.0), Color(0.9, 0.3, 0.35)],
	"supply": [Color(0.35, 0.9, 0.72), Color(0.98, 0.48, 0.2)],
	"relic": [Color(1.0, 0.78, 0.28), Color(0.55, 0.34, 0.9)],
}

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

## Doors stand taller than the soldiers crowding against them.
const DOOR_HEIGHT := 1.35
var theme: Dictionary
var theme_name := "oasis"
var font: Font
var gate_words: Dictionary = {}
var _dust: CPUParticles3D
var _gate_nodes: Array = []
var _fork_nodes: Array = []
var _lane: Array = []
var _length := 24.0
var _obstacle_nodes: Array = []
var _tower_nodes: Array = []
var _turret_nodes: Array = []
var _crate_nodes: Array = []
var _prop_material: StandardMaterial3D
var _glow_material: StandardMaterial3D
var _scenery: Node3D
var _rng := RandomNumberGenerator.new()
var _sun_yaw := 0.0
var _fog_jitter := 1.0
var _sun_gain := 1.0
var _road_phase := 0.0
var _grade_gain := 1.0
var _sat_jitter := 1.14
var _tod_tint := Color.WHITE
var _tod_sky := Color(0.5, 0.7, 1.0)
var _tod_gain := 1.0
var _road_mode := 0.0

func build(level: Dictionary, sim, p_font: Font, shadows: bool) -> void:
	font = p_font
	theme_name = str(level.get("theme", "oasis"))
	if not THEMES.has(theme_name):
		theme_name = "oasis"
	theme = THEMES[theme_name]
	_lane = sim.lane
	_length = float(sim.length)
	# No two stages share the same sunlight: a few degrees of yaw per stage.
	_sun_yaw = float((int(level.get("id", 1)) * 37) % 17 - 8)
	_fog_jitter = 0.82 + 0.09 * float((int(level.get("id", 1)) * 29) % 5)
	_sun_gain = 0.9 + 0.05 * float((int(level.get("id", 1)) * 13) % 5)
	# The road's worn patches and the colour grade also turn with the
	# stage, so no two sieges in one theme wear the same light.
	_road_phase = float((int(level.get("id", 1)) * 53) % 360) * 0.0174533
	_grade_gain = 0.85 + 0.075 * float((int(level.get("id", 1)) * 17) % 5)
	_sat_jitter = 1.14 + 0.03 * float((int(level.get("id", 1)) * 11) % 5 - 2)
	var tod: Array = TOD[(int(level.get("id", 1)) * 7) % 4]
	_tod_tint = tod[0]
	_tod_sky = (theme["sky"] as Color).lerp(tod[0], 0.38)
	_tod_gain = float(tod[1])
	_road_mode = float(int(level.get("id", 1)) % 3)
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
	_build_overlay(shadows)
	_build_ground(sim.lane, sim.length)
	_build_scenery(sim.lane, sim.length, int(level.get("id", 1)) * 7919)
	_build_player_line(sim.lane)
	_build_dust()
	for g in sim.gates:
		_gate_nodes.append(_make_gate(g))
	for f in sim.forks:
		_fork_nodes.append(_make_fork(f))
	for o in sim.obstacles:
		_obstacle_nodes.append(_make_obstacle(o))
	var keep_i := -1
	var keep_z := -1.0
	var keep_d := 1e9
	for idx in sim.towers.size():
		var tt: Dictionary = sim.towers[idx]
		var tz2 := float(tt["z"])
		var dd := absf(float(tt["x"]) - LevelData.center(sim.lane, tz2))
		if tz2 > keep_z + 0.01 or (absf(tz2 - keep_z) <= 0.01 and dd < keep_d):
			keep_i = idx
			keep_z = tz2
			keep_d = dd
	var push_all := castle_push(int(level.get("id", 1)))
	var bonus_mode: bool = level.get("mode", "siege") == "bonus"
	for idx in sim.towers.size():
		var t: Dictionary = sim.towers[idx]
		var push := push_all if idx == keep_i and not bonus_mode else 0.0
		_tower_nodes.append(_make_tower(t, bonus_mode, sim.towers.size() == 1, push))
	for t in sim.turrets:
		_turret_nodes.append(_make_turret(t))
	for c in sim.crates:
		_crate_nodes.append(_make_crate(c))

func ambient() -> Dictionary:
	var a: Array = AIR[theme_name]
	return {"color": a[0], "drift": Vector3(0, a[1], 0), "rate": a[2], "size": a[3]}

## Colour grade per world: a tint and a vignette. Low quality keeps the same
## brightness (no extra darkening) and simply drops the vignette and the tint,
## so a weak phone sees the same picture, only flatter.
const GRADE := {
	"oasis": [Color(0.06, 0.10, 0.02), 0.30], "beach": [Color(0.10, 0.06, 0.0), 0.26],
	"night": [Color(0.0, 0.04, 0.12), 0.34], "dunes": [Color(0.12, 0.06, 0.0), 0.30],
	"canyon": [Color(0.08, 0.04, 0.02), 0.28], "volcano": [Color(0.14, 0.02, 0.0), 0.38],
	"crystal": [Color(0.04, 0.0, 0.14), 0.34], "sakura": [Color(0.10, 0.02, 0.06), 0.24],
	"jungle": [Color(0.0, 0.10, 0.04), 0.30], "sunset": [Color(0.14, 0.04, 0.02), 0.32],
}

const GRADE_SHADER := """shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.05, 0.04, 0.08, 1.0);
uniform float vignette = 0.3;
uniform float tint_mix = 0.18;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p * vec2(1.0, 1.12));
	float v = smoothstep(0.34, 0.92, d) * vignette;
	vec3 c = tint.rgb;
	float a = v + tint_mix * 0.22;
	COLOR = vec4(c, clamp(a, 0.0, 0.6));
}
"""

func _build_overlay(shadows: bool) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GRADE_SHADER
	m.shader = sh
	var g: Array = GRADE.get(theme_name, GRADE["oasis"])
	m.set_shader_parameter("tint", g[0])
	# Quality 0 is the same picture without the darkening at the edges.
	m.set_shader_parameter("vignette", float(g[1]) if shadows else 0.0)
	m.set_shader_parameter("tint_mix", (1.0 if shadows else 0.45) * _grade_gain)
	rect.material = m
	layer.add_child(rect)

func _build_environment(shadows: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = _tod_sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 1.0)
	env.ambient_light_energy = 0.44
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = _sat_jitter
	env.adjustment_contrast = 1.08
	# Let enchanted stones and champion auras bloom softly on capable phones.
	env.glow_enabled = shadows
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	# Fog reach varies by stage: two sieges in one theme still breathe
	# differently, and the far keeps emerge at different moments.
	env.fog_depth_begin = 55.0 * _fog_jitter
	env.fog_depth_end = 100.0 * _fog_jitter
	env.fog_light_color = _tod_sky
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	var light: Array = SUN[theme_name]
	sun.light_color = (light[0] as Color).lerp(_tod_tint, 0.35)
	sun.light_energy = light[1] * _sun_gain * _tod_gain
	sun.rotation_degrees = light[2]
	sun.rotation_degrees.y += _sun_yaw
	sun.shadow_enabled = shadows
	sun.shadow_opacity = 0.72
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)
	if shadows:
		# A soft sky-coloured light from the other side rounds off every shape.
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-28, -light[2].y * 3.0, 0)
		fill.light_color = (theme["sky"] as Color).lerp(Color.WHITE, 0.4)
		fill.light_energy = 0.14
		fill.light_specular = 0.2
		add_child(fill)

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
		var c0 := LevelData.center(lane, clampf(z, 0.0, length))
		var c1 := LevelData.center(lane, clampf(z1, 0.0, length))
		var a := Vector3(c0 + (side * (w0 + inner) if side != 0.0 else -w0 - outer), y, -z)
		var b := Vector3(c0 + (side * (w0 + outer) if side != 0.0 else w0 + outer), y, -z)
		var c := Vector3(c1 + (side * (w1 + outer) if side != 0.0 else w1 + outer), y, -z1)
		var d := Vector3(c1 + (side * (w1 + inner) if side != 0.0 else -w1 - outer), y, -z1)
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
	# Every world's road is pulled towards the same calm slate: both armies and
	# the gates stand out on it whatever the scenery does.
	road.set_shader_parameter("base", (theme["road"] as Color).lerp(Color(0.27, 0.28, 0.33), 0.5))
	road.set_shader_parameter("half_width", 99.0 if LevelData.is_curved(lane) else LevelData.half_width(lane, length * 0.5) + 0.3)
	road.set_shader_parameter("phase", _road_phase)
	road.set_shader_parameter("mode", _road_mode)
	_mesh_node(_strip(lane, length, 0.0, 0.0, 0.3, 0.0), road, Vector3.ZERO, null, false)
	var paint := _flat(Color(0.93, 0.94, 0.96))
	for side: float in [-1.0, 1.0]:
		_mesh_node(_strip(lane, length, 0.006, -0.34, -0.22, side), paint, Vector3.ZERO, null, false)
	var kind: String = theme["land"]
	var painter := Scenery.new()
	painter.theme = theme
	painter.theme_name = theme_name
	var land := painter.ground_material()
	var kerb := _flat((theme["rock"] as Color).darkened(0.12))
	var beach := theme_name == "beach"
	var shoulder := _flat((theme["road"] as Color).darkened(0.7))
	for side: float in [-1.0, 1.0]:
		_mesh_node(_strip(lane, length, -0.012, 0.0, 0.5, side), kerb, Vector3.ZERO, null, false)
		# A dark gutter draws a hard line between the lane and the world.
		_mesh_node(_strip(lane, length, -0.008, 0.26, 0.62, side), shoulder, Vector3.ZERO, null, false)
		var over := kind == "bridge" or (kind == "coast" and side > 0.0)
		var reach := 30.0 if not over else (2.6 if beach else 0.85)
		_mesh_node(_strip(lane, length, -0.04, 0.3, reach, side), land, Vector3.ZERO, null, false)
	if theme.has("water"):
		var plane := PlaneMesh.new()
		plane.size = Vector2(140, 160)
		if beach:
			# Shallow sea just below the sand.
			var shore := LevelData.half_width(lane, length * 0.5) + 2.5
			_mesh_node(plane, painter.sea_material(shore), Vector3(0, -0.14, -30), null, false)
		else:
			var water := ShaderMaterial.new()
			var shader := Shader.new()
			shader.code = LAVA_SHADER if theme.has("lava") else WATER_SHADER
			water.shader = shader
			water.set_shader_parameter("deep", theme["water"])
			_mesh_node(plane, water, Vector3(0, -2.2, -30), null, false)
	painter.free()
	var b := Meshes.Builder.new()
	# Dashed centre line.
	b.style(Color(0.95, 0.96, 0.98))
	var z := 1.0
	while z < length + FAR - 1.0:
		b.rbox(Vector3(LevelData.center(lane, z), 0.0, -z), Vector3(0.14, 0.02, 0.8), 0.005)
		z += 2.0
	# Fences (or stone parapets over water) and the walls of the raised road.
	var fence: Color = theme["fence"]
	z = -3.0
	var n := 0
	while z < length + FAR - 1.0:
		var w0 := LevelData.half_width(lane, clampf(z, 0.0, length))
		var w1 := LevelData.half_width(lane, clampf(z + 1.0, 0.0, length))
		for s: float in [-1.0, 1.0]:
			var c0 := LevelData.center(lane, clampf(z, 0.0, length))
			var p0 := Vector3(c0 + s * (w0 + 0.4), 0, -z)
			var p1 := Vector3(LevelData.center(lane, clampf(z + 1.0, 0.0, length)) + s * (w1 + 0.4), 0, -(z + 1.0))
			b.style(fence.lightened(0.1) if n % 2 == 0 else fence)
			b.lathe([Vector2(0.17, 0), Vector2(0.15, 0.62), Vector2(0.2, 0.64), Vector2(0.19, 0.74), Vector2(0.09, 0.84), Vector2(0, 0.85)], 8,
				Transform3D(Basis.IDENTITY, p0))
			b.style(fence.lightened(0.22))
			b.capsule(p0 + Vector3(0, 0.52, 0), p1 + Vector3(0, 0.52, 0), 0.08, 6)
			b.style(fence.darkened(0.08))
			b.capsule(p0 + Vector3(0, 0.25, 0), p1 + Vector3(0, 0.25, 0), 0.065, 6)
			if kind == "bridge" or (kind == "coast" and s > 0.0):
				b.style((theme["rock"] as Color).darkened(0.12 + 0.08 * float(n % 2)))
				b.rbox(Vector3(c0 + s * ((w0 + w1) * 0.5 + 0.62), -1.15, -(z + 0.5)), Vector3(0.45, 2.2 if n % 4 == 0 else 0.55, 1.02 if n % 4 != 0 else 0.6), 0.07)
				b.rbox(Vector3(c0 + s * ((w0 + w1) * 0.5 + 0.62), -0.32, -(z + 0.5)), Vector3(0.5, 0.55, 1.02), 0.07)
		z += 1.0
		n += 1
	_mesh_node(b.commit(), _prop_material)

func _prop(name: String, pos: Vector3, scale := 1.0, yaw := 0.0, parent: Node = null, casts := true) -> MeshInstance3D:
	var mi := _mesh_node(Models.prop(name), Models.prop_material(), pos, parent, casts)
	mi.scale = Vector3.ONE * scale
	mi.rotation.y = yaw
	return mi

## Where a keep stands, so the fight can throw debris off it.
func tower_pos(k: int) -> Vector3:
	if k < 0 or k >= _tower_nodes.size():
		return Vector3.ZERO
	return (_tower_nodes[k]["node"] as Node3D).position

func _build_scenery(lane: Array, length: float, seed_value: int) -> void:
	var land: String = theme["land"]
	var open := {-1.0: land != "bridge", 1.0: land == "ground"}
	_scenery = Scenery.new()
	add_child(_scenery)
	# Scenery is toned down as a whole; the lane keeps the bright colours.
	var quiet: StandardMaterial3D = _prop_material.duplicate()
	quiet.albedo_color = Color(0.76, 0.75, 0.80)
	_scenery.build(theme_name, theme, quiet, lane, length, FAR, seed_value, open)
	_scenery.weather(length, FAR)

## Footfall dust: one emitter for the whole army, never more than 128
## particles, so a thousand soldiers cost the same air as ten.
func _build_dust() -> void:
	var p := CPUParticles3D.new()
	p.amount = 128
	p.lifetime = 1.1
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.2, 0.15, 2.2)
	p.position = Vector3(0, 0.08, -0.9 - 2.0)
	p.direction = Vector3(0, 1, 0.35)
	p.spread = 35.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.2
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.color = Color(0.82, 0.78, 0.7, 0.35)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.82, 0.78, 0.7, 0.32)
	quad.material = m
	p.mesh = quad
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_dust = p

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

## A fork: twin pylons in the two roads' colours over a pale disc the
## spearhead crosses to decide. The HUD chip names both bargains.
func _make_fork(f: Dictionary) -> Dictionary:
	var z := float(f["z"])
	var mid := LevelData.center(_lane, z)
	var hw := LevelData.half_width(_lane, z)
	var node := Node3D.new()
	node.position = Vector3(mid, 0, -z)
	add_child(node)
	var cols: Array = FORK_COLORS.get(str(f.get("kind", "road")), FORK_COLORS["road"])
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		var col: Color = cols[0] if s < 0.0 else cols[1]
		var x := s * (hw + 0.55)
		b.style((theme["rock"] as Color).darkened(0.15))
		b.lathe([Vector2(0.34, 0), Vector2(0.34, 0.22), Vector2(0.24, 0.3), Vector2(0.22, 2.2), Vector2(0, 2.26)], 12,
			Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
		b.style(col)
		b.sphere(Vector3(x, 2.42, 0), 0.17, 12, 9)
		b.rbox(Vector3(x - s * 0.3, 1.75, 0), Vector3(0.62, 0.85, 0.1), 0.04)
	b.style(Color(0.95, 0.9, 0.75))
	b.lathe([Vector2(0.01, 0.0), Vector2(0.95, 0.0), Vector2(0.95, 0.06), Vector2(0.01, 0.06)], 20,
		Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	return {"node": node, "z": z}

func _make_gate(g: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(g["x"], 0, -g["z"])
	add_child(node)
	var w: float = g["half_w"] * 2.0
	var col: Color = _gate_color(g["effects"])
	if g["team"] == 1:
		col = Color(1.0, 0.35, 0.1)
	if g.get("rung", false):
		return _make_tile(node, g, w, col)
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		var x := s * (w * 0.5 + 0.02)
		b.style(col.darkened(0.3))
		b.lathe([Vector2(0.32, 0), Vector2(0.32, 0.18), Vector2(0.22, 0.24), Vector2(0.2, 1.24), Vector2(0, 1.26)], 18,
			Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
		b.style(Color(1.0, 0.78, 0.18))
		b.lathe([Vector2(0.27, 1.2), Vector2(0.27, 1.34), Vector2(0.18, 1.38), Vector2(0, 1.39)], 18, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
		b.sphere(Vector3(x, 1.48, 0), 0.13, 14, 9)
		b.lathe([Vector2(0.25, 0.3), Vector2(0.25, 0.42)], 18, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
	b.style(Color(1.0, 0.82, 0.25))
	b.rbox(Vector3(0, 1.2, 0), Vector3(w - 0.3, 0.16, 0.36), 0.09)
	b.style(col.darkened(0.2))
	b.rbox(Vector3(0, 0.2, 0), Vector3(w - 0.3, 0.22, 0.44), 0.08)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	var slab := BoxMesh.new()
	slab.size = Vector3(w - 0.36, 0.94, 0.24)
	var pm := _holo(col, 0.5)
	# A dark backing keeps the caption readable whatever the sky does.
	var back := BoxMesh.new()
	back.size = Vector3(w - 0.4, 0.9, 0.02)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = col.darkened(0.68)
	_mesh_node(back, bm, Vector3(0, 0.64, -0.14), node, false)
	_mesh_node(slab, pm, Vector3(0, 0.64, 0), node, false)
	# A light band across the top half gives the banner some depth.
	var shine := BoxMesh.new()
	shine.size = Vector3(w - 0.5, 0.3, 0.02)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1.0, 1.0, 1.0, 0.24)
	_mesh_node(shine, sm, Vector3(0, 0.86, 0.135), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 120 if w >= 2.4 else 100
	label.outline_size = 40
	label.outline_modulate = col.darkened(0.9)
	label.pixel_size = 0.0062
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.position = Vector3(0, 1.0, 0.3)
	_fit_label(label, w * 0.96)
	node.add_child(label)
	return {"node": node, "label": label, "panel": pm, "color": col, "pulse": 0.0}

## Long captions (two effects, Arabic words) shrink until they fit their gate,
## so neighbouring labels never run into each other.
func _fit_label(label: Label3D, width: float) -> void:
	if label.font == null:
		return
	var px := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	var wide := px * label.pixel_size
	if wide > width:
		label.font_size = int(label.font_size * width / wide)

## A rung of a side ladder: a flat, low tile so a stack of them reads as steps.
## A gate is a hologram: a translucent panel with rolling scan lines and a lit
## edge, so a buff reads as something the army steps through, not a painted slab.
const HOLO_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color;
uniform float alpha = 0.55;
uniform float pulse = 0.0;
varying vec2 uv;
void vertex() {
	uv = UV;
}
void fragment() {
	float lines = 0.55 + 0.45 * sin((uv.y + TIME * 0.55) * 46.0);
	float edge = smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.94, uv.x);
	float band = smoothstep(0.02, 0.0, uv.y) + smoothstep(0.98, 1.0, uv.y);
	vec3 c = tint * (0.75 + lines * 0.5 + pulse * 1.6);
	c += tint * band * 1.4;
	c += tint * (1.0 - edge) * 0.8;
	ALBEDO = c * alpha;
}
"""

func _holo(col: Color, alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = HOLO_SHADER
	m.shader = sh
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("alpha", alpha)
	return m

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
	var pm := _holo(col, 0.42)
	# The unlit frame stays solid underneath so the tile is never invisible in
	# a bright sky or on a low-quality device.
	var frame := BoxMesh.new()
	frame.size = Vector3(w - 0.02, 0.02, 0.94)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 1.0)
	_mesh_node(frame, fm, Vector3(0, -0.02, 0), node, false)
	_mesh_node(slab, pm, Vector3(0, 0.08, 0), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 64
	label.outline_size = 24
	label.outline_modulate = col.darkened(0.9)
	label.pixel_size = 0.0066
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.position = Vector3(0, 0.3, 0.1)
	_fit_label(label, w * 0.96)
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
		"door":
			var w: float = o.get("w", 2.0)
			b.style(Color(0.85, 0.12, 0.1))
			b.rbox(Vector3(0, DOOR_HEIGHT * 0.5, 0), Vector3(w, DOOR_HEIGHT, 0.35), 0.08)
			b.style(Color(1.0, 0.82, 0.15))
			for k in int(w / 0.6):
				b.rbox(Vector3(-w * 0.5 + 0.35 + k * 0.6, DOOR_HEIGHT * 0.5, 0), Vector3(0.16, DOOR_HEIGHT + 0.08, 0.42), 0.03)
			b.rbox(Vector3(0, DOOR_HEIGHT + 0.08, 0), Vector3(w, 0.16, 0.5), 0.05)
			# The pillars stay up, so the doorway reads even while it is open.
			var frame := Meshes.Builder.new()
			frame.style(stone.lightened(0.2))
			for side: float in [-1.0, 1.0]:
				frame.rbox(Vector3(side * w * 0.5, DOOR_HEIGHT * 0.65, 0), Vector3(0.34, DOOR_HEIGHT * 1.3, 0.55), 0.08)
			var posts := MeshInstance3D.new()
			posts.mesh = frame.commit()
			posts.material_override = _prop_material
			posts.position = node.position
			add_child(posts)
		"barricade":
			var w: float = o.get("w", 4.0)
			var n := maxi(1, int(w / 0.8))
			for k in n:
				var x := -w * 0.5 + (k + 0.5) * w / n
				b.style(Color(0.56, 0.34, 0.16) if k % 2 == 0 else Color(0.45, 0.27, 0.12))
				b.rbox(Vector3(x, 0.6, 0), Vector3(w / n - 0.05, 1.2, 0.5), 0.1)
				b.style(Color(0.8, 0.8, 0.86))
				b.lathe([Vector2(0.14, 0), Vector2(0, 0.45)], 5, Transform3D(Basis.IDENTITY, Vector3(x, 1.2, 0)))
			var tag := Label3D.new()
			tag.name = "Hp"
			tag.font = font
			tag.font_size = 96
			tag.outline_size = 30
			tag.pixel_size = 0.0075
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.no_depth_test = true
			tag.position = Vector3(0, 2.1, 0)
			node.add_child(tag)
		"wall":
			var w: float = o.get("w", 1.0)
			var d: float = o.get("d", 0.6)
			b.style(stone)
			b.rbox(Vector3(0, 0.55, 0), Vector3(w, 1.1, d), 0.12)
			b.style(Color(1.0, 0.78, 0.2) if o.has("move") else stone.lightened(0.3))
			b.rbox(Vector3(0, 1.14, 0), Vector3(w * 0.92, 0.1, d * 0.92), 0.04)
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
		"pit":
			# A chasm: a dark floor that reads as a hole from the camera height,
			# with broken stone along the lips.
			var w: float = o.get("w", 1.0)
			var d: float = o.get("d", 1.0)
			b.style(Color(0.02, 0.03, 0.06))
			b.rbox(Vector3(0, 0.02, 0), Vector3(w, 0.02, d), 0.02)
			b.style(Color(0.05, 0.07, 0.13))
			b.rbox(Vector3(0, 0.035, 0), Vector3(maxf(0.2, w - 0.5), 0.02, maxf(0.2, d - 0.5)), 0.02)
			b.style(stone.darkened(0.1))
			for side: float in [-1.0, 1.0]:
				b.rbox(Vector3(side * (w * 0.5 + 0.12), 0.09, 0), Vector3(0.28, 0.2, d + 0.2), 0.05)
			var studs := int(maxf(2.0, d / 1.4))
			for k in studs:
				var zz := -d * 0.5 + (k + 0.5) * d / studs
				b.style(stone.lightened(0.12))
				for side: float in [-1.0, 1.0]:
					b.rbox(Vector3(side * (w * 0.5 - 0.1), 0.14, zz), Vector3(0.3, 0.22, 0.34), 0.05)
		"rift":
			# A tear in the world: it blocks like a pit, but the wound glows
			# violet and sheds crystal shards, so a magic hole never reads
			# as an earthy one in the late stages.
			var w: float = o.get("w", 1.0)
			var d: float = o.get("d", 1.0)
			b.style(Color(0.03, 0.01, 0.08))
			b.rbox(Vector3(0, 0.02, 0), Vector3(w, 0.02, d), 0.02)
			b.style(Color(0.62, 0.25, 1.0, 1.0))
			var cracks := int(maxf(2.0, d / 0.9))
			for k in cracks:
				var zz := -d * 0.5 + (float(k) + 0.5) * d / float(cracks)
				b.rbox(Vector3(sin(float(k) * 12.9) * w * 0.18, 0.045, zz), Vector3(w * 0.55, 0.02, 0.05), 0.008)
			b.style(Color(0.85, 0.6, 1.0, 1.0))
			var shards := int(maxf(2.0, w / 0.8))
			for k in shards:
				var xx := -w * 0.5 + (float(k) + 0.5) * w / float(shards)
				b.lathe([Vector2(0.09, 0), Vector2(0, 0.30)], 4, Transform3D(Basis.IDENTITY, Vector3(xx, 0.05, sin(float(k) * 7.7) * d * 0.3)))
			b.style(stone.darkened(0.15))
			for side: float in [-1.0, 1.0]:
				b.rbox(Vector3(side * (w * 0.5 + 0.12), 0.09, 0), Vector3(0.28, 0.2, d + 0.2), 0.05)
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
		return 1.75
	if stage == 2:
		return 1.7
	return (1.8 if big else 2.05) * (0.93 if stage == 1 else 1.0)

func _make_tower(t: Dictionary, chest: bool, big: bool, push := 0.0) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(t["x"], 0, -t["z"])
	add_child(node)
	var mi := _mesh_node(_tower_mesh(0, chest, big), Models.prop_material(), Vector3(0, 0, -push), node)
	mi.scale = Vector3.ONE * _tower_scale(0, chest, big) * (1.12 if push > 0.0 else 1.0)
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
	if push > 0.0:
		_build_castle_approach(t, push)
	return {"node": node, "mesh": mi, "label": label, "bar": bar, "bar_bg": bar_bg, "stage": 0, "shake": 0.0, "chest": chest, "big": big, "push": push}

## The fortified approach between the keep's defence line (where the fight
## is) and the castle itself: low curtain walls following the road out,
## gate towers flanking the last stretch and banners at the castle foot.
## The road strip already runs past the lane end, so the way to the castle
## reads continuous instead of ending at the front rank.
func _build_castle_approach(t: Dictionary, push: float) -> void:
	var tz := float(t["z"])
	var mat := _flat((theme["rock"] as Color).darkened(0.18))
	var seg_mesh := BoxMesh.new()
	seg_mesh.size = Vector3(0.45, 0.85, push / 3.0 + 0.15)
	var segs := 3
	for s in segs:
		var zm := tz + push * (float(s) + 0.5) / float(segs)
		var c := LevelData.center(_lane, minf(zm, _length))
		var hw := LevelData.half_width(_lane, minf(zm, _length))
		for side: float in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			wall.mesh = seg_mesh
			wall.material_override = mat
			wall.position = Vector3(c + side * (hw + 0.85), 0.42, -zm)
			add_child(wall)
	var gz := tz + push * 0.62
	var gc := LevelData.center(_lane, minf(gz, _length))
	var gw := LevelData.half_width(_lane, minf(gz, _length))
	for side: float in [-1.0, 1.0]:
		_prop("building_tower_A_red", Vector3(gc + side * (gw + 1.6), 0, -gz), 1.35)
	var fz := tz + push - 0.6
	var fc := LevelData.center(_lane, minf(fz, _length))
	var fw := LevelData.half_width(_lane, minf(fz, _length))
	for side: float in [-1.0, 1.0]:
		_prop("flag_red", Vector3(fc + side * (fw + 0.5), 0, -fz), 1.1)
	# A stone footing grounds the castle at the end of its road.
	var foot := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(fw * 2.0 + 5.0, 0.3, 7.0)
	foot.mesh = fm
	foot.material_override = mat
	foot.position = Vector3(fc, 0.05, -(tz + push + 0.6))
	add_child(foot)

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

const CRATE_COLORS := {"soldiers": Color(0.2, 0.6, 1.0), "charge": Color(0.7, 0.4, 1.0), "heal": Color(0.25, 0.8, 0.4), "fever": Color(1.0, 0.5, 0.1), "rescue": Color(1.0, 0.45, 0.72)}

func _make_crate(c: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(c["x"], 0, -c["z"])
	node.scale = Vector3.ONE * 1.55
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
		"rescue": # a caged squad: bars over a guardian waiting to break out
			b.style(Color(0.85, 0.88, 0.95))
			for bx: float in [-0.3, -0.1, 0.1, 0.3]:
				b.capsule(Vector3(bx, 1.0, 0.28), Vector3(0.05, 1.1, 0.05), 0.035, 6)
			b.style(col)
			b.capsule(Vector3(0, 0.72, 0), Vector3(0.26, 0.9, 0.22), 0.2, 10)
			b.sphere(Vector3(0, 1.28, 0), 0.19, 10, 7)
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
	label.font_size = 130
	label.outline_size = 40
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 0.3, 0.62)
	node.add_child(label)
	return {"node": node, "mesh": mi, "label": label, "hp": c["hp"], "shake": 0.0}

# ------------------------------------------------------------------- update

func sync(sim, delta: float) -> void:
	if _dust:
		var marching: bool = sim.store.logical[0] > 24 and sim.result == ""
		_dust.emitting = marching
		_dust.position.x = sim.cannon_x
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
		var pm: ShaderMaterial = v["panel"]
		var cooling: bool = g.has("ready_at") and sim.time < g["ready_at"]
		pm.set_shader_parameter("tint", Color(0.5, 0.5, 0.55) if cooling else col)
		pm.set_shader_parameter("alpha", 0.22 if cooling else 0.5)
		pm.set_shader_parameter("pulse", maxf(0.0, v["pulse"]) * 2.5)
		if g.has("pool"):
			v["label"].text = "\u200e-%d" % g["pool"]
	for i in mini(_obstacle_nodes.size(), sim.obstacles.size()):
		var o: Dictionary = sim.obstacles[i]
		var node: Node3D = _obstacle_nodes[i]
		node.position.x = o["x"]
		if o["kind"] == "door":
			# An open door sinks into the road.
			node.position.y = move_toward(node.position.y, -DOOR_HEIGHT - 0.2 if o["open"] else 0.0, delta * 4.0)
		elif o["kind"] == "barricade":
			node.visible = not o["open"]
			var tag: Label3D = node.get_node("Hp")
			var left := str(int(ceil(o["hp"])))
			if tag.text != left:
				tag.text = left
		if o["kind"] == "rotor":
			node.rotation.y = o["angle"]
		if o.has("collapse_at") or o.has("opens_at"):
			# The bridge drops out of the road, or a walled shortcut opens.
			var down := -1.5 if o["open"] else 0.0
			var rate := 7.0 if o.has("collapse_at") else 2.4
			node.position.y = move_toward(node.position.y, down, delta * rate)
			node.visible = node.position.y > -1.45
	for k in mini(_tower_nodes.size(), sim.towers.size()):
		var t: Dictionary = sim.towers[k]
		var v: Dictionary = _tower_nodes[k]
		v["node"].position.x = t["x"]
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
		var kscale := 1.12 if float(v.get("push", 0.0)) > 0.0 else 1.0
		if v["shake"] > 0.0:
			v["shake"] -= delta
			v["mesh"].position = Vector3(sin(v["shake"] * 140.0) * 0.07, 0, -float(v.get("push", 0.0)))
			v["mesh"].scale = Vector3.ONE * _tower_scale(v["stage"], v["chest"], v["big"]) * kscale * (1.0 + maxf(0.0, v["shake"]) * 0.2)
		else:
			v["mesh"].position = Vector3(0, 0, -float(v.get("push", 0.0)))
			v["mesh"].scale = Vector3.ONE * _tower_scale(v["stage"], v["chest"], v["big"]) * kscale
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
