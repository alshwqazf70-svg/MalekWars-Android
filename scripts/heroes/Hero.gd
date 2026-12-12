class_name Hero
extends RefCounted

static var _missing_gear_warned: Dictionary = {}

var id: String = ""
var level: int = 1
var xp: int = 0
var gear: Dictionary = {}


func from_state(hid: String, data: Dictionary) -> void:
	id = hid
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	gear = data.get("gear", {})


func display_name() -> String:
	return Catalog.hero_name(id, "ar")


func lore() -> String:
	var h: Dictionary = Catalog.heroes.get(id, {})
	return str(h.get("lore_ar", ""))


func battle_stats() -> Dictionary:
	var h: Dictionary = Catalog.heroes.get(id, {}).duplicate()
	h["is_hero"] = true
	h["hp"] = float(h.get("hp", 200)) * (1.0 + 0.08 * float(level - 1))
	h["atk"] = float(h.get("atk", 20)) * (1.0 + 0.07 * float(level - 1))
	h["def"] = float(h.get("def", 10)) * (1.0 + 0.05 * float(level - 1))
	for slot in gear.keys():
		var uid := str(gear[slot])
		var it: Dictionary = {}
		if GameState != null:
			it = GameState.find_item(uid)
		var def_id := str(it.get("def_id", uid))
		var e: Dictionary = Catalog.equipment.get(def_id, {})
		if e.is_empty() and not _missing_gear_warned.has(uid):
			_missing_gear_warned[uid] = true
			push_warning("Hero gear uid %s resolved to no item" % uid)
		h["hp"] = float(h["hp"]) + float(e.get("hp", 0))
		h["atk"] = float(h["atk"]) + float(e.get("atk", 0))
		h["def"] = float(h["def"]) + float(e.get("def", 0))
	return h
