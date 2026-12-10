class_name ProgressRules
extends RefCounted

## Data-driven tutorial steps and feature gates. No Godot autoloads.

const TUTORIAL: Array = [
	{"id": "welcome", "text_key": "tut_welcome", "target": "", "event": "ack"},
	{"id": "tap_castle", "text_key": "tut_tap_castle", "target": "castle", "event": "open_building"},
	{"id": "build_farm", "text_key": "tut_build_farm", "target": "farm", "event": "built_farm"},
	{"id": "see_food", "text_key": "tut_see_food", "target": "", "event": "ack"},
	{"id": "done", "text_key": "tut_done", "target": "", "event": "complete"},
]


static func step_count() -> int:
	return TUTORIAL.size()


static func step_at(i: int) -> Dictionary:
	if i < 0 or i >= TUTORIAL.size():
		return {}
	return TUTORIAL[i]


static func clamp_step(i: int) -> int:
	return clampi(i, 0, TUTORIAL.size())


static func feature_open(id: String, snap: Dictionary) -> bool:
	var done := bool(snap.get("tutorial_done", false))
	var step := int(snap.get("tutorial_step", 0))
	var tutorial_ok := done or step >= 4
	match id:
		"kingdom", "settings", "build":
			return true
		"army":
			return int(snap.get("barracks", 0)) >= 1
		"campaign":
			return tutorial_ok
		"heroes":
			return int(snap.get("castle", 1)) >= 2
		"research":
			return int(snap.get("academy", 0)) >= 1
		"world":
			return tutorial_ok and int(snap.get("castle", 1)) >= 2
		"workshop":
			return int(snap.get("workshop", 0)) >= 1
		"hospital":
			return int(snap.get("hospital", 0)) >= 1
		_:
			return false


static func lock_reason(id: String) -> String:
	match id:
		"army":
			return "tut_need_barracks"
		"campaign":
			return "tut_need_intro"
		"heroes":
			return "tut_need_castle2"
		"research":
			return "tut_need_academy"
		"world":
			return "tut_need_world"
		_:
			return "locked"
