extends "res://src/gameplay/battle_sim.gd"
## "Ladder siege": the cannon is a squad that grows by collecting upgrade tiles
## rolling down two side ladders, a heavy golden block locks the rich ladder, a
## packed red horde presses down the middle road and a golden colossus charges.
## The horde is one number (soldiers) plus a front line, so it can be thousands
## strong on a phone.

const ROAD_X := 2.25      # half width of the middle road
const TILE_X := 3.55      # centre of each side ladder
const WALL_Z := 6.0       # where the dividing walls begin
const DENSITY := 60.0     # horde soldiers per metre of road
const SQUAD_MAX := 40
const TILE_REACH := 1.3
const BOSS_LINE := 2.2    # the colossus slams when it gets this close
const CHAMP_LIFE := 8.0

var horde_hp := 0.0
var horde_regen := 80.0
var squad := 1
var tiles: Array = []     # {lane: -1/1, z, value, kind}
var tile_speed := 1.7
var blocks: Array = []    # {x, z, half_w, hp, max_hp, gate}
var boss_hp := 500.0
var boss_max := 500.0
var boss_z := 0.0
var boss_at := 16.0
var boss_speed := 0.75
var boss_slot := -1
var slams := 0
var rapid_until := 0.0
var _span := {-1: 1.0, 1: 1.0}
var _champs := {}         # pool slot -> time it leaves
var _clash_next := 0.0
var _exposed := false

func setup(level_data: Dictionary, p_loadout: Dictionary = {}) -> void:
	super.setup(level_data, p_loadout)
	var cfg: Dictionary = level["ladder"]
	squad = 1
	slams = 0
	rapid_until = 0.0
	_champs = {}
	_clash_next = 0.0
	_exposed = false
	tile_speed = float(cfg.get("speed", 1.7))
	horde_regen = float(cfg.get("regen", 80.0))
	horde_hp = (far_z() - float(cfg.get("front", 10.0))) * DENSITY
	boss_max = float(cfg.get("boss_hp", 500.0))
	boss_hp = boss_max
	boss_at = float(cfg.get("boss_at", 16.0))
	boss_speed = float(cfg.get("boss_speed", 0.75))
	boss_z = far_z() + 0.4
	boss_slot = store.spawn(UT.GOLEM, 0.0, boss_z)
	blocks = [
		{"x": 0.0, "z": 3.7, "half_w": 0.9, "hp": float(cfg.get("starter", 6)), "max_hp": float(cfg.get("starter", 6)), "gate": false},
		{"x": TILE_X - 0.35, "z": WALL_Z - 0.6, "half_w": 1.35, "hp": float(cfg.get("block", 250)), "max_hp": float(cfg.get("block", 250)), "gate": true},
	]
	tiles = []
	_add_ladder(-1, 1.9, 0.62, 1)
	_add_ladder(1, WALL_Z + 0.2, 1.0, int(cfg.get("jackpot", 5)))

func _add_ladder(side: int, z0: float, gap: float, value: int) -> void:
	var z := z0
	var k := 0
	while z <= length - 0.6:
		var kind := "squad"
		# Twists the original does not have: fury and dragon-fire tiles.
		if side < 0 and k % 11 == 7:
			kind = "rapid"
		elif side > 0 and k % 6 == 4:
			kind = "dragon"
		tiles.append({"lane": side, "z": z, "value": value, "kind": kind})
		z += gap
		k += 1
	_span[side] = z - 0.3

func far_z() -> float:
	return length - 1.0

## Depth of the first rank of the horde.
func horde_front() -> float:
	return clampf(far_z() - horde_hp / DENSITY, 1.0, far_z())

func jackpot_open() -> bool:
	return blocks[1]["hp"] <= 0.0

func boss_charging() -> bool:
	return time >= boss_at

func boss_alive() -> bool:
	return boss_hp > 0.0

## Soldiers per volley grows with the squad standing on the launch ring.
func volley_size() -> int:
	return clampi(3 + squad / 4, 3, 12)

func step(dt: float) -> void:
	if result != "":
		return
	time += dt
	tick += 1
	_update_cannon(dt)
	_update_tiles(dt)
	_update_legion(dt)
	_update_horde(dt)
	_update_boss_charge(dt)
	_update_champions(dt)
	if dragon_t >= 0.0:
		dragon_t += dt
		if dragon_t >= DRAGON_TIME:
			dragon_t = -1.0
	_check_end()

