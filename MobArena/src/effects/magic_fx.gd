extends Node3D
## Soft glowing particles (fire, sparks, magic motes, fireworks) and smoke.
## Two fixed pools drawn as billboards; nothing is allocated during play.

const GLOWS := 700
const PUFFS := 160
const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))

class Pool:
	var mm: MultiMesh
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var span := PackedFloat32Array()
	var size := PackedFloat32Array()
	var grow := PackedFloat32Array()
	var lift := PackedFloat32Array()
	var color := PackedColorArray()
	var next := 0

var _glow := Pool.new()
var _smoke := Pool.new()
var _rng := RandomNumberGenerator.new()
var _ambient := {}
var _ambient_t := 0.0
var _length := 30.0

func _init() -> void:
	_setup(_glow, GLOWS, true)
	_setup(_smoke, PUFFS, false)

static func soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

func _setup(p: Pool, count: int, additive: bool) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft_dot()
	p.mm = MultiMesh.new()
	p.mm.transform_format = MultiMesh.TRANSFORM_3D
	p.mm.use_colors = true
	p.mm.mesh = quad
	p.mm.instance_count = count
	for a in [p.pos, p.vel]:
		a.resize(count)
	p.pos.resize(count)
	p.vel.resize(count)
	p.life.resize(count)
	p.span.resize(count)
	p.size.resize(count)
	p.grow.resize(count)
	p.lift.resize(count)
	p.color.resize(count)
	for i in count:
		p.mm.set_instance_transform(i, HIDDEN)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = p.mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -2, -60), Vector3(40, 25, 70))
	add_child(mi)

func _put(p: Pool, at: Vector3, v: Vector3, color: Color, size: float, life: float, grow: float, lift: float) -> void:
	var i := p.next
	p.next = (i + 1) % p.life.size()
	p.pos[i] = at
	p.vel[i] = v
	p.color[i] = color
	p.size[i] = size
	p.life[i] = life
	p.span[i] = life
	p.grow[i] = grow
	p.lift[i] = lift

func _dir() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()

## A burst of glowing sparks. `lift` is vertical acceleration (negative falls).
func spark(at: Vector3, color: Color, n: int, speed: float, size: float, life: float, lift: float = -6.0) -> void:
	for k in n:
		var v := _dir() * speed * _rng.randf_range(0.35, 1.0)
		v.y = absf(v.y)
		_put(_glow, at, v, color, size * _rng.randf_range(0.6, 1.3), life * _rng.randf_range(0.6, 1.2), -0.4, lift)

## One directed flame / magic particle.
func flame(at: Vector3, velocity: Vector3, color: Color, size: float, life: float, grow: float = 1.6) -> void:
	_put(_glow, at + _dir() * 0.12, velocity + _dir() * 0.8, color, size, life * _rng.randf_range(0.7, 1.2), grow, 0.6)

func smoke(at: Vector3, n: int, size: float, color: Color = Color(0.2, 0.17, 0.2, 0.55)) -> void:
	for k in n:
		var v := _dir() * 0.7
		v.y = _rng.randf_range(0.5, 1.8)
		_put(_smoke, at + _dir() * size * 0.5, v, color, size * _rng.randf_range(0.7, 1.3),
			_rng.randf_range(0.9, 1.7), 1.0, 0.25)

## Sky firework: a shell of sparks around one point.
func firework(at: Vector3, color: Color) -> void:
	for k in 46:
		_put(_glow, at, _dir() * _rng.randf_range(3.5, 4.5), color, 0.34, _rng.randf_range(0.7, 1.1), -0.5, -3.0)
	_put(_glow, at, Vector3.ZERO, color, 3.0, 0.25, 1.5, 0.0)

## Pillar of light used when a champion enters the field.
func pillar(at: Vector3, color: Color) -> void:
	for k in 26:
		_put(_glow, at + Vector3(_rng.randf_range(-0.3, 0.3), k * 0.16, _rng.randf_range(-0.3, 0.3)),
			Vector3(0, _rng.randf_range(2.0, 5.0), 0), color, 0.8 - k * 0.015, 0.55, -0.8, 0.0)

## Drifting motes that give each world its own air (fireflies, embers, petals).
func set_ambient(spec: Dictionary, length: float) -> void:
	_ambient = spec
	_length = length

func _process(delta: float) -> void:
	if not _ambient.is_empty():
		_ambient_t += delta * float(_ambient.get("rate", 14.0))
		while _ambient_t >= 1.0:
			_ambient_t -= 1.0
			var at := Vector3(_rng.randf_range(-10, 10), _rng.randf_range(0.2, 3.5), -_rng.randf_range(-1.0, _length + 4.0))
			var drift: Vector3 = _ambient.get("drift", Vector3(0, 0.3, 0))
			_put(_glow, at, drift + _dir() * 0.35, _ambient["color"], float(_ambient.get("size", 0.18)),
				_rng.randf_range(2.0, 3.5), 0.0, 0.0)
	_advance(_glow, delta, false)
	_advance(_smoke, delta, true)

func _advance(p: Pool, delta: float, is_smoke: bool) -> void:
	for i in p.life.size():
		if p.life[i] <= 0.0:
			continue
		p.life[i] -= delta
		if p.life[i] <= 0.0:
			p.mm.set_instance_transform(i, HIDDEN)
			continue
		var v := p.vel[i]
		v.y += p.lift[i] * delta
		v *= 1.0 - delta * 0.9
		p.vel[i] = v
		p.pos[i] += v * delta
		var age := 1.0 - p.life[i] / p.span[i]
		var s := p.size[i] * maxf(0.05, 1.0 + p.grow[i] * age)
		var fade := minf(1.0, age * 8.0) * clampf((1.0 - age) * 1.8, 0.0, 1.0)
		var c := p.color[i]
		c.a *= fade
		if not is_smoke:
			c = Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
		p.mm.set_instance_transform(i, Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, s, 0), Vector3(0, 0, s)), p.pos[i]))
		p.mm.set_instance_color(i, c)
