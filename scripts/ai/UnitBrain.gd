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
		unit.target = _select_target()
	if unit.target == null:
		var home := unit.formation_slot if unit.has_formation_slot else unit.rally
		unit.state = UnitActor.ST_MOVE if unit.global_position.distance_to(home) > 0.6 else UnitActor.ST_IDLE
		_move_to(home, delta)
		return

	var target_pos := unit.target.global_position
	var to_target := target_pos - unit.global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var ranged := unit.attack_range > 2.2 and unit.role in ["archer", "magic", "siege"]
	var engage := unit.attack_range

	# Ranged troops keep a firing lane instead of charging into melee.
	if ranged:
		var ideal := maxf(2.2, engage * (0.76 if unit.role != "siege" else 0.86))
		var minimum := maxf(1.8, ideal * 0.58)
		if dist > engage * 0.94:
			unit.state = UnitActor.ST_MOVE
			_move_to(_ranged_position(target_pos, ideal), delta)
			return
		if dist < minimum:
			unit.state = UnitActor.ST_MOVE
			var away := -to_target.normalized() if dist > 0.05 else Vector3(-1, 0, 0)
			var retreat := unit.global_position + away * (minimum - dist + 1.2)
			if unit.has_formation_slot:
				retreat = unit.formation_slot + away * 1.2
			_move_to(retreat, delta)
			return
	else:
		# Give every melee fighter a stable ring slot around its target. This
		# avoids the single-point pile-up that causes soldiers to clip together.
		var melee_spot := _melee_position(target_pos)
		var slot_distance := unit.global_position.distance_to(melee_spot)
		if dist > engage or slot_distance > maxf(0.42, engage * 0.30):
			unit.state = UnitActor.ST_MOVE
			_move_to(melee_spot, delta)
			return

	unit.turn_toward(target_pos, delta)
	if unit.can_attack():
		unit.begin_attack()
		controller.call("resolve_attack", unit, unit.target)
	else:
		unit.state = UnitActor.ST_ATTACK


func _ranged_position(target_pos: Vector3, distance: float) -> Vector3:
	var away := (unit.formation_slot if unit.has_formation_slot else unit.global_position) - target_pos
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(-1 if unit.team == 0 else 1, 0, 0)
	var dest := target_pos + away.normalized() * distance
	if unit.has_formation_slot:
		dest.z = lerpf(dest.z, unit.formation_slot.z, 0.24)
	return Vector3(dest.x, 0, dest.z)


func _melee_position(target_pos: Vector3) -> Vector3:
	# Derive a stable engagement angle from each soldier's assigned formation
	# lane, so large groups distribute around a defender without duplicate IDs.
	var anchor := unit.formation_slot if unit.has_formation_slot else unit.global_position
	var lane := anchor - target_pos
	lane.y = 0.0
	if lane.length_squared() < 0.04:
		var fallback_angle := TAU * float(unit.get_instance_id() % 24) / 24.0
		lane = Vector3(cos(fallback_angle), 0.0, sin(fallback_angle))
	var angle := atan2(lane.z, lane.x)
	if unit.team != 0:
		angle += 0.08
	var radius := clampf(unit.attack_range * 0.68, 0.82, 1.28)
	if unit.role == "cavalry":
		radius = maxf(radius, 1.48)
	var offset := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	return Vector3(target_pos.x + offset.x, 0.0, target_pos.z + offset.z)


func _move_to(dest: Vector3, delta: float) -> void:
	var p := Vector3(dest.x, 0, dest.z)
	if controller != null and controller.has_method("navigate_unit"):
		if bool(controller.call("navigate_unit", unit, p, delta)):
			return
	if controller != null and controller.has_method("navigation_destination"):
		p = controller.call("navigation_destination", unit, p)
	# Small, continuously updated steering offset keeps moving units from
	# occupying the same footprint without destroying their assigned lanes.
	var separation := _separation_vector()
	if separation.length_squared() > 0.0001:
		p += separation * 0.72
	var here := Vector3(unit.global_position.x, 0, unit.global_position.z)
	var d := p - here
	if d.length() < 0.12:
		unit.stop_moving(delta)
		return
	# Footing matters: roads speed troops up, marsh and rock slow them down.
	var scale := 1.0
	if controller != null and controller.has_method("terrain_speed_scale"):
		scale = float(controller.call("terrain_speed_scale", unit))
	unit.move_towards_point(p, delta, scale)


