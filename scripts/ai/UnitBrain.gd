class_name UnitBrain
extends RefCounted

var unit: UnitActor
var allies: Array
var enemies: Array
var controller: Node


func _init(u: UnitActor, a: Array, e: Array, c: Node) -> void:
	unit = u
	allies = a
	enemies = e
	controller = c


func tick(delta: float) -> void:
	if unit == null or not unit.alive:
		return
	if unit.target == null or not is_instance_valid(unit.target) or not unit.target.alive:
		unit.target = _nearest(enemies)
	if unit.target == null:
		unit.state = UnitActor.ST_MOVE if unit.global_position.distance_to(unit.rally) > 0.6 else UnitActor.ST_IDLE
		_move_to(unit.rally, delta)
		return
	var dist := unit.global_position.distance_to(unit.target.global_position)
	var engage := unit.attack_range
	# Player units honor rally if far from it and not already in melee
	if unit.team == 0 and unit.rally != Vector3.ZERO:
		var rd := unit.global_position.distance_to(unit.rally)
		if rd > 6.0 and dist > engage * 1.2:
			unit.state = UnitActor.ST_MOVE
			_move_to(unit.rally, delta)
			return
	if dist > engage:
		unit.state = UnitActor.ST_MOVE
		_move_to(unit.target.global_position, delta)
	else:
		unit.look_flat(unit.target.global_position)
		if unit.can_attack():
			unit.begin_attack()
			controller.call("resolve_attack", unit, unit.target)
		else:
			unit.state = UnitActor.ST_ATTACK


func _move_to(dest: Vector3, delta: float) -> void:
	var p := Vector3(dest.x, 0, dest.z)
	var here := Vector3(unit.global_position.x, 0, unit.global_position.z)
	var d := p - here
	if d.length() < 0.12:
		return
	unit.look_flat(dest)
	var step := d.normalized() * unit.move_speed * delta
	if step.length() > d.length():
		step = d
	unit.global_position += Vector3(step.x, 0, step.z)
	unit.global_position.y = 0


func _nearest(pool: Array) -> UnitActor:
	var best: UnitActor = null
	var best_d := 1e9
	for u in pool:
		if u == null or not is_instance_valid(u) or not u.alive:
			continue
		var d := unit.global_position.distance_squared_to(u.global_position)
		if d < best_d:
			best_d = d
			best = u
	return best
