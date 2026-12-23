extends SceneTree
## Headless smoke run: opens every screen and plays a few seconds of battles so
## runtime script errors surface without a display.

const Bot := preload("res://tests/bot.gd")

func _initialize() -> void:
	_run.call_deferred()

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _run() -> void:
	var save: Node = root.get_node("SaveSystem")
	save.path = "user://smoke_save.json"
	save.erase()
	root.get_node("Profile").load_profile()
	var main: Node = load("res://src/ui/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.5)
	for screen in ["levels", "armory", "missions", "settings", "menu"]:
		main.goto(screen)
		await _wait(0.2)
	for level in [1, 8, 12, 23, 0, -1]:
		main.goto("raid" if level < 0 else ("endless" if level == 0 else "battle"), level)
		await _wait(0.2)
		var battle: Node = main.get("_battle")
		battle.sim.champion_charge = battle.sim.champion_cost()
		battle.sim.ult_charge = battle.sim.ult_cost()
		var until := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < until:
			battle.sim.set_cannon_target(Bot.choose_x(battle.sim))
			battle.sim.set_firing(true)
			if battle.sim.champion_ready():
				battle.release_champion()
			if battle.sim.ult_ready():
				battle.use_ultimate()
			await process_frame
		main.call("_pause")
		await _wait(0.2)
		main.call("_resume")
		print("played level ", level, " t=", snappedf(battle.sim.time, 0.1), " kills=", battle.sim.stats["kills"])
	# Result screens (victory and defeat).
	for won in [true, false]:
		main.goto("battle", 1)
		await _wait(0.3)
		var fought: Node = main.get("_battle")
		fought.sim.result = "win" if won else "lose"
		await _wait(3.0)
	save.erase()
	print("SMOKE_DONE")
	quit(0)
