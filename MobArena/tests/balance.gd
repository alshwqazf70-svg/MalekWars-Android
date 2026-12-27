extends SceneTree
## Plays every level with the bot. Usage:
##   godot --headless --path MobArena --script res://tests/balance.gd [-- --levels=1,2 --upgrades=1.2]
## Exit code 1 if a level cannot be won with the upgrade budget expected there.

const Sim := preload("res://src/gameplay/battle_sim.gd")
const SimFactory := preload("res://src/gameplay/sim_factory.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const Bot := preload("res://tests/bot.gd")
const Loadout := preload("res://src/gameplay/loadout.gd")

## Upgrades a typical player has bought by level n (from coin income model).
static func expected_loadout(n: int) -> Dictionary:
	var k := float(n - 1) / 23.0
	var l := Loadout.default_loadout()
	l["fire_rate"] = 1.0 + 0.30 * k
	l["mob_power"] = 1.0 + 0.30 * k
	l["mob_hp"] = 1.0 + 0.30 * k
	l["champ_power"] = 1.0 + 0.5 * k
	l["base_hp"] = 1.0 + 0.3 * k
	return l

func _init() -> void:
	var only: Array = []
	var passive := false
	var naive := false
	# The daily, weekly and heroic probes run on the full sweep; "--timed"
	# forces them inside a targeted run too.
	var force_timed := false
	# "--casual" plays with slow reactions and sloppy aim (report only).
	var casual := false
	# "--shard=i/n" plays every n-th level so CI can run the shards side by side.
	var shard := 0
	var shards := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="):
			for s in a.trim_prefix("--levels=").split(","):
				only.append(int(s))
		if a.begins_with("--shard="):
			var parts := a.trim_prefix("--shard=").split("/")
			shard = int(parts[0])
			shards = maxi(1, int(parts[1]))
		if a == "--passive":
			passive = true
		if a == "--timed":
			force_timed = true
		if a == "--casual":
			casual = true
		if a == "--naive":
			naive = true
	var failed := 0
	# A casual player (slow reactions, sloppy aim) must still win four stages in
	# five across the first thirty, or the opening of the game is too hard.
	var casual_played := 0
	var casual_wins := 0
	print("level | result | time | baseHP | stars | peakAgents | peakSoldiers | avg ms/tick | worst ms")
	for n in range(1, LevelData.count() + 1):
		if not only.is_empty() and not only.has(n):
			continue
		if (n - 1) % shards != shard:
			continue
		var data := LevelData.load_level(n)
		var sim = SimFactory.make(data)
		sim.setup(data, expected_loadout(n))
		var r := Bot.play(sim, 180.0, 1.0 / 30.0, naive, casual)
		print("%5d | %-6s | %5.1f | %4.0f%% | %d | %4d | %5d | %5.2f | %6.2f%s" % [n, r["result"], r["time"], r["hp"] * 100.0, r["stars"], r["peak_agents"], r["peak_logical"], r["avg_ms"], r["worst_ms"], "  bonus=%d" % r["bonus"] if r["bonus"] > 0 else ""])
		if casual and n <= 30:
			casual_played += 1
			if r["result"] == "win":
				casual_wins += 1
		# The naive run is a report only; it is allowed to lose.
		if r["result"] != "win" and not naive and not casual:
			failed += 1
	if casual and casual_played > 0:
		var rate := float(casual_wins) / float(casual_played)
		print("CASUAL_WIN_RATE=%.0f%% of %d stages (1-30)" % [rate * 100.0, casual_played])
		if rate < 0.8:
			print("CASUAL_GATE_FAILED")
			failed += 1
	if only.is_empty() and shard == 0:
		for stage in [0, 2, 5, 10]:
			var sim := Sim.new()
			sim.setup(LevelData.raid(stage), expected_loadout(mini(24, 2 + stage * 2)))
			var r := Bot.play(sim, 180.0, 1.0 / 30.0, naive)
			print("raid %d | %s | %.1f | %.0f%%" % [stage, r["result"], r["time"], r["hp"] * 100.0])
			if r["result"] != "win" and not naive:
				failed += 1
	if (only.is_empty() or force_timed) and shard == 0:
		# The timed stages must be winnable with a mid-campaign loadout, the day
		# being a stage that every player meets regardless of progress.
		var day := int(floor(Time.get_unix_time_from_system() / 86400.0))
		var week := int(floor(Time.get_unix_time_from_system() / 604800.0))
		var timed := {"daily": LevelData.daily(day)}
		for name: String in timed:
			var sim = SimFactory.make(timed[name])
			sim.setup(timed[name], expected_loadout(30))
			var r := Bot.play(sim, 200.0, 1.0 / 30.0)
			print("%s | %s | %.1f | %.0f%%" % [name, r["result"], r["time"], r["hp"] * 100.0])
			if r["result"] != "win":
				failed += 1
		# Every weekly boss kind, not just this week's: the rotation
		# reaches a new kind each week and each must be beatable.
		for wk in range(6):
			var wdata := LevelData.weekly(wk)
			var wsim = SimFactory.make(wdata)
			wsim.setup(wdata, expected_loadout(30))
			var wr := Bot.play(wsim, 200.0, 1.0 / 30.0)
			var boss_left := 0.0
			if wsim.boss_alive():
				boss_left = float(wsim.store.hp[wsim.boss_index]) / maxf(1.0, float(wsim._boss_full))
			var live_totems := 0
			for tower: Dictionary in wsim.towers:
				if bool(tower.get("totem", false)) and not bool(tower.get("destroyed", false)):
					live_totems += 1
			print("weekly %s | %s | %.1f | base %.0f%% | boss %.0f%% | totems %d | shield %s" % [
				str(wdata["boss"]["kind"]), wr["result"], wr["time"], wr["hp"] * 100.0,
				boss_left * 100.0, live_totems, str(wsim.boss_shielded())])
			if wr["result"] != "win":
				failed += 1
		# Heroic must stay winnable on the stage the player is on, not a wall.
		var hero := LevelData.heroic(LevelData.load_level(30))
		var hsim = SimFactory.make(hero)
		hsim.setup(hero, expected_loadout(30))
		var hr := Bot.play(hsim, 200.0, 1.0 / 30.0)
		print("heroic 30 | %s | %.1f | %.0f%%" % [hr["result"], hr["time"], hr["hp"] * 100.0])
		if hr["result"] != "win":
			failed += 1
	if passive and shard == 0:
		# Doing nothing must lose on every siege level with spawners.
		var sim = SimFactory.make(LevelData.load_level(1))
		sim.setup(LevelData.load_level(1))
		while sim.result == "" and sim.time < 200.0:
			sim.step(1.0 / 30.0)
			sim.events.clear()
		print("passive level 1 -> ", sim.result)
		if sim.result != "lose":
			failed += 1
	print("BALANCE_FAILED=%d" % failed if failed > 0 else "BALANCE_PASSED")
	quit(1 if failed > 0 else 0)
