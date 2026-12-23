extends Node3D
## The great dragon: a procedural model with beating wings and a swaying neck
## and tail. It faces -Z (towards the enemy).

const Meshes := preload("res://src/units/mesh_library.gd")

var SCALES := Color(0.3, 0.12, 0.6)
var BACK := Color(0.15, 0.05, 0.36)
var BELLY := Color(1.0, 0.76, 0.3)
var HORN := Color(1.0, 0.92, 0.7)
var MEMBRANE := Color(0.8, 0.12, 0.42)
var EDGE := Color(1.0, 0.55, 0.16)

var _wings: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _tail: Array[Node3D] = []
var _neck: Array[Node3D] = []
var _head: Node3D
var _mat: StandardMaterial3D
var _time := 0.0

func _init(foe: bool = false) -> void:
	if foe: # the enemy wyrm: black scales, blood and embers
		SCALES = Color(0.55, 0.06, 0.07)
		BACK = Color(0.16, 0.03, 0.05)
		BELLY = Color(1.0, 0.45, 0.08)
		HORN = Color(0.95, 0.85, 0.7)
		MEMBRANE = Color(0.35, 0.03, 0.08)
		EDGE = Color(1.0, 0.3, 0.04)
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.3
	_mat.metallic = 0.2
	_mat.rim_enabled = true
	_mat.rim = 0.25
	_mat.emission_enabled = true
	_mat.emission = Color(0.02, 0.01, 0.05)
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build_body()
	_build_neck()
	_build_tail()
	for side: float in [-1.0, 1.0]:
		_build_wing(side)

## Mouth position in world space, where the fire comes out.
func mouth() -> Vector3:
	return _head.global_transform * Vector3(0, -0.1, -0.85)

