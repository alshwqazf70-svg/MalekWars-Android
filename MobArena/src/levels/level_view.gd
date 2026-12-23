extends Node3D
## Builds the 3D arena for a level (ground, props, gates, obstacles, towers,
## turrets) and animates it from the simulation state. All art is procedural.

const Meshes := preload("res://src/units/mesh_library.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const GateEffects := preload("res://src/gates/gate_effects.gd")

const THEMES := {
	"oasis": {"sky": Color(0.46, 0.76, 0.95), "floor": Color(0.93, 0.86, 0.71), "floor2": Color(0.88, 0.79, 0.62), "edge": Color(0.62, 0.45, 0.3), "below": Color(0.12, 0.62, 0.72), "sun": Color(1.0, 0.96, 0.88), "amb": Color(0.6, 0.68, 0.82)},
	"dunes": {"sky": Color(0.98, 0.74, 0.48), "floor": Color(0.95, 0.79, 0.55), "floor2": Color(0.9, 0.72, 0.47), "edge": Color(0.66, 0.38, 0.22), "below": Color(0.82, 0.55, 0.3), "sun": Color(1.0, 0.9, 0.75), "amb": Color(0.68, 0.58, 0.55)},
	"canyon": {"sky": Color(0.6, 0.52, 0.72), "floor": Color(0.82, 0.66, 0.57), "floor2": Color(0.76, 0.59, 0.5), "edge": Color(0.45, 0.22, 0.2), "below": Color(0.3, 0.14, 0.18), "sun": Color(1.0, 0.86, 0.76), "amb": Color(0.55, 0.5, 0.65)},
	"night": {"sky": Color(0.08, 0.09, 0.2), "floor": Color(0.42, 0.44, 0.62), "floor2": Color(0.36, 0.38, 0.55), "edge": Color(0.2, 0.18, 0.34), "below": Color(0.05, 0.07, 0.17), "sun": Color(0.72, 0.76, 1.0), "amb": Color(0.45, 0.45, 0.7)},
}

var theme: Dictionary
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
	theme = THEMES.get(level.get("theme", "oasis"), THEMES["oasis"])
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
		_tower_nodes.append(_make_tower(t, level.get("mode", "siege") == "bonus"))
	for t in sim.turrets:
		_turret_nodes.append(_make_turret(t))
	for c in sim.crates:
		_crate_nodes.append(_make_crate(c))

func _build_environment(shadows: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = theme["sky"]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = theme["amb"]
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 30.0
	env.fog_depth_end = 70.0
	env.fog_light_color = theme["sky"]
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = theme["sun"]
	sun.light_energy = 0.95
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

func _build_ground(lane: Array, length: float) -> void:
	var b := Meshes.Builder.new()
	var z := -3.0
	var step := 1.0
	var row := 0
	while z < length + 3.0:
		var z1 := minf(z + step, length + 3.0)
		var w0 := LevelData.half_width(lane, maxf(0.0, z)) + 0.15
		var w1 := LevelData.half_width(lane, maxf(0.0, z1)) + 0.15
		b.style(theme["floor"] if row % 2 == 0 else theme["floor2"])
		var p0 := Vector3(-w0, 0, -z)
		var p1 := Vector3(w0, 0, -z)
		var p2 := Vector3(w1, 0, -z1)
		var p3 := Vector3(-w1, 0, -z1)
		b.tri(p0, p3, p2, Vector3.UP, Vector3.UP, Vector3.UP)
		b.tri(p0, p2, p1, Vector3.UP, Vector3.UP, Vector3.UP)
		# Cliff sides.
		for s: float in [-1.0, 1.0]:
			var a := Vector3(s * w0, 0, -z)
			var c := Vector3(s * w1, 0, -z1)
			var n := Vector3(s, 0.3, 0).normalized()
			b.style(theme["edge"])
			var da := a + Vector3(s * 0.5, -2.4, 0)
			var dc := c + Vector3(s * 0.5, -2.4, 0)
			if s > 0:
				b.tri(a, c, dc, n, n, n)
				b.tri(a, dc, da, n, n, n)
			else:
				b.tri(a, dc, c, n, n, n)
				b.tri(a, da, dc, n, n, n)
			# Curb stones.
			b.style(theme["edge"].lightened(0.25))
			b.rbox(Vector3((a.x + c.x) * 0.5 + s * 0.1, 0.1, (a.z + c.z) * 0.5), Vector3(0.26, 0.24, (z1 - z) * 0.86), 0.07)
		z = z1
		row += 1
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, null, false)
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 140)
	var m := StandardMaterial3D.new()
	m.albedo_color = theme["below"]
	m.roughness = 0.4
	_mesh_node(plane, m, Vector3(0, -2.3, -30), null, false)

