class_name BossBrain
extends UnitBrain


func tick(delta: float) -> void:
	if unit == null or not unit.alive:
		return
	var ratio := unit.hp / maxf(1.0, unit.max_hp)
	var next_phase := 1
	if ratio <= 0.30:
		next_phase = 3
	elif ratio <= 0.66:
		next_phase = 2
	if next_phase > unit.boss_phase:
		unit.boss_phase = next_phase
		unit.buff_atk = 1.12 if next_phase == 2 else 1.32
		unit.buff_time = 999.0
		controller.call("boss_phase_changed", unit, next_phase)
	if unit.skill_cd <= 0.0 and not unit.skill.is_empty():
		controller.call("cast_skill", unit)
	super.tick(delta)