func _update_cannon(dt: float) -> void:
	cannon_x = lerpf(cannon_x, cannon_target_x, minf(1.0, dt * 22.0))
	_fire_timer = maxf(_fire_timer - dt, -0.2)
	if not firing:
		_fire_timer = maxf(_fire_timer, 0.0)
		return
	var spec: Dictionary = Loadout.CANNONS[loadout["cannon"]]
	var mob: String = loadout["mob"]
	var interval: float = float(spec["interval"]) * float(Loadout.MOBS[mob]["interval_mult"]) / float(loadout["fire_rate"])
	if time < rapid_until:
		interval *= 0.6
	var t := UT.id_of(mob)
	var streams: Array = spec["streams"]
	# Extra barrels add a little, not a full extra volley each.
	var each := maxi(1, int(round(volley_size() * (1.0 + 0.15 * (streams.size() - 1)) / streams.size())))
	var volleys := 0
	while _fire_timer <= 0.0 and volleys < 3:
		volleys += 1
		_fire_timer += interval
		for off in streams:
			for n in each:
				var jitter := (float((stats["fired"] * 37) % 11) / 11.0 - 0.5) * 0.2
				var side := (n - (each - 1) * 0.5) * 0.24
				var ux := clampf(cannon_x + float(off) * 0.6 + side + jitter, -4.5, 4.5)
				store.spawn(t, ux, CANNON_Z + 0.5)
				stats["fired"] += 1
		champion_charge = mini(champion_charge + 1, champion_cost())
		_event(["fire", cannon_x])

func _update_tiles(dt: float) -> void:
	for tl in tiles:
		var side: int = tl["lane"]
		# The rich ladder stands still until its block is broken.
		if side > 0 and not jackpot_open():
			continue
		var before: float = tl["z"]
		tl["z"] = before - tile_speed * dt
		if before > CANNON_Z + 0.2 and tl["z"] <= CANNON_Z + 0.2 and absf(cannon_x - side * TILE_X) < TILE_REACH:
			_collect(tl)
			tl["z"] -= 100.0 # gone until it comes round again
		if tl["z"] <= -0.6:
			while tl["z"] <= -0.6:
				tl["z"] += float(_span[side])

func _collect(tl: Dictionary) -> void:
	var value: int = tl["value"]
	squad = mini(SQUAD_MAX, squad + value)
	stats["gate_passes"] += value
	match str(tl["kind"]):
		"rapid":
			rapid_until = time + 5.0
			_event(["fever"])
		"dragon":
			ult_charge = mini(ult_cost(), ult_charge + ult_cost() / 4)
	_event(["tile", float(tl["lane"]) * TILE_X, value, tl["kind"]])

func _weight(i: int) -> float:
	var w := float(loadout["mob_power"])
	if store.type[i] == UT.GUARDIAN:
		w *= 2.2
	return w

func _update_legion(dt: float) -> void:
	var front := horde_front()
	_exposed = boss_z <= front + 0.7
	for i in Store.CAP_BLUE:
		if (store.flags[i] & 1) == 0 or UT.is_champion(store.type[i]):
			continue
		var x: float = store.x[i]
		var z: float = store.z[i]
		store.px[i] = x
		store.pz[i] = z
		var speed: float = UT.TABLE[store.type[i]][5] * (1.45 if store.flags[i] & Store.F_HASTE else 1.0)
		var nz := z + speed * dt
		# Loose ranks spread across the road instead of one thin line.
		var nx := x + (fposmod(store.phase[i] * 3.17, 1.0) - 0.5) * 0.35 * dt
		if nz >= WALL_Z - 0.3:
			if absf(nx) > ROAD_X and absf(nx) < ROAD_X + 0.5:
				nx = signf(nx) * ROAD_X
			if absf(nx) > ROAD_X and nz >= WALL_Z:
				# Fired up a side ladder: nothing to fight there.
				store.remove(i, store.count[i])
				continue
		var hit := false
		for b in blocks:
			if b["hp"] > 0.0 and z <= float(b["z"]) and nz >= float(b["z"]) - 0.25 and absf(nx - float(b["x"])) < float(b["half_w"]):
				_hit_block(b, i)
				hit = true
				break
		if hit:
			continue
		store.x[i] = nx
		store.z[i] = nz
		_cross_ladder_gates(i, z, nz, nx)
		if boss_hp > 0.0 and _exposed and nz >= boss_z - 0.9 and z < boss_z + 1.0 and absf(nx) < 1.5:
			_hit_boss(i)
		elif absf(nx) <= ROAD_X + 0.3 and nz >= front - 0.15 and horde_hp > 0.0:
			_hit_horde(i)
			front = horde_front()
		elif nz >= length:
			if boss_hp > 0.0 and horde_hp <= 0.0:
				_hit_boss(i)
			else:
				store.remove(i, store.count[i])

