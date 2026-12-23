extends Control
## The player's keep, drawn in code. Every building grows with its level.

var levels := {"logistics": 0, "defense": 0, "arsenal": 0}

func _init() -> void:
	custom_minimum_size = Vector2(0, 430)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _block(x: float, ground: float, w: float, h: float, col: Color) -> void:
	draw_rect(Rect2(x - w * 0.5, ground - h, w, h), col)
	draw_rect(Rect2(x + w * 0.22, ground - h, w * 0.28, h), col.darkened(0.18))
	draw_rect(Rect2(x - w * 0.56, ground - h - 10, w * 1.12, 12), Color(0.95, 0.93, 0.86))
	for row in int(h / 46.0):
		for k in [-0.24, 0.12]:
			var at := Vector2(x + w * k - 9, ground - 38 - row * 46)
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(26, 32)), Color(0.95, 0.93, 0.86))
			draw_rect(Rect2(at, Vector2(18, 24)), Color(1.0, 0.8, 0.35))

func _draw() -> void:
	var w := size.x
	var ground := size.y - 40.0
	draw_rect(Rect2(0, 0, w, size.y), Color(0.45, 0.72, 0.96))
	draw_circle(Vector2(w * 0.86, 62), 34, Color(1.0, 0.9, 0.55))
	for k in 5:
		var x := w * (0.05 + k * 0.23)
		var peak := Vector2(x, ground - 200 - (k % 2) * 40)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 150, ground), peak, Vector2(x + 150, ground)]),
			Color(0.5, 0.56, 0.78))
	draw_rect(Rect2(0, ground, w, 40), Color(0.9, 0.78, 0.55))
	var lg: int = levels["logistics"]
	var df: int = levels["defense"]
	var ar: int = levels["arsenal"]
	_block(w * 0.2, ground, 130, 100 + lg * 7, Color(0.72, 0.48, 0.3))
	_block(w * 0.8, ground, 130, 100 + ar * 7, Color(0.55, 0.36, 0.55))
	_block(w * 0.5, ground, 150, 180 + (lg + df + ar) * 2, Color(0.66, 0.42, 0.27))
	var flag := Vector2(w * 0.5, ground - 190 - (lg + df + ar) * 2)
	draw_line(flag, flag - Vector2(0, 54), Color(0.2, 0.15, 0.2), 5)
	draw_colored_polygon(PackedVector2Array([flag - Vector2(0, 54), flag + Vector2(52, -40), flag - Vector2(0, 24)]),
		Color(0.16, 0.55, 0.98))
	var wall := 44.0 + df * 3.0
	var x := 20.0
	while x < w - 20.0:
		draw_rect(Rect2(x, ground - wall, 34, wall), Color(0.62, 0.6, 0.66))
		draw_rect(Rect2(x, ground - wall - 14, 16, 16), Color(0.62, 0.6, 0.66))
		x += 36.0
	draw_rect(Rect2(w * 0.5 - 34, ground - 62, 68, 62), Color(0.3, 0.18, 0.12))
