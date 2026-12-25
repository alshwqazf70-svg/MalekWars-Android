extends RefCounted
## A breadth-first flow field over the battlefield.
##
## Road stages only ever pushed the army uphill on z: a corridor with some
## decoration. Levels that opt in with `"nav": true` get a real walkable map
## built from the road envelope minus its solid pieces (walls, closed doors,
## pits, barricades), and two distance fields: one to the enemy keep, one back
## to the cannon. Soldiers read the field instead of marching blindly, so they
## pick a fork, walk out of a dead end, and re-route the moment a bridge opens
## or a causeway collapses.
##
## Rebuilding is spread over frames on purpose: a door opening must cost a
## fraction of a frame, never a visible hitch, so the work is chopped into
## small budgets and the previous field keeps serving until the new one is
## complete.

const LevelData := preload("res://src/levels/level_data.gd")

const CELL := 0.4
const PAD := 0.18 # a soldier's shoulder, kept off every wall
const REBUILD_EVERY := 0.2
## Work per refresh call: BFS cells popped, or flow cells written.
const BFS_BUDGET := 900
const FLOW_BUDGET := 900

var lane: Array = []
var length := 24.0
var curved := false
var cols := 0
var rows := 0
var x_origin := 0.0
var z_origin := 0.0
var solid := PackedByteArray()
var ready_ok := false

var _d_blue := PackedInt32Array()
var _d_red := PackedInt32Array()
var _f_blue := PackedVector2Array()
var _f_red := PackedVector2Array()

var _goals: Array = []
var _sig := ""
var _next_check := 0.0
var _queue := PackedInt32Array()
var _nb_dc := PackedInt32Array([-1, 1, 0, 0, -1, 1, -1, 1])
var _nb_dr := PackedInt32Array([0, 0, -1, 1, -1, -1, 1, 1])
var _nb_diag := PackedByteArray([0, 0, 0, 0, 1, 1, 1, 1])

# Rebuild job state. Packed arrays are copied on write when passed to a
# function, so the working buffers are members and every step writes them in
# place.
enum { IDLE, BFS_BLUE, BFS_RED, FLOW_BLUE, FLOW_RED }
var _phase := 0
var _seeded := false
var _head := 0
var _tail := 0
var _cursor := 0
var _job_goals: Array = []
var _bd := PackedInt32Array()
var _rd := PackedInt32Array()
var _bf := PackedVector2Array()
var _rf := PackedVector2Array()

func configure(p_lane: Array, p_length: float, p_curved: bool) -> void:
	lane = p_lane
	length = p_length
	curved = p_curved
	var lo := INF
	var hi := -INF
	var z := 0.0
	while z <= length:
		var hw := LevelData.half_width(lane, z)
		var c := LevelData.center(lane, z)
		lo = minf(lo, c - hw)
		hi = maxf(hi, c + hw)
		z += 0.25
	if lo == INF:
		lo = -4.8
		hi = 4.8
	x_origin = lo - 0.8
	z_origin = -0.8
	cols = maxi(int(ceil((hi + 0.8 - x_origin) / CELL)) + 1, 4)
	rows = maxi(int(ceil((length + 1.6 - z_origin) / CELL)) + 1, 4)
	solid.resize(cols * rows)
	solid.fill(0)
	_queue.resize(cols * rows)

func cells() -> int:
	return cols * rows

## True when the map is wide enough that routing matters at all.
func useful() -> bool:
	return cols >= 8 and rows >= 12

func busy() -> bool:
	return _phase != IDLE

## Cheap signature of everything that can open or close a route.
func signature(obstacles: Array) -> String:
	var s := ""
	for o in obstacles:
		var k := str(o["kind"])
		if k == "door" or k == "barricade" or k == "pit" or k == "rift":
			s += k + ("1" if o.get("open", false) else "0") + ("1" if float(o.get("hp", 1.0)) > 0.0 else "0")
		elif k == "wall" and o.has("open"):
			s += "w" + ("1" if o["open"] else "0")
	return s

## Call once per tick: notices route changes and keeps a rebuild going.
func refresh(time: float, obstacles: Array, goals: Array = []) -> void:
	if _phase == IDLE and time >= _next_check:
		_next_check = time + REBUILD_EVERY
		var s := signature(obstacles) + str(goals)
		if s != _sig:
			_sig = s
			begin(obstacles, goals)
	if _phase != IDLE:
		advance()

## Starts a rebuild. The old field keeps answering queries meanwhile.
func begin(obstacles: Array, goals: Array = []) -> void:
	_job_goals = goals
	_mark(obstacles)
	var n := cols * rows
	_bd.resize(n)
	_bd.fill(-1)
	_rd.resize(n)
	_rd.fill(-1)
	_bf.resize(n)
	_rf.resize(n)
	_phase = BFS_BLUE
	_seeded = false
	_head = 0
	_tail = 0
	_cursor = 0

