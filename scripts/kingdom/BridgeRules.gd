class_name BridgeRules
extends RefCounted

# A deliberately bounded timber crossing. Placement, navigation, rendering and
# save validation all use this geometry; no separate decorative crossing mask.
const MIN_LENGTH := 6.0
const MAX_LENGTH := 18.0
const WIDTH := 3.6
const BASE_WOOD := 40
const WOOD_PER_METRE := 18
const SECONDS_PER_METRE := 1.4
const MAX_BRIDGES := 12

static func cost(length: float) -> int:
	return BASE_WOOD + ceili(length * WOOD_PER_METRE)

static func endpoint(record: Dictionary, side: float) -> Vector3:
	return Vector3(float(record.x), 0, float(record.z)) + Vector3(side * float(record.length) * 0.5, 0, 0).rotated(Vector3.UP, float(record.yaw))

static func local_point(record: Dictionary, point: Vector3) -> Vector3:
	return (point - Vector3(float(record.x), 0, float(record.z))).rotated(Vector3.UP, -float(record.yaw))

static func contains(record: Dictionary, point: Vector3, inset := 0.0) -> bool:
	var local := local_point(record, point)
	return absf(local.x) <= float(record.length) * 0.5 + maxf(0.01, -inset) and absf(local.z) <= WIDTH * 0.5 - inset

static func surface_height(record: Dictionary, point: Vector3) -> float:
	var along := local_point(record, point).x + float(record.length) * 0.5
	var length := float(record.length)
	if along <= length * 0.5:
		return lerpf(float(record.bank_a), float(record.deck_y), clampf(along / (length * 0.5), 0, 1))
	return lerpf(float(record.deck_y), float(record.bank_b), clampf((along - length * 0.5) / (length * 0.5), 0, 1))

static func propose(z: float, yaw: float, planner) -> Dictionary:
	# Follow the existing blocked shoreline, including its safety dilation. The
	# player chooses a row and a small oblique angle; endpoints snap to dry banks.
	var center := Vector3(TerrainFactory.kingdom_river_x(z), 0, z)
	var direction := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var ends: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		var bank := Vector3.INF
		for step in range(12, 46):
			var p: Vector3 = center + direction * side * float(step) * 0.25
			var clear := true
			for offset in [-1.0, 0.0, 1.0]:
				var edge := p + Vector3(0, 0, offset).rotated(Vector3.UP, yaw)
				clear = clear and planner.is_walkable(edge) and planner.is_walkable(edge + direction * side)
			if clear:
				bank = p + direction * side * 0.75
				break
		ends.append(bank)
	if not ends[0].is_finite() or not ends[1].is_finite():
		return {}
	var midpoint := (ends[0] + ends[1]) * 0.5
	var a := TerrainFactory.visual_height_at(ends[0].x, ends[0].z, "kingdom")
	var b := TerrainFactory.visual_height_at(ends[1].x, ends[1].z, "kingdom")
	# A timber abutment seats across the full deck width, not only its centre.
	# Otherwise a transverse bank slope amplifies a corner into a false high arch.
	for offset in [-1.4, 0.0, 1.4]:
		var edge_a := ends[0] + Vector3(0, 0, offset).rotated(Vector3.UP, yaw)
		var edge_b := ends[1] + Vector3(0, 0, offset).rotated(Vector3.UP, yaw)
		a = maxf(a, TerrainFactory.visual_height_at(edge_a.x, edge_a.z, "kingdom"))
		b = maxf(b, TerrainFactory.visual_height_at(edge_b.x, edge_b.z, "kingdom"))
	var deck := maxf(maxf(a, b), TerrainFactory.river_water_y(z) + 0.45)
	for step in range(1, 20):
		var t := float(step) / 20.0
		var p := ends[0].lerp(ends[1], t)
		var bank := a if t <= 0.5 else b
		var blend := minf(t, 1.0 - t) * 2.0
		for offset in [-1.0, 0.0, 1.0]:
			var sample := p + Vector3(0, 0, offset).rotated(Vector3.UP, yaw)
			var needed := TerrainFactory.visual_height_at(sample.x, sample.z, "kingdom") + 0.08
			if absf(sample.x - TerrainFactory.kingdom_river_x(sample.z)) < 3.0:
				needed = maxf(needed, TerrainFactory.river_water_y(sample.z) + 0.25)
			deck = maxf(deck, bank + (needed - bank) / blend)
	return {"x": midpoint.x, "z": midpoint.z, "yaw": yaw, "length": ends[0].distance_to(ends[1]), "type": "wooden", "bank_a": a, "bank_b": b, "deck_y": deck}