func _house(b, base: Vector3, w: float, h: float, lit: bool) -> void:
	# Tower house with white gypsum window frames.
	var mud := Color(0.66, 0.42, 0.27).darkened(_rng.randf_range(0.0, 0.15))
	b.style(mud)
	b.rbox(base + Vector3(0, h * 0.5, 0), Vector3(w, h, w), 0.06)
	b.style(Color(0.95, 0.93, 0.86))
	b.rbox(base + Vector3(0, h + 0.05, 0), Vector3(w * 1.08, 0.12, w * 1.08), 0.03)
	var floors := int(h / 0.7)
	for f in floors:
		var y := 0.45 + f * 0.7
		for dx: float in [-0.25, 0.25]:
			b.style(Color(0.95, 0.93, 0.86))
			b.rbox(base + Vector3(dx * w, y, w * 0.5), Vector3(w * 0.24, 0.34, 0.06), 0.02)
			b.style(Color(1.0, 0.82, 0.35, 1.0) if lit and _rng.randf() > 0.35 else Color(0.18, 0.2, 0.3))
			b.rbox(base + Vector3(dx * w, y - 0.03, w * 0.53), Vector3(w * 0.14, 0.2, 0.05), 0.02)

func _build_decor(lane: Array, length: float) -> void:
	var b := Meshes.Builder.new()
	var night: bool = theme == THEMES["night"]
	var z := -1.0
	while z < length + 6.0:
		for s: float in [-1.0, 1.0]:
			var x := s * (LevelData.half_width(lane, clampf(z, 0.0, length)) + _rng.randf_range(1.4, 3.4))
			var pos := Vector3(x, -2.3, -z + _rng.randf_range(-0.8, 0.8))
			var r := _rng.randf()
			if r < 0.3:
				# Palm tree on a small island.
				b.style(theme["edge"])
				b.lathe([Vector2(0.9, 0), Vector2(0.7, 1.4), Vector2(0, 1.5)], 8, Transform3D(Basis.IDENTITY, pos))
				b.style(Color(0.45, 0.28, 0.16))
				var top := pos + Vector3(_rng.randf_range(-0.3, 0.3), 3.6, 0)
				b.capsule(pos + Vector3(0, 1.4, 0), top, 0.1, 5)
				b.style(Color(0.2, 0.55, 0.25))
				for k in 6:
					var a := TAU * k / 6.0
					b.capsule(top, top + Vector3(cos(a) * 0.9, -0.3, sin(a) * 0.9), 0.07, 4)
			elif r < 0.62:
				b.style(theme["edge"].darkened(0.1))
				b.lathe([Vector2(1.0, 0), Vector2(0.9, 1.0), Vector2(0.6, 1.6), Vector2(0, 1.7)], 7, Transform3D(Basis.IDENTITY, pos))
				_house(b, pos + Vector3(0, 1.6, 0), _rng.randf_range(0.8, 1.2), _rng.randf_range(1.4, 2.8), night)
			elif r < 0.85:
				b.style(theme["edge"].lightened(0.1))
				for k in 3:
					b.sphere(pos + Vector3(_rng.randf_range(-0.8, 0.8), 0.4, _rng.randf_range(-0.8, 0.8)), _rng.randf_range(0.35, 0.8), 6, 4, Vector3(1, _rng.randf_range(0.6, 1.3), 1))
		z += 2.6
	# Skyline behind the enemy end.
	for k in 9:
		var x := -9.0 + k * 2.25 + _rng.randf_range(-0.4, 0.4)
		_house(b, Vector3(x, -2.3, -length - 8.0 - _rng.randf() * 3.0), _rng.randf_range(1.4, 2.0), _rng.randf_range(3.0, 6.0), night)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, null, false)

