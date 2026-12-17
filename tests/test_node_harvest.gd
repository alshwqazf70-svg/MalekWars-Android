extends SceneTree

# Behaviour contract for the king's harvest job (scripts/kingdom/NodeHarvestJob.gd):
# normal cycle, cancel, retarget, walking away, late timer, duplicate payouts,
# stale orders, energy and storage failures, and the guard against starting a
# swing the king is not standing next to. The machine is pure logic, so this
# runs headless in milliseconds; KingdomController only feeds it world facts.
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("NODE_HARVEST_FAILED: " + message)


func _good_ctx(version: int) -> Dictionary:
	return {
		"order_version": version,
		"node_exists": true,
		"node_full": true,
		"adjacent": true,
		"newer_order": false,
		"energy_ok": true,
		"storage_ok": true,
	}


func _fresh_job(id := "resource_tree_001", version := 1) -> NodeHarvestJob:
	var job := NodeHarvestJob.new()
	job.order_to(id, version)
	job.arrive(id)
	return job


func _run() -> void:
	_test_states()
	_test_normal_cycle()
	_test_cancel_blocks_payout()
	_test_retarget_cancels_running_job()
	_test_left_site_pays_nothing()
	_test_late_timer_is_idempotent()
	_test_stale_order_and_newer_order()
	_test_energy_and_storage_block_without_consuming()
	_test_press_without_arrival()
	_test_controller_wiring()
	print("NODE_HARVEST_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("NODE_HARVEST_PASSED")
	quit(0 if failures == 0 else 1)


func _test_states() -> void:
	var job := NodeHarvestJob.new()
	check(job.state_name() == "idle", "a new job starts idle")
	check(not job.is_running(), "an idle job never pays")

	job.order_to("resource_tree_001", 3)
	check(job.state_name() == "moving", "an order puts the job in the moving state")
	check(job.node_id == "resource_tree_001", "the order remembers the node")

	check(job.arrive("resource_tree_009") == false, "arriving at another node is refused")
	check(job.state_name() == "moving", "a refused arrival keeps the job moving")
	check(job.arrive("resource_tree_001"), "arriving at the ordered node is accepted")
	check(job.state_name() == "ready", "arrival moves the job to ready")

	check(job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 3), "a ready job can start a swing")
	check(job.state_name() == "harvesting", "the swing state is harvesting")
	check(job.is_running(), "a running job reports itself")
	check(not job.is_due(101.0), "the swing is not due before its work time")
	check(is_equal_approx(job.progress(100.75), 0.5), "the bar follows the work clock")
	check(job.progress(100.0) >= 0.0 and job.progress(200.0) <= 1.0, "progress stays inside zero..one")


func _test_normal_cycle() -> void:
	var job := _fresh_job()
	var ctx := _good_ctx(1)
	check(job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1), "the swing starts beside the node")
	var first := job.settle(101.5, ctx)
	check(bool(first.get("ok", false)), "a valid swing pays out once")
	check(str(first.get("job", {}).get("node_id", "")) == "resource_tree_001", "the payout carries the harvested node")
	check(str(first.get("job", {}).get("res", "")) == "wood", "the payout carries the resource")
	var second := job.settle(101.5, ctx)
	check(not bool(second.get("ok", true)), "the same swing can never pay twice")
	check(job.state_name() == "completed", "a paid swing ends completed")
	check(job.claim().is_empty(), "claiming a finished job returns nothing")


func _test_cancel_blocks_payout() -> void:
	var job := _fresh_job()
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	check(job.cancel(NodeHarvestJob.REASON_RETARGET), "cancelling an active job reports a change")
	check(job.state_name() == "cancelled", "the cancelled state is explicit")
	check(not job.is_running(), "a cancelled job is not running")
	var settled := job.settle(101.5, _good_ctx(1))
	check(not bool(settled.get("ok", true)), "a cancelled job pays nothing even when the timer fires")
	check(str(settled.get("reason", "")) == NodeHarvestJob.REASON_STALE, "the refusal names the stale state")
	check(not job.cancel(), "cancelling twice is a no-op")


func _test_retarget_cancels_running_job() -> void:
	var job := _fresh_job("resource_tree_001", 1)
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	job.order_to("resource_rock_004", 4)
	check(job.state_name() == "moving", "a new order moves the job to the other node")
	check(job.node_id == "resource_rock_004", "the job now points at the new node")
	check(not job.is_running(), "the old swing no longer runs after a retarget")
	check(not bool(job.settle(101.5, _good_ctx(4)).get("ok", true)), "the retargeted node pays nothing for the old swing")


