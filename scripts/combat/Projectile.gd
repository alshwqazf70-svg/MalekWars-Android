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
var in_pool: bool = false
var _trail_acc: float = 0.0
var _spin: float = 0.0
var _visual: Node3D
var _visuals: Dictionary = {}
var battle: Node = null


func launch(p_kind: String, p_team: int, p_damage: float, p_target: UnitActor, origin: Vector3) -> void:
	if _visual == null or not is_instance_valid(_visual):
		_build_visuals()
	kind = p_kind
	team = p_team
	damage = p_damage
	target = p_target
	life = 2.6 if kind == "boulder" else 2.2
	impact_done = false
	in_pool = false
	_trail_acc = 0.0
	_spin = 0.0
	velocity = Vector3.ZERO
	_set_visual_kind(kind)
	visible = true
	set_process(true)
	global_position = origin
	if is_instance_valid(target) and target.alive:
		var initial_aim := target.global_position + Vector3(0, 0.8, 0) - origin
		if initial_aim.length() > 0.05:
			var initial_direction := initial_aim.normalized()
			velocity = initial_direction * (12.5 if kind == "boulder" else 18.0)
			if absf(initial_direction.dot(Vector3.UP)) < 0.98:
				look_at(global_position + initial_direction, Vector3.UP)


func _ready() -> void:
	if _visual == null:
		_build_visuals()
	set_process(false)


func _build_visuals() -> void:
	_visual = Node3D.new()
	_visual.name = "bolt"
	add_child(_visual)
	_build_arrow_visual()
	_build_magic_visual()
	_build_boulder_visual()
	_set_visual_kind(kind)


func _build_arrow_visual() -> void:
	var arrow := Node3D.new()
	arrow.name = "arrow_visual"
	_visual.add_child(arrow)
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.022
	cyl.bottom_radius = 0.022
	cyl.height = 0.62
	shaft.mesh = cyl
	shaft.rotation_degrees.x = 90.0
	shaft.material_override = MeshFactory.mat(Color(0.48, 0.29, 0.12), 0.02, 0.78)
	arrow.add_child(shaft)
	var tip := MeshInstance3D.new()
	tip.name = "tip"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.052
	cone.height = 0.18
	tip.mesh = cone
	tip.position.z = -0.37
	tip.rotation_degrees.x = -90.0
	tip.material_override = MeshFactory.mat(Color(0.72, 0.76, 0.82), 0.62, 0.28)
	arrow.add_child(tip)
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.14, 0.025, 0.12)
		fin.mesh = fin_mesh
		fin.position = Vector3(side * 0.045, 0.0, 0.23)
		fin.rotation_degrees.y = side * 24.0
		fin.material_override = MeshFactory.mat(Color(0.16, 0.42, 0.34), 0.0, 0.82)
		arrow.add_child(fin)
	_visuals["arrow"] = arrow


func _build_magic_visual() -> void:
	var magic := Node3D.new()
	magic.name = "magic_visual"
	_visual.add_child(magic)
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	core.mesh = sphere
	core.material_override = MeshFactory.mat(Color(0.58, 0.82, 1.0), 0.0, 0.22, Color(0.35, 0.62, 1.0))
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	magic.add_child(core)
	var halo := MeshInstance3D.new()
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.24
	halo_mesh.height = 0.48
	halo.mesh = halo_mesh
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.38, 0.68, 1.0, 0.28)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.3, 0.55, 1.0)
	halo_mat.emission_energy_multiplier = 1.8
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	magic.add_child(halo)
	var orbit := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.25
	ring.outer_radius = 0.29
	orbit.mesh = ring
	orbit.rotation_degrees = Vector3(25, 0, 0)
	orbit.material_override = MeshFactory.mat(Color(0.42, 0.78, 1.0), 0.0, 0.3, Color(0.25, 0.55, 1.0))
	orbit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	magic.add_child(orbit)
	_visuals["magic"] = magic


func _build_boulder_visual() -> void:
	var boulder := Node3D.new()
	boulder.name = "boulder_visual"
	_visual.add_child(boulder)
	var rock := MeshInstance3D.new()
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.27
	rock_mesh.height = 0.5
	rock_mesh.radial_segments = 9
	rock_mesh.rings = 6
	rock.mesh = rock_mesh
	rock.material_override = MeshFactory.mat(Color(0.38, 0.32, 0.25), 0.02, 0.94)
	boulder.add_child(rock)
	var ember := MeshInstance3D.new()
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.18
	ember_mesh.height = 0.34
	ember.mesh = ember_mesh
	ember.material_override = MeshFactory.mat(Color(1.0, 0.42, 0.1, 0.78), 0.0, 0.38, Color(1.0, 0.28, 0.04))
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boulder.add_child(ember)
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.19
	ring_mesh.outer_radius = 0.24
	ring.mesh = ring_mesh
	ring.rotation_degrees.x = 65.0
	ring.material_override = MeshFactory.mat(Color(1.0, 0.55, 0.16), 0.0, 0.35, Color(1.0, 0.32, 0.06))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boulder.add_child(ring)
	_visuals["boulder"] = boulder


func _set_visual_kind(p_kind: String) -> void:
	for key in _visuals.keys():
		var part := _visuals[key] as Node3D
		if is_instance_valid(part):
			part.visible = str(key) == p_kind
	if not _visuals.has(p_kind):
		_visuals["arrow"].visible = true


func _process(delta: float) -> void:
	if battle != null and is_instance_valid(battle) and battle.has_method("combat_delta"):
		delta = battle.combat_delta(delta)
		if delta <= 0.0:
			return
	life -= delta
	if life <= 0.0:
		_retire()
		return
	if kind == "boulder":
		_spin += delta * 9.0
		var boulder_visual := _visuals.get("boulder") as Node3D
		if is_instance_valid(boulder_visual):
			boulder_visual.rotation_degrees = Vector3(_spin * 40.0, _spin * 28.0, _spin * 22.0)
	_trail_acc += delta
	var trail_step := CombatVfx.trail_interval()
	if _trail_acc >= trail_step:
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
	else:
		target = null
		# Keep the last valid heading if the target dies mid-flight. A shot that
		# never had a target must retire instead of remaining motionless.
		if velocity.length_squared() <= 0.001:
			_retire()
			return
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
	if in_pool:
		return
	in_pool = true
	visible = false
	set_process(false)
	target = null
	velocity = Vector3.ZERO
	_trail_acc = 0.0
	if recycler.is_valid():
		recycler.call(self)
	else:
		queue_free()
