class_name BossBrain
extends UnitBrain


func tick(delta: float) -> void:
	if unit == null or not unit.alive:
		return
	if unit.hp / unit.max_hp < 0.32:
		unit.buff_atk = 1.25
	if unit.skill_cd <= 0.0 and unit.skill.size() > 0:
		unit.skill_cd = float(unit.skill.get("cooldown", 10.0))
		controller.call("cast_skill", unit)
	super.tick(delta)
