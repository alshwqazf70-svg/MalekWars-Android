extends SceneTree

# Contracts for the procedural harvest cycles: one motion per resource family,
# a repeating wind-up/strike rhythm instead of one frozen swing, symmetric
# two-handed mining, bending and picking for berries, and an animator that can be
# started and stopped without a skeleton in the tree.
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("HARVEST_ANIM_FAILED: " + message)


func _run() -> void:
	_test_kind_mapping()
	_test_cycles_repeat_within_the_work_time()
	_test_chop_is_a_wind_up_and_a_strike()
	_test_pick_bends_and_plucks()
	_test_mine_is_two_handed_and_heavier()
	_test_the_weapon_stays_in_the_hand()
	_test_lifecycle_without_a_skeleton()
	_test_controller_wiring()
	print("HARVEST_ANIM_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("HARVEST_ANIM_PASSED")
	quit(0 if failures == 0 else 1)


func _test_kind_mapping() -> void:
	check(HarvestAnimator.kind_for_node("tree") == HarvestAnimator.KIND_CHOP, "a tree is chopped")
	check(HarvestAnimator.kind_for_node("berry") == HarvestAnimator.KIND_PICK, "a bush is picked")
	for kind in ["rock", "iron_rock", "gold_vein"]:
		check(HarvestAnimator.kind_for_node(kind) == HarvestAnimator.KIND_MINE, "%s is mined" % kind)
	# Every node kind the world can place has a motion.
	for kind in ResourceNodes.KINDS.keys():
		var motion := HarvestAnimator.kind_for_node(str(kind))
		check(HarvestAnimator.CYCLES.has(motion), "%s maps to a real cycle" % kind)


func _test_cycles_repeat_within_the_work_time() -> void:
	for kind in ResourceNodes.KINDS.keys():
		var spec: Dictionary = ResourceNodes.KINDS[kind]
		var motion := HarvestAnimator.kind_for_node(str(kind))
		var cycle := HarvestAnimator.cycle_seconds(motion)
		var swings := float(spec["work"]) / cycle
		check(cycle > 0.25, "%s swing is not a single-frame flash" % kind)
		check(swings >= 2.0, "%s shows repeated swings during its work time" % kind)
	# The three motions are visibly different rhythms.
	check(not is_equal_approx(HarvestAnimator.cycle_seconds(HarvestAnimator.KIND_CHOP),
			HarvestAnimator.cycle_seconds(HarvestAnimator.KIND_MINE)),
			"mining is a different rhythm from chopping")


func _test_chop_is_a_wind_up_and_a_strike() -> void:
	var cycle := HarvestAnimator.cycle_seconds(HarvestAnimator.KIND_CHOP)
	var raised := HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "arm_r", cycle * 0.5)
	var struck := HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "arm_r", cycle * 0.70)
	check(raised < -1.0, "the axe is raised behind the shoulder during the wind-up")
	check(struck > 0.5, "the axe is driven down past the rest pose on the strike")
	check(raised < struck, "the swing travels from up to down")
	var rest := HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "arm_r", 0.0)
	check(is_zero_approx(rest), "the cycle starts from the idle pose")
	check(absf(HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "weapon", cycle * 0.7)) > 0.15,
			"the wrist snaps the tool through the strike")
	# The same arm angle comes back one whole cycle later: it repeats.
	var repeated := HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "arm_r", cycle * 0.5 + cycle)
	check(is_equal_approx(raised, repeated), "the chop repeats on the next cycle")


func _test_pick_bends_and_plucks() -> void:
	var cycle := HarvestAnimator.cycle_seconds(HarvestAnimator.KIND_PICK)
	var bend := HarvestAnimator.angle_for(HarvestAnimator.KIND_PICK, "spine", cycle * 0.5)
	check(bend > 0.25, "picking bends the king forward at the waist")
	var reach := HarvestAnimator.angle_for(HarvestAnimator.KIND_PICK, "arm_l", cycle * 0.5)
	check(reach < -0.6, "the free hand reaches down to the bush")
	var hips := HarvestAnimator.angle_for(HarvestAnimator.KIND_PICK, "hips", cycle * 0.5)
	check(hips > 0.05, "the hips follow the bend instead of the spine folding alone")
	# Berry picking is not a chop with a different label.
	check(not is_equal_approx(bend, HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "spine", cycle * 0.5)),
			"the berry bend is its own motion")
	check(is_zero_approx(HarvestAnimator.angle_for(HarvestAnimator.KIND_PICK, "weapon", cycle * 0.5)),
			"picking never swings the weapon")


