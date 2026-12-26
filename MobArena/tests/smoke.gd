extends SceneTree
## Headless smoke run: opens every screen and plays a few seconds of battles so
## runtime script errors surface without a display.

const Bot := preload("res://tests/bot.gd")

func _initialize() -> void:
	_run.call_deferred()

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

var hud_fail := false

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
	# HUD bands on a boss stage: the boss name clear of its bar, the warning
	# strip parked under the boss plate (never over the fight centre),
	# warnings queued one at a time, and the keep standing behind its line.
	main.goto("battle", 8)
	await _wait(0.6)
	var hb: Node = main.get("_battle")
	var hud: Node = main.get("_hud")
	var boss_box: Control = hud.get("_boss_box")
	var boss_label: Control = hud.get("_boss_label")
	var boss_bar: Control = hud.get("_boss_bar")
	var banner: Label = hud.get("_banner")
	if not boss_box.visible:
		hud_fail = true
		push_error("HUD: boss plate hidden on a boss stage")
	if boss_label.get_global_rect().end.y > boss_bar.get_global_rect().position.y + 1.0:
		hud_fail = true
		push_error("HUD: boss name overlaps its health bar")
	if banner.get_global_rect().position.y < boss_box.get_global_rect().end.y - 1.0:
		hud_fail = true
		push_error("HUD: warning strip overlaps the boss plate")
	var vh: float = (hud as Control).get_viewport_rect().size.y
	if banner.get_global_rect().end.y > vh * 0.45:
		hud_fail = true
		push_error("HUD: warning strip reaches the fight centre")
	hud.call("show_banner", "warn_one", Color.RED)
	hud.call("show_banner", "warn_two", Color.GOLD)
	hud.call("show_banner", "warn_one", Color.RED)
	if str(banner.text) != "warn_one":
		hud_fail = true
		push_error("HUD: first warning not on stage (%s)" % banner.text)
	if (hud.get("_queue") as Array).size() != 1:
		hud_fail = true
		push_error("HUD: warnings did not queue and dedupe")
	hud.call("_process", 1.3)
	if str(banner.text) != "warn_two":
		hud_fail = true
		push_error("HUD: queued warning never reached the strip (%s)" % banner.text)
	var view8: Node = hb.get("_view")
	var keep_ok := false
	for v in view8.get("_tower_nodes"):
		if float(v.get("push", 0.0)) > 0.0:
			keep_ok = (v["mesh"] as Node3D).global_position.z < (v["node"] as Node3D).global_position.z - 4.0
	if not keep_ok:
		hud_fail = true
		push_error("CASTLE: the keep mesh does not stand behind its defence line")
	print("HUD_CASTLE_OK" if not hud_fail else "HUD_CASTLE_BAD")
	# Result screens (victory and defeat).
	for won in [true, false]:
		main.goto("battle", 1)
		await _wait(0.3)
		var fought: Node = main.get("_battle")
		fought.sim.result = "win" if won else "lose"
		await _wait(3.0)
	save.erase()
	print("SMOKE_DONE")
	quit(1 if hud_fail else 0)