func _build_player_line(lane: Array) -> void:
	var w := LevelData.half_width(lane, 0.7)
	var b := Meshes.Builder.new()
	b.style(Color(0.2, 0.65, 1.0, 1.0))
	b.rbox(Vector3(0, 0.02, -0.55), Vector3(w * 2.0, 0.04, 0.12), 0.01)
	for s: float in [-1.0, 1.0]:
		b.style(Color(0.9, 0.93, 1.0))
		b.lathe([Vector2(0.45, 0), Vector2(0.35, 1.2), Vector2(0.42, 1.3), Vector2(0.42, 1.45), Vector2(0, 1.5)], 10, Transform3D(Basis.IDENTITY, Vector3(s * (w + 0.35), 0, -0.4)))
		b.style(Color(0.2, 0.55, 1.0))
		b.lathe([Vector2(0.5, 1.45), Vector2(0.0, 2.2)], 10, Transform3D(Basis.IDENTITY, Vector3(s * (w + 0.35), 0, -0.4)))
	_mesh_node(b.commit(), _prop_material)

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
		b.capsule(Vector3(s * w * 0.5, 0.05, 0), Vector3(s * w * 0.5, 1.05, 0), 0.09, 8)
		b.style(Color(1, 1, 1, 1.0))
		b.sphere(Vector3(s * w * 0.5, 1.2, 0), 0.1, 8, 5)
	b.style(col.darkened(0.3))
	b.rbox(Vector3(0, 0.04, 0), Vector3(w, 0.08, 0.25), 0.02)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	var quad := QuadMesh.new()
	quad.size = Vector2(w, 0.9)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.albedo_color = Color(col.r, col.g, col.b, 0.42)
	_mesh_node(quad, pm, Vector3(0, 0.55, 0), node, false)
	var label := Label3D.new()
	label.font = font
	label.font_size = 96
	label.outline_size = 24
	label.pixel_size = 0.0075
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "\u200e" + GateEffects.label(g["effects"], gate_words)
	label.language = "en"
	label.text_direction = TextServer.DIRECTION_LTR
	label.position = Vector3(0, 0.66, 0.12)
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

func _tower_mesh(stage: int, chest: bool) -> ArrayMesh:
	var b := Meshes.Builder.new()
	if chest:
		b.style(Color(0.55, 0.32, 0.14))
		b.rbox(Vector3(0, 0.55, 0), Vector3(2.2, 1.1, 1.4), 0.15)
		b.style(Color(1.0, 0.78, 0.2))
		for x in [-0.8, 0.0, 0.8]:
			b.rbox(Vector3(x, 0.6, 0), Vector3(0.18, 1.22, 1.5), 0.04)
		b.style(Color(1.0, 0.85, 0.3, 0.8))
		b.sphere(Vector3(0, 1.25, 0), 0.55, 12, 6, Vector3(1.6, 0.6, 1.0))
		return b.commit()
	var mud := Color(0.45, 0.17, 0.2)
	var trim := Color(0.96, 0.9, 0.82)
	if stage >= 1:
		mud = mud.darkened(0.2)
	if stage >= 3:
		for k in 12:
			b.style(mud if k % 3 else trim.darkened(0.3))
			var r := RandomNumberGenerator.new()
			r.seed = k * 31
			b.rbox(Vector3(r.randf_range(-0.9, 0.9), 0.14 + r.randf() * 0.15, r.randf_range(-0.6, 0.6)), Vector3(0.45, 0.3, 0.4), 0.06,
				Transform3D(Basis(Vector3.UP, r.randf() * TAU), Vector3.ZERO))
		return b.commit()
	var h := 2.4 if stage == 0 else (2.0 if stage == 1 else 1.4)
	b.style(mud)
	b.rbox(Vector3(0, h * 0.5, 0), Vector3(1.7, h, 1.3), 0.14)
	b.style(trim)
	b.rbox(Vector3(0, h * 0.62, 0), Vector3(1.8, 0.1, 1.4), 0.03)
	b.rbox(Vector3(0, 0.08, 0), Vector3(1.9, 0.16, 1.5), 0.04)
	for x: float in [-0.45, 0.45]:
		b.style(trim)
		b.rbox(Vector3(x, h * 0.8, 0.66), Vector3(0.36, 0.42, 0.08), 0.03)
		b.style(Color(1.0, 0.4, 0.1, 1.0))
		b.rbox(Vector3(x, h * 0.79, 0.7), Vector3(0.22, 0.26, 0.05), 0.02)
	b.style(Color(0.1, 0.04, 0.07))
	b.rbox(Vector3(0, 0.45, 0.64), Vector3(0.6, 0.9, 0.08), 0.2)
	if stage <= 1:
		for x: float in [-0.72, -0.24, 0.24, 0.72]:
			if stage == 1 and x > 0.3:
				continue
			b.style(trim)
			b.lathe([Vector2(0.14, h), Vector2(0.1, h + 0.28), Vector2(0, h + 0.4)], 4, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0.5)))
		b.style(Color(0.2, 0.08, 0.1))
		b.capsule(Vector3(0, h, -0.2), Vector3(0, h + 1.2, -0.2), 0.04, 5)
		b.style(Color(1.0, 0.25, 0.15))
		b.rbox(Vector3(0.34, h + 1.0, -0.2), Vector3(0.62, 0.38, 0.05), 0.02)
	if stage >= 1:
		b.style(Color(0.08, 0.04, 0.05))
		for p in [Vector3(-0.5, h * 0.45, 0.66), Vector3(0.55, h * 0.3, 0.66), Vector3(0.2, h * 0.9, 0.66)]:
			b.capsule(p, p + Vector3(0.18, -0.3, 0), 0.035, 4)
			b.capsule(p + Vector3(0.18, -0.3, 0), p + Vector3(0.05, -0.52, 0), 0.028, 4)
	return b.commit()

