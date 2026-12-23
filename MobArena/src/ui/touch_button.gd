extends Control
## Round battle button that works with any finger (Godot's Button only follows
## the first touch) and shows a charge ring.

signal tapped

const UIKit := preload("res://src/ui/ui_kit.gd")

var color := Color.WHITE
var charge := 0.0
var glyph := ""
var caption := ""
var _was_ready := false
var _pulse := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_charge(v: float) -> void:
	charge = clampf(v, 0.0, 1.0)
	queue_redraw()

func _process(delta: float) -> void:
	if charge >= 1.0:
		_pulse += delta
		queue_redraw()
	_was_ready = charge >= 1.0

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch and event.pressed:
		var local := get_global_transform_with_canvas().affine_inverse() * event.position as Vector2
		if Rect2(Vector2.ZERO, size).has_point(local):
			get_viewport().set_input_as_handled()
			tapped.emit()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 6.0
	var ready := charge >= 1.0
	if ready:
		r += sin(_pulse * 7.0) * 3.0
	draw_circle(c, r + 5.0, UIKit.INK)
	draw_circle(c, r, color.darkened(0.55) if not ready else color)
	if not ready and charge > 0.0:
		var pts := PackedVector2Array([c])
		var steps := 40
		for i in steps + 1:
			var a := -PI / 2 + TAU * charge * i / steps
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		if charge > 0.02:
			draw_colored_polygon(pts, color.darkened(0.15))
	var f := UIKit.font()
	var fs := int(r * 0.42)
	var w := size.x
	draw_string_outline(f, Vector2(0, c.y + fs * 0.1), glyph, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 8, UIKit.INK)
	draw_string(f, Vector2(0, c.y + fs * 0.1), glyph, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color.WHITE)
	var sub := caption if not ready else Loc.t("ready")
	draw_string_outline(f, Vector2(0, c.y + fs * 1.1), sub, HORIZONTAL_ALIGNMENT_CENTER, w, int(fs * 0.65), 6, UIKit.INK)
	draw_string(f, Vector2(0, c.y + fs * 1.1), sub, HORIZONTAL_ALIGNMENT_CENTER, w, int(fs * 0.65), UIKit.GOLD if ready else Color.WHITE)
