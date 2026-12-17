extends SceneTree

const Rules := preload("res://scripts/world/WorldRaidRules.gd")
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("WORLD_RAID_RULES_FAILED: " + message)


func _run() -> void:
	var catalog = root.get_node("Catalog")
	var seen := {}
	for sequence in range(3):
		var previous_total := 0
		for level in range(2, 11):
			var raid: Dictionary = Rules.plan(level, sequence)
			check(raid == Rules.plan(level, sequence), "raid planning is deterministic")
			var enemy: Dictionary = raid.get("enemy", {})
			var total := 0
			for id in enemy:
				check(catalog.units.has(id) and int(enemy[id]) > 0, "each raid unit exists and has positive count")
				total += int(enemy[id])
			check(total >= previous_total and total <= 50, "troop budget is bounded and nondecreasing across castle tiers")
			previous_total = total
			var reward: Dictionary = raid.get("reward", {})
			check(int(reward.get("gold", 0)) == 40 + level * 10 and int(reward.get("wood", 0)) == 40 + level * 10, "reward follows its disclosed tier formula")
			check(not str(raid.get("name_ar", "")).is_empty(), "faction has a visible name")
		seen[str(Rules.plan(2, sequence).get("kind", ""))] = true
	check(seen.size() == 3, "rotation has three distinct factions")
	check(Rules.plan(1, 0) == Rules.plan(2, 0) and Rules.plan(100, 0) == Rules.plan(10, 0), "out-of-range castle tiers are clamped")
	check(Rules.plan(5, 3) == Rules.plan(5, 0), "rotation repeats only after all factions")
	check(is_equal_approx(Rules.travel_fraction("warning", 1900.0, 1000.0), 0.0) and is_equal_approx(Rules.travel_fraction("warning", 1900.0, 1450.0), 0.5), "visible raid progress follows its real warning timer")
	check(is_equal_approx(Rules.travel_fraction("warning", 1900.0, 2200.0), 1.0) and is_equal_approx(Rules.travel_fraction("ready", 1900.0, 2200.0), 1.0), "raid marker stops at the kingdom when ready")
	print("WORLD_RAID_RULES_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("WORLD_RAID_RULES_PASSED")
	quit(0 if failures == 0 else 1)
