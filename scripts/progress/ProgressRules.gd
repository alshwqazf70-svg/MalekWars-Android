class_name ProgressRules
extends RefCounted

## Data-driven tutorial steps and feature gates. No Godot autoloads.

const TUTORIAL: Array = [
	{"id": "tap_castle", "text_key": "tut_tap_castle", "target": "castle", "event": "open_building"},
	{"id": "build_farm", "text_key": "tut_build_farm", "target": "farm", "event": "level_ready", "min_level": 1},
	{"id": "open_farm", "text_key": "tut_open_farm", "target": "farm", "event": "open_building"},
	{"id": "build_barracks", "text_key": "tut_build_barracks", "target": "barracks", "event": "level_ready", "min_level": 1},
	{"id": "train_first_army", "text_key": "tut_train_swords", "target": "barracks", "tab": "army", "event": "army_ready", "unit": "swordsman", "min_count": 6},
	{"id": "open_campaign", "text_key": "tut_open_campaign", "tab": "campaign", "event": "tab"},
	{"id": "win_first", "text_key": "tut_win_first", "event": "battle_win", "stage": "c1s1"},
	{"id": "open_heroes", "text_key": "tut_open_heroes", "tab": "heroes", "event": "tab"},
	{"id": "equip_gear", "text_key": "tut_equip_gear", "tab": "heroes", "event": "equip"},
	{"id": "upgrade_castle", "text_key": "tut_upgrade_castle", "target": "castle", "event": "level_ready", "min_level": 2},
	{"id": "expand_academy_district", "text_key": "tut_expand_academy", "target": "castle", "event": "district_ready", "min_district": 4},
	{"id": "build_academy", "text_key": "tut_build_academy", "target": "academy", "event": "level_ready", "min_level": 1},
	{"id": "start_research", "text_key": "tut_start_research", "target": "academy", "tab": "research", "event": "research"},
	{"id": "open_world", "text_key": "tut_open_world", "tab": "world", "event": "tab"},
]

const QUESTS: Array = [
	{"id": "q_farm", "text_key": "quest_farm", "event": "level_ready", "target": "farm", "min_level": 1, "reward": {"food": 80, "wood": 40}},
	{"id": "q_barracks", "text_key": "quest_barracks", "event": "level_ready", "target": "barracks", "min_level": 1, "reward": {"gold": 40, "food": 40}},
	{"id": "q_train", "text_key": "quest_train", "event": "train", "reward": {"gold": 30, "iron": 10}},
	{"id": "q_c1s1", "text_key": "quest_c1s1", "event": "battle_win", "stage": "c1s1", "reward": {"wood": 80, "gold": 50, "xp": 20}},
	{"id": "q_research", "text_key": "quest_research", "event": "research", "reward": {"gold": 45, "iron": 20, "xp": 15}},
	{"id": "q_world_gather", "text_key": "quest_world_gather", "event": "gather", "reward": {"gold": 30, "food": 30}},
	{"id": "q_manual_gather", "text_key": "quest_manual_gather", "event": "manual_gather", "need": 30, "reward": {"gold": 20, "wood": 40}},
]

const DAILY: Array = [
	{"id": "d_train", "text_key": "daily_train", "event": "train", "reward": {"gold": 25, "food": 40}},
	{"id": "d_upgrade", "text_key": "daily_upgrade", "event": "level_ready", "reward": {"wood": 40, "stone": 20}},
	{"id": "d_battle", "text_key": "daily_battle", "event": "battle_win", "reward": {"gold": 35, "iron": 15}},
	{"id": "d_research", "text_key": "daily_research", "event": "research", "reward": {"gold": 20, "stone": 20}},
	{"id": "d_world_gather", "text_key": "daily_world_gather", "event": "gather", "reward": {"wood": 25}},
	{"id": "d_manual_gather", "text_key": "daily_manual_gather", "event": "manual_gather", "need": 40, "reward": {"gold": 25}},
	{"id": "d_harvest", "text_key": "daily_harvest", "event": "harvest", "need": 3, "reward": {"food": 60}},
	{"id": "d_arrange", "text_key": "daily_arrange", "event": "build_move", "need": 1, "reward": {"stone": 40}},
]


static func step_count() -> int:
	return TUTORIAL.size()


static func step_at(i: int) -> Dictionary:
	if i < 0 or i >= TUTORIAL.size():
		return {}
	return TUTORIAL[i]


static func clamp_step(i: int) -> int:
	return clampi(i, 0, TUTORIAL.size())


static func step_index(id: String) -> int:
	for i in TUTORIAL.size():
		if str(TUTORIAL[i].get("id", "")) == id:
			return i
	return -1


static func reached(snap: Dictionary, id: String) -> bool:
	if bool(snap.get("tutorial_done", false)):
		return true
	var idx := step_index(id)
	if idx < 0:
		return false
	return int(snap.get("tutorial_step", 0)) > idx


static func feature_open(id: String, snap: Dictionary) -> bool:
	match id:
		"kingdom", "settings", "build":
			return true
		"army":
			return int(snap.get("barracks", 0)) >= 1
		"campaign":
			return int(snap.get("barracks", 0)) >= 1
		"heroes":
			return int(snap.get("c1s1_stars", 0)) >= 1
		"research":
			return int(snap.get("academy", 0)) >= 1
		"world":
			return int(snap.get("c1s1_stars", 0)) >= 1 and int(snap.get("castle", 1)) >= 2
		"workshop":
			return int(snap.get("workshop", 0)) >= 1
		"hospital":
			return int(snap.get("hospital", 0)) >= 1
		"quests":
			return true
		_:
			return false


static func lock_reason(id: String) -> String:
	match id:
		"army":
			return "tut_need_barracks"
		"campaign":
			return "tut_need_barracks"
		"heroes":
			return "tut_need_first_win"
		"research":
			return "tut_need_academy"
		"world":
			return "tut_need_world"
		_:
			return "locked_feature"
