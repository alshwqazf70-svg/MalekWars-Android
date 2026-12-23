extends RefCounted
## Uniform grid with intrusive linked lists (no allocations per tick).

var cell := 0.9
var min_x := -8.0
var min_z := -4.0
var cols := 18
var rows := 60
var head := PackedInt32Array()
var next := PackedInt32Array()

func _init(capacity: int, width: float = 16.0, length: float = 54.0) -> void:
	cols = int(ceil(width / cell))
	rows = int(ceil(length / cell))
	min_x = -width * 0.5
	head.resize(cols * rows)
	next.resize(capacity)
	clear()

func clear() -> void:
	head.fill(-1)

func col_of(ux: float) -> int:
	return clampi(int((ux - min_x) / cell), 0, cols - 1)

func row_of(uz: float) -> int:
	return clampi(int((uz - min_z) / cell), 0, rows - 1)

func insert(i: int, ux: float, uz: float) -> void:
	var c := row_of(uz) * cols + col_of(ux)
	next[i] = head[c]
	head[c] = i