func _hit_block(b: Dictionary, i: int) -> void:
	var n: int = store.count[i]
	b["hp"] = maxf(0.0, float(b["hp"]) - n * _weight(i))
	var x: float = store.x[i]
	var z: float = store.z[i]
	store.remove(i, n)
	var idx := blocks.find(b)
	_event(["block_hit", idx])
	if b["hp"] <= 0.0:
		_event(["block_down", idx, b["x"], b["z"]])
	elif tick % 3 == 0:
		_event(["die", x, z, 0, UT.SPRITE])

## Multiplies with a few visible clones and folds the rest into their count, so
## the horde-sized carpet never overflows the pool.
func _cross_ladder_gates(i: int, z: float, nz: float, x: float) -> void:
	for g in gates:
		var gz: float = g["z"]
		if g["broken"] or not (z < gz and nz >= gz) or absf(x - float(g["x"])) > float(g["half_w"]):
			continue
		var bit: int = 1 << int(g["id"])
		if store.gates[i] & bit:
			continue
		store.gates[i] |= bit
		var mult := 1
		for e in g["effects"]:
			if e["type"] == "multiply":
				mult *= int(e["value"])
		var total: int = store.count[i] * mult
		var clones: int = mini(3, mini(store.free_slots(0) - 90, total - 1))
		var share: int = total / (maxi(clones, 0) + 1)
		var before: int = store.logical[0]
		for k in maxi(clones, 0):
			var cx := clampf(x + (k - 1) * 0.3 + (store.phase[i] - PI) * 0.04, -ROAD_X, ROAD_X)
			store.spawn(store.type[i], cx, nz + 0.12 + k * 0.14, share, store.gates[i])
		var rest: int = total - share * maxi(clones, 0) - store.count[i]
		store.count[i] += rest
		store.logical[0] += rest
		if tick % 4 == 0:
			_event(["gate", g["id"], store.logical[0] - before, x, gz])

func _hit_horde(i: int) -> void:
	var n: int = store.count[i]
	var fury := 1.0
	# Last stand: a tide already past the gate is met with doubled force.
	if not gates.is_empty() and horde_front() < float(gates[0]["z"]) + 0.6:
		fury = 8.0
	var dmg := minf(horde_hp, n * _weight(i) * fury)
	horde_hp -= dmg
	stats["kills"] += int(dmg)
	ult_charge = mini(ult_cost(), ult_charge + (1 if (tick + i) % 9 == 0 else 0))
	if time >= _clash_next:
		_clash_next = time + 0.08
		_event(["clash", store.x[i], horde_front()])
	store.remove(i, n)

func _hit_boss(i: int) -> void:
	var n: int = store.count[i]
	# A gate multiplies bodies on the road, not blows against the colossus.
	var mult := 1.0
	for g in gates:
		if store.gates[i] & (1 << int(g["id"])):
			for e in g["effects"]:
				if e["type"] == "multiply":
					mult *= float(e["value"])
	_damage_boss(n * _weight(i) / mult)
	if time >= _clash_next:
		_clash_next = time + 0.08
		_event(["clash", store.x[i], boss_z - 0.6])
	store.remove(i, n)

func _damage_boss(amount: float) -> void:
	if boss_hp <= 0.0:
		return
	boss_hp = maxf(0.0, boss_hp - amount)
	if not boss_enraged and boss_hp < boss_max * 0.4:
		boss_enraged = true
		_event(["enrage", 0.0, boss_z])
	if boss_hp <= 0.0:
		stats["bosses"] += 1
		_event(["boss_down", 0.0, boss_z])
		horde_hp = 0.0
		if boss_slot >= 0:
			store.remove(boss_slot, 1)
			boss_slot = -1

func _update_horde(dt: float) -> void:
	if boss_hp <= 0.0 or time < stun_until:
		return
	# Reinforcements keep arriving, faster the longer the battle lasts.
	var cap := (far_z() - 1.0) * DENSITY
	horde_hp = minf(cap, horde_hp + horde_regen * (1.0 + time / 60.0) * dt)
	if horde_front() <= 1.9:
		var dmg := player_max_hp * 0.16 * dt
		player_hp = maxf(0.0, player_hp - dmg)
		horde_hp = maxf(0.0, horde_hp - 40.0 * dt)
		if tick % 12 == 0:
			_event(["base_hit", dmg])