static func validate(record: Dictionary, planner, nodes: Array = [], existing: Dictionary = {}) -> String:
	if not geometry_valid(record):
		return "اختر عبوراً بطول ٦ إلى ١٨ متراً بين ضفتي النهر"
	var a := endpoint(record, -1)
	var b := endpoint(record, 1)
	if a.x >= TerrainFactory.kingdom_river_x(a.z) or b.x <= TerrainFactory.kingdom_river_x(b.z):
		return "يجب وصل ضفتي النهر المتقابلتين"
	for bank in [a, b]:
		for offset in [-1.0, 0.0, 1.0]:
			var p: Vector3 = bank + Vector3(0, 0, offset).rotated(Vector3.UP, float(record.yaw))
			if not planner.is_walkable(p):
				return "طرف الجسر غير متصل بضفة صالحة"
	var wet := 0
	for step in range(ceili(float(record.length) * 4.0) + 1):
		var p := a.lerp(b, minf(1.0, float(step) / (float(record.length) * 4.0)))
		var center := TerrainFactory.kingdom_river_x(p.z)
		if absf(p.x - center) < 1.0 and TerrainFactory.height_at(p.x, p.z, "kingdom") < TerrainFactory.river_water_y(p.z):
			wet += 1
		for offset in [-1.0, 0.0, 1.0]:
			var sample := p + Vector3(0, 0, offset).rotated(Vector3.UP, float(record.yaw))
			var state: String = planner.cell_state(sample)
			if state in ["blocked", "outside"]:
				return "توجد مبانٍ أو عوائق أو منحدرات في موقع الجسر"
			if TerrainFactory.visual_height_at(sample.x, sample.z, "kingdom") > surface_height(record, sample) + 0.3:
				return "الضفة مرتفعة جداً لهذا الجسر"
	if wet < 4:
		return "لا يمكن بناء الجسر على اليابسة"
	for node in nodes:
		if contains(record, node.get("pos", Vector3.ZERO), -1.1):
			return "أزل مورد الموقع أولاً أو اختر موضعاً آخر"
	for other in existing.values():
		for sample in [a, b, a.lerp(b, 0.5)]:
			if contains(other, sample, -WIDTH):
				return "يوجد جسر في هذا الموقع"
	return ""

static func geometry_valid(record: Dictionary) -> bool:
	for key in ["x", "z", "yaw", "length", "bank_a", "bank_b", "deck_y"]:
		if typeof(record.get(key)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(record[key])):
			return false
	if str(record.get("type", "")) != "wooden" or absf(float(record.yaw)) > PI / 6.0:
		return false
	if float(record.length) < MIN_LENGTH or float(record.length) > MAX_LENGTH:
		return false
	for side in [-1.0, 1.0]:
		var p := endpoint(record, side)
		if absf(p.x) > 36.5 or absf(p.z) > 36.5:
			return false
		var bank := float(record.bank_a) if side < 0 else float(record.bank_b)
		if absf(bank - TerrainFactory.visual_height_at(p.x, p.z, "kingdom")) > 1.5:
			return false
	if absf(float(record.deck_y) - float(record.bank_a)) > float(record.length) * 0.4 or absf(float(record.deck_y) - float(record.bank_b)) > float(record.length) * 0.4:
		return false
	return true

static func clean(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary or raw.size() > MAX_BRIDGES:
		return result
	for id in raw:
		var record: Variant = raw[id]
		if not record is Dictionary or not geometry_valid(record):
			continue
		if str(record.get("id", "")) != str(id) or str(id).is_empty() or str(id).length() > 80:
			continue
		if str(record.get("state", "")) not in ["building", "complete"]:
			continue
		var work: Variant = record.get("work", 0.0)
		if typeof(work) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(work)) or float(work) < 0.0:
			continue
		if float(work) > float(record.length) * SECONDS_PER_METRE + 0.01 or int(record.get("wood_paid", -1)) != cost(float(record.length)):
			continue
		if record.state == "complete" and float(work) < float(record.length) * SECONDS_PER_METRE - 0.01:
			continue
		result[str(id)] = record.duplicate(true)
	return result
