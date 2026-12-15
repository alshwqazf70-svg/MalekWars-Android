class_name WorldRaidRules
extends RefCounted

const WARNING_SECONDS := 900.0


static func travel_fraction(status: String, arrive: float, current_time: float) -> float:
	if status == "warning":
		return clampf((current_time - (arrive - WARNING_SECONDS)) / WARNING_SECONDS, 0.0, 1.0)
	return 1.0 if status == "ready" else 0.0


# Fixed castle-tier budgets: training more troops never increases incoming raid
# strength, so a player is not punished for recruiting or leaving soldiers home.
# These authored budgets are bounds for testing, not proof of play balance.
static func plan(castle_level: int, sequence: int) -> Dictionary:
	var level := clampi(castle_level, 2, 10)
	var kind := posmod(sequence, 3)
	var enemy := {}
	var label := ""
	match kind:
		0:
			label = "قطاع الطرق"
			enemy = {"bandit": 6 + level * 2, "archer": maxi(2, level)}
			if level >= 4:
				enemy["spearman"] = level
		1:
			label = "غزاة السهول"
			enemy = {"bandit": 5 + level * 2, "spearman": 2 + level}
			if level >= 4:
				enemy["rider"] = maxi(1, floori(float(level) / 2.0))
		_:
			label = "قطيع البراري"
			enemy = {"wolf": 6 + level * 2, "spider": maxi(2, level)}
			if level >= 7:
				enemy["giant"] = 1
	if level >= 5 and kind != 2:
		enemy["ram"] = maxi(1, floori(float(level) / 3.0))
	return {
		"kind": ["bandits", "raiders", "beasts"][kind],
		"name_ar": label,
		"enemy": enemy,
		"reward": {"gold": 40 + level * 10, "wood": 40 + level * 10},
	}
