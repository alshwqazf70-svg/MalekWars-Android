extends RefCounted
## Uniform grid with intrusive linked lists (no allocations per tick).

var cell := 0.9
var min_x := -8.0
var min_z := -4.0
var cols := 18
var rows := 60
var head := PackedInt32Array()
var next := PackedInt32Array()
## Rows that actually hold someone; searches never walk the empty road.
var used := PackedInt32Array()

func _init(capacity: int, width: float = 16.0, length: float = 54.0) -> void:
	cols = int(ceil(width / cell))
	rows = int(ceil(length / cell))
	min_x = -width * 0.5
	head.resize(cols * rows)
	next.resize(capacity)
	used.resize(rows)
	clear()

func clear() -> void:
	head.fill(-1)
	used.fill(0)

func col_of(ux: float) -> int:
	return clampi(int((ux - min_x) / cell), 0, cols - 1)

func row_of(uz: float) -> int:
	return clampi(int((uz - min_z) / cell), 0, rows - 1)

func insert(i: int, ux: float, uz: float) -> void:
	var r := row_of(uz)
	used[r] = 1
	var c := r * cols + col_of(ux)
	next[i] = head[c]
	head[c] = i