func _separation_vector() -> Vector3:
	if unit == null:
		return Vector3.ZERO
	var desired_gap: float = 1.18 if unit.role != "cavalry" else 1.72
	var push := Vector3.ZERO
	for ally_ref in allies:
		# Army arrays can briefly retain freed units after a death/removal.
		# Validate the Variant before casting it to a typed object reference.
		if ally_ref == null or not is_instance_valid(ally_ref):
			continue
		var ally := ally_ref as UnitActor
		if ally == null or ally == unit or not ally.alive or ally.is_structure:
			continue
		var away: Vector3 = unit.global_position - ally.global_position
		away.y = 0.0
		var distance: float = away.length()
		if distance >= desired_gap:
			continue
		if distance < 0.001:
			# Stable tie-breaker for exact overlaps; avoids random frame-to-frame jitter.
			var angle := TAU * float(unit.get_instance_id() % 16) / 16.0
			away = Vector3(cos(angle), 0.0, sin(angle))
		else:
			away /= distance
		push += away * (1.0 - distance / desired_gap)
	if push.length_squared() > 1.0:
		push = push.normalized()
	return push


func _select_target() -> UnitActor:
	var best: UnitActor = null
	var best_score := INF
	var attacker_kind := _kind_at(unit.global_position)
	for candidate in enemies:
		if candidate == null or not is_instance_valid(candidate) or not candidate.alive:
			continue
		# Concealment: units hidden in forest are only spotted at close range,
		# unless the attacker is standing in the trees itself.
		if not TerrainRules.can_target(unit.global_position, candidate.global_position, _kind_at(candidate.global_position), attacker_kind):
			continue
		var distance_sq := unit.global_position.distance_squared_to(candidate.global_position)
		var priority := 1.0
		if candidate.is_structure:
			if unit.role == "siege":
				priority = 5.5 if unit.def_id == "ram" and candidate.def_id == "gate" else 2.35
			else:
				# Keep the frontline focused on living defenders; siege engines
				# are responsible for opening the breach.
				priority = 0.12
		elif unit.role == "cavalry" and candidate.role in ["archer", "siege", "magic"]:
			priority = 1.75
		elif unit.role == "archer" and candidate.role in ["siege", "magic", "archer"]:
			priority = 1.45
		elif unit.role == "siege" and (candidate.is_boss or candidate.is_hero):
			priority = 1.55
		elif unit.role == "infantry" and candidate.role in ["cavalry", "monster"]:
			priority = 1.18
		if unit.role == "infantry" and not candidate.is_structure:
			priority = maxf(priority, _guard_priority(candidate))
		var score := distance_sq / priority
		if score < best_score:
			best_score = score
			best = candidate

	return best


func _kind_at(pos: Vector3) -> int:
	if controller != null and controller.has_method("terrain_kind_at"):
		return int(controller.call("terrain_kind_at", pos.x, pos.z))
	return TerrainRules.Kind.PLAIN


func _guard_priority(candidate: UnitActor) -> float:
	# Infantry and shield troops intercept enemies threatening nearby ranged allies.
	var priority := 1.0
	for ally in allies:
		if ally == null or ally == unit or not is_instance_valid(ally) or not ally.alive:
			continue
		if ally.attack_range <= 2.2 or ally.role not in ["archer", "magic", "siege"]:
			continue
		var threat_distance := candidate.global_position.distance_to(ally.global_position)
		if threat_distance <= 3.8:
			priority = maxf(priority, 9.0 - threat_distance * 0.55)
	return priority
