extends Node3D
## Renders every soldier with two MultiMeshes per unit type (running and
## attacking), animated on the GPU from vertex-animation textures.
## Transforms are written into per-type buffers that grow only to the number
## of visible instances actually needed — no per-unit nodes or per-frame
## allocations. Also draws blob shadows and pooled "pop" death animations.

const UT := preload("res://src/units/unit_types.gd")
const Meshes := preload("res://src/units/mesh_library.gd")
const Models := preload("res://src/units/model_library.gd")
const Chibi := preload("res://src/units/chibi_mesh.gd")
const Store := preload("res://src/units/unit_store.gd")

## Plain 3x4 transforms only: no per-instance colour or custom data, which the
## Compatibility renderer corrupted (green armies). Team colour is baked into
## each mesh and animation state is encoded in the transform.
const STRIDE := 12
const CORPSES := 96
## Soldiers stay small enough to be told apart inside the crowd.
const SMALL_SCALE := 2.0
const CHAMP_SCALE := 0.84
## Depth of the cannon muzzle, and how far a fresh soldier flies from it.
const MUZZLE_Z := 1.0
const FLIGHT := 2.4
const CORPSE_TIME := FALL_TIME
## Level of detail for the small soldiers. In a big battle each one covers a
## few dozen pixels, where the coarser spheres look the same and cost a third.
## Two limits, so the models do not flicker when the army hovers around one.
const LOD_DETAIL := 0.62
## Animation clips per unit type: run, attack, victory. (Death is geometric:
## a corpse falls over its own feet, which needs no extra clip.)
const RUN := 0
const ATTACK := 1
const VICTORY := 2
const STATES := 3
## The corpse falls backwards about its heels and settles.
const FALL_TIME := 0.62
const LOD_ON := 260
const LOD_OFF := 200

const SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pos_tex : filter_nearest, repeat_disable;
uniform sampler2D nrm_tex : filter_nearest, repeat_disable;
uniform int rows = 1;
uniform int first_frame = 0;
uniform int frames = 1;
uniform float seconds = 1.0;
uniform vec3 team = vec3(1.0);
uniform float glow = 0.0;
uniform float min_tint = 0.0;
// Battle clock: only the simulation advances it, so a paused game holds every
// soldier mid-stride (and a cinematic slow motion is a scale on this clock).
uniform float clock = 0.0;
// 1 for common troops, 0 for heroes and heavies: keeps the rank and file matte.
uniform float matte = 0.0;
varying vec4 v_color;
varying float v_shade;
void vertex() {
	int vid = int(UV2.x + 0.5);
	float t = fract(clock / seconds + float(INSTANCE_ID) * 0.618) * float(frames);
	int a = int(t) % frames;
	int b = (a + 1) % frames;
	float w = fract(t);
	ivec2 cell = ivec2(vid % 1024, vid / 1024);
	ivec2 fa = cell + ivec2(0, (first_frame + a) * rows);
	ivec2 fb = cell + ivec2(0, (first_frame + b) * rows);
	VERTEX = mix(texelFetch(pos_tex, fa, 0).xyz, texelFetch(pos_tex, fb, 0).xyz, w);
	NORMAL = normalize(mix(texelFetch(nrm_tex, fa, 0).xyz, texelFetch(nrm_tex, fb, 0).xyz, w));
	v_color = COLOR;
	v_shade = 0.92 + 0.16 * fract(float(INSTANCE_ID) * 0.7548);
	v_color.rgb *= 0.82 + 0.18 * smoothstep(0.0, 0.55, VERTEX.y);
}
void fragment() {
	float lum = dot(v_color.rgb, vec3(0.3, 0.59, 0.11));
	vec3 c = mix(v_color.rgb, team * (0.6 + lum * 1.0), max(v_color.a, min_tint));
	vec3 base = pow(c, vec3(2.2));
	// Darkened silhouette edges separate neighbours inside a packed crowd.
	float edge = smoothstep(0.0, 0.5, abs(dot(normalize(NORMAL), VIEW)));
	base *= mix(0.74, 1.0, edge) * v_shade;
	ALBEDO = base * 0.82;
	EMISSION = base * (0.2 + glow);
	// A team-coloured arcane edge helps soldiers separate in dense formations.
	float aura_rim = pow(1.0 - edge, 2.0);
	vec3 aura_color = mix(team, vec3(1.0, 0.72, 0.24), clamp(glow * 3.0, 0.0, 1.0));
	EMISSION += aura_color * aura_rim * (0.12 + glow * 0.42);
	// Soft gold-white glints sell enamel, steel, and enchanted armour.
	float glint = pow(max(dot(normalize(NORMAL), normalize((VIEW_MATRIX * vec4(-0.25, 1.0, 0.35, 0.0)).xyz + VIEW)), 0.0), 16.0);
	EMISSION += mix(vec3(1.0), base, 0.55) * glint * mix(0.26, 0.14, matte);
	// Common troops are matte so the heroes and the enemy heavies, which are
	// glossy, catch the light and separate from the crowd.
	ROUGHNESS = mix(0.18, 0.38, matte);
	SPECULAR = mix(0.75, 0.42, matte);
	RIM = 0.2;
	RIM_TINT = 0.82;
}
"""

## Ink line around every soldier: the same animated mesh, slightly inflated,
## showing only its back faces.
static func outline_code() -> String:
	var head: String = SHADER.substr(0, SHADER.find("void fragment()"))
	head = head.replace("render_mode diffuse_burley, specular_schlick_ggx;", "render_mode unshaded, cull_front;")
	head = head.replace("\tv_color = COLOR;", "\tVERTEX += NORMAL * 0.012;\n\tv_color = COLOR;")
	return head + "void fragment() {\n\tALBEDO = team * 0.22;\n}\n"

var team_colors := [Color(0.18, 0.62, 1.0), Color(0.95, 0.26, 0.22)]
## Visual form of the small troops: the player's tier comes from the troop
## upgrades, the enemy's from how deep the campaign has gone.
var troop_tier := 0
var foe_tier := 0
var _mm: Array[MultiMesh] = []
var _mi: Array[MultiMeshInstance3D] = []
## Per slot: [full mesh, full material, crowd mesh, crowd material].
var _lods: Array = []
## Every ShaderMaterial of the crowd, so the battle clock can be pushed to them
## (only for the clips that are actually on screen this frame).
var _clock_mats: Array[ShaderMaterial] = []
var _slot_from := PackedInt32Array()
var _slot_to := PackedInt32Array()
## Culling box, replaced by set_bounds() with the real size of the stage.
var _bounds := AABB(Vector3(-10, -1, -45), Vector3(20, 8, 55))
var lite := false
## Reused every frame: the alive indices, the per-type tables and the shadow
## instance. Nothing here is allocated inside update_from().
var _alive := PackedInt32Array()
var _alive_n := 0
var _big := PackedByteArray()
var _scales := PackedFloat32Array()
var _teams := PackedByteArray()
var _smi: MultiMeshInstance3D
## The base fell: the surviving army raises its weapons.
var _victory := false

func set_victory(on: bool) -> void:
	_victory = on
var _buf: Array[PackedFloat32Array] = []
var _cnt := PackedInt32Array()
var _shadow: MultiMesh
var _sbuf := PackedFloat32Array()
var _corpse_t := PackedFloat32Array()
var _corpse_pos := PackedVector3Array()
var _corpse_type := PackedInt32Array()
var _corpse_next := 0
## Pool slot -> seconds since a giant appeared (for its landing from the sky).
var _landing := {}
var _clock := 0.0
## Slot drawn by someone else (the dragon boss has its own model).
var hidden_slot := -1
## The stage boss: its health lives in the HUD strip, never over its body.
var boss_slot := -1
## Golden halos under every hero, so they stand out of the army.
var _halo: Array[MeshInstance3D] = []
## Red rings under enemy heavies and bosses: whatever their colour, foe.
var _foe_rings: Array[MeshInstance3D] = []
## Health numbers over the enemy giants.
var _tags: Array[Label3D] = []

## Grow geometrically only when a type needs more instances. The old renderer
## reserved the full team capacity for every unit type and both animation
## states, then uploaded all those mostly-empty buffers every rendered frame.
func _ensure_slot_capacity(slot: int, needed: int) -> void:
	if needed <= _mm[slot].instance_count:
		return
	var cap := maxi(8, _mm[slot].instance_count)
	while cap < needed:
		cap = mini(Store.CAPACITY + CORPSES, cap * 2)
	_mm[slot].instance_count = cap
	_mm[slot].visible_instance_count = 0
	_buf[slot].resize(cap * STRIDE)

func _ensure_shadow_capacity(needed: int) -> void:
	if needed <= _shadow.instance_count:
		return
	var cap := maxi(32, _shadow.instance_count)
	while cap < needed:
		cap = mini(Store.CAPACITY, cap * 2)
	_shadow.instance_count = cap
	_shadow.visible_instance_count = 0
	_sbuf.resize(cap * STRIDE)

func setup(blue: Color, shadows: bool = true, font: Font = null, tier := 0, enemy_tier := 0) -> void:
	troop_tier = clampi(tier, 0, Chibi.TIERS - 1)
	foe_tier = clampi(enemy_tier, 0, Chibi.TIERS - 1)
	for n in 8:
		var tag := Label3D.new()
		tag.font = font
		tag.font_size = 76
		tag.outline_size = 24
		tag.outline_modulate = Color(0.35, 0.02, 0.02)
		tag.pixel_size = 0.0075
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.render_priority = 4
		tag.outline_render_priority = 3
		tag.visible = false
		add_child(tag)
		_tags.append(tag)
	team_colors[0] = blue
	_alive.resize(Store.CAPACITY)
	_big.resize(UT.COUNT)
	_teams.resize(UT.COUNT)
	_scales.resize(UT.COUNT)
	for t in UT.COUNT:
		_big[t] = 1 if UT.is_big(t) else 0
		_teams[t] = UT.team_of(t)
		var base: float = UT.TABLE[t][11]
		if not UT.is_big(t):
			base *= SMALL_SCALE
		elif UT.is_champion(t):
			base *= CHAMP_SCALE
		if t == UT.GOLEM:
			base *= 1.25
		_scales[t] = base
	var shader := Shader.new()
	shader.code = SHADER
	var ink := Shader.new()
	ink.code = outline_code()
	_cnt.resize(UT.COUNT * STATES)
	for t in UT.COUNT:
		var kit: int = foe_tier if UT.team_of(t) == 1 else troop_tier
		var model := Models.unit(UT.type_name(t), 1.0, kit)
		var small := Models.unit(UT.type_name(t), LOD_DETAIL, kit)
		for state in STATES:
			var mats_from := _clock_mats.size()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = model["mesh"]
			mm.instance_count = 8
			mm.visible_instance_count = 0
			# The outline pass doubles the draw calls of a clip. On the low quality
			# setting it is dropped for the rank and file, but heroes and heavies
			# keep it: that ink is what makes them read as different.
			var pen: Shader = ink if (shadows or UT.is_big(t) or UT.is_champion(t)) else null
			var mat := _material(t, state, model, shader, pen)
			_clock_mats.append(mat)
			var low: ShaderMaterial = mat
			if small != model:
				low = _material(t, state, small, shader, pen)
				_clock_mats.append(low)
			_lods.append([model["mesh"], mat, small["mesh"], low])
			_slot_from.append(mats_from)
			_slot_to.append(_clock_mats.size())
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and UT.is_big(t) \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = _bounds
			add_child(mi)
			_mi.append(mi)
			_mm.append(mm)
			var buf := PackedFloat32Array()
			buf.resize(8 * STRIDE)
			_buf.append(buf)
	_shadow = MultiMesh.new()
	_shadow.transform_format = MultiMesh.TRANSFORM_3D
	_shadow.mesh = Meshes.disc_mesh(0.22)
	_shadow.instance_count = 32
	_shadow.visible_instance_count = 0
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.05, 0.05, 0.1, 0.28)
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _shadow
	smi.material_override = smat
	smi.visible = shadows
	smi.custom_aabb = _bounds
	_smi = smi
	add_child(smi)
	_sbuf.resize(32 * STRIDE)
	_corpse_t.resize(CORPSES)
	_corpse_pos.resize(CORPSES)
	_corpse_type.resize(CORPSES)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold.albedo_color = Color(1.0, 0.85, 0.2, 0.85)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.72
	torus.outer_radius = 0.95
	torus.rings = 28
	torus.ring_segments = 4
	for n in 6:
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = gold
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_halo.append(ring)
	var red: StandardMaterial3D = gold.duplicate()
	red.albedo_color = Color(1.0, 0.06, 0.03, 0.9)
	for n in 8:
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = red
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_foe_rings.append(ring)

## The enemy reserve massed behind the keeps. Pure scenery (the battle itself
## is the simulation's): it thins out as the keeps lose health.
var _reserve: MultiMesh
## Pool slot drawn as a colossus (ladder siege boss).
var giant_slot := -1

## Each tyrant of the ladder siege wears its own colour. Every heavy that is not
## one of the player's golden heroes follows it, so a tyrant that swaps its unit
## type keeps its colour instead of turning back into a yellow brute.
func set_giant_color(col: Color) -> void:
	for t in UT.COUNT:
		if not UT.is_big(t) or UT.is_champion(t):
			continue
		for state in STATES:
			var mat: ShaderMaterial = _lods[t * STATES + state][1]
			mat.set_shader_parameter("team", Vector3(col.r, col.g, col.b))
var _reserve_total := 0

func set_reserve(lane_half: float, towers: Array, far_z: float) -> void:
	if towers.is_empty():
		return
	var front := 1.0e9
	for t in towers:
		front = minf(front, float(t["z"]))
	var spots: Array[Vector3] = []
	var z := far_z
	var row := 0
	while z > front + 1.3:
		var x := -lane_half + 0.45 + (0.25 if row % 2 == 1 else 0.0)
		while x <= lane_half - 0.45:
			var blocked := false
			for t in towers:
				if absf(x - float(t["x"])) < 1.5 and z < float(t["z"]) + 1.9:
					blocked = true
			if not blocked:
				var seed := fposmod(x * 12.9898 + z * 78.233, 1.0)
				spots.append(Vector3(x + (seed - 0.5) * 0.12, 0.0, -z))
			x += 0.5
		z -= 0.55
		row += 1
	# The massed reserve is the farthest and smallest thing on the field.
	var model := Models.unit("imp", LOD_DETAIL)
	_reserve = MultiMesh.new()
	_reserve.transform_format = MultiMesh.TRANSFORM_3D
	_reserve.mesh = model["mesh"]
	_reserve.instance_count = spots.size()
	_reserve_total = spots.size()
	var basis := Basis(Vector3.UP, PI).scaled(Vector3.ONE * float(UT.TABLE[UT.IMP][11]) * SMALL_SCALE)
	for i in spots.size():
		_reserve.set_instance_transform(i, Transform3D(basis, spots[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _reserve
	mi.material_override = _lods[UT.IMP * 2][3]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Fraction of the keeps' health still standing.
func set_reserve_strength(f: float) -> void:
	if _reserve:
		_reserve.visible_instance_count = int(ceil(_reserve_total * clampf(f, 0.0, 1.0)))

func _material(t: int, state: int, model: Dictionary, shader: Shader, ink: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("matte", 0.0 if UT.is_big(t) else 1.0)
	mat.set_shader_parameter("pos_tex", model["pos"])
	mat.set_shader_parameter("nrm_tex", model["nrm"])
	mat.set_shader_parameter("rows", model["rows"])
	var first := 0
	var frames: int = int(model["run_frames"])
	var seconds: float = model["run_seconds"]
	match state:
		ATTACK:
			first = int(model["run_frames"])
			frames = int(model["attack_frames"])
			seconds = minf(float(model["attack_seconds"]), float(UT.TABLE[t][4]) * 1.6)
		VICTORY:
			if model.has("first_victory"):
				first = int(model["first_victory"])
				frames = int(model["victory_frames"])
				seconds = float(model["victory_seconds"])
	mat.set_shader_parameter("first_frame", first)
	mat.set_shader_parameter("frames", frames)
	mat.set_shader_parameter("seconds", seconds)
	var col := _team_color(t)
	mat.set_shader_parameter("team", Vector3(col.r, col.g, col.b))
	mat.set_shader_parameter("min_tint", 0.82 if t == UT.GOLEM else (0.7 if t == UT.BRUTE or t == UT.HEXER else 0.0))
	mat.set_shader_parameter("glow", 0.14 if t == UT.BOMBER or UT.is_champion(t) else 0.0)
	if ink != null: # no outline on the low quality setting
		var line := ShaderMaterial.new()
		line.shader = ink
		_clock_mats.append(line)
		for key in ["pos_tex", "nrm_tex", "rows", "first_frame", "frames", "seconds", "team"]:
			line.set_shader_parameter(key, mat.get_shader_parameter(key))
		mat.next_pass = line
	return mat

## The culling box has to hold the whole stage: the open battlefields are wider
## than the old fixed box, and a culled MultiMesh would drop the army.
func set_bounds(far_z: float, half: float) -> void:
	var h := maxf(7.0, half + 5.0)
	var z := maxf(24.0, far_z + 20.0)
	_bounds = AABB(Vector3(-h, -2.0, -z), Vector3(h * 2.0, 12.0, z + 14.0))
	for mi in _mi:
		mi.custom_aabb = _bounds
	if _smi != null:
		_smi.custom_aabb = _bounds

func bounds() -> AABB:
	return _bounds

## Battle clock, advanced by the simulation only (paused battles freeze).
func advance_clock(seconds: float) -> void:
	if seconds == 0.0:
		return
	_clock += seconds

## Push the battle clock to one clip. Called only for the clips drawn this
## frame, so a battle with six unit types touches a dozen materials, not forty.
func _push_clock(slot: int) -> void:
	for k in range(_slot_from[slot], _slot_to[slot]):
		_clock_mats[k].set_shader_parameter("clock", _clock)

func set_lite(on: bool) -> void:
	if on == lite:
		return
	lite = on
	for slot in _mm.size():
		_mm[slot].mesh = _lods[slot][2 if on else 0]
		_mi[slot].material_override = _lods[slot][3 if on else 1]

## Which clip a unit plays: cheering when the base has fallen, otherwise
## attacking while it fights and running while it marches.
func _state_of(t: int, flags: int) -> int:
	if _victory and _teams[t] == 0:
		return VICTORY
	return ATTACK if flags & Store.F_FIGHTING else RUN

## Per-type liveries chosen in the armory: the player's own types wear them.
var livery: Dictionary = {}

func set_livery(map: Dictionary) -> void:
	livery = map

func _team_color(t: int) -> Color:
	var blue: Color = team_colors[0]
	var named: String = UT.type_name(t)
	if team_colors.size() > 0 and UT.team_of(t) == 0 and livery.has(named):
		return livery[named]
	match t:
		UT.GIANT:
			return Color(1.0, 0.76, 0.1)
		UT.GUARDIAN:
			return blue.darkened(0.2)
		UT.DASHER:
			return blue.lightened(0.3)
		UT.IMP:
			return Color(0.95, 0.24, 0.18)
		UT.BRUTE:
			return Color(0.92, 0.1, 0.1)
		UT.SPRINTER:
			return Color(1.0, 0.45, 0.12)
		UT.HEXER:
			return Color(0.95, 0.25, 0.85)
		UT.BOMBER:
			return Color(1.0, 0.55, 0.05)
		UT.SUMMONER:
			return Color(0.2, 0.85, 0.45)
		UT.SHIELDER:
			return Color(0.55, 0.35, 0.9) # iron and violet boards
		UT.SPLITTER:
			return Color(0.9, 0.4, 0.55)
		UT.TOTEM:
			return Color(0.35, 0.95, 0.6)
		UT.LANCER:
			return Color(0.25, 0.72, 0.95)
		UT.SHADE:
			return Color(0.45, 0.35, 0.72)
		UT.CHAMP_DJINN, UT.CHAMP_COLOSSUS:
			return Color(0.25, 0.55, 1.0)
		UT.GOLEM:
			return Color(1.0, 0.72, 0.05) # the big yellow brute
		UT.WARLORD:
			return Color(0.6, 0.06, 0.16)
	if UT.is_champion(t):
		return Color(1.0, 0.74, 0.08) # heroes are golden, never lost in the army
	return blue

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
	# Typed local references: this loop runs for every soldier every frame.
	var flags: PackedInt32Array = store.flags
	var types: PackedInt32Array = store.type
	var xs: PackedFloat32Array = store.x
	var zs: PackedFloat32Array = store.z
	var pxs: PackedFloat32Array = store.px
	var pzs: PackedFloat32Array = store.pz
	var phases: PackedFloat32Array = store.phase
	var hurts: PackedFloat32Array = store.hurt
	var counts: PackedInt32Array = store.count
	# Count first so each MultiMesh and its upload buffer are sized to the
	# active population, not the maximum capacity of every team/type.
	_cnt.fill(0)
	_alive_n = 0
	for i in Store.CAPACITY:
		if (flags[i] & 1) == 0:
			if not _landing.is_empty():
				_landing.erase(i)
			continue
		if i == hidden_slot:
			continue
		_alive[_alive_n] = i
		_alive_n += 1
		_cnt[types[i] * STATES + _state_of(types[i], flags[i])] += 1
	for c in CORPSES:
		if _corpse_t[c] > 0.0:
			_cnt[_corpse_type[c] * STATES + RUN] += 1
	for slot in _cnt.size():
		_ensure_slot_capacity(slot, _cnt[slot])
	_ensure_shadow_capacity(_alive_n)
	if _alive_n >= LOD_ON:
		set_lite(true)
	elif _alive_n <= LOD_OFF:
		set_lite(false)
	_cnt.fill(0)
	advance_clock(delta)
	var shadow_n := 0
	var halo_n := 0
	var tag_n := 0
	var foe_n := 0
	var hop_clock := _clock * 9.0
	var crowded := _alive_n >= LOD_ON
	for q in _alive_n:
		var i := _alive[q]
		var t := types[i]
		var f := flags[i]
		var team := _teams[t]
		var is_big := _big[t] != 0
		var cx := xs[i]
		var cz := zs[i]
		var x := lerpf(pxs[i], cx, alpha)
		var z := lerpf(pzs[i], cz, alpha)
		var dx := cx - pxs[i]
		var dz := cz - pzs[i]
		var seed := phases[i]
		var sc := _scales[t]
		var px := x
		var py := 0.0
		var pz := -z
		if not is_big:
			sc *= 0.9 + 0.2 * seed / TAU
		if i == giant_slot:
			sc *= 1.75
		var n := counts[i]
		if n > 1:
			sc *= 1.0 + minf(0.35, log(float(n)) * 0.08)
		if f & (Store.F_FIRE | Store.F_SHIELD):
			sc *= 1.15
		if is_big:
			var age: float = _landing.get(i, 0.0) + delta
			_landing[i] = age
			if age < 0.45:
				var fall := 1.0 - age / 0.45
				py = fall * fall * 7.0
			if (t == UT.GIANT or UT.is_champion(t)) and halo_n < _halo.size():
				var ring := _halo[halo_n]
				ring.visible = true
				ring.position = Vector3(x, 0.09, -z)
				ring.scale = Vector3.ONE * (1.0 + sin(_clock * 6.0) * 0.08) * (1.0 if UT.is_champion(t) else 0.7)
				halo_n += 1
			if team == 1:
				if foe_n < _foe_rings.size():
					var mark := _foe_rings[foe_n]
					mark.visible = true
					mark.position = Vector3(x, 0.1, -z)
					var wide := sc * 0.5 * (1.0 + sin(_clock * 5.0) * 0.07)
					mark.scale = Vector3(wide, 0.3, wide)
					foe_n += 1
				if t != UT.WARLORD and i != giant_slot and i != boss_slot and tag_n < _tags.size():
					var tag := _tags[tag_n]
					tag.visible = true
					tag.text = ("★ %d" if t == UT.GOLEM else "%d") % int(ceil(store.hp[i]))
					# At peak density the HP tags step back with the counters:
					# eight floating numbers over a brawl become noise.
					tag.modulate = Color(1, 1, 1, 0.62) if crowded else Color.WHITE
					tag.scale = Vector3.ONE * (0.82 if crowded else 1.0)
					tag.position = Vector3(x, sc * 0.9 + 0.35, -z)
					tag_n += 1
		else:
			if not (f & Store.F_FIGHTING):
				# Every runner hops to its own beat.
				py = absf(sin(hop_clock + seed)) * 0.11
				if team == 0 and z < MUZZLE_Z + FLIGHT:
					# Shot out of the cannon: a high arc, growing as it flies.
					var fly := clampf((z - MUZZLE_Z) / FLIGHT, 0.0, 1.0)
					py += sin(fly * PI) * 0.8 + (1.0 - fly) * 0.55
					sc *= 0.65 + 0.35 * fly
			# Drawn slightly off the rank so every soldier stays distinct.
			px += (fposmod(seed * 7.31, 1.0) - 0.5) * 0.62
			pz += (fposmod(seed * 3.77, 1.0) - 0.5) * 0.3
		# Yaw from the direction of travel, written straight into the 3x4 row
		# layout (equivalent to Basis(UP, yaw).scaled(...)).
		var cs := 1.0 if team == 0 else -1.0
		var sn := 0.0
		if absf(dx) + absf(dz) > 0.005:
			var inv := 1.0 / sqrt(dx * dx + dz * dz)
			cs = dz * inv
			sn = -dx * inv
		var hurt := maxf(0.0, hurts[i]) * 2.2
		var wide_s := sc * (1.0 + hurt)
		var tall := sc * (1.0 - hurt * 0.6)
		var slot := t * STATES + _state_of(t, f)
		var k := _cnt[slot]
		var buf := _buf[slot]
		var o := k * STRIDE
		if o >= buf.size():
			continue
		buf[o] = wide_s * cs
		buf[o + 1] = 0.0
		buf[o + 2] = wide_s * sn
		buf[o + 3] = px
		buf[o + 4] = 0.0
		buf[o + 5] = tall
		buf[o + 6] = 0.0
		buf[o + 7] = py
		buf[o + 8] = -wide_s * sn
		buf[o + 9] = 0.0
		buf[o + 10] = wide_s * cs
		buf[o + 11] = pz
		_cnt[slot] = k + 1
		var so := shadow_n * 12
		_sbuf[so] = sc
		_sbuf[so + 1] = 0.0
		_sbuf[so + 2] = 0.0
		_sbuf[so + 3] = x
		_sbuf[so + 4] = 0.0
		_sbuf[so + 5] = 1.0
		_sbuf[so + 6] = 0.0
		_sbuf[so + 7] = 0.02
		_sbuf[so + 8] = 0.0
		_sbuf[so + 9] = 0.0
		_sbuf[so + 10] = sc
		_sbuf[so + 11] = -z
		shadow_n += 1
	for n in range(tag_n, _tags.size()):
		_tags[n].visible = false
	for n in range(halo_n, _halo.size()):
		_halo[n].visible = false
	for n in range(foe_n, _foe_rings.size()):
		_foe_rings[n].visible = false
	# Death pops: squash, spin and fade out.
	for c in CORPSES:
		if _corpse_t[c] <= 0.0:
			continue
		_corpse_t[c] -= delta
		var t := _corpse_type[c]
		var f := 1.0 - maxf(0.0, _corpse_t[c]) / CORPSE_TIME
		# The body tips over its heels, bounces once and settles on the ground.
		var sc: float = UT.TABLE[t][11] * (1.0 + f * 0.12)
		var lean: float = lerpf(0.0, PI * 0.52, minf(1.0, f * 1.25))
		var basis := Basis(Vector3.RIGHT, lean).scaled(Vector3(sc, sc, sc))
		var resting: float = minf(1.0, maxf(0.0, (f - 0.82) * 3.0)) * 0.06
		var k: int = _cnt[t * STATES + RUN]
		var buf := _buf[t * STATES + RUN]
		if k * STRIDE >= buf.size():
			continue
		var o := k * STRIDE
		_put(buf, o, basis, _corpse_pos[c] + Vector3(0, sin(f * PI) * 0.12 - resting, 0))
		_cnt[t * STATES + RUN] = k + 1
	for t in UT.COUNT * STATES:
		if _cnt[t] > 0:
			_mm[t].buffer = _buf[t]
			_push_clock(t)
		_mm[t].visible_instance_count = _cnt[t]
	if shadow_n > 0:
		_shadow.buffer = _sbuf
	_shadow.visible_instance_count = shadow_n
