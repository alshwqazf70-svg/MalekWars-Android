class_name UnitActor
extends Node3D

const ST_IDLE := "idle"
const ST_MOVE := "move"
const ST_ATTACK := "attack"
const ST_DEAD := "dead"

var def_id: String = ""
var role: String = "infantry"
var team: int = 0
var max_hp: float = 100.0
var hp: float = 100.0
var atk: float = 10.0
var defense: float = 5.0
var move_speed: float = 3.0
var attack_range: float = 1.3
var attack_cd: float = 0.9
var attack_timer: float = 0.0
var state: String = ST_IDLE
var target: UnitActor
var rally: Vector3 = Vector3.ZERO
var is_hero: bool = false
var is_boss: bool = false
var skill: Dictionary = {}
var skill_cd: float = 0.0
var buff_atk: float = 1.0
var buff_time: float = 0.0
var shield: float = 0.0
var visual_kind: String = "swordsman"
var hp_bar: MeshInstance3D
var bob: float = 0.0
var facing: Vector3 = Vector3.FORWARD
var rng: RandomNumberGenerator
var alive: bool = true

signal died(unit: UnitActor)
signal struck(unit: UnitActor, amount: float)


func setup(p_id: String, p_team: int, stats: Dictionary, p_rng: RandomNumberGenerator) -> void:
	def_id = p_id
	team = p_team
	rng = p_rng
	role = str(stats.get("role", "infantry"))
	max_hp = float(stats.get("hp", 100))
	hp = max_hp
	atk = float(stats.get("atk", 10))
	defense = float(stats.get("def", 5))
	move_speed = float(stats.get("speed", 3))
	attack_range = float(stats.get("range", 1.3))
	visual_kind = str(stats.get("visual", p_id))
	is_hero = bool(stats.get("is_hero", false))
	is_boss = bool(stats.get("is_boss", false))
	skill = stats.get("skill", {})
	attack_cd = 0.75 if attack_range < 2.0 else 1.05
	if is_hero:
		attack_cd *= 0.9
	var vis := MeshFactory.make_unit(visual_kind, team, is_hero)
	add_child(vis)
	hp_bar = MeshFactory.make_hp_bar()
	hp_bar.position.y = 1.85 if not is_boss else 3.2
	if is_boss:
		scale = Vector3(1.35, 1.35, 1.35)
	add_child(hp_bar)
	bob = rng.randf() * TAU


func _process(delta: float) -> void:
	if not alive:
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	skill_cd = maxf(0.0, skill_cd - delta)
	if buff_time > 0.0:
		buff_time -= delta
		if buff_time <= 0.0:
			buff_atk = 1.0
	bob += delta * (8.0 if state == ST_MOVE else 3.0)
	if state == ST_MOVE:
		var vis := get_child(0)
		if vis is Node3D:
			(vis as Node3D).position.y = absf(sin(bob)) * 0.06


func set_rally(p: Vector3) -> void:
	rally = p
	if alive and state != ST_ATTACK:
		state = ST_MOVE


func look_flat(to: Vector3) -> void:
	var p := Vector3(to.x, global_position.y, to.z)
	if global_position.distance_to(p) < 0.08:
		return
	look_at(p, Vector3.UP)


func take_damage(amount: float) -> void:
	if not alive:
		return
	if shield > 0.0:
		var use := minf(shield, amount)
		shield -= use
		amount -= use
	hp -= amount
	_refresh_bar()
	struck.emit(self, amount)
	if hp <= 0.0:
		_die()


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)
	_refresh_bar()


func _refresh_bar() -> void:
	if hp_bar == null:
		return
	var r := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	hp_bar.scale = Vector3(r, 1, 1)
	hp_bar.material_override = MeshFactory.mat(Color(0.75 - r * 0.5, 0.15 + r * 0.65, 0.12), 0.0, 0.45)


func _die() -> void:
	alive = false
	state = ST_DEAD
	hp = 0
	rotation_degrees.z = 80
	if hp_bar:
		hp_bar.visible = false
	died.emit(self)
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35)
	tw.tween_callback(queue_free)


func can_attack() -> bool:
	return alive and attack_timer <= 0.0


func begin_attack() -> void:
	attack_timer = attack_cd
	state = ST_ATTACK