func _test_mine_is_two_handed_and_heavier() -> void:
	var cycle := HarvestAnimator.cycle_seconds(HarvestAnimator.KIND_MINE)
	for step in range(0, 20):
		var t := cycle * float(step) / 20.0
		var left := HarvestAnimator.angle_for(HarvestAnimator.KIND_MINE, "arm_l", t)
		var right := HarvestAnimator.angle_for(HarvestAnimator.KIND_MINE, "arm_r", t)
		if not is_equal_approx(left, right):
			check(false, "both arms drive the pick together at t=%.3f" % t)
			return
	check(true, "both arms stay symmetric through the mining cycle")
	var mine_peak := absf(HarvestAnimator.angle_for(HarvestAnimator.KIND_MINE, "arm_l", cycle * 0.5))
	var chop_peak := absf(HarvestAnimator.angle_for(HarvestAnimator.KIND_CHOP, "arm_r", cycle * 0.5))
	check(mine_peak > chop_peak, "the overhead pick has a wider arc than the one-handed swing")
	check(HarvestAnimator.angle_for(HarvestAnimator.KIND_MINE, "forearm_l", cycle * 0.5) != 0.0,
			"the elbows take part in the mining slam")
	for kind in ["rock", "iron_rock", "gold_vein"]:
		check(HarvestAnimator.kind_for_node(kind) == HarvestAnimator.KIND_MINE,
				"%s uses the overhead mining pose" % kind)


func _test_the_weapon_stays_in_the_hand() -> void:
	# The animation only rotates bones. The weapon bone is one of them and nothing
	# here reparents the mesh, so the tool can never leave the hand mid-swing.
	check(HarvestAnimator.POSED_BONES.has("weapon"), "the weapon bone is driven by the swing")
	check(HarvestAnimator.POSED_BONES.size() <= 10, "the pose touches a small, cheap set of bones")
	var source := FileAccess.get_file_as_string("res://scripts/units/HarvestAnimator.gd")
	check(source != "", "the animator source is readable")
	check(not source.contains("reparent"), "the animator never reparents the weapon")
	check(not source.contains("AnimationPlayer.new"), "the animator creates no extra clips")
	check(source.contains("set_bone_pose_rotation"), "the pose is applied as bone rotation")


func _test_lifecycle_without_a_skeleton() -> void:
	# No skeleton in the tree: the animator must refuse politely instead of
	# crashing, which is what the box fallback model needs.
	var animator := HarvestAnimator.new()
	check(not animator.setup(null), "setup without a root fails cleanly")
	check(not animator.is_active(), "a fresh animator is inactive")
	check(not animator.start(HarvestAnimator.KIND_CHOP), "starting without bones reports failure")
	animator.stop()
	check(not animator.is_active(), "stopping an inactive animator is safe")
	check(animator.PROCESS_PRIORITY > 0, "the pose runs after the AnimationPlayer wrote its frame")
	animator.free()


func _test_controller_wiring() -> void:
	var script: Script = load("res://scripts/kingdom/KingdomController.gd")
	var names: Array = []
	for method in script.get_script_method_list():
		names.append(str(method["name"]))
	for wanted in ["_start_harvest_pose", "_stop_harvest_pose", "_harvest_animator", "_tick_hero_action"]:
		check(names.has(wanted), "the controller exposes %s" % wanted)
	var source := FileAccess.get_file_as_string("res://scripts/kingdom/KingdomController.gd")
	check(source.contains("_stop_harvest_pose(actor)"), "cancelling a job restores the idle pose")
	check(not source.contains("actor[\"phase\"] = \"gather\"\n\t\tactor[\"phase_time\"] = work"),
			"the node harvest no longer reuses the generic gather pose")
