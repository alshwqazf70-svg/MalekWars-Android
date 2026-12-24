extends Node3D
## Everything the ladder siege adds to the arena: walls, the two rolling
## ladders, the golden blocks, the packed horde, the launch ring with its squad
## and the colossus health bar.

const Meshes := preload("res://src/units/mesh_library.gd")
const Ladder := preload("res://src/gameplay/ladder_sim.gd")

const BLUE_TILE := Color(0.1, 0.5, 1.0)
const GOLD_TILE := Color(1.0, 0.72, 0.05)
const RAPID_TILE := Color(1.0, 0.34, 0.04)
const DRAGON_TILE := Color(0.62, 0.2, 0.95)
const CARPET_GAP := 0.27

## Bobbing ranks: every soldier hops to its own beat on the GPU.
const CARPET_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void vertex() {
	float s = fract(float(INSTANCE_ID) * 0.618);
	VERTEX.y += abs(sin(TIME * 7.0 + s * 6.28)) * 0.07;
}
void fragment() {
	float edge = smoothstep(0.0, 0.6, abs(dot(normalize(NORMAL), VIEW)));
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * mix(0.5, 1.0, edge);
	ALBEDO = c * 0.85;
	EMISSION = c * 0.22;
	ROUGHNESS = 0.3;
}
"""

var font: Font
var _tiles: Array = []     # {node, label, mat, kind}
var _blocks: Array = []    # {node, label, hp, shake, fall}
var _carpet: MultiMesh
var _rows: PackedInt32Array = PackedInt32Array() # instances up to each row
var _row_z: PackedFloat32Array = PackedFloat32Array()
var _foam: MultiMesh
var _foam_t := 0.0
var _foam_at := Vector3.ZERO
var _squad: MultiMesh
var _ring: Node3D
var _boss_tag: Node3D
var _boss_label: Label3D
var _boss_bar: MeshInstance3D
var _materials := {}
var _clock := 0.0

func build(sim, p_font: Font) -> void:
	font = p_font
	_build_walls(sim.length)
	_build_tiles(sim)
	for b in sim.blocks:
		_blocks.append(_make_block(b))
	_build_carpet(sim)
	_build_squad()
	_build_boss_tag()

func _mat(col: Color, rough := 0.45, glow := 0.16) -> StandardMaterial3D:
	var key := [col, rough, glow]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.emission_enabled = true
		m.emission = col * glow
		_materials[key] = m
	return _materials[key]

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = null, casts := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if not casts:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(mi)
	return mi

func _box(size: Vector3, bevel: float) -> ArrayMesh:
	var b := Meshes.Builder.new()
	b.style(Color.WHITE)
	b.rbox(Vector3.ZERO, size, bevel)
	return b.commit()

func _text(text: String, size: int, parent: Node, pos: Vector3, outline := Color(0.05, 0.1, 0.25)) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.text = text
	l.font_size = size
	l.outline_size = size / 4
	l.outline_modulate = outline
	l.pixel_size = 0.006
	l.position = pos
	l.render_priority = 3
	l.outline_render_priority = 2
	parent.add_child(l)
	return l

func _build_walls(length: float) -> void:
	var concrete := _mat(Color(0.22, 0.2, 0.22), 0.9, 0.04)
	var cap := _mat(Color(0.62, 0.55, 0.48), 0.8, 0.05)
	var run := length - Ladder.WALL_Z + 1.0
	var mid := Ladder.WALL_Z + run * 0.5
	for side: float in [-1.0, 1.0]:
		_mesh(_box(Vector3(0.3, 0.62, run), 0.05), concrete, Vector3(side * (Ladder.ROAD_X + 0.27), 0.3, -mid))
		_mesh(_box(Vector3(0.38, 0.1, run), 0.03), cap, Vector3(side * (Ladder.ROAD_X + 0.27), 0.64, -mid))
		# Raised beds that carry the rolling ladders.
		_mesh(_box(Vector3(1.85, 0.12, length + 0.5), 0.03), concrete,
			Vector3(side * Ladder.TILE_X, 0.02, -(length + 0.5) * 0.5 + 0.2), null, false)

func _tile_color(t: Dictionary) -> Color:
	match str(t["kind"]):
		"rapid": return RAPID_TILE
		"dragon": return DRAGON_TILE
	return BLUE_TILE if int(t["lane"]) < 0 else GOLD_TILE

func _build_tiles(sim) -> void:
	var small := _box(Vector3(1.6, 0.34, 0.52), 0.1)
	var big := _box(Vector3(1.6, 0.52, 0.82), 0.12)
	for t in sim.tiles:
		var rich: bool = int(t["lane"]) > 0
		var node := Node3D.new()
		add_child(node)
		var top := 0.52 if rich else 0.34
		var col := _tile_color(t)
		_mesh(big if rich else small, _mat(col, 0.3, 0.22), Vector3(0, 0.08 + top * 0.5, 0), node)
		# The mark keeps "+" in front inside the right-to-left interface.
		var text := "\u200e+%d" % int(t["value"])
		if t["kind"] == "rapid":
			text += " ⚡"
		elif t["kind"] == "dragon":
			text += " ★"
		var label := _text(text, 92 if rich else 76, node, Vector3(0, 0.1 + top, 0.02),
			col.darkened(0.65))
		label.rotation.x = -PI / 2
		_tiles.append(node)

func _make_block(b: Dictionary) -> Dictionary:
	var node := Node3D.new()
	node.position = Vector3(b["x"], 0, -float(b["z"]))
	add_child(node)
	var w: float = float(b["half_w"]) * 2.0
	var high := 1.55 if b["gate"] else 0.8
	var gold := _mat(Color(0.98, 0.7, 0.14), 0.28, 0.2)
	_mesh(_box(Vector3(w, high, 0.8), 0.16), gold, Vector3(0, high * 0.5, 0), node)
	_mesh(_box(Vector3(w * 0.9, 0.08, 0.6), 0.03), _mat(Color(1.0, 0.84, 0.36), 0.25, 0.25),
		Vector3(0, high + 0.02, 0), node)
	# The big iron bolt that pins it to the road.
	var iron := _mat(Color(0.25, 0.27, 0.34), 0.25, 0.08)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.15
	cyl.bottom_radius = 0.17
	cyl.height = 0.34
	var head := CylinderMesh.new()
	head.top_radius = 0.27
	head.bottom_radius = 0.27
	head.height = 0.12
	head.radial_segments = 8
	_mesh(cyl, iron, Vector3(-w * 0.28, high + 0.18, 0), node)
	_mesh(head, iron, Vector3(-w * 0.28, high + 0.4, 0), node)

	var label := _text(str(int(b["hp"])), 210 if b["gate"] else 160, node, Vector3(0.12, high * 0.55, 0.46), Color(0.35, 0.18, 0.02))
	return {"node": node, "label": label, "hp": float(b["hp"]), "shake": 0.0, "fall": 0.0}

## A low-poly red soldier: a few dozen triangles, so thousands stay cheap.
func _carpet_mesh() -> ArrayMesh:
	var b := Meshes.Builder.new()
	var red := Color(0.9, 0.08, 0.07)
	b.style(red.darkened(0.25))
	b.lathe([Vector2(0.0, 0.0), Vector2(0.1, 0.02), Vector2(0.14, 0.2), Vector2(0.1, 0.34), Vector2(0.0, 0.36)], 6)
	b.style(red)
	b.sphere(Vector3(0, 0.46, 0), 0.135, 7, 4)
	return b.commit()

func _build_carpet(sim) -> void:
	var spots: Array[Transform3D] = []
	var z: float = sim.far_z() + 4.0
	var row := 0
	var half := Ladder.ROAD_X - 0.12
	while z > 1.0:
		var x := -half + (CARPET_GAP * 0.5 if row % 2 == 1 else 0.0)
		while x <= half:
			var s := fposmod(x * 12.9898 + z * 78.233, 1.0)
			var basis := Basis(Vector3.UP, s * 0.8 - 0.4).scaled(Vector3.ONE * (0.92 + 0.2 * fposmod(s * 7.7, 1.0)))
			spots.append(Transform3D(basis, Vector3(x + (s - 0.5) * 0.08, 0.0, -z)))
			x += CARPET_GAP
		_rows.append(spots.size())
		_row_z.append(z)
		z -= CARPET_GAP * 0.94
		row += 1
	_carpet = MultiMesh.new()
	_carpet.transform_format = MultiMesh.TRANSFORM_3D
	_carpet.mesh = _carpet_mesh()
	_carpet.instance_count = spots.size()
	for i in spots.size():
		_carpet.set_instance_transform(i, spots[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _carpet
	var shader := Shader.new()
	shader.code = CARPET_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# White burst foam along the line where the two tides meet.
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	ball.radial_segments = 8
	ball.rings = 4
	_foam = MultiMesh.new()
	_foam.transform_format = MultiMesh.TRANSFORM_3D
	_foam.mesh = ball
	_foam.instance_count = 44
	_foam.visible_instance_count = 0
	var fm := MultiMeshInstance3D.new()
	fm.multimesh = _foam
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.93, 0.97, 1.0)
	fm.material_override = white
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)

func _build_squad() -> void:
	_ring = Node3D.new()
	add_child(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 1.76
	torus.rings = 36
	torus.ring_segments = 4
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.9, 0.98, 1.0)
	_mesh(torus, glow, Vector3(0, 0.06, 0), _ring, false).scale = Vector3(1.0, 0.2, 1.0)
	var b := Meshes.Builder.new()
	var blue := Color(0.08, 0.55, 1.0)
	b.style(blue.darkened(0.15))
	b.lathe([Vector2(0.0, 0.0), Vector2(0.09, 0.02), Vector2(0.13, 0.2), Vector2(0.09, 0.34), Vector2(0.0, 0.36)], 10)
	b.style(blue)
	b.sphere(Vector3(0, 0.47, 0), 0.14, 10, 7)
	b.sphere(Vector3(-0.16, 0.2, 0), 0.06, 6, 4)
	b.sphere(Vector3(0.16, 0.2, 0), 0.06, 6, 4)
	_squad = MultiMesh.new()
	_squad.transform_format = MultiMesh.TRANSFORM_3D
	_squad.mesh = b.commit()
	_squad.instance_count = Ladder.SQUAD_MAX
	var k := 0
	# Ranks fill in behind and beside the cannon, never over the barrel.
	for spot in _squad_spots():
		if k >= Ladder.SQUAD_MAX:
			break
		_squad.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * 1.3), spot))
		k += 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _squad
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = Color(0.01, 0.07, 0.16)
	mi.material_override = mat
	_ring.add_child(mi)

func _squad_spots() -> Array:
	var spots := []
	for row in 11:
		var z := -0.6 + row * 0.27
		for k in 13:
			var x := (k - 6) * 0.27
			if Vector2(x, z - 0.2).length() < 1.66 and (absf(x) > 0.72 or z > 1.0):
				spots.append(Vector3(x, 0.02, z))
	spots.sort_custom(func(a, b): return Vector2(a.x, a.z - 0.5).length() < Vector2(b.x, b.z - 0.5).length())
	return spots

func _build_boss_tag() -> void:
	_boss_tag = Node3D.new()
	add_child(_boss_tag)
	var back := StandardMaterial3D.new()
	back.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back.albedo_color = Color(0.08, 0.02, 0.02)
	back.no_depth_test = true
	back.render_priority = 4
	var fill: StandardMaterial3D = back.duplicate()
	fill.albedo_color = Color(0.95, 0.08, 0.06)
	fill.render_priority = 5
	var q := QuadMesh.new()
	q.size = Vector2(2.3, 0.3)
	_mesh(q, back, Vector3.ZERO, _boss_tag, false)
	var f := QuadMesh.new()
	f.size = Vector2(2.2, 0.22)
	_boss_bar = _mesh(f, fill, Vector3(0, 0, 0.02), _boss_tag, false)
	_boss_label = _text("", 130, _boss_tag, Vector3(0, 0.36, 0), Color(0.3, 0.02, 0.02))
	_boss_label.no_depth_test = true
	_boss_label.render_priority = 7
	_boss_label.outline_render_priority = 6
	_boss_tag.rotation.x = deg_to_rad(-45.0)

## Where the two tides just met (drives the foam).
func clash(x: float, z: float) -> void:
	_foam_t = 0.22
	_foam_at = Vector3(x, 0.3, -z)

func hit_block(i: int) -> void:
	_blocks[i]["shake"] = 0.14

func drop_block(i: int) -> void:
	_blocks[i]["fall"] = 0.001

func sync(sim, delta: float) -> void:
	_clock += delta
	for i in _tiles.size():
		var t: Dictionary = sim.tiles[i]
		var z: float = t["z"]
		var node: Node3D = _tiles[i]
		node.visible = z > -0.6 and z < sim.length
		node.position = Vector3(float(t["lane"]) * Ladder.TILE_X, 0.0, -z)
	for i in _blocks.size():
		var v: Dictionary = _blocks[i]
		var b: Dictionary = sim.blocks[i]
		var node: Node3D = v["node"]
		v["label"].text = str(int(ceil(b["hp"])))
		if v["fall"] > 0.0:
			# Topples backwards, sinks and is gone.
			v["fall"] += delta
			node.rotation.x = -minf(1.4, v["fall"] * 4.0)
			node.position.y = -maxf(0.0, v["fall"] - 0.3) * 2.5
			node.visible = v["fall"] < 0.85
			continue
		v["shake"] = maxf(0.0, v["shake"] - delta)
		# The stream visibly shoves the block back as it wears down.
		var pushed: float = (1.0 - float(b["hp"]) / float(b["max_hp"])) * 0.35
		node.position.z = -float(b["z"]) - pushed - v["shake"] * 0.5
		node.position.x = float(b["x"]) + sin(v["shake"] * 150.0) * 0.04
		node.rotation.y = sin(v["shake"] * 90.0) * 0.03
	var front: float = sim.horde_front()
	var rows := 0
	if sim.horde_hp > 1.0:
		# _row_z runs far to near: show every row still behind the front.
		var high := _row_z.size()
		while rows < high:
			var mid := (rows + high) / 2
			if _row_z[mid] >= front:
				rows = mid + 1
			else:
				high = mid
	_carpet.visible_instance_count = _rows[rows - 1] if rows > 0 else 0
	_foam_t = maxf(0.0, _foam_t - delta)
	var n := 0
	if _foam_t > 0.0:
		n = _foam.instance_count
		for i in n:
			var s := fposmod(i * 0.618 + floorf(_clock * 14.0) * 0.137, 1.0)
			var wide := 1.0 if i % 3 == 0 else 2.1
			var at := Vector3(clampf(lerpf(-wide, wide, fposmod(i * 0.381, 1.0)), -2.1, 2.1),
				0.2 + s * 0.45, _foam_at.z + (s - 0.5) * 0.5)
			_foam.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (0.5 + s)), at))
	_foam.visible_instance_count = n
	_ring.position = Vector3(sim.cannon_x, 0.0, -sim.CANNON_Z + 0.15)
	_squad.visible_instance_count = sim.squad
	_boss_tag.visible = sim.boss_hp > 0.0
	_boss_tag.position = Vector3(0, 4.3, -minf(sim.boss_z, sim.length - 3.0))
	var f := clampf(sim.boss_hp / sim.boss_max, 0.001, 1.0)
	_boss_bar.scale.x = f
	_boss_bar.position.x = -1.1 * (1.0 - f)
	_boss_label.text = str(int(ceil(sim.boss_hp)))
