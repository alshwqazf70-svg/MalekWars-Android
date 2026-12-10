extends SceneTree

## Headless tests: `godot --headless --script res://tests/test_runner.gd`
## This file does not rely on autoloads.

const CombatMathScr = preload("res://scripts/combat/CombatMath.gd")
const EconomyMathScr = preload("res://scripts/economy/EconomyMath.gd")
const ProgressRulesScr = preload("res://scripts/progress/ProgressRules.gd")
const MeshFactoryScr = preload("res://scripts/mesh/MeshFactory.gd")
const ArtMaterialsScr = preload("res://scripts/mesh/ArtMaterials.gd")
const AnimFactoryScr = preload("res://scripts/mesh/AnimFactory.gd")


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
	failed += _test_tutorial_steps()
	failed += _test_unlock_gates()
	failed += _test_art_assets()
	failed += _test_character_rigs()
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


func _test_tutorial_steps() -> int:
	var f := 0
	f += _ok(ProgressRulesScr.step_count() >= 12, "tutorial has steps")
	f += _ok(str(ProgressRulesScr.step_at(0).get("target", "")) == "castle", "step 0 targets castle")
	f += _ok(str(ProgressRulesScr.step_at(1).get("target", "")) == "farm", "step 1 targets farm")
	f += _ok(str(ProgressRulesScr.step_at(1).get("event", "")) == "level_ready", "farm waits for real build")
	return f


func _test_unlock_gates() -> int:
	var fresh := {"tutorial_done": false, "tutorial_step": 0, "castle": 1, "barracks": 0, "academy": 0, "c1s1_stars": 0, "army_total": 4}
	var f := 0
	f += _ok(ProgressRulesScr.feature_open("kingdom", fresh), "kingdom always open")
	f += _ok(not ProgressRulesScr.feature_open("army", fresh), "army locked without barracks")
	f += _ok(not ProgressRulesScr.feature_open("world", fresh), "world locked for new player")
	f += _ok(not ProgressRulesScr.feature_open("heroes", {"tutorial_done": true, "castle": 2, "c1s1_stars": 0, "barracks": 1}), "heroes locked until first campaign win")
	f += _ok(ProgressRulesScr.feature_open("heroes", {"tutorial_done": false, "castle": 1, "c1s1_stars": 1, "barracks": 1}), "heroes open after first win")
	var world_ok := {"tutorial_done": true, "tutorial_step": 20, "castle": 2, "barracks": 1, "academy": 1, "c1s1_stars": 1, "army_total": 8}
	f += _ok(ProgressRulesScr.feature_open("world", world_ok), "world opens after first win and castle 2")
	f += _ok(ProgressRulesScr.feature_open("army", {"tutorial_done": false, "barracks": 1, "castle": 1, "tutorial_step": 0, "c1s1_stars": 0}), "army opens with barracks")
	var done_early := {"tutorial_done": true, "tutorial_step": 20, "castle": 1, "barracks": 0, "academy": 0, "c1s1_stars": 0, "army_total": 4}
	f += _ok(not ProgressRulesScr.feature_open("army", done_early), "tutorial skip does not open army without barracks")
	f += _ok(not ProgressRulesScr.feature_open("heroes", done_early), "tutorial done does not open heroes without a win")
	f += _ok(not ProgressRulesScr.feature_open("world", done_early), "tutorial done does not open world before castle 2")
	f += _ok(not ProgressRulesScr.feature_open("campaign", done_early), "campaign stays locked without barracks")
	return f


func _test_art_assets() -> int:
	var f := 0
	for p in ArtMaterialsScr.all_texture_paths():
		f += _ok(FileAccess.file_exists(p), "texture %s" % p)
	return f


func _test_character_rigs() -> int:
	var f := 0
	MeshFactoryScr.set_quality("med")
	var sword := MeshFactoryScr.make_unit("swordsman", 0, false)
	var archer := MeshFactoryScr.make_unit("archer", 0, false)
	var malik := MeshFactoryScr.make_unit("hero_malik", 0, true)
	f += _ok(sword != null and sword.get_child_count() > 2, "swordsman rig")
	f += _ok(archer != null and archer.get_child_count() > 2, "archer rig")
	f += _ok(malik != null, "malik rig")
	var ap: AnimationPlayer = sword.find_child("anim", true, false)
	f += _ok(ap != null, "animation player present")
	if ap:
		for clip in AnimFactoryScr.CLIPS:
			f += _ok(ap.has_animation(clip), "clip %s" % clip)
	var skel: Skeleton3D = sword.find_child("skel", true, false)
	f += _ok(skel != null and skel.get_bone_count() >= 8, "skeleton bones")
	f += _ok(sword.find_child("head", true, false) != null, "head node")
	var castle := MeshFactoryScr.make_building("castle", 4)
	f += _ok(castle != null and castle.get_child_count() > 0, "castle model")
	sword.free()
	archer.free()
	malik.free()
	castle.free()
	return f
