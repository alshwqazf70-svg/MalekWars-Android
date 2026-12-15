class_name EconomyMath
extends RefCounted

const RES_KEYS: PackedStringArray = ["food", "wood", "stone", "iron", "gold", "gems"]


static func empty_res() -> Dictionary:
	return {"food": 0, "wood": 0, "stone": 0, "iron": 0, "gold": 0, "gems": 0}


static func clone_res(src: Dictionary) -> Dictionary:
	var out := empty_res()
	for k in RES_KEYS:
		out[k] = int(src.get(k, 0))
	return out


static func add_res(dst: Dictionary, src: Dictionary) -> void:
	for k in RES_KEYS:
		dst[k] = int(dst.get(k, 0)) + int(src.get(k, 0))


static func sub_res(dst: Dictionary, src: Dictionary) -> void:
	for k in RES_KEYS:
		dst[k] = int(dst.get(k, 0)) - int(src.get(k, 0))


static func can_afford(have: Dictionary, cost: Dictionary) -> bool:
	for k in cost.keys():
		if int(have.get(k, 0)) < int(cost[k]):
			return false
	return true


static func scale_cost(base: Dictionary, level: int, growth: float = 1.10) -> Dictionary:
	var mul := pow(growth, max(0, level - 1))
	var out := empty_res()
	for k in RES_KEYS:
		out[k] = int(round(float(base.get(k, 0)) * mul))
	return out


static func production_for(building_id: String, level: int) -> Dictionary:
	var out := empty_res()
	if level <= 0:
		return out
	match building_id:
		"farm":
			out["food"] = 8 + level * 6
		"lumber":
			out["wood"] = 8 + level * 6
		"quarry":
			out["stone"] = 6 + level * 5
		"iron_mine":
			out["iron"] = 4 + level * 4
		"gold_mine":
			out["gold"] = 4 + level * 3
		_:
			pass
	# Apply the resource-building bonus once, retaining fractional rates.
	for k in RES_KEYS:
		out[k] = float(out[k]) * 1.2
	return out


static func storage_cap(castle_level: int, warehouse_level: int) -> Dictionary:
	var base := 4000 + castle_level * 1500 + warehouse_level * 2500
	return {
		"food": base,
		"wood": base,
		"stone": base,
		"iron": int(base * 0.7),
		"gold": int(base * 0.6),
		"gems": 999999,
	}


static func clamp_res(res: Dictionary, cap: Dictionary) -> void:
	for k in RES_KEYS:
		if k == "gems":
			continue
		res[k] = clampi(int(res.get(k, 0)), 0, int(cap.get(k, 999999)))


static func build_seconds(level: int, speed_bonus: float) -> int:
	var raw: float = 12.0 + float(level) * 14.0
	return maxi(4, int(raw / maxf(0.25, 1.0 + speed_bonus)))


static func train_seconds(base_time: float, count: int, speed_bonus: float) -> int:
	return maxi(2, int((base_time * float(count)) / maxf(0.25, 1.0 + speed_bonus)))


static func research_seconds(level: int, speed_bonus: float) -> int:
	var raw: float = 18.0 + float(level) * 16.0
	return maxi(6, int(raw / maxf(0.25, 1.0 + speed_bonus)))


static func apply_production(res: Dictionary, per_hour: Dictionary, seconds: float, cap: Dictionary) -> void:
	var hours := seconds / 3600.0
	for k in RES_KEYS:
		if k == "gems":
			continue
		res[k] = int(res.get(k, 0)) + int(floor(float(per_hour.get(k, 0)) * hours))
	clamp_res(res, cap)
