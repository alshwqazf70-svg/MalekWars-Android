extends Node3D
## Player cannon on a rail: procedural model with recoil and muzzle flash.

const Meshes := preload("res://src/units/mesh_library.gd")

var _barrels: Node3D
var _wheels: Array[Node3D] = []
var _flash: MeshInstance3D
var _recoil := 0.0
var _flash_t := 0.0
var _last_x := 0.0

func setup(kind: String, team: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.55
	var b := Meshes.Builder.new()
	b.style(team.darkened(0.15))
	b.rbox(Vector3(0, 0.34, 0.1), Vector3(1.2, 0.28, 0.9), 0.12)
	b.style(Color(0.95, 0.93, 0.85))
	b.rbox(Vector3(0, 0.5, 0.1), Vector3(0.8, 0.14, 0.7), 0.06)
	b.style(Color(1.0, 0.75, 0.2))
	b.sphere(Vector3(0, 0.58, 0.34), 0.24, 12, 8)
	_add(b.commit(), mat, self)
	var wb := Meshes.Builder.new()
	wb.style(Color(0.16, 0.17, 0.24))
	wb.lathe([Vector2(0, -0.11), Vector2(0.3, -0.11), Vector2(0.34, 0.0), Vector2(0.3, 0.11), Vector2(0, 0.11)], 14,
		Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3.ZERO))
	wb.style(Color(1.0, 0.75, 0.2))
	wb.rbox(Vector3.ZERO, Vector3(0.26, 0.42, 0.09), 0.02)
	var wheel := wb.commit()
	for s: float in [-1.0, 1.0]:
		var w := _add(wheel, mat, self)
		w.position = Vector3(s * 0.7, 0.34, 0.15)
		_wheels.append(w)
	_barrels = Node3D.new()
	_barrels.position = Vector3(0, 0.68, 0.1)
	add_child(_barrels)
	var offsets := {"basic": [0.0], "twin": [-0.25, 0.25], "scatter": [-0.32, 0.0, 0.32], "rapid": [0.0]}
	var angles := {"scatter": [0.32, 0.0, -0.32]}
	var list: Array = offsets.get(kind, [0.0])
	for i in list.size():
		var bb := Meshes.Builder.new()
		var r := 0.2 if list.size() > 1 else 0.3
		var length := 1.15 if kind == "rapid" else 0.95
		bb.style(team)
		bb.capsule(Vector3(0, 0, 0.2), Vector3(0, 0.04, -length * 0.6), r, 12)
		bb.style(Color(0.2, 0.22, 0.32))
		bb.lathe([Vector2(r * 1.08, 0), Vector2(r * 1.22, length * 0.45), Vector2(r * 0.8, length * 0.45), Vector2(r * 0.6, length * 0.2)], 14,
			Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.04, -length * 0.55)))
		bb.style(Color(1.0, 0.75, 0.2))
		bb.lathe([Vector2(r * 1.14, 0), Vector2(r * 1.14, 0.12)], 14,
			Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.02, -length * 0.3)))
		var m := _add(bb.commit(), mat, _barrels)
		m.position.x = list[i]
		if angles.has(kind):
			m.rotation.y = angles[kind][i]
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.92, 0.45)
	_flash = _add(Meshes.shard_mesh(), fm, self)
	_flash.position = Vector3(0, 0.72, -0.95)
	_flash.visible = false

func _add(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func fired() -> void:
	_recoil = 0.1
	_flash_t = 0.05

func update(x: float, delta: float) -> void:
	position.x = x
	var spin := (x - _last_x) / 0.34
	_last_x = x
	for w in _wheels:
		w.rotate_x(-spin)
	_recoil = maxf(0.0, _recoil - delta)
	_barrels.position.z = 0.1 + _recoil * 1.8
	_flash_t -= delta
	_flash.visible = _flash_t > 0.0
	_flash.scale = Vector3.ONE * (2.0 + randf())
