extends Node3D
## Renders every soldier with one MultiMesh per unit type (GPU instancing).
## Transforms are written into a single preallocated buffer per type — no
## per-unit nodes, no per-frame allocations. Also draws blob shadows and the
## short "pop" death animation from a fixed pool.

const UT := preload("res://src/units/unit_types.gd")
const Meshes := preload("res://src/units/mesh_library.gd")
const Store := preload("res://src/units/unit_store.gd")

## 12 transform + 4 colour (always white) + 4 custom floats. The colour block is
## required: without it the Compatibility renderer corrupts vertex COLOR.
const STRIDE := 20
const CORPSES := 96
const CORPSE_TIME := 0.38

const SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, vertex_lighting;
uniform vec3 team_color : source_color = vec3(0.2, 0.6, 1.0);
uniform float walk_speed = 11.0;
uniform float stride = 0.08;
varying vec3 v_albedo;
varying float v_glow;
void vertex() {
	float part = UV.y;
	float ph = INSTANCE_CUSTOM.r;
	float fight = INSTANCE_CUSTOM.g;
	float hurt = INSTANCE_CUSTOM.b;
	float buff = INSTANCE_CUSTOM.a;
	float s = sin(TIME * walk_speed + ph);
	float moving = 1.0 - fight;
	if (part > 0.5 && part < 1.5) {
		VERTEX.z += s * stride * moving;
		VERTEX.y += max(0.0, s) * stride * 0.5 * moving;
	} else if (part > 1.5 && part < 2.5) {
		VERTEX.z -= s * stride * moving;
		VERTEX.y += max(0.0, -s) * stride * 0.5 * moving;
	} else if (part > 2.5) {
		float hit = fight * max(0.0, sin(TIME * 13.0 + ph));
		VERTEX.z -= hit * 0.2 - s * 0.04 * moving;
		VERTEX.y += hit * 0.07;
	}
	VERTEX.y += abs(cos(TIME * walk_speed + ph)) * 0.035 * moving;
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	v_albedo = mix(base, base * team_color, UV.x);
	v_glow = COLOR.a < 0.99 ? COLOR.a : 0.0;
	v_albedo = mix(v_albedo, vec3(1.0), clamp(hurt * 4.0, 0.0, 0.8));
	if (buff > 1.5) { v_albedo = mix(v_albedo, vec3(1.0, 0.35, 0.02), 0.45); v_glow = max(v_glow, 0.35); }
	else if (buff > 0.5) { v_albedo = mix(v_albedo, vec3(1.0, 0.85, 0.3), 0.3); }
}
void fragment() {
	ALBEDO = v_albedo;
	EMISSION = v_albedo * (v_glow * 1.2 + 0.12);
}
"""

var team_colors := [Color(0.18, 0.62, 1.0), Color(0.95, 0.26, 0.22)]
var champion_colors := [Color(0.3, 0.85, 1.0), Color(0.7, 0.1, 0.2)]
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
		var cap: int = 4 if UT.is_big(t) else (Store.CAP_BLUE if team == 0 else Store.CAP_RED) + CORPSES
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = Meshes.unit_mesh(t)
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
		mat.set_shader_parameter("team_color", col)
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
		for k in cap:
			for c in 4:
				buf[k * STRIDE + 12 + c] = 1.0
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
		var n: int = store.count[i]
		if n > 1:
			sc *= 1.0 + minf(0.35, log(float(n)) * 0.08)
		var yaw := 0.0 if team == 0 else PI
		var dx: float = store.x[i] - store.px[i]
		var dz: float = store.z[i] - store.pz[i]
		if absf(dx) + absf(dz) > 0.005:
			yaw = atan2(-dx, dz)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
		var buf := _buf[t]
		var k: int = _cnt[t]
		if k * STRIDE >= buf.size():
			continue
		var o := k * STRIDE
		_put(buf, o, basis, p)
		buf[o + 16] = store.phase[i]
		buf[o + 17] = 1.0 if store.flags[i] & Store.F_FIGHTING else 0.0
		buf[o + 18] = maxf(0.0, store.hurt[i])
		buf[o + 19] = 2.0 if store.flags[i] & Store.F_FIRE else (1.0 if store.flags[i] & Store.F_SHIELD else 0.0)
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
		buf[o + 16] = 0.0
		buf[o + 17] = 1.0
		buf[o + 18] = 0.3 * (1.0 - f)
		buf[o + 19] = 0.0
		_cnt[t] = k + 1
	for t in UT.COUNT:
		if _cnt[t] > 0:
			_mm[t].buffer = _buf[t]
		_mm[t].visible_instance_count = _cnt[t]
	if shadow_n > 0:
		_shadow.buffer = _sbuf
	_shadow.visible_instance_count = shadow_n
