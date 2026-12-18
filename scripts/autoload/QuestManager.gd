extends Node

signal quests_changed

# Counters for the active-play dailies ("gather X by hand", "plant and harvest",
# "arrange a building"). They live for one day and only feed the claim checks;
# what is claimed is persisted in GameState.daily_claimed.
var _progress: Dictionary = {}
var _progress_day := ""


func _ready() -> void:
	pass


func snapshot_day() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(t.get("year", 0)), int(t.get("month", 0)), int(t.get("day", 0))]


func _counters() -> Dictionary:
	var today := snapshot_day()
	if _progress_day != today:
		_progress_day = today
		_progress.clear()
	return _progress


func _bump(event: String, amount: int) -> int:
	var counters := _counters()
	counters[event] = int(counters.get(event, 0)) + amount
	return int(counters[event])


func progress_of(event: String) -> int:
	return int(_counters().get(event, 0))


func _roll_daily_if_needed() -> void:
	var today := snapshot_day()
	if GameState.resources.is_empty():
		return
	if str(GameState.daily_day) != today:
		GameState.daily_day = today
		GameState.daily_claimed = {}
		if not GameState.buildings.is_empty():
			SaveSystem.request_save()
		quests_changed.emit()


func is_claimed(id: String) -> bool:
	return bool(GameState.quest_claimed.get(id, false))


func is_daily_claimed(id: String) -> bool:
	_roll_daily_if_needed()
	return bool(GameState.daily_claimed.get(id, false))


func _grant(reward: Dictionary) -> void:
	for k in reward.keys():
		if k == "xp":
			GameState._grant_hero_xp(int(reward[k]))
	GameState.grant_resources(reward)


func _try_claim(list: Array, id_key: String, claimed: Dictionary, ev: String, payload: Dictionary) -> void:
	for q in list:
		var qid := str(q.get("id", ""))
		if qid == "" or bool(claimed.get(qid, false)):
			continue
		if str(q.get("event", "")) != ev:
			continue
		if ev == "level_ready":
			var target := str(q.get("target", ""))
			if target != "" and GameState.building_level(target) < int(q.get("min_level", 1)):
				continue
			if target == "" and payload.is_empty():
				continue
		var need := int(q.get("need", 0))
		if need > 0 and int(payload.get("count", 0)) < need:
			continue
		if ev == "battle_win":
			var st := str(q.get("stage", ""))
			if st != "" and st != str(payload.get("stage", "")):
				continue
			if st == "" and not bool(payload.get("win", false)):
				continue
		_grant(q.get("reward", {}))
		claimed[qid] = true
		quests_changed.emit()
		SaveSystem.request_save()


func notify_buildings() -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "level_ready", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "level_ready", {"any": true})


func notify_train(_unit_id: String) -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "train", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "train", {})


func notify_battle(win: bool, stage_id: String) -> void:
	if not win:
		return
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "battle_win", {"stage": stage_id, "win": true})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "battle_win", {"stage": stage_id, "win": true})


func notify_gather(delivered: Dictionary) -> void:
	var total := 0
	for resource in delivered:
		total += maxi(0, int(delivered[resource]))
	if total <= 0:
		return
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "gather", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "gather", {})


func notify_manual_gather(amount: int) -> void:
	if amount <= 0:
		return
	_roll_daily_if_needed()
	var total := _bump("manual_gather", amount)
	var payload := {"count": total}
	# The world-gather quests keep their own event; kingdom gathering never
	# completes a world map mission.
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "manual_gather", payload)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "manual_gather", payload)


func notify_harvest() -> void:
	_roll_daily_if_needed()
	var total := _bump("harvest", 1)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "harvest", {"count": total})


func notify_build_move() -> void:
	_roll_daily_if_needed()
	var total := _bump("build_move", 1)
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "build_move", {"count": total})


func notify_research() -> void:
	_roll_daily_if_needed()
	_try_claim(ProgressRules.QUESTS, "id", GameState.quest_claimed, "research", {})
	_try_claim(ProgressRules.DAILY, "id", GameState.daily_claimed, "research", {})