func _update_boss_charge(dt: float) -> void:
	if boss_slot < 0:
		return
	store.px[boss_slot] = store.x[boss_slot]
	store.pz[boss_slot] = store.z[boss_slot]
	store.flags[boss_slot] &= ~Store.F_FIGHTING
	if time >= boss_at and time >= stun_until:
		if time - dt < boss_at:
			_event(["boss_in"])
			_event(["charge"])
		boss_z -= boss_speed * (1.45 if boss_enraged else 1.0) * dt
		if boss_z <= BOSS_LINE:
			_slam()
	store.z[boss_slot] = boss_z

## The colossus reaches the line: it scatters the squad and leaps back.
func _slam() -> void:
	slams += 1
	var dmg := player_max_hp * 0.34
	player_hp = maxf(0.0, player_hp - dmg)
	squad = maxi(1, squad / 2)
	for i in Store.CAP_BLUE:
		if store.flags[i] & 1 and store.z[i] < boss_z + 2.5 and not UT.is_champion(store.type[i]):
			store.remove(i, store.count[i])
	_event(["boss_stomp", 0.0, boss_z])
	_event(["base_hit", dmg])
	boss_z = length * 0.62
	store.px[boss_slot] = 0.0
	store.pz[boss_slot] = boss_z

func release_champion() -> bool:
	if not champion_ready():
		return false
	var i := store.spawn(UT.id_of(str(loadout["champion"])), 0.0, CANNON_Z + 0.6)
	if i < 0:
		return false
	champion_charge = 0
	_champs[i] = time + CHAMP_LIFE
	stats["champions"] += 1
	_event(["champion", cannon_x, CANNON_Z])
	return true

## A hero wades into the horde (or duels the colossus) for a few seconds.
func _update_champions(dt: float) -> void:
	for i in _champs.keys():
		if (store.flags[i] & 1) == 0 or time >= float(_champs[i]):
			if store.flags[i] & 1:
				_event(["die", store.x[i], store.z[i], 0, UT.SPRITE])
				store.remove(i, store.count[i])
			_champs.erase(i)
			continue
		store.px[i] = store.x[i]
		store.pz[i] = store.z[i]
		var goal := horde_front() - 0.7
		if _exposed and boss_hp > 0.0:
			goal = minf(goal, boss_z - 1.2)
		var z: float = store.z[i]
		store.z[i] = move_toward(z, maxf(CANNON_Z, goal), float(UT.TABLE[store.type[i]][5]) * dt)
		if absf(store.z[i] - goal) < 0.3:
			store.flags[i] |= Store.F_FIGHTING
			var power := float(loadout["champ_power"])
			if _exposed and boss_hp > 0.0 and goal < horde_front() - 0.9:
				_damage_boss(14.0 * power * dt)
			else:
				horde_hp = maxf(0.0, horde_hp - 90.0 * power * dt)
			if tick % 24 == 0:
				_event(["special", "slam", store.x[i], store.z[i] + 1.0])
		else:
			store.flags[i] &= ~Store.F_FIGHTING

func use_ultimate() -> bool:
	if not ult_ready():
		return false
	ult_charge = 0
	stats["ultimates"] += 1
	var power := float(loadout["ult_power"])
	var kind := str(loadout["ultimate"])
	var front := horde_front()
	var horde_cut := 450.0
	var boss_cut := 0.1
	match kind:
		"meteor":
			_event(["ult", "meteor", 0.0, front + 2.0])
		"rockets":
			for k in 9:
				_event(["blast", (k % 3 - 1) * 1.6, front + 1.0 + (k / 3) * 2.2])
			horde_cut = 550.0
		"dragon":
			dragon_t = 0.0
			horde_cut = 700.0
			boss_cut = 0.16
			_event(["ult", "dragon", cannon_x, CANNON_Z])
		"sandstorm":
			stun_until = time + 6.0 * power
			horde_cut = 150.0
			_event(["ult", "sandstorm", 0.0, length * 0.5])
		"portal":
			squad = mini(SQUAD_MAX, squad + int(15 * power))
			rapid_until = time + 6.0
			horde_cut = 100.0
			_event(["fever"])
	horde_hp = maxf(0.0, horde_hp - horde_cut * power)
	_damage_boss(boss_max * boss_cut * power)
	return true

func _check_end() -> void:
	if player_hp <= 0.0:
		_finish("lose")
	elif boss_hp <= 0.0:
		_finish("win")
