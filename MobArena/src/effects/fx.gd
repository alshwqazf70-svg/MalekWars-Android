extends Node3D
## Fixed-size pooled effects: debris particles (one MultiMesh), shot tracers,
## floating labels and shockwave rings. Nothing is allocated during play.

const Meshes := preload("res://src/units/mesh_library.gd")

const MAX_PARTICLES := 280
const TRACERS := 24
const LABELS := 18
const RINGS := 6

var quality := 1
var _mm: MultiMesh
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _color := PackedColorArray()
var _next := 0
var _tracers: Array[MeshInstance3D] = []
var _tracer_t := PackedFloat32Array()
var _labels: Array[Label3D] = []
var _label_t := PackedFloat32Array()
var _rings: Array[MeshInstance3D] = []
var _ring_t := PackedFloat32Array()
var _ring_r := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _tracer_skip := false

func setup(font: Font, p_quality: int) -> void:
	quality = p_quality
	_pos.resize(MAX_PARTICLES)
	_vel.resize(MAX_PARTICLES)
	_life.resize(MAX_PARTICLES)
	_size.resize(MAX_PARTICLES)
	_color.resize(MAX_PARTICLES)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = Meshes.shard_mesh()
	_mm.instance_count = MAX_PARTICLES
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-10, -1, -45), Vector3(20, 10, 55))
	add_child(mi)
	for i in MAX_PARTICLES:
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var tracer_mesh := CylinderMesh.new()
	tracer_mesh.top_radius = 0.03
	tracer_mesh.bottom_radius = 0.07
	tracer_mesh.height = 1.0
	tracer_mesh.radial_segments = 5
	tracer_mesh.rings = 0
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.9, 0.5)
	for i in TRACERS:
		var t := MeshInstance3D.new()
		t.mesh = tracer_mesh
		t.material_override = tm
		t.visible = false
		add_child(t)
		_tracers.append(t)
	_tracer_t.resize(TRACERS)
	for i in LABELS:
		var l := Label3D.new()
		l.font = font
		l.font_size = 56
		l.outline_size = 14
		l.text_direction = TextServer.DIRECTION_LTR
		l.pixel_size = 0.008
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.visible = false
		add_child(l)
		_labels.append(l)
	_label_t.resize(LABELS)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.86
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 4
	for i in RINGS:
		var r := MeshInstance3D.new()
		r.mesh = ring_mesh
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		r.material_override = m
		r.visible = false
		add_child(r)
		_rings.append(r)
	_ring_t.resize(RINGS)
	_ring_r.resize(RINGS)

func burst(p: Vector3, color: Color, n: int, speed: float = 3.0, size: float = 1.0) -> void:
	if quality == 0:
		n = maxi(1, n / 3)
	for k in n:
		var i := _next
		_next = (_next + 1) % MAX_PARTICLES
		_pos[i] = p
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.3, 1.4), _rng.randf_range(-1, 1))
		_vel[i] = dir * speed * _rng.randf_range(0.5, 1.0)
		_life[i] = _rng.randf_range(0.35, 0.7)
		_size[i] = size * _rng.randf_range(0.7, 1.3)
		_color[i] = color

func tracer(a: Vector3, b: Vector3) -> void:
	# When the tracer pool runs hot, alternate shots go unpainted:
	# the volley still reads, the clutter does not pile up.
	var busy := 0
	for i in TRACERS:
		if _tracer_t[i] > 0.0:
			busy += 1
	if busy >= 16:
		_tracer_skip = not _tracer_skip
		if _tracer_skip:
			return
	for i in TRACERS:
		if _tracer_t[i] <= 0.0:
			var d := b - a
			var length := d.length()
			if length < 0.05:
				return
			var up := d / length
			var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
			var basis := Basis(side, up * length, side.cross(up).normalized())
			_tracers[i].transform = Transform3D(basis, (a + b) * 0.5)
			_tracers[i].visible = true
			_tracer_t[i] = 0.1
			return

func floating(p: Vector3, text: String, color: Color, big: float = 1.0) -> void:
	var best := -1
	for i in LABELS:
		if _label_t[i] <= 0.0:
			best = i
			break
		if best < 0 or _label_t[i] < _label_t[best]:
			best = i
	if _label_t[best] > 0.0 and big <= 1.0:
		# Every label is mid-flight: drop this ordinary number rather
		# than blink out one the eye is already reading. Big hits
		# (crits, heals, gate payouts) still take the oldest slot.
		return
	var l := _labels[best]
	l.text = "\u200e" + text
	l.language = "en"
	l.modulate = color
	l.scale = Vector3.ONE * big
	# Stagger by slot so simultaneous numbers at one spot fan out
	# instead of printing exactly on top of each other.
	l.position = p + Vector3(float(best % 3 - 1) * 0.22, float(best / 3 % 2) * 0.13, 0.0)
	l.visible = true
	# Brief on purpose: damage numbers are a beat, not a caption.
	_label_t[best] = 0.26

func ring(p: Vector3, radius: float, color: Color) -> void:
	for i in RINGS:
		if _ring_t[i] <= 0.0:
			_rings[i].position = p
			_rings[i].visible = true
			(_rings[i].material_override as StandardMaterial3D).albedo_color = color
			_ring_t[i] = 0.45
			_ring_r[i] = radius
			return

func _process(delta: float) -> void:
	for i in MAX_PARTICLES:
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		_vel[i].y -= 11.0 * delta
		_pos[i] += _vel[i] * delta
		if _pos[i].y < 0.02:
			_pos[i].y = 0.02
			_vel[i] *= 0.6
			_vel[i].y = absf(_vel[i].y) * 0.5
		var s := _size[i] * clampf(_life[i] * 2.5, 0.0, 1.0)
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _life[i] * 9.0).scaled(Vector3(s, s, s)), _pos[i]))
		_mm.set_instance_color(i, _color[i])
	for i in TRACERS:
		if _tracer_t[i] > 0.0:
			_tracer_t[i] -= delta
			if _tracer_t[i] <= 0.0:
				_tracers[i].visible = false
	for i in LABELS:
		if _label_t[i] > 0.0:
			_label_t[i] -= delta
			_labels[i].position.y += delta * 1.1
			_labels[i].modulate.a = clampf(_label_t[i] * 3.6, 0.0, 1.0)
			if _label_t[i] <= 0.0:
				_labels[i].visible = false
	for i in RINGS:
		if _ring_t[i] > 0.0:
			_ring_t[i] -= delta
			var f := 1.0 - maxf(0.0, _ring_t[i]) / 0.45
			var r := _ring_r[i] * (0.2 + f * 0.8)
			_rings[i].scale = Vector3(r, 0.2, r)
			var m := _rings[i].material_override as StandardMaterial3D
			m.albedo_color.a = 1.0 - f
			if _ring_t[i] <= 0.0:
				_rings[i].visible = false
