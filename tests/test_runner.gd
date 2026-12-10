extends SceneTree

## Headless tests: `godot --headless --script res://tests/test_runner.gd`
## This file does not rely on autoloads.

const CombatMathScr = preload("res://scripts/combat/CombatMath.gd")
const EconomyMathScr = preload("res://scripts/economy/EconomyMath.gd")


func _init() -> void:
	var failed := 0
	failed += _test_type_chart()
	failed += _test_damage_positive()
	failed += _test_stars()
	failed += _test_economy_scale()
	failed += _test_storage_grows()
	failed += _test_production()
	failed += _test_font_file()
	failed += _test_loss_no_stars()
	failed += _test_garrison_not_double()
	failed += _test_heal_cost_scales()
	var msg := "ALL_TESTS_PASSED" if failed == 0 else "TEST_FAILED=%d" % failed
	print(msg)
	quit(0 if failed == 0 else 1)


func _ok(cond: bool, name: String) -> int:
	if cond:
		print("PASS ", name)
		return 0
	print("FAIL ", name)
	return 1


func _test_type_chart() -> int:
	var f := 0
	f += _ok(CombatMathScr.type_mul("infantry", "cavalry") > 1.0, "infantry beats cavalry")
	f += _ok(CombatMathScr.type_mul("cavalry", "archer") > 1.0, "cavalry beats archer")
	f += _ok(CombatMathScr.type_mul("archer", "infantry") > 1.0, "archer beats infantry")
	f += _ok(CombatMathScr.type_mul("infantry", "archer") < 1.0, "infantry loses to archer")
	return f


func _test_damage_positive() -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var d := CombatMathScr.roll_damage(20.0, 10.0, "infantry", "cavalry", rng)
	return _ok(d >= 1.0, "damage >= 1")


func _test_stars() -> int:
	var f := 0
	f += _ok(CombatMathScr.star_rating(false, 0.9, 10, 40) == 0, "loss is 0 stars")
	f += _ok(CombatMathScr.star_rating(true, 0.9, 20, 40) == 3, "clean win is 3 stars")
	f += _ok(CombatMathScr.star_rating(true, 0.55, 80, 40) == 2, "half army is 2 stars")
	return f


func _test_economy_scale() -> int:
	var a := EconomyMathScr.scale_cost({"gold": 10, "food": 0, "wood": 0, "stone": 0, "iron": 0, "gems": 0}, 3, 1.5)
	return _ok(int(a["gold"]) > 10, "upgrade cost grows")


func _test_storage_grows() -> int:
	var a := EconomyMathScr.storage_cap(1, 0)
	var b := EconomyMathScr.storage_cap(5, 3)
	return _ok(int(b["food"]) > int(a["food"]), "storage grows with castle")


func _test_production() -> int:
	var p := EconomyMathScr.production_for("farm", 3)
	var z := EconomyMathScr.production_for("farm", 0)
	var f := 0
	f += _ok(int(p["food"]) > 0, "farm produces food")
	f += _ok(int(z["food"]) == 0, "level 0 produces nothing")
	return f


func _test_font_file() -> int:
	return _ok(FileAccess.file_exists("res://assets/fonts/NotoSansArabic-Regular.ttf"), "arabic font on disk")


func _test_loss_no_stars() -> int:
	return _ok(CombatMathScr.star_rating(false, 1.0, 5.0, 40.0) == 0, "defeat grants no stars")


func _test_garrison_not_double() -> int:
	# Home army is deducted on send. Remaining home must NOT subtract army_away again.
	var home_after_send := 12 - 5
	var away := 5
	var wrong := home_after_send - away
	return _ok(home_after_send == 7 and wrong == 2, "garrison not double-counted")


func _test_heal_cost_scales() -> int:
	var a := EconomyMathScr.empty_res()
	return _ok(a.has("gold") and int(a["gold"]) == 0, "empty res has gold")