func _part(b, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = _mat
	(parent if parent else self).add_child(mi)
	return mi

func _build_body() -> void:
	var b := Meshes.Builder.new()
	b.style(SCALES)
	b.capsule(Vector3(0, 0, 0.55), Vector3(0, 0.08, -0.45), 0.52, 14)
	b.style(BELLY)
	b.capsule(Vector3(0, -0.2, 0.45), Vector3(0, -0.14, -0.45), 0.4, 12)
	for i in 4:
		var z := -0.42 + i * 0.3
		b.style(BELLY)
		b.sphere(Vector3(0, 0.47, z), 0.17 - i * 0.012, 8, 5)
		b.style(HORN)
		b.capsule(Vector3(0, 0.55, z), Vector3(0, 0.82 - i * 0.04, z + 0.16), 0.055, 6)
		b.style(BACK)
		for side: float in [-1.0, 1.0]:
			b.sphere(Vector3(side * 0.34, 0.34, z), 0.15, 8, 5)
	for side: float in [-1.0, 1.0]:
		b.style(BACK)
		b.capsule(Vector3(side * 0.42, -0.2, 0.35), Vector3(side * 0.55, -0.65, 0.55), 0.17, 8)
		b.capsule(Vector3(side * 0.4, -0.25, -0.35), Vector3(side * 0.5, -0.6, -0.55), 0.13, 8)
		b.style(HORN)
		b.sphere(Vector3(side * 0.55, -0.74, 0.47), 0.1, 8, 5)
	_part(b)

func _build_neck() -> void:
	var parent: Node3D = self
	var at := Vector3(0, 0.22, -0.72)
	for i in 3:
		var seg := Node3D.new()
		seg.position = at
		parent.add_child(seg)
		var b := Meshes.Builder.new()
		b.style(SCALES)
		b.capsule(Vector3(0, 0, 0.12), Vector3(0, 0.16, -0.22), 0.3 - i * 0.035, 10)
		b.style(BELLY)
		b.capsule(Vector3(0, -0.11, 0.1), Vector3(0, 0.05, -0.2), 0.21 - i * 0.025, 8)
		b.style(HORN)
		b.sphere(Vector3(0, 0.33 - i * 0.03, -0.05), 0.07, 8, 5)
		_part(b, seg)
		_neck.append(seg)
		parent = seg
		at = Vector3(0, 0.16, -0.3)
	_head = Node3D.new()
	_head.position = at
	parent.add_child(_head)
	var h := Meshes.Builder.new()
	h.style(SCALES)
	h.sphere(Vector3(0, 0.04, -0.12), 0.34, 14, 9)
	h.capsule(Vector3(0, -0.02, -0.25), Vector3(0, -0.08, -0.68), 0.19, 10)
	h.style(BELLY)
	h.capsule(Vector3(0, -0.22, -0.2), Vector3(0, -0.27, -0.55), 0.11, 8)
	for side: float in [-1.0, 1.0]:
		h.style(HORN)
		h.capsule(Vector3(side * 0.18, 0.25, 0.0), Vector3(side * 0.34, 0.55, 0.42), 0.075, 8)
		h.capsule(Vector3(side * 0.26, 0.05, 0.02), Vector3(side * 0.5, 0.14, 0.3), 0.05, 6)
		h.style(BACK)
		h.sphere(Vector3(side * 0.09, 0.04, -0.82), 0.06, 8, 5)
	_part(h, _head)
	var eyes := Meshes.Builder.new()
	eyes.style(Color(1.0, 0.95, 0.35))
	for side: float in [-1.0, 1.0]:
		eyes.sphere(Vector3(side * 0.23, 0.15, -0.32), 0.085, 8, 6)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	_part(eyes, _head).material_override = glow

func _build_tail() -> void:
	var parent: Node3D = self
	var at := Vector3(0, 0.0, 0.98)
	for i in 6:
		var seg := Node3D.new()
		seg.position = at
		parent.add_child(seg)
		var b := Meshes.Builder.new()
		b.style(SCALES)
		b.capsule(Vector3(0, 0, -0.1), Vector3(0, -0.02, 0.28), 0.29 - i * 0.04, 8)
		b.style(HORN)
		b.sphere(Vector3(0, 0.29 - i * 0.04, 0.1), 0.065 - i * 0.006, 6, 4)
		if i == 5:
			b.style(MEMBRANE)
			b.sphere(Vector3(0, 0, 0.45), 0.17, 6, 3)
		_part(b, seg)
		_tail.append(seg)
		parent = seg
		at = Vector3(0, -0.02, 0.36)

func _build_wing(side: float) -> void:
	var shoulder := Node3D.new()
	shoulder.position = Vector3(side * 0.4, 0.3, -0.15)
	add_child(shoulder)
	var elbow_at := Vector3(side * 1.25, 0.12, -0.35)
	_wing_half(shoulder, [Vector3.ZERO, elbow_at, Vector3(side * 1.15, -0.02, 0.62), Vector3(side * 0.15, -0.08, 0.75)],
		elbow_at)
	var elbow := Node3D.new()
	elbow.position = elbow_at
	shoulder.add_child(elbow)
	var tip := Vector3(side * 1.55, 0.0, 0.1)
	_wing_half(elbow, [Vector3.ZERO, tip, Vector3(side * 0.9, -0.05, 0.6), Vector3(side * 0.75, -0.04, 0.72),
		Vector3(side * 0.3, -0.05, 0.78), Vector3(-side * 0.1, -0.14, 0.97)], tip)
	_wings.append(shoulder)
	_tips.append(elbow)

## Membrane fan from the joint plus the bone along its leading edge.
func _wing_half(parent: Node3D, outline: Array, bone_end: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(MEMBRANE)
	for i in range(1, outline.size() - 1):
		for v: Vector3 in [outline[0], outline[i], outline[i + 1]]:
			# Dark at the joint, glowing amber towards the edge.
			st.set_color(BACK if v == outline[0] else (EDGE if i % 2 == 0 else MEMBRANE))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat
	parent.add_child(mi)
	var b := Meshes.Builder.new()
	b.style(BELLY)
	b.capsule(Vector3.ZERO, bone_end, 0.085, 8)
	b.style(BACK)
	for i in range(2, outline.size() - 1):
		b.capsule(Vector3.ZERO, outline[i], 0.035, 6)
	b.style(HORN)
	b.sphere(bone_end, 0.09, 8, 5)
	_part(b, parent)

func _process(delta: float) -> void:
	_time += delta
	var beat := sin(_time * 7.0)
	for i in _wings.size():
		var side := -1.0 if i == 0 else 1.0
		_wings[i].rotation.z = side * (beat * 0.5 + 0.12)
		_tips[i].rotation.z = side * sin(_time * 7.0 - 1.0) * 0.45
	for i in _tail.size():
		_tail[i].rotation.y = sin(_time * 4.0 - i * 0.8) * 0.16
		_tail[i].rotation.x = sin(_time * 7.0 - i * 0.5) * 0.05
	for i in _neck.size():
		_neck[i].rotation.y = sin(_time * 2.2 - i * 0.6) * 0.07
	_head.rotation.x = -0.55 + sin(_time * 3.1) * 0.05
