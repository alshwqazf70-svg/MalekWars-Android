extends SceneTree

var state
var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("AI_DIPLOMACY_FAILED: " + message)


func _run() -> void:
	state = root.get_node("GameState")
	state.reset_new_game()
	state.tutorial_done = true
	check(not state.can_upgrade("alliance") and not state.establish_ai_pact("cedar"), "hall and diplomacy require an unlocked district and a built hall")
	state.districts_unlocked = 4
	state.buildings["castle"]["level"] = 4
	check(state.can_upgrade("alliance") and state.start_upgrade("alliance"), "alliance hall is constructible using the normal economy")
	check(not state.establish_ai_pact("cedar"), "a construction job is not a finished hall")
	state.buildings["alliance"]["busy_until"] = state.now() - 1.0
	state._resolve_timers(state.now())
	check(state.building_level("alliance") == 1, "construction actually completes")
	check(not state.establish_ai_pact("missing"), "unknown computer partner is rejected")
	state.resources["gold"] = 49
	check(not state.establish_ai_pact("cedar"), "pact cannot be established without payment")
	state.resources["gold"] = 100
	check(state.establish_ai_pact("cedar") and int(state.resources["gold"]) == 50, "one pact deducts its disclosed cost")
	check(not state.establish_ai_pact("forge"), "only one pact may be active")
	state.resources["food"] = 99
	var before: Dictionary = state.resources.duplicate(true)
	check(not state.trade_with_ai_pact() and state.resources == before, "insufficient trade resources do not alter balances")
	state.resources["food"] = 200
	state.resources["wood"] = int(state.storage_caps()["wood"]) - 119
	before = state.resources.duplicate(true)
	check(not state.trade_with_ai_pact() and state.resources == before, "full storage does not charge for undeliverable goods")
	state.resources["wood"] = 200
	check(state.trade_with_ai_pact() and int(state.resources["food"]) == 100 and int(state.resources["wood"]) == 320, "exchange deducts and delivers its disclosed amounts")
	check(not state.trade_with_ai_pact(), "cooldown prevents repeated trades")
	var snapshot: Dictionary = state.to_save().duplicate(true)
	state.apply_save(snapshot)
	check(str(state.ai_diplomacy.get("partner", "")) == "cedar" and not state.trade_with_ai_pact(), "partner and cooldown survive a save reload")
	check(state.end_ai_pact() and state.establish_ai_pact("forge") and not state.trade_with_ai_pact(), "switching partners cannot bypass cooldown")
	state.ai_diplomacy["next_trade"] = state.now() - 1.0
	state.resources["food"] = 100
	state.resources["iron"] = 0
	check(state.trade_with_ai_pact() and int(state.resources["iron"]) == 120, "a different AI faction exchanges its own resource")
	var old: Dictionary = state.to_save().duplicate(true)
	old.erase("ai_diplomacy")
	state.apply_save(old)
	check(str(state.ai_diplomacy.get("partner", "")) == "" and float(state.ai_diplomacy.get("next_trade", -1.0)) == 0.0, "old saves migrate without a fabricated pact")
	var bad: Dictionary = state.to_save().duplicate(true)
	bad["ai_diplomacy"] = {"partner": "cedar", "next_trade": "broken"}
	check(not root.get_node("SaveSystem")._is_loadable_data(bad), "malformed diplomacy timer is rejected")
	print("AI_DIPLOMACY_CHECKS=", checks, " FAILURES=", failures)
	if failures == 0:
		print("AI_DIPLOMACY_PASSED")
	quit(0 if failures == 0 else 1)