func _make_tower(t: Dictionary, chest: bool) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(t["x"], 0, -t["z"])
	add_child(node)
	var mi := _mesh_node(_tower_mesh(0, chest), _prop_material, Vector3.ZERO, node)
	var label := Label3D.new()
	label.font = font
	label.font_size = 80
	label.outline_size = 22
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 3.55, 0)
	node.add_child(label)
	var bar_bg := _bar(node, Color(0.08, 0.05, 0.08), 1.5, Vector3(0, 3.15, 0), 0)
	var bar := _bar(node, Color(1.0, 0.3, 0.22), 1.44, Vector3(0, 3.15, 0), 1)
	return {"node": node, "mesh": mi, "label": label, "bar": bar, "bar_bg": bar_bg, "stage": 0, "shake": 0.0, "chest": chest}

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
	var b := Meshes.Builder.new()
	b.style(Color(0.3, 0.15, 0.22))
	b.lathe([Vector2(0.55, 0), Vector2(0.4, 0.4), Vector2(0.28, 1.0), Vector2(0.45, 1.15), Vector2(0, 1.2)], 10)
	b.style(Color(1.0, 0.3, 0.6, 1.0))
	b.lathe([Vector2(0, 1.25), Vector2(0.24, 1.55), Vector2(0, 1.9)], 6)
	_mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
	return node

# ------------------------------------------------------------------- crates

const CRATE_COLORS := {"soldiers": Color(0.2, 0.6, 1.0), "charge": Color(0.7, 0.4, 1.0), "heal": Color(0.25, 0.8, 0.4), "fever": Color(1.0, 0.5, 0.1)}

func _make_crate(c: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(c["x"], 0, -c["z"])
	add_child(node)
	var col: Color = CRATE_COLORS.get(c["reward"], Color.WHITE)
	var b := Meshes.Builder.new()
	b.style(Color(0.55, 0.35, 0.18))
	b.rbox(Vector3(0, 0.42, 0), Vector3(1.3, 0.84, 0.9), 0.08)
	b.style(col)
	for x: float in [-0.5, 0.5]:
		b.rbox(Vector3(x, 0.42, 0), Vector3(0.14, 0.9, 0.96), 0.03)
	b.style(Color(col.r, col.g, col.b, 0.6))
	b.sphere(Vector3(0, 0.98, 0), 0.18, 10, 6)
	var mi := _mesh_node(b.commit(), _prop_material, Vector3.ZERO, node)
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
			v["mesh"].mesh = _tower_mesh(stage, false)
		var label: Label3D = v["label"]
		label.text = str(sim.bonus_score) if v["chest"] else str(int(ceil(t["hp"])))
		label.visible = not t["destroyed"]
		v["bar"].visible = not t["destroyed"] and not v["chest"]
		v["bar_bg"].visible = v["bar"].visible
		v["bar"].scale.x = maxf(0.001, f)
		if v["shake"] > 0.0:
			v["shake"] -= delta
			v["mesh"].position = Vector3(sin(v["shake"] * 140.0) * 0.07, 0, 0)
			v["mesh"].scale = Vector3.ONE * (1.0 + maxf(0.0, v["shake"]) * 0.2)
		else:
			v["mesh"].position = Vector3.ZERO
			v["mesh"].scale = Vector3.ONE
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
