class_name Projectile
extends Node3D

var velocity: Vector3 = Vector3.ZERO
var target: UnitActor
var damage: float = 10.0
var life: float = 2.2
var team: int = 0
var kind: String = "arrow"
var impact_done: bool = false
var recycler: Callable = Callable()
var _trail_acc: float = 0.0
var _spin: float = 0.0
var _visual: Node3D


func launch(p_kind: String, p_team: int, p_damage: float, p_target: UnitActor, origin: Vector3) -> void:
	kind = p_kind
	team = p_team
	damage = p_damage
	target = p_target
	life = 2.6 if kind == "boulder" else 2.2
	impact_done = false
	_trail_acc = 0.0
	_spin = 0.0
	visible = true
	set_process(true)
	global_position = origin
	_rebuild_visual()


func _ready() -> void:
	if _visual == null:
		_rebuild_visual()


func _rebuild_visual() -> void:
	if _visual and is_instance_valid(_visual):
		_visual.queue_free()
	_visual = Node3D.new()
	_visual.name = "bolt"
	add_child(_visual)
	if kind == "magic":
		var core := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.13
		s.height = 0.26
		core.mesh = s
		core.material_override = MeshFactory.mat(Color(0.55, 0.78, 1.0), 0.0, 0.25, Color(0.35, 0.6, 1.0))
		_visual.add_child(core)
		var halo := MeshInstance3D.new()
		var hs := SphereMesh.new()
		hs.radius = 0.22
		hs.height = 0.44
		halo.mesh = hs
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.4, 0.7, 1.0, 0.32)
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.emission_enabled = true
		hm.emission = Color(0.3, 0.55, 1.0)
		hm.emission_energy_multiplier = 1.8
		halo.material_override = hm
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(halo)
	elif kind == "boulder":
		var rock := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.24
		s.height = 0.48
		rock.mesh = s
		rock.material_override = MeshFactory.mat(Color(0.42, 0.36, 0.28), 0.05, 0.85)
		_visual.add_child(rock)
		var ember := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.16
		es.height = 0.32
		ember.mesh = es
		ember.material_override = MeshFactory.mat(Color(1.0, 0.45, 0.12, 0.7), 0.0, 0.4, Color(1.0, 0.35, 0.05))
		_visual.add_child(ember)
	else:
		var shaft := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.025
		cyl.bottom_radius = 0.025
		cyl.height = 0.52
		shaft.mesh = cyl
		shaft.rotation_degrees.x = 90.0
		shaft.material_override = MeshFactory.mat(Color(0.55, 0.36, 0.16))
		_visual.add_child(shaft)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.045
		cone.height = 0.14
		tip.mesh = cone
		tip.position.z = -0.30
		tip.rotation_degrees.x = 90.0
		tip.material_override = MeshFactory.mat(Color(0.72, 0.74, 0.78), 0.55, 0.32)
		_visual.add_child(tip)
		var fletch := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.12, 0.04, 0.10)
		fletch.mesh = fb
		fletch.position.z = 0.22
		fletch.material_override = MeshFactory.mat(Color(0.12, 0.42, 0.38))
		_visual.add_child(fletch)


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		_retire()
		return
	if kind == "boulder":
		_spin += delta * 9.0
		if _visual:
			_visual.rotation_degrees.x = _spin * 40.0
			_visual.rotation_degrees.z = _spin * 22.0
	_trail_acc += delta
	if _trail_acc >= 0.04:
		_trail_acc = 0.0
		var host := get_parent()
		if host is Node3D:
			CombatVfx.trail_ghost(host as Node3D, global_position, kind)
	if is_instance_valid(target) and target.alive:
		var to := target.global_position + Vector3(0, 0.8, 0)
		var dir := to - global_position
		if dir.length() < 0.35:
			_impact(target)
			_retire()
			return
		velocity = dir.normalized() * (12.5 if kind == "boulder" else 18.0)
		if dir.length() > 0.05 and absf(dir.normalized().dot(Vector3.UP)) < 0.98:
			look_at(to, Vector3.UP)
	global_position += velocity * delta


func _impact(primary: UnitActor) -> void:
	if impact_done:
		return
	impact_done = true
	var root := get_parent()
	if kind != "boulder":
		if is_instance_valid(primary) and primary.alive:
			primary.take_damage(damage)
		if root is Node3D:
			CombatVfx.projectile_impact(root as Node3D, global_position, kind)
		return
	if root == null:
		if is_instance_valid(primary) and primary.alive:
			primary.take_damage(damage)
		return
	var hit_any := false
	for child in root.get_children():
		if not child is UnitActor:
			continue
		var victim := child as UnitActor
		if not victim.alive or victim.team == team:
			continue
		var distance := victim.global_position.distance_to(global_position)
		if distance > 2.6:
			continue
		var falloff := 1.0 - 0.48 * (distance / 2.6)
		victim.take_damage(damage * falloff)
		hit_any = true
	if not hit_any and is_instance_valid(primary) and primary.alive:
		primary.take_damage(damage)
	if root is Node3D:
		CombatVfx.projectile_impact(root as Node3D, global_position, "boulder")


func _retire() -> void:
	visible = false
	set_process(false)
	if recycler.is_valid():
		recycler.call(self)
	else:
		queue_free()
