extends SceneTree

# Run in an isolated user-data directory: skip() exercises the real save path.
var failed := 0
var state
var tutorial


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	state = root.get_node_or_null("GameState")
	tutorial = root.get_node_or_null("TutorialDirector")
	if state == null or tutorial == null:
		print("TEST_FAILED: required autoloads are unavailable")
		quit(1)
		return
	test_starter_mode_small()
	test_building_appears_after_construction()
	test_district_gating()
	test_castle_tier_progression()
	test_save_round_trip()
	test_skip_tutorial()
	if failed == 0:
		print("ALL_PROGRESSION_TESTS_PASSED")
	else:
		print("PROGRESSION_TESTS_FAILED=", failed)
	quit(0 if failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failed += 1
		print("TEST_FAILED: ", label)


func test_starter_mode_small() -> void:
	state.reset_new_game()
	_check(state.building_level("castle") == 1, "starter castle level")
	for id in ["farm", "barracks", "walls"]:
		_check(state.building_level(id) == 0, "starter has no " + id)
	var keep := ModelLibrary.starter_keep()
	_check(keep.get_child_count() >= 15, "starter keep has handcrafted architectural detail")
	_check(keep.find_child("starter_keep_foundation", true, false) != null, "starter keep has stone foundation")
	_check(keep.find_child("starter_keep_timber_post", true, false) != null, "starter keep has timber framing")
	_check(keep.find_child("starter_keep_warm_window", true, false) != null, "starter keep has warm windows")
	_check(keep.find_child("starter_keep_roof_ridge", true, false) != null, "starter keep has finished roof ridge")
	_check(keep.find_child("starter_keep_roof_eave", true, false) != null, "starter keep has detailed roof eaves")
	_check(keep.find_child("starter_keep_timber_brace", true, false) != null, "starter keep has diagonal timber braces")
	_check(keep.find_child("starter_keep_corner_stone", true, false) != null, "starter keep has individual corner stones")
	_check(keep.find_child("starter_keep_chimney", true, false) != null, "starter keep has a low working chimney")
	_check(keep.find_child("starter_keep_lookout", true, false) != null, "starter royal hall has a commanding lookout")
	keep.free()


func test_building_appears_after_construction() -> void:
	state.reset_new_game()
	state.buildings["farm"] = {"level": 1, "busy_until": 0, "pending_level": 0}
	_check(state.building_level("farm") == 1, "farm construction level persisted in state")
	var farm := ModelLibrary.building("farm", 1, "low")
	_check(farm.get_child_count() > 0, "completed farm has a model")
	farm.free()


func test_district_gating() -> void:
	state.reset_new_game()
	_check(state.districts_unlocked == 1, "one starting district")
	for id in ["lumber", "warehouse", "quarry", "gold_mine"]:
		_check(not state.is_district_open(id), id + " locked initially")
	_check(state.expand_district() and state.districts_unlocked == 2, "actual expansion opens district two")
	for id in ["lumber", "warehouse", "quarry", "gold_mine"]:
		_check(state.is_district_open(id), id + " opens after expansion")


func test_castle_tier_progression() -> void:
	state.reset_new_game()
	var c1 := ModelLibrary.building("castle", 1, "low")
	var c3 := ModelLibrary.building("castle", 3, "low")
	var c5 := ModelLibrary.building("castle", 5, "low")
	var c8 := ModelLibrary.building("castle", 8, "low")
	var c10 := ModelLibrary.building("castle", 10, "low")
	_check(c1.find_child("castle_outer_tower", true, false) == null, "castle L1 has no outer tower")
	_check(c3.get_child_count() > c1.get_child_count(), "castle L3 gains architecture")
	_check(c5.find_child("castle_keep_upper_storey", true, false) != null, "castle L5 has upper storey")
	_check(c8.find_child("castle_outer_tower", true, false) != null and c8.find_child("castle_royal_banner", true, false) != null, "castle L8 gains outer towers and banner")
	_check(c8.find_child("castle_golden_dome", true, false) == null, "castle L8 has no golden dome")
	_check(c10.find_child("castle_golden_dome", true, false) != null and c10.find_child("castle_marble_column", true, false) != null, "castle L10 gains dome and columns")
	for model in [c1, c3, c5, c8, c10]:
		model.free()
	for level in [1, 3, 5, 8, 10]:
		state.buildings["castle"]["level"] = level
		_check(state.building_level("castle") == level, "castle state level %d" % level)
	var b8 := ModelLibrary.building("barracks", 8, "low")
	var b10 := ModelLibrary.building("barracks", 10, "low")
	_check(b8.find_child("barracks_stone_extension", true, false) != null, "barracks L8 gains extension")
	_check(b10.find_child("barracks_regiment_banner_large", true, false) != null, "barracks L10 gains banner")
	b8.free()
	b10.free()


func test_save_round_trip() -> void:
	state.reset_new_game()
	state.buildings["castle"]["level"] = 8
	state.buildings["farm"] = {"level": 2, "busy_until": 0, "pending_level": 0}
	state.districts_unlocked = 2
	state.tutorial_step = 3
	var payload: Dictionary = JSON.parse_string(JSON.stringify(state.to_save()))
	state.reset_new_game()
	state.apply_save(payload)
	_check(state.building_level("castle") == 8 and state.building_level("farm") == 2, "building levels survive JSON save round-trip")
	_check(state.districts_unlocked == 2 and state.tutorial_step == 3, "district and tutorial survive JSON save round-trip")


func test_skip_tutorial() -> void:
	state.reset_new_game()
	for resource in ["food", "wood", "stone", "gold"]:
		state.resources[resource] = 0
	tutorial.skip()
	_check(state.tutorial_done and state.building_level("farm") == 1, "skip grants farm")
	_check(state.building_level("barracks") == 0 and state.building_level("lumber") == 0, "skip grants neither barracks nor lumber")
	_check(int(state.resources["food"]) >= 500 and int(state.resources["wood"]) >= 500 and int(state.resources["stone"]) >= 300 and int(state.resources["gold"]) >= 200, "skip supplies minimum resources")