func _test_left_site_pays_nothing() -> void:
	var job := _fresh_job()
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	var ctx := _good_ctx(1)
	ctx["adjacent"] = false
	var settled := job.settle(101.5, ctx)
	check(not bool(settled.get("ok", true)), "a king who left the site is not paid")
	check(str(settled.get("reason", "")) == NodeHarvestJob.REASON_LEFT_SITE, "the refusal names the abandoned site")

	var missing := _fresh_job()
	missing.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	var gone := _good_ctx(1)
	gone["node_exists"] = false
	check(str(missing.settle(101.5, gone).get("reason", "")) == NodeHarvestJob.REASON_MISSING, "a vanished node pays nothing")

	var depleted := _fresh_job()
	depleted.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	var cut := _good_ctx(1)
	cut["node_full"] = false
	check(str(depleted.settle(101.5, cut).get("reason", "")) == NodeHarvestJob.REASON_DEPLETED, "an already cut node pays nothing")


func _test_late_timer_is_idempotent() -> void:
	var job := _fresh_job()
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	# A tick that arrives minutes late (app paused, device slept) still pays once.
	var late := job.settle(5000.0, _good_ctx(1))
	check(bool(late.get("ok", false)), "a late timer still settles the swing")
	check(not bool(job.settle(5001.0, _good_ctx(1)).get("ok", true)), "a second late tick cannot pay again")


func _test_stale_order_and_newer_order() -> void:
	var job := _fresh_job()
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 5)
	var older := _good_ctx(6)
	var settled := job.settle(101.5, older)
	check(str(settled.get("reason", "")) == NodeHarvestJob.REASON_STALE, "an order version mismatch refuses the payout")
	check(job.is_running(), "a refused payout leaves the job intact for the real check")

	var newer := _fresh_job()
	newer.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 7)
	var ctx := _good_ctx(7)
	ctx["newer_order"] = true
	check(str(newer.settle(101.5, ctx).get("reason", "")) == NodeHarvestJob.REASON_NEWER_ORDER, "a newer move order cancels the reward")


func _test_energy_and_storage_block_without_consuming() -> void:
	var job := _fresh_job()
	job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 1)
	var tired := _good_ctx(1)
	tired["energy_ok"] = false
	check(str(job.settle(101.5, tired).get("reason", "")) == NodeHarvestJob.REASON_TIRED, "no energy means no harvest")
	check(job.is_running(), "a tired refusal does not burn the job")

	var full := _good_ctx(1)
	full["storage_ok"] = false
	check(str(job.settle(101.5, full).get("reason", "")) == NodeHarvestJob.REASON_STORAGE, "a full store means no harvest")

	var early := _good_ctx(1)
	check(str(job.settle(100.2, early).get("reason", "")) == "early", "a timer that is early pays nothing")
	check(bool(job.settle(101.5, _good_ctx(1)).get("ok", false)), "the swing still pays once the conditions hold")


func _test_press_without_arrival() -> void:
	var job := NodeHarvestJob.new()
	job.order_to("resource_tree_001", 2)
	check(not job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 2), "the king cannot chop from mid-walk")
	job.arrive("resource_tree_001")
	check(not job.begin("resource_tree_002", "tree", "wood", 100.0, 1.5, 2), "the swing is bound to the node he was sent to")
	check(job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 2), "the same node accepts the swing after arrival")
	check(not job.begin("resource_tree_001", "tree", "wood", 100.0, 1.5, 2), "a running swing cannot be restarted")


func _test_controller_wiring() -> void:
	var script: Script = load("res://scripts/kingdom/KingdomController.gd")
	var names: Array = []
	for method in script.get_script_method_list():
		names.append(str(method["name"]))
	for wanted in ["_command_hero_to_node", "_begin_node_harvest", "_finish_node_harvest",
			"_cancel_node_action", "_tick_node_world", "_on_tap", "_king_at_node"]:
		check(names.has(wanted), "the controller still exposes %s" % wanted)
	var konst: Dictionary = script.get_script_constant_map()
	check(is_equal_approx(float(konst.get("NODE_ACTION_RANGE", 0.0)), 2.6), "the reach of the verb is unchanged")
	check(is_equal_approx(float(konst.get("GATHER_COST", 0.0)), 12.0), "the harvest cost is unchanged")
	var job_script: Script = load("res://scripts/kingdom/NodeHarvestJob.gd")
	var job_names: Array = []
	for method in job_script.get_script_method_list():
		job_names.append(str(method["name"]))
	for wanted in ["order_to", "arrive", "make_ready", "begin", "settle", "cancel"]:
		check(job_names.has(wanted), "the job machine exposes %s" % wanted)
