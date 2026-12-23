extends Node3D
## Renders every soldier with one MultiMesh per unit type (GPU instancing).
## Transforms are written into a single preallocated buffer per type — no
## per-unit nodes, no per-frame allocations. Also draws blob shadows and the
## short "pop" death animation from a fixed pool.

const UT := preload("res://src/units/unit_types.gd")
const Meshes := preload("res://src/units/mesh_library.gd")
const Store := preload("res://src/units/unit_store.gd")

## Plain 3x4 transforms only: no per-instance colour or custom data, which the
## Compatibility renderer corrupted (green armies). Team colour is baked into
## each mesh and animation state is encoded in the transform.
const STRIDE := 12
const CORPSES := 96
## Chunkier soldiers so the crowd reads as one dense mass.
const SMALL_SCALE := 1.45
const CORPSE_TIME := 0.38

const SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float walk_speed = 11.0;
uniform float stride = 0.08;
varying vec4 v_color;
void vertex() {
	float part = UV.y;
	float ph = float(INSTANCE_ID) * 2.39996;
	float s = sin(TIME * walk_speed + ph);
	if (part > 0.5 && part < 1.5) {
		VERTEX.z += s * stride;
		VERTEX.y += max(0.0, s) * stride * 0.5;
	} else if (part > 1.5 && part < 2.5) {
		VERTEX.z -= s * stride;
		VERTEX.y += max(0.0, -s) * stride * 0.5;
	} else if (part > 2.5) {
		VERTEX.z -= s * 0.05;
	}
	VERTEX.y += abs(cos(TIME * walk_speed + ph)) * 0.035;
	v_color = COLOR;
}
void fragment() {
	vec3 base = pow(v_color.rgb, vec3(2.2));
	float glow = v_color.a < 0.99 ? v_color.a : 0.0;
	ALBEDO = base;
	EMISSION = base * (glow * 1.2 + 0.55) + vec3(0.015, 0.04, 0.06) * step(base.r, base.b);
}
"""

var team_colors := [Color(0.18, 0.62, 1.0), Color(0.95, 0.26, 0.22)]
var champion_colors := [Color(0.3, 0.85, 1.0), Color(0.7, 0.1, 0.2)]
var _time := 0.0
var _mm: Array[MultiMesh] = []
var _buf: Array[PackedFloat32Array] = []
var _cnt := PackedInt32Array()
var _shadow: MultiMesh
var _sbuf := PackedFloat32Array()
var _corpse_t := PackedFloat32Array()
var _corpse_pos := PackedVector3Array()
var _corpse_type := PackedInt32Array()
var _corpse_next := 0

func setup(blue: Color, shadows: bool = true) -> void:
	team_colors[0] = blue
	var shader := Shader.new()
	shader.code = SHADER
	_cnt.resize(UT.COUNT)
	for t in UT.COUNT:
		var team: int = UT.team_of(t)
		var cap: int = 48 if UT.is_big(t) else (Store.CAP_BLUE if team == 0 else Store.CAP_RED) + CORPSES
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = cap
		mm.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var col: Color = team_colors[team]
		if UT.is_champion(t):
			col = champion_colors[0]
		elif t == UT.WARLORD:
			col = champion_colors[1]
		elif t == UT.BRUTE:
			col = col.darkened(0.2)
		elif t == UT.SPRINTER:
			col = Color(1.0, 0.45, 0.15)
		elif t == UT.HEXER:
			col = Color(0.75, 0.2, 0.55)
		mm.mesh = Meshes.tinted(t, col)
		mat.set_shader_parameter("walk_speed", 14.0 if t in [UT.DASHER, UT.SPRINTER] else (6.0 if UT.is_big(t) else 10.0))
		mat.set_shader_parameter("stride", 0.1 if UT.is_big(t) else 0.075)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-10, -1, -45), Vector3(20, 8, 55))
		add_child(mi)
		_mm.append(mm)
		var buf := PackedFloat32Array()
		buf.resize(cap * STRIDE)
		_buf.append(buf)
	_shadow = MultiMesh.new()
	_shadow.transform_format = MultiMesh.TRANSFORM_3D
	_shadow.mesh = Meshes.disc_mesh(0.22)
	_shadow.instance_count = Store.CAPACITY
	_shadow.visible_instance_count = 0
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.05, 0.05, 0.1, 0.28)
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _shadow
	smi.material_override = smat
	smi.visible = shadows
	smi.custom_aabb = AABB(Vector3(-10, -1, -45), Vector3(20, 8, 55))
	add_child(smi)
	_sbuf.resize(Store.CAPACITY * 12)
	_corpse_t.resize(CORPSES)
	_corpse_pos.resize(CORPSES)
	_corpse_type.resize(CORPSES)

func pop(x: float, z: float, t: int) -> void:
	if UT.is_big(t):
		return
	_corpse_t[_corpse_next] = CORPSE_TIME
	_corpse_pos[_corpse_next] = Vector3(x, 0, -z)
	_corpse_type[_corpse_next] = t
	_corpse_next = (_corpse_next + 1) % CORPSES

static func _put(buf: PackedFloat32Array, o: int, basis: Basis, p: Vector3) -> void:
	buf[o] = basis.x.x
	buf[o + 1] = basis.y.x
	buf[o + 2] = basis.z.x
	buf[o + 3] = p.x
	buf[o + 4] = basis.x.y
	buf[o + 5] = basis.y.y
	buf[o + 6] = basis.z.y
	buf[o + 7] = p.y
	buf[o + 8] = basis.x.z
	buf[o + 9] = basis.y.z
	buf[o + 10] = basis.z.z
	buf[o + 11] = p.z

func update_from(store, alpha: float, delta: float) -> void:
	_cnt.fill(0)
	_time += delta
	var shadow_n := 0
	for i in Store.CAPACITY:
		if (store.flags[i] & 1) == 0:
			continue
		var t: int = store.type[i]
		var team: int = UT.team_of(t)
		var x: float = lerpf(store.px[i], store.x[i], alpha)
		var z: float = lerpf(store.pz[i], store.z[i], alpha)
		var p := Vector3(x, 0.0, -z)
		var sc: float = UT.TABLE[t][11]
		if not UT.is_big(t):
			sc *= SMALL_SCALE
		var n: int = store.count[i]
		if n > 1:
			sc *= 1.0 + minf(0.35, log(float(n)) * 0.08)
		var yaw := 0.0 if team == 0 else PI
		var dx: float = store.x[i] - store.px[i]
		var dz: float = store.z[i] - store.pz[i]
		if absf(dx) + absf(dz) > 0.005:
			yaw = atan2(-dx, dz)
		var f: int = store.flags[i]
		if f & (Store.F_FIRE | Store.F_SHIELD):
			sc *= 1.15
		var basis := Basis(Vector3.UP, yaw)
		if f & Store.F_FIGHTING:
			# Lunge: lean into the enemy and snap back.
			var hit := maxf(0.0, sin(store.phase[i] + _time * 13.0))
			basis = basis * Basis(Vector3.RIGHT, -0.45 * hit)
			p += basis.z * (-0.14 * hit)
		var hurt := maxf(0.0, store.hurt[i]) * 2.2
		basis = basis.scaled(Vector3(sc * (1.0 + hurt), sc * (1.0 - hurt * 0.6), sc * (1.0 + hurt)))
		var buf := _buf[t]
		var k: int = _cnt[t]
		if k * STRIDE >= buf.size():
			continue
		var o := k * STRIDE
		_put(buf, o, basis, p)
		_cnt[t] = k + 1
		var so := shadow_n * 12
		_put(_sbuf, so, Basis.from_scale(Vector3(sc, 1, sc)), Vector3(x, 0.02, -z))
		shadow_n += 1
	# Death pops: squash, spin and fade out.
	for c in CORPSES:
		if _corpse_t[c] <= 0.0:
			continue
		_corpse_t[c] -= delta
		var t := _corpse_type[c]
		var f := 1.0 - maxf(0.0, _corpse_t[c]) / CORPSE_TIME
		var sc: float = UT.TABLE[t][11] * (1.0 - f * 0.6)
		var basis := Basis(Vector3.RIGHT, f * 1.8).scaled(Vector3(sc * (1.0 + f * 0.5), sc * (1.0 - f * 0.5), sc))
		var k: int = _cnt[t]
		var buf := _buf[t]
		if k * STRIDE >= buf.size():
			continue
		var o := k * STRIDE
		_put(buf, o, basis, _corpse_pos[c] + Vector3(0, sin(f * PI) * 0.45, 0))
		_cnt[t] = k + 1
	for t in UT.COUNT:
		if _cnt[t] > 0:
			_mm[t].buffer = _buf[t]
		_mm[t].visible_instance_count = _cnt[t]
	if shadow_n > 0:
		_shadow.buffer = _sbuf
	_shadow.visible_instance_count = shadow_n
