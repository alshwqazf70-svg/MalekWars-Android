extends RefCounted
## Scripted player used for balance testing: steers toward the most valuable
## reachable gate, fires continuously, and uses champion/ultimate when ready.

const LevelData := preload("res://src/levels/level_data.gd")

static func _gate_value(g: Dictionary) -> float:
	var v := 1.0
	for e in g["effects"]:
		match e["type"]:
			"multiply": v *= float(e["value"])
			"add": v += 0.6
			"subtract", "divide": v *= 0.3
			"fire", "shield": v *= 1.3
			"haste": v *= 1.1
			"transform": v *= 1.1
	return v

static func choose_x(sim) -> float:
	var want := _ladder(sim) if sim.mode == "ladder" else _aim(sim)
	# Fork in the road: commit to the safe road early — the choice is
	# settled by where the cannon stands when the spearhead crosses.
	for f in sim.forks:
		if not f["done"] and float(f["z"]) > sim._blue_front and float(f["z"]) - sim._blue_front < 12.0:
			var fz := float(f["z"])
			want = LevelData.center(sim.lane, fz) - maxf(1.5, LevelData.half_width(sim.lane, fz) * 0.4)
			break
	# Apply the same telegraphed-shell avoidance to every mode, including ladder
	# sieges. Previously ladder returned early and walked directly into boss fire.
	# Dodge tower shells and telegraphed boss strikes alike: a strike
	# lands where the cannon stood at the warning, so standing in
	# the mark is never the competent play the bot is meant to model.
	var danger: Array = []
	for shell in sim.shells:
		danger.append(float(shell["x"]))
	var strikes: Array = []
	var got = sim.get("boss_strikes")
	if got is Array:
		strikes = got
	for st in strikes:
		if float(st["t"]) - sim.time < 1.6:
			danger.append(float(st["x"]))
	if danger.is_empty():
		return want
	var best := want
	var best_d := INF
	var hw: float = LevelData.half_width(sim.lane, 0.6) - 0.3
	for k in range(-20, 21):
		var x := k / 20.0 * hw
		var safe := true
		for dx in danger:
			if absf(x - float(dx)) < 1.3:
				safe = false
		if safe and absf(x - want) < best_d:
			best_d = absf(x - want)
			best = x
	return best

static func _aim(sim) -> float:
	# Urgent defence: aim at the closest enemy near our line.
	var rng: Vector2i = sim.store.team_range(1)
	var danger_x := 0.0
	var danger_z := 7.0
	for j in range(rng.x, rng.y):
		if sim.store.flags[j] & 1 and sim.store.z[j] < danger_z:
			danger_z = sim.store.z[j]
			danger_x = sim.store.x[j]
	if danger_z < 4.5:
		return danger_x
	# A shielded boss cannot be damaged until its flank totems fall. Focus
	# the weakest surviving totem before chasing another gate reward.
	if sim.boss_alive() and sim.boss_shielded():
		var totem_x := 0.0
		var totem_z := 0.0
		var weakest := INF
		for tower: Dictionary in sim.towers:
			if bool(tower.get("totem", false)) and not bool(tower.get("destroyed", false)):
				var ratio := float(tower["hp"]) / maxf(1.0, float(tower["max_hp"]))
				if ratio < weakest:
					weakest = ratio
					totem_x = float(tower["x"])
					totem_z = float(tower["z"])
		if weakest < INF:
			return totem_x - LevelData.center(sim.lane, totem_z)
	var best_x := 0.0
	var best := 0.0
	for g in sim.gates:
		if g["team"] != 0 or g["broken"]:
			continue
		var score: float = _gate_value(g) / (1.0 + g["z"] * 0.08)
		# Prefer unobstructed gates.
		for o in sim.obstacles:
			if o["kind"] == "wall" or o["kind"] == "spikes":
				if o["z"] < g["z"] and absf(o["x"] - g["x"]) < float(o.get("w", 1.0)) * 0.5:
					score *= 0.5
		if score > best:
			best = score
			# On a winding road the stream follows the bend to the gate.
			best_x = g["x"] - LevelData.center(sim.lane, g["z"])
	if sim.gates.is_empty():
		for t in sim.towers:
			if not t["destroyed"]:
				return t["x"]
	# Sweep a little to break stalemates.
	return best_x + sin(sim.time * 1.3) * 0.35

## Ladder siege: defend the road when pressed, otherwise grow the squad,
## break the golden block and harvest the rich ladder.
static func _ladder(sim) -> float:
	var front: float = sim.horde_front()
	var defending: bool = sim.get_meta("defending", false)
	if front < 6.0 or (sim.boss_alive() and sim.boss_z < 9.0):
		defending = true
	elif front > 11.0:
		defending = false
	sim.set_meta("defending", defending)
	var rich: float = sim.rich_side * sim.TILE_X
	for e in sim.elites:
		# Runners deal less damage individually, but arrive in packs; intercept
		# them too when they reach the near half of the road.
		if sim.store.z[e] < 8.5:
			return sim.store.x[e]
	if sim.blocks[0]["hp"] > 0.0 or defending or (sim.squad >= 30 and sim.boss_charging()):
		return sin(sim.time * 1.7) * 0.4
	if sim.squad < 14:
		return -rich if sim.side_open(-sim.rich_side) else -sim.rich_side * 3.2
	if not sim.jackpot_open():
		return sim.rich_side * 3.2
	if sim.squad < 36:
		return rich
	return 0.0

## Plays a full level. Returns a result dictionary.
static func play(sim, max_time: float = 180.0, dt: float = 1.0 / 30.0, naive: bool = false, casual: bool = false) -> Dictionary:
	var peak_agents := 0
	var peak_logical := 0
	var steps := 0
	var t0 := Time.get_ticks_usec()
	var worst := 0
	var aim := 0.0
	var next_think := 0.0
	while sim.result == "" and sim.time < max_time:
		# A naive player only holds the trigger: no steering, no abilities.
		# A casual player looks again only every second and aims a bit off.
		if not casual or sim.time >= next_think:
			next_think = sim.time + 1.1
			aim = choose_x(sim) + (sin(sim.time * 7.3) * 0.9 if casual else 0.0)
		sim.set_cannon_target(0.0 if naive else aim)
		sim.set_firing(true)
		if not naive and sim.champion_ready():
			sim.release_champion()
		if not naive and sim.ult_ready():
			sim.use_ultimate()
		var s0 := Time.get_ticks_usec()
		sim.step(dt)
		worst = maxi(worst, Time.get_ticks_usec() - s0)
		sim.events.clear()
		steps += 1
		peak_agents = maxi(peak_agents, sim.store.alive_agents[0] + sim.store.alive_agents[1])
		peak_logical = maxi(peak_logical, sim.store.logical[0] + sim.store.logical[1])
	var total := Time.get_ticks_usec() - t0
	return {
		"result": sim.result if sim.result != "" else "timeout",
		"time": sim.time,
		"hp": sim.player_hp / sim.player_max_hp,
		"stars": sim.stars(),
		"peak_agents": peak_agents,
		"peak_logical": peak_logical,
		"avg_ms": float(total) / maxf(1, steps) / 1000.0,
		"worst_ms": float(worst) / 1000.0,
		"stats": sim.stats.duplicate(),
		"bonus": sim.bonus_score,
	}
