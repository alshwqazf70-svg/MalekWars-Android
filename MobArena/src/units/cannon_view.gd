extends Node3D
## Player cannon on a rail: procedural model with recoil and muzzle flash.

const Meshes := preload("res://src/units/mesh_library.gd")

var _barrels: Node3D
var _wheels: Array[Node3D] = []
var _flash: MeshInstance3D
var _recoil := 0.0
var _orb: MeshInstance3D
var _time := 0.0
var _flash_t := 0.0
var _last_x := 0.0
## Muzzle smoke: a small pool of puffs, each with its own transparent material so
## it can fade on its own. No allocation while firing.
const SMOKE := 9
const SMOKE_TIME := 0.55
var _smoke: Array[MeshInstance3D] = []
var _smoke_t := PackedFloat32Array()
var _smoke_v := PackedVector3Array()
var _smoke_next := 0

const WOOD := Color(0.12, 0.2, 0.45)
const IRON := Color(0.2, 0.23, 0.32)
const BRASS := Color(0.95, 0.72, 0.28)

func setup(kind: String, team: Color) -> void:
	team = team.darkened(0.18) # deep, glossy colour under the sun
	scale = Vector3.ONE * 1.18
	var wood := _material(0.0, 0.8)
	var metal := _material(0.3, 0.2) # glossy enamel
	# Wooden carriage with painted cheeks and iron straps.
	var b := Meshes.Builder.new()
	b.style(WOOD)
	b.rbox(Vector3(0, 0.32, 0.25), Vector3(0.62, 0.16, 1.15), 0.05)
	b.rbox(Vector3(0, 0.2, 0.85), Vector3(0.34, 0.12, 0.45), 0.04)
	for s: float in [-1.0, 1.0]:
		b.style(team.darkened(0.1))
		b.rbox(Vector3(s * 0.38, 0.5, 0.12), Vector3(0.13, 0.34, 0.74), 0.05)
		b.style(BRASS)
		b.sphere(Vector3(s * 0.46, 0.62, 0.05), 0.09, 10, 6)
	_add(b.commit(), wood, self)
	var ab := Meshes.Builder.new()
	ab.style(IRON)
	ab.lathe(_tube(0.07, -0.72, 0.72), 10, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.36, 0.15)))
	_add(ab.commit(), metal, self)
	# Fat rubber tyres with gold-rimmed hubs in the army's colour.
	var wb := Meshes.Builder.new()
	var axle := Basis(Vector3.FORWARD, PI / 2)
	wb.style(Color(0.07, 0.07, 0.09))
	wb.lathe([Vector2(0.24, -0.15), Vector2(0.36, -0.17), Vector2(0.44, -0.11), Vector2(0.46, 0.0),
		Vector2(0.44, 0.11), Vector2(0.36, 0.17), Vector2(0.24, 0.15)], 30, Transform3D(axle, Vector3.ZERO))
	wb.style(BRASS)
	wb.lathe([Vector2(0, -0.16), Vector2(0.25, -0.155), Vector2(0.25, 0.155), Vector2(0, 0.16)], 24, Transform3D(axle, Vector3.ZERO))
	wb.style(team)
	wb.lathe([Vector2(0, -0.19), Vector2(0.17, -0.175), Vector2(0.17, 0.175), Vector2(0, 0.19)], 20, Transform3D(axle, Vector3.ZERO))
	# Bolts make the rolling visible.
	wb.style(Color(0.95, 0.97, 1.0))
	for i in 5:
		var a := TAU * i / 5.0
		for x: float in [-0.19, 0.19]:
			wb.sphere(Vector3(x, sin(a) * 0.11, cos(a) * 0.11), 0.035, 8, 5)
	var wheel := wb.commit()
	for s: float in [-1.0, 1.0]:
		var w := _add(wheel, metal, self)
		w.position = Vector3(s * 0.64, 0.46, 0.15)
		_wheels.append(w)
	_barrels = Node3D.new()
	_barrels.position = Vector3(0, 0.68, 0.1)
	add_child(_barrels)
	var offsets := {"basic": [0.0], "twin": [-0.22, 0.22], "scatter": [-0.3, 0.0, 0.3], "rapid": [-0.1, 0.1],
		"triple": [-0.3, 0.0, 0.3], "bertha": [0.0]}
	var angles := {"scatter": [0.32, 0.0, -0.32]}
	var list: Array = offsets.get(kind, [0.0])
	for i in list.size():
		var r := 0.17 if list.size() > 1 else (0.4 if kind == "bertha" else 0.29)
		if kind == "rapid":
			r = 0.13
		var length := 1.5 if kind == "rapid" else 1.25
		var forward := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.04, 0.42))
		var bb := Meshes.Builder.new()
		# Classic muzzle-loader profile: thick breech, tapered chase, flared mouth.
		# Glossy barrels in the army's colour, readable at a glance.
		bb.style(team)
		bb.lathe([Vector2(0, -0.02), Vector2(r * 0.8, 0.0), Vector2(r * 1.08, 0.1), Vector2(r * 0.95, length * 0.4),
			Vector2(r * 0.78, length * 0.86), Vector2(r * 1.05, length * 0.9), Vector2(r * 1.1, length),
			Vector2(r * 0.7, length), Vector2(r * 0.6, length * 0.82), Vector2(0, length * 0.82)], 32, forward)
		bb.style(team.lightened(0.45))
		bb.lathe([Vector2(r * 0.99, length * 0.34), Vector2(r * 0.93, length * 0.62)], 32, forward)
		bb.style(BRASS)
		for ring: float in [0.1, 0.32, 0.64]:
			var rr := r * (1.14 if ring < 0.5 else 0.96)
			bb.lathe([Vector2(rr * 0.9, length * ring - 0.04), Vector2(rr, length * ring), Vector2(rr * 0.9, length * ring + 0.04)],
				32, forward)
		bb.sphere(Vector3(0, 0.04, 0.5), r * 0.55, 18, 12)
		_dragon_head(bb, r * 1.22, length)
		var m := _add(bb.commit(), metal, _barrels)
		m.position.x = list[i]
		# Burning eyes, lit with their own unshaded material so the gilded head
		# still reads from behind the cannon at phone distance.
		var eyes := Meshes.Builder.new()
		eyes.style(Color(1.0, 0.62, 0.12))
		for side: float in [-1.0, 1.0]:
			eyes.sphere(Vector3(side * r * 1.22 * 0.45, 0.04 + r * 1.22 * 1.22, 0.42 - length - 0.02 + 0.1), r * 0.3, 10, 6)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(1.0, 0.72, 0.2)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.55, 0.1)
		glow.emission_energy_multiplier = 1.6
		var eye_mi := _add(eyes.commit(), glow, _barrels)
		eye_mi.position.x = list[i]
		if angles.has(kind):
			m.rotation.y = angles[kind][i]
	# A soul crystal floats over the breech.
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = team.lightened(0.55)
	var orb := SphereMesh.new()
	orb.radius = 0.17
	orb.height = 0.5
	orb.radial_segments = 6
	orb.rings = 2
	_orb = _add(orb, gm, self)
	_orb.position = Vector3(0, 1.35, 0.45)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.92, 0.45)
	_flash = _add(Meshes.shard_mesh(), fm, self)
	_flash.position = Vector3(0, 0.72, -1.05)
	_flash.visible = false
	# A glowing pad under the carriage.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.82
	ring.outer_radius = 0.98
	ring.rings = 32
	ring.ring_segments = 4
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.45, 0.85, 1.0, 0.75)
	var pad := _add(ring, rm, self)
	pad.position = Vector3(0, 0.02, 0.2)
	pad.scale = Vector3(1.0, 0.15, 1.0)
	var puff := SphereMesh.new()
	puff.radius = 0.24
	puff.height = 0.48
	puff.radial_segments = 10
	puff.rings = 6
	for k in SMOKE:
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.albedo_color = Color(0.86, 0.84, 0.8, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = puff
		mi.material_override = pm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_smoke.append(mi)
	_smoke_t.resize(SMOKE)
	_smoke_v.resize(SMOKE)

## Gilded dragon head around the muzzle: brow, horns, fangs and burning eyes.
func _dragon_head(b, r: float, length: float) -> void:
	var tip := 0.42 - length
	b.style(BRASS)
	b.sphere(Vector3(0, 0.04 + r * 0.75, tip + 0.22), r * 0.75, 10, 6)
	for side: float in [-1.0, 1.0]:
		b.style(BRASS)
		b.capsule(Vector3(side * r * 0.6, 0.04 + r * 1.2, tip + 0.28), Vector3(side * r * 1.7, 0.04 + r * 2.3, tip + 0.85), r * 0.22, 8)
		b.capsule(Vector3(side * r * 0.95, 0.04, tip + 0.25), Vector3(side * r * 1.9, 0.04 + r * 0.5, tip + 0.6), r * 0.14, 6)
		b.style(Color(0.97, 0.95, 0.85))
		b.capsule(Vector3(side * r * 0.62, 0.04 - r * 0.5, tip + 0.02), Vector3(side * r * 0.55, 0.04 - r * 1.25, tip - 0.08), r * 0.1, 6)
		b.style(Color(1.0, 0.35, 0.08))
		b.sphere(Vector3(side * r * 0.45, 0.04 + r * 1.22, tip - 0.02 + 0.1), r * 0.2, 8, 5)

static func _tube(r: float, from: float, to: float) -> Array:
	return [Vector2(0, from), Vector2(r, from), Vector2(r, to), Vector2(0, to)]

func _material(metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.metallic = metallic
	mat.roughness = roughness
	# A little self light: the cannon is seen from behind and must stand out.
	mat.emission_enabled = true
	mat.emission = Color(0.01, 0.015, 0.03)
	return mat

func _add(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func fired() -> void:
	_recoil = 0.16
	_flash_t = 0.05
	# Three puffs per volley, thrown back and up from the muzzle.
	for k in 3:
		var i := _smoke_next
		_smoke_next = (_smoke_next + 1) % SMOKE
		_smoke_t[i] = SMOKE_TIME
		var mi := _smoke[i]
		mi.position = Vector3(randf_range(-0.16, 0.16), 0.72 + randf_range(0.0, 0.1), -1.0 + randf_range(-0.1, 0.1))
		mi.scale = Vector3.ONE * 0.6
		mi.visible = true
		_smoke_v[i] = Vector3(randf_range(-0.5, 0.5), 0.5, -1.1 + randf_range(-0.4, 0.4))

func update(x: float, delta: float) -> void:
	position.x = x
	var spin := (x - _last_x) / 0.38
	_last_x = x
	for w in _wheels:
		w.rotate_x(-spin)
	_recoil = maxf(0.0, _recoil - delta)
	_barrels.position.z = 0.1 + _recoil * 3.4
	# Squash and stretch with every volley.
	var kick := _recoil * 1.6
	_barrels.scale = Vector3(1.0 + kick, 1.0 + kick, 1.0 - kick * 0.8)
	_time += delta
	_orb.position.y = 1.35 + sin(_time * 3.0) * 0.08
	_orb.rotation.y = _time * 2.5
	_flash_t -= delta
	_flash.visible = _flash_t > 0.0
	for i in SMOKE:
		if _smoke_t[i] <= 0.0:
			continue
		_smoke_t[i] -= delta
		var mi := _smoke[i]
		if _smoke_t[i] <= 0.0:
			mi.visible = false
			continue
		var k := 1.0 - _smoke_t[i] / SMOKE_TIME
		mi.position += _smoke_v[i] * delta
		mi.scale = Vector3.ONE * (0.6 + k * 1.5)
		(mi.material_override as StandardMaterial3D).albedo_color = Color(0.86, 0.84, 0.8, 0.34 * (1.0 - k))
	_flash.scale = Vector3.ONE * (3.0 + randf() * 2.0)
