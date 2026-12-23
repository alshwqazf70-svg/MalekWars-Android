extends Node3D
## Builds the 3D arena for a level (ground, props, gates, obstacles, towers,
## turrets) and animates it from the simulation state. All art is procedural.

const Meshes := preload("res://src/units/mesh_library.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const Models := preload("res://src/units/model_library.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")

const THEMES := {
	"oasis": {"sky": Color(0.55, 0.78, 0.96), "road": Color(0.66, 0.61, 0.52), "ground": Color(0.42, 0.62, 0.22), "ground_tex": "grass", "edge": Color(0.55, 0.5, 0.44), "water": Color(0.08, 0.46, 0.62), "sun": Color(1.0, 0.94, 0.82), "amb": Color(0.55, 0.66, 0.85), "sun_energy": 1.0, "rock": "mountain_A_grass_trees", "flora": "trees_A_large"},
	"dunes": {"sky": Color(0.96, 0.8, 0.58), "road": Color(0.62, 0.5, 0.37), "ground": Color(0.93, 0.74, 0.45), "ground_tex": "sand", "edge": Color(0.66, 0.46, 0.3), "water": Color(0.1, 0.5, 0.56), "sun": Color(1.0, 0.88, 0.68), "amb": Color(0.62, 0.6, 0.66), "sun_energy": 0.95, "rock": "mountain_B", "flora": "tree_single_A"},
	"canyon": {"sky": Color(0.72, 0.62, 0.78), "road": Color(0.58, 0.49, 0.45), "ground": Color(0.66, 0.36, 0.25), "ground_tex": "sand", "edge": Color(0.45, 0.28, 0.24), "water": Color(0.14, 0.36, 0.48), "sun": Color(1.0, 0.82, 0.68), "amb": Color(0.55, 0.52, 0.72), "sun_energy": 0.95, "rock": "mountain_B", "flora": "rock_single_C"},
	"night": {"sky": Color(0.12, 0.16, 0.34), "road": Color(0.44, 0.46, 0.56), "ground": Color(0.2, 0.34, 0.3), "ground_tex": "grass", "edge": Color(0.34, 0.34, 0.45), "water": Color(0.05, 0.14, 0.32), "sun": Color(0.74, 0.8, 1.0), "amb": Color(0.5, 0.54, 0.82), "sun_energy": 0.7, "rock": "mountain_C_grass", "flora": "trees_B_large"},
	"volcano": {"sky": Color(0.2, 0.07, 0.1), "road": Color(0.42, 0.34, 0.36), "ground": Color(0.24, 0.17, 0.19), "ground_tex": "sand", "edge": Color(0.25, 0.18, 0.2), "water": Color(1.0, 0.36, 0.02), "sun": Color(1.0, 0.8, 0.66), "amb": Color(0.72, 0.45, 0.45), "sun_energy": 0.9, "rock": "mountain_B", "flora": "rock_single_A", "lava": true, "crystal": Color(1.0, 0.42, 0.08)},
	"crystal": {"sky": Color(0.17, 0.08, 0.36), "road": Color(0.5, 0.45, 0.66), "ground": Color(0.3, 0.2, 0.5), "ground_tex": "grass", "edge": Color(0.42, 0.32, 0.64), "water": Color(0.45, 0.12, 0.85), "sun": Color(0.92, 0.86, 1.0), "amb": Color(0.6, 0.5, 0.95), "sun_energy": 0.85, "rock": "mountain_C_grass", "flora": "trees_B_large", "crystal": Color(0.3, 0.95, 1.0)},
}

## Drifting motes of each world: [colour, upward drift, per second, size].
const AIR := {
	"oasis": [Color(1.0, 0.95, 0.55, 0.8), 0.25, 9.0, 0.16],
	"dunes": [Color(1.0, 0.82, 0.45, 0.6), 0.1, 14.0, 0.14],
	"canyon": [Color(1.0, 0.55, 0.65, 0.7), -0.15, 14.0, 0.18],
	"night": [Color(0.65, 1.0, 0.45, 1.0), 0.15, 18.0, 0.2],
	"volcano": [Color(1.0, 0.45, 0.08, 1.0), 1.1, 34.0, 0.2],
	"crystal": [Color(0.55, 0.85, 1.0, 1.0), 0.45, 26.0, 0.22],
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
	env.ambient_light_color = theme["amb"]
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	# Fire and magic bloom on capable phones.
	env.glow_enabled = shadows
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 70.0
	env.fog_light_color = theme["sky"]
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = theme["sun"]
	sun.light_energy = theme["sun_energy"]
	sun.shadow_enabled = shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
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

func _ground_material(tex: String, tint: Color, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load("res://assets/textures/%s.png" % tex)
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/%s_n.png" % tex)
	m.normal_scale = 0.8
	m.roughness = 0.9
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m

## Flat strip between lateral offsets from the lane edges, following its shape.
func _strip(lane: Array, length: float, y: float, inner: float, outer: float, side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := -6.0
	while z < length + 4.0:
		var z1 := minf(z + 1.0, length + 4.0)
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

func _build_ground(lane: Array, length: float) -> void:
	# Cobbled road, stone kerbs, then land, a river and more land on each side.
	_mesh_node(_strip(lane, length, 0.0, 0.0, 0.15, 0.0), _ground_material("cobble", theme["road"], 0.34),
		Vector3.ZERO, null, false)
	var land := _ground_material(theme["ground_tex"], theme["ground"], 0.16)
	for side: float in [-1.0, 1.0]:
		_mesh_node(_strip(lane, length, -0.05, 0.15, 2.6, side), land, Vector3.ZERO, null, false)
	var water := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = LAVA_SHADER if theme.has("lava") else WATER_SHADER
	water.shader = shader
	water.set_shader_parameter("deep", theme["water"])
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 140)
	_mesh_node(plane, water, Vector3(0, -0.45, -30), null, false)
	for side: float in [-1.0, 1.0]:
		_mesh_node(_strip(lane, length, -0.1, 4.2, 30.0, side), land, Vector3.ZERO, null, false)
	var b := Meshes.Builder.new()
	var z := -3.0
	while z < length + 3.0:
		var z1 := z + 1.0
		var w0 := LevelData.half_width(lane, clampf(z, 0.0, length))
		var w1 := LevelData.half_width(lane, clampf(z1, 0.0, length))
		for s: float in [-1.0, 1.0]:
			b.style(theme["edge"].lightened(_rng.randf_range(0.0, 0.18)))
			b.rbox(Vector3(s * ((w0 + w1) * 0.5 + 0.28), 0.1, -(z + 0.5)), Vector3(0.3, 0.3, 0.88), 0.09)
			# Banks down to the river.
			b.style(theme["edge"].darkened(0.15))
			b.rbox(Vector3(s * ((w0 + w1) * 0.5 + 2.62), -0.3, -(z + 0.5)), Vector3(0.24, 0.55, 1.02), 0.08)
			b.rbox(Vector3(s * ((w0 + w1) * 0.5 + 4.18), -0.35, -(z + 0.5)), Vector3(0.24, 0.55, 1.02), 0.08)
		z = z1
	_mesh_node(b.commit(), _prop_material)

func _prop(name: String, pos: Vector3, scale := 1.0, yaw := 0.0, parent: Node = null, casts := true) -> MeshInstance3D:
	var mi := _mesh_node(Models.prop(name), Models.prop_material(), pos, parent, casts)
	mi.scale = Vector3.ONE * scale
	mi.rotation.y = yaw
	return mi

func _build_decor(lane: Array, length: float) -> void:
	var houses := ["building_home_A_blue", "building_home_B_blue", "building_windmill_blue",
		"building_church_blue", "building_market_blue", "building_blacksmith_blue"]
	var z := 1.5
	var row := 0
	while z < length + 4.0:
		for s: float in [-1.0, 1.0]:
			var w := LevelData.half_width(lane, clampf(z, 0.0, length))
			# Small things on the near bank, so the road stays readable.
			var near := Vector3(s * (w + _rng.randf_range(0.9, 2.0)), -0.05, -z + _rng.randf_range(-0.9, 0.9))
			var r := _rng.randf()
			if r < 0.3:
				_prop("tree_single_A", near, _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
			elif r < 0.45:
				_prop("rock_single_C", near, _rng.randf_range(1.5, 2.6), _rng.randf() * TAU)
			elif r < 0.55:
				_prop("barrel", near, 2.4)
			elif r < 0.62:
				_prop("tent", near, 1.6, _rng.randf() * TAU)
			# Village and forest across the river.
			var far := Vector3(s * (w + _rng.randf_range(5.0, 6.4)), -0.1, -z + _rng.randf_range(-0.6, 0.6))
			if row % 3 == int(s > 0):
				_prop(houses[_rng.randi() % houses.size()], far, _rng.randf_range(1.2, 1.6), -s * PI * 0.5, null, false)
			else:
				_prop(theme["flora"], far, _rng.randf_range(1.2, 1.7), _rng.randf() * TAU, null, false)
			_prop(theme["rock"], far + Vector3(s * 3.2, 0, _rng.randf_range(-1.0, 1.0)), _rng.randf_range(1.3, 2.3),
				_rng.randf() * TAU, null, false)
		z += 2.5
		row += 1
	if theme.has("crystal"):
		_build_crystals(lane, length)
	# Enemy rampart and mountains behind it.
	var w_end := LevelData.half_width(lane, length)
	var x := -w_end - 4.0
	while x <= w_end + 4.0:
		if absf(x) > w_end - 0.5:
			_prop("wall_straight", Vector3(x, -0.05, -length - 2.0), 1.0, 0.0, null, false)
		x += 2.0
	for k in 7:
		_prop(theme["rock"], Vector3(-12.0 + k * 4.0 + _rng.randf_range(-1.0, 1.0), -0.3, -length - 8.0 - _rng.randf() * 3.0),
			_rng.randf_range(2.6, 4.2), _rng.randf() * TAU, null, false)
	for k in (0 if theme.has("crystal") else 3):
		_prop("cloud_big", Vector3(-9.0 + k * 9.0, 5.0, -length - 7.0), _rng.randf_range(0.8, 1.2), 0.0, null, false)

## Glowing crystal clusters on the banks and giant shards floating above.
func _build_crystals(lane: Array, length: float) -> void:
	var tint: Color = theme["crystal"]
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	var b := Meshes.Builder.new()
	for k in 5:
		var h := 1.0 if k == 0 else _rng.randf_range(0.45, 0.75)
		var lean := Basis(Vector3.FORWARD, 0.0 if k == 0 else _rng.randf_range(-0.6, 0.6)) \
			* Basis(Vector3.RIGHT, 0.0 if k == 0 else _rng.randf_range(-0.6, 0.6))
		var at := Vector3.ZERO if k == 0 else Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3))
		b.style(tint.lightened(0.45) if k % 2 == 0 else tint)
		b.lathe([Vector2(0, 0), Vector2(0.17, 0.0), Vector2(0.21, h * 0.72), Vector2(0, h)], 6, Transform3D(lean, at))
	var cluster := b.commit()
	var z := 2.0
	while z < length + 2.0:
		for s: float in [-1.0, 1.0]:
			var w := LevelData.half_width(lane, clampf(z, 0.0, length))
			var c := _mesh_node(cluster, glow, Vector3(s * (w + _rng.randf_range(1.0, 2.1)), -0.1, -z), null, false)
			c.scale = Vector3.ONE * _rng.randf_range(0.6, 1.25)
			c.rotation.y = _rng.randf() * TAU
		z += 4.5
	for k in 8:
		var side := -1.0 if k % 2 == 0 else 1.0
		var shard := _mesh_node(cluster, glow, Vector3(side * _rng.randf_range(7.5, 10.0), _rng.randf_range(1.5, 4.0),
			-length * (k / 8.0) - 3.0), null, false)
		shard.scale = Vector3.ONE * _rng.randf_range(1.2, 2.4)
		var bob := shard.create_tween().set_loops()
		bob.tween_property(shard, "position:y", shard.position.y + 0.7, 1.6 + k * 0.15).set_trans(Tween.TRANS_SINE)
		bob.tween_property(shard, "position:y", shard.position.y, 1.6 + k * 0.15).set_trans(Tween.TRANS_SINE)

func _build_player_line(lane: Array) -> void:
	var w := LevelData.half_width(lane, 0.7)
	var b := Meshes.Builder.new()
	b.style(Color(0.2, 0.65, 1.0, 1.0))
	b.rbox(Vector3(0, 0.02, -0.55), Vector3(w * 2.0, 0.04, 0.12), 0.01)
	_mesh_node(b.commit(), _prop_material)
	for s: float in [-1.0, 1.0]:
		_prop("building_tower_A_blue", Vector3(s * (w + 1.05), -0.05, -0.2), 1.1, -s * 0.4)

# ------------------------------------------------------------------- gates

func _gate_color(effects: Array) -> Color:
	if GateEffects.is_negative(effects):
		return Color(1.0, 0.2, 0.2)
	for e in effects:
		if e["type"] in ["fire", "shield", "haste", "transform"]:
			return Color(0.72, 0.35, 1.0)
	for e in effects:
		if e["type"] == "add":
			return Color(1.0, 0.72, 0.15)
		if e["type"] == "multiply" and int(e["value"]) >= 4:
			return Color(0.6, 0.3, 1.0)
	return Color(0.15, 0.55, 1.0)

func _make_gate(g: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(g["x"], 0, -g["z"])
	add_child(node)
	var w: float = g["half_w"] * 2.0
	var col: Color = _gate_color(g["effects"])
	if g["team"] == 1:
		col = Color(1.0, 0.35, 0.1)
	var b := Meshes.Builder.new()
	for s: float in [-1.0, 1.0]:
		b.style(col.darkened(0.25))
		b.capsule(Vector3(s * w * 0.5, 0.05, 0), Vector3(s * w * 0.5, 1.55, 0), 0.11, 8)
		b.style(Color(1, 1, 1, 1.0))
		b.sphere(Vector3(s * w * 0.5, 1.72, 0), 0.15, 8, 5)
	b.style(col.darkened(0.3))
	b.rbox(Vector3(0, 0.04, 0), Vector3(w, 0.08, 0.25), 0.02)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	var quad := QuadMesh.new()
	quad.size = Vector2(w, 1.6)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.albedo_color = Color(col.r, col.g, col.b, 0.42)
	_mesh_node(quad, pm, Vector3(0, 0.9, 0), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 132
	label.outline_size = 32
	label.pixel_size = 0.0088
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.position = Vector3(0, 1.45, 0.12)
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
	var stone: Color = theme["edge"].lerp(Color(0.25, 0.26, 0.34), 0.55)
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
	var b := Meshes.Builder.new()
	b.style(Color(col.r, col.g, col.b, 0.6))
	b.sphere(Vector3(0, 0.98, 0), 0.18, 10, 6)
	var mi := Node3D.new()
	node.add_child(mi)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, mi)
	_prop("crate_A_big", Vector3.ZERO, 5.0, 0.3, mi)
	var label := Label3D.new()
	label.font = font
	label.font_size = 64
	label.outline_size = 18
	label.pixel_size = 0.0075
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 1.55, 0)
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
		pm.albedo_color = Color(0.5, 0.5, 0.55, 0.25) if cooling else Color(col.r, col.g, col.b, 0.42 + maxf(0.0, v["pulse"]) * 2.0)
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
