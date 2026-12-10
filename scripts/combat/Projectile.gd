class_name Projectile
extends Node3D

var velocity: Vector3 = Vector3.ZERO
var target: UnitActor
var damage: float = 10.0
var life: float = 2.2
var team: int = 0
var kind: String = "arrow"


func _ready() -> void:
	var mi := MeshInstance3D.new()
	if kind == "magic":
		var s := SphereMesh.new()
		s.radius = 0.12
		s.height = 0.24
		mi.mesh = s
		mi.material_override = MeshFactory.mat(Color(0.45, 0.7, 1.0), 0.0, 0.3, Color(0.3, 0.5, 1.0))
	elif kind == "boulder":
		var s := SphereMesh.new()
		s.radius = 0.22
		s.height = 0.44
		mi.mesh = s
		mi.material_override = MeshFactory.mat(Color(0.4, 0.38, 0.34))
	else:
		var b := BoxMesh.new()
		b.size = Vector3(0.06, 0.06, 0.42)
		mi.mesh = b
		mi.material_override = MeshFactory.mat(Color(0.55, 0.38, 0.16))
	add_child(mi)


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if is_instance_valid(target) and target.alive:
		var to := target.global_position + Vector3(0, 0.8, 0)
		var dir := (to - global_position)
		if dir.length() < 0.35:
			target.take_damage(damage)
			queue_free()
			return
		velocity = dir.normalized() * 18.0
		if dir.length() > 0.05 and absf(dir.normalized().dot(Vector3.UP)) < 0.98:
			look_at(to, Vector3.UP)
	global_position += velocity * delta