## Does a bounded slice of the job. Returns true when the whole job is done.
func advance() -> bool:
	match _phase:
		BFS_BLUE:
			if not _seeded:
				_tail = _seed(true, _bd)
				_head = 0
				_seeded = true
			_pump(_bd, BFS_BUDGET)
			if _head >= _tail:
				_d_blue = _bd
				_phase = BFS_RED
				_seeded = false
		BFS_RED:
			if not _seeded:
				_tail = _seed(false, _rd)
				_head = 0
				_seeded = true
			_pump(_rd, BFS_BUDGET)
			if _head >= _tail:
				_d_red = _rd
				_phase = FLOW_BLUE
				_cursor = 0
		FLOW_BLUE:
			_write_flow(_d_blue, _bf, 1)
			if _cursor >= cols * rows:
				_f_blue = _bf
				_phase = FLOW_RED
				_cursor = 0
		FLOW_RED:
			_write_flow(_d_red, _rf, -1)
			if _cursor >= cols * rows:
				_f_red = _rf
				_phase = IDLE
				_cursor = 0
				ready_ok = true
				return true
	return false

## Build the whole field at once (setup, tests, small maps).
func rebuild(obstacles: Array, goals: Array = []) -> void:
	begin(obstacles, goals)
	var guard := 0
	while _phase != IDLE and guard < 100000:
		advance()
		guard += 1
	ready_ok = true

func _seed(toward_keep: bool, d: PackedInt32Array) -> int:
	var n := cols * rows
	var band := length - 2.2 if toward_keep else 1.4
	var near_goal := toward_keep and not _job_goals.is_empty()
	var gx := PackedFloat32Array()
	var gz := PackedFloat32Array()
	for g: Vector2 in _job_goals:
		gx.append(g.x)
		gz.append(g.y)
	var gn := gx.size()
	var tail := 0
	for i in n:
		if solid[i] != 0:
			continue
		var rr := i / cols
		var z := z_origin + (rr + 0.5) * CELL
		var inside := false
		if near_goal:
			var x := x_origin + (i % cols + 0.5) * CELL
			for k in gn:
				# A tight drop-off zone, so the army stops at the keep rather
				# than walking past it to the end of the road.
				if (x - gx[k]) * (x - gx[k]) + (z - gz[k]) * (z - gz[k]) <= 3.24:
					inside = true
					break
		else:
			inside = z >= band if toward_keep else z <= band
		if inside:
			d[i] = 0
			_queue[tail] = i
			tail += 1
	return tail

func _pump(d: PackedInt32Array, budget: int) -> void:
	var spent := 0
	while _head < _tail and spent < budget:
		var i := _queue[_head]
		_head += 1
		spent += 1
		var c := i % cols
		var r := i / cols
		var nd := d[i] + 1
		for k in 8:
			var cc := c + _nb_dc[k]
			if cc < 0 or cc >= cols:
				continue
			var rr := r + _nb_dr[k]
			if rr < 0 or rr >= rows:
				continue
			var j := rr * cols + cc
			if solid[j] != 0 or d[j] >= 0:
				continue
			d[j] = nd
			_queue[_tail] = j
			_tail += 1

func _write_flow(d: PackedInt32Array, f: PackedVector2Array, bias: int) -> void:
	var n := cols * rows
	var spent := 0
	while _cursor < n and spent < FLOW_BUDGET:
		spent += 1
		var i := _cursor
		_cursor += 1
		if solid[i] != 0 or d[i] < 0:
			f[i] = Vector2.ZERO
			continue
		if d[i] == 0:
			f[i] = Vector2.ZERO # already at the destination
			continue
		var c := i % cols
		var r := i / cols
		var here := d[i]
		var bx := 0
		var br := 0
		# Straight steps first: an army that walks up the road should not weave.
		# Only when no cardinal neighbour is closer do diagonals come into it.
		for sweep in 2:
			for k in 8:
				if int(_nb_diag[k]) != sweep:
					continue
				var cc := c + _nb_dc[k]
				if cc < 0 or cc >= cols:
					continue
				var rr := r + _nb_dr[k]
				if rr < 0 or rr >= rows:
					continue
				var j := rr * cols + cc
				if solid[j] != 0 or d[j] < 0 or d[j] >= here:
					continue
				here = d[j]
				bx = _nb_dc[k]
				br = _nb_dr[k]
			if bx != 0 or br != 0:
				break
		if bx == 0 and br == 0:
			f[i] = Vector2(0.0, float(bias))
		else:
			f[i] = Vector2(float(bx), float(br)).normalized()

