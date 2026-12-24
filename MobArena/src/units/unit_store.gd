extends RefCounted
## Fixed-capacity, struct-of-arrays object pool for every soldier in a battle.
## No per-unit Objects or Nodes are ever created, so spawning thousands of
## soldiers produces no garbage. When a team's pool is full, extra soldiers are
## folded into an existing agent's `count` so the *logical* army stays exact.

const UT := preload("res://src/units/unit_types.gd")

const CAP_BLUE := 560
const CAP_RED := 760
const CAPACITY := CAP_BLUE + CAP_RED
## Hard ceiling on logical soldiers per team (protects integer maths / balance).
const MAX_LOGICAL := 99999

const F_ALIVE := 1
const F_FIGHTING := 2
const F_SHIELD := 4
const F_FIRE := 8
const F_HASTE := 16
## Part of the massed legion: creeps forward until our army comes close.
const F_MARCH := 32

var x := PackedFloat32Array()
var z := PackedFloat32Array()
var px := PackedFloat32Array() # previous tick position (render interpolation)
var pz := PackedFloat32Array()
var hp := PackedFloat32Array()
var cd := PackedFloat32Array()
var hurt := PackedFloat32Array()
var phase := PackedFloat32Array()
var type := PackedInt32Array()
var flags := PackedInt32Array()
var count := PackedInt32Array()
var gates := PackedInt64Array() # bitmask of gate ids already applied
var target := PackedInt32Array()

var _free := [PackedInt32Array(), PackedInt32Array()]
var _free_top := [0, 0]
var alive_agents := [0, 0]
var logical := [0, 0]
var _rng_state := 1

func _init() -> void:
	for a in [x, z, px, pz, hp, cd, hurt, phase]:
		a.resize(CAPACITY)
	for a in [type, flags, count, target]:
		a.resize(CAPACITY)
	gates.resize(CAPACITY)
	clear()

func clear() -> void:
	flags.fill(0)
	count.fill(0)
	alive_agents = [0, 0]
	logical = [0, 0]
	var blue := PackedInt32Array()
	blue.resize(CAP_BLUE)
	for i in CAP_BLUE:
		blue[i] = CAP_BLUE - 1 - i
	var red := PackedInt32Array()
	red.resize(CAP_RED)
	for i in CAP_RED:
		red[i] = CAPACITY - 1 - i
	_free = [blue, red]
	_free_top = [CAP_BLUE, CAP_RED]

func team_range(team: int) -> Vector2i:
	return Vector2i(0, CAP_BLUE) if team == 0 else Vector2i(CAP_BLUE, CAPACITY)

func is_alive(i: int) -> bool:
	return (flags[i] & F_ALIVE) != 0

func free_slots(team: int) -> int:
	return _free_top[team]

func _next_phase() -> float:
	_rng_state = (_rng_state * 1103515245 + 12345) & 0x7fffffff
	return float(_rng_state % 1000) / 1000.0 * TAU

## Spawn `n` soldiers of type `t`. Returns the agent index, or -1 when the
## soldiers were merged into an existing agent (pool full) or rejected.
func spawn(t: int, ux: float, uz: float, n: int = 1, gate_mask: int = 0, extra_flags: int = 0) -> int:
	var team: int = UT.team_of(t)
	n = mini(n, MAX_LOGICAL - int(logical[team]))
	if n <= 0:
		return -1
	if _free_top[team] == 0:
		_merge(team, t, ux, uz, n, gate_mask)
		return -1
	_free_top[team] -= 1
	var i: int = _free[team][_free_top[team]]
	x[i] = ux
	z[i] = uz
	px[i] = ux
	pz[i] = uz
	type[i] = t
	hp[i] = UT.TABLE[t][2]
	if extra_flags & F_SHIELD:
		hp[i] *= 2.0
	cd[i] = 0.0
	hurt[i] = 0.0
	phase[i] = _next_phase()
	flags[i] = F_ALIVE | extra_flags
	count[i] = n
	gates[i] = gate_mask
	target[i] = -1
	alive_agents[team] += 1
	logical[team] += n
	return i

## Fold soldiers into the nearest same-type agent with the same gate history.
func _merge(team: int, t: int, ux: float, uz: float, n: int, gate_mask: int) -> void:
	var r := team_range(team)
	var best := -1
	var best_d := INF
	var fallback := -1
	var fallback_d := INF
	# Sample with a stride: exact nearest is not required, only a nearby stack.
	var i := r.x
	while i < r.y:
		if (flags[i] & F_ALIVE) != 0 and type[i] == t:
			var d := absf(x[i] - ux) + absf(z[i] - uz)
			if gates[i] == gate_mask and d < best_d:
				best_d = d
				best = i
			elif d < fallback_d:
				fallback_d = d
				fallback = i
		i += 1
	var dest := best if best >= 0 else fallback
	if dest < 0:
		# No agent of this type at all: join any agent of the team.
		for j in range(r.x, r.y):
			if (flags[j] & F_ALIVE) != 0 and not UT.is_big(type[j]):
				dest = j
				break
	if dest >= 0:
		count[dest] += n
		logical[team] += n
		# Union of gate histories: a merged stack can never re-trigger a gate
		# that any of its members already used.
		gates[dest] |= gate_mask

## Remove `n` soldiers from an agent; releases the slot when empty.
## Returns how many soldiers were actually removed.
func remove(i: int, n: int = 1) -> int:
	if (flags[i] & F_ALIVE) == 0:
		return 0
	var team: int = UT.team_of(type[i])
	var taken := mini(n, count[i])
	count[i] -= taken
	logical[team] -= taken
	if count[i] <= 0:
		flags[i] = 0
		alive_agents[team] -= 1
		_free[team][_free_top[team]] = i
		_free_top[team] += 1
	return taken

## Apply damage to the front soldier of an agent. Overkill spills into the next
## soldier of the stack. Returns the number of soldiers killed.
func damage(i: int, amount: float) -> int:
	if (flags[i] & F_ALIVE) == 0 or amount <= 0.0:
		return 0
	hurt[i] = 0.18
	var t := type[i]
	var max_hp: float = UT.TABLE[t][2]
	if flags[i] & F_SHIELD:
		max_hp *= 2.0
	var h := hp[i] - amount
	var killed := 0
	while h <= 0.0001 and killed < count[i]:
		killed += 1
		h += max_hp
		if amount < max_hp * 2.0:
			break
	hp[i] = h if h > 0.0 else max_hp
	if killed > 0:
		remove(i, killed)
	return killed
