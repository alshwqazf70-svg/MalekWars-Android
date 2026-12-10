extends Node

signal unlocks_changed


func snapshot() -> Dictionary:
	return {
		"tutorial_done": GameState.tutorial_done,
		"tutorial_step": GameState.tutorial_step,
		"castle": GameState.building_level("castle"),
		"barracks": GameState.building_level("barracks"),
		"academy": GameState.building_level("academy"),
		"workshop": GameState.building_level("workshop"),
		"hospital": GameState.building_level("hospital"),
		"farm": GameState.building_level("farm"),
	}


func is_open(id: String) -> bool:
	return ProgressRules.feature_open(id, snapshot())


func reason(id: String) -> String:
	return Loc.t(ProgressRules.lock_reason(id))


func refresh() -> void:
	unlocks_changed.emit()