func _mark(obstacles: Array) -> void:
	solid.fill(0)
	# Lane bounds once per row: half_width/center are pure functions of z, and
	# calling them per cell was most of the rebuild cost.
	var row_hw := PackedFloat32Array()
	var row_c := PackedFloat32Array()
	row_hw.resize(rows)
	row_c.resize(rows)
	for r in rows:
		var z := z_origin + (r + 0.5) * CELL
		if z < -0.3 or z > length + 0.6:
			row_hw[r] = -1.0
			continue
		row_hw[r] = LevelData.half_width(lane, clampf(z, 0.0, length)) - PAD
		row_c[r] = LevelData.center(lane, clampf(z, 0.0, length)) if curved else 0.0
	var x0 := x_origin + CELL * 0.5
	for r in rows:
		var base := r * cols
		var hw := row_hw[r]
		if hw <= 0.0:
			for c in cols:
				solid[base + c] = 1
			continue
		var c := row_c[r]
		for i in cols:
			solid[base + i] = 1 if absf(x0 + i * CELL - c) > hw else 0
	for o in obstacles:
		var k := str(o["kind"])
		match k:
			"wall", "door", "pit", "rift":
				if o.get("open", false):
					continue
				_block_rect(float(o["x"]), float(o["z"]), float(o.get("w", 1.0)), float(o.get("d", 1.0)) + PAD * 2.0)
			"barricade":
				if float(o.get("hp", 1.0)) <= 0.0:
					continue
				_block_rect(float(o["x"]), float(o["z"]), float(o.get("w", 1.0)), float(o.get("d", 0.6)) + PAD)
			"post":
				_block_circle(float(o["x"]), float(o["z"]), float(o.get("r", 0.5)) + PAD)
			"pipe", "spikes", "speed", "rotor":
				pass # passable: hazards and shortcuts, not walls

func _block_rect(cx: float, cz: float, w: float, d: float) -> void:
	var r0 := int(floor((cz - d * 0.5 - z_origin) / CELL))
	var r1 := int(ceil((cz + d * 0.5 - z_origin) / CELL))
	var c0 := int(floor((cx - w * 0.5 - x_origin) / CELL))
	var c1 := int(ceil((cx + w * 0.5 - x_origin) / CELL))
	for r in range(maxi(r0, 0), mini(r1 + 1, rows)):
		var base := r * cols
		for c in range(maxi(c0, 0), mini(c1 + 1, cols)):
			solid[base + c] = 1

func _block_circle(cx: float, cz: float, rad: float) -> void:
	var r0 := int(floor((cz - rad - z_origin) / CELL))
	var r1 := int(ceil((cz + rad - z_origin) / CELL))
	var c0 := int(floor((cx - rad - x_origin) / CELL))
	var c1 := int(ceil((cx + rad - x_origin) / CELL))
	var rr := rad * rad
	for r in range(maxi(r0, 0), mini(r1 + 1, rows)):
		var dz := z_origin + (r + 0.5) * CELL - cz
		var base := r * cols
		for c in range(maxi(c0, 0), mini(c1 + 1, cols)):
			var dx := x_origin + (c + 0.5) * CELL - cx
			if dx * dx + dz * dz <= rr:
				solid[base + c] = 1

func index_of(x: float, z: float) -> int:
	var c := int((x - x_origin) / CELL)
	var r := int((z - z_origin) / CELL)
	if c < 0 or c >= cols or r < 0 or r >= rows:
		return -1
	return r * cols + c

func walkable_at(x: float, z: float) -> bool:
	var i := index_of(x, z)
	return i >= 0 and solid[i] == 0

## Unit direction toward the enemy keep (team 0) or the cannon (team 1).
func dir(x: float, z: float, team: int) -> Vector2:
	var i := index_of(x, z)
	if i < 0:
		return Vector2(0.0, 1.0 if team == 0 else -1.0)
	if team == 0:
		return _f_blue[i] if i < _f_blue.size() else Vector2.ZERO
	return _f_red[i] if i < _f_red.size() else Vector2.ZERO

func dist_to_keep(x: float, z: float) -> int:
	var i := index_of(x, z)
	return _d_blue[i] if i >= 0 and i < _d_blue.size() else -1

## Centre of the nearest cell that is free, for a soldier pushed into a wall.
func nearest_open(x: float, z: float) -> Vector2:
	var i0 := index_of(x, z)
	if i0 >= 0 and solid[i0] == 0:
		return Vector2(x, z)
	for ring in range(1, 8):
		for dr in range(-ring, ring + 1):
			for dc in range(-ring, ring + 1):
				if absi(dr) != ring and absi(dc) != ring:
					continue
				var i := index_of(x + dc * CELL, z + dr * CELL)
				if i >= 0 and solid[i] == 0:
					return Vector2(x_origin + (int(i % cols) + 0.5) * CELL, z_origin + (int(i / cols) + 0.5) * CELL)
	return Vector2(x, z)

## How many walkable cells the army can use, and how many are walled off.
func coverage() -> Dictionary:
	var open := 0
	var blocked := 0
	var unreachable := 0
	for i in cols * rows:
		if solid[i] != 0:
			blocked += 1
		elif i < _d_blue.size() and _d_blue[i] < 0:
			unreachable += 1
		else:
			open += 1
	return {"open": open, "blocked": blocked, "unreachable": unreachable}

## Split the map down the middle and count usable cells on each side, so a test
## can prove a fork really has two walkable branches.
func sides() -> Array:
	var left := 0
	var right := 0
	var mid := x_origin + cols * CELL * 0.5
	for i in cols * rows:
		if solid[i] != 0:
			continue
		if i < _d_blue.size() and _d_blue[i] < 0:
			continue
		var x := x_origin + (int(i % cols) + 0.5) * CELL
		if x < mid:
			left += 1
		else:
			right += 1
	return [left, right]
