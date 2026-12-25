extends RefCounted
## Shared theme and widget helpers so every screen looks consistent.

const INK := Color(0.07, 0.08, 0.18)
const PANEL := Color(0.13, 0.15, 0.32, 0.97)
const CARD := Color(0.19, 0.22, 0.45)
const BLUE := Color(0.16, 0.55, 0.98)
const GREEN := Color(0.16, 0.72, 0.4)
const GOLD := Color(1.0, 0.76, 0.18)
const RED := Color(0.92, 0.28, 0.27)
const PURPLE := Color(0.52, 0.32, 0.92)
const GREY := Color(0.36, 0.38, 0.5)

static var _font: Font

static func font() -> Font:
	if _font == null:
		var ar: FontFile = load("res://assets/fonts/NotoSansArabic-Bold.ttf")
		var latin: FontFile = load("res://assets/fonts/NotoSans-Bold.ttf")
		ar.fallbacks = [latin]
		_font = ar
	return _font

static func box(color: Color, radius: int = 24, border: Color = Color(0, 0, 0, 0), bottom: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	if bottom > 0:
		s.border_width_bottom = bottom
		s.border_color = color.darkened(0.35)
	if border.a > 0:
		s.set_border_width_all(4)
		s.border_color = border
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 30
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 6)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 32))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_outline_color", "Button", INK)
	t.set_constant("outline_size", "Button", 6)
	return t

static func label(text: String, size: int = 30, color: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func button(text: String, color: Color = BLUE, size: int = 34, min_size := Vector2(0, 84)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", box(color, 26, Color(0, 0, 0, 0), 8))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.08), 26, Color(0, 0, 0, 0), 8))
	b.add_theme_stylebox_override("pressed", box(color.darkened(0.15), 26, Color(0, 0, 0, 0), 2))
	b.add_theme_stylebox_override("disabled", box(GREY, 26, Color(0, 0, 0, 0), 8))
	b.pressed.connect(func():
		Audio.play("click"))
	# Springy feel: the button squashes under the finger and bounces back.
	b.button_down.connect(func(): _spring(b, 0.93, 0.08))
	b.button_up.connect(func(): _spring(b, 1.0, 0.28))
	return b

static func _spring(c: Control, to: float, seconds: float) -> void:
	if not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	c.create_tween().tween_property(c, "scale", Vector2.ONE * to, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Puts a vector icon inside the leading edge of a button.
static func with_icon(b: Button, kind: String, size: float = 52.0) -> Button:
	var i := icon(kind, size, Color.WHITE)
	b.add_child(i)
	var rtl := Loc.is_rtl()
	i.set_anchors_preset(Control.PRESET_CENTER_RIGHT if rtl else Control.PRESET_CENTER_LEFT)
	i.offset_left = -size - 18.0 if rtl else 18.0
	i.offset_right = -18.0 if rtl else 18.0 + size
	i.offset_top = -size * 0.5
	i.offset_bottom = size * 0.5
	return b

## Entrance: the control pops in after `delay` seconds.
static func pop_in(c: Control, delay: float) -> void:
	c.modulate.a = 0.0
	c.ready.connect(func():
		c.pivot_offset = c.size * 0.5
		c.scale = Vector2.ONE * 0.6
		var tw := c.create_tween().set_parallel(true)
		tw.tween_property(c, "modulate:a", 1.0, 0.2).set_delay(delay)
		tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		, CONNECT_ONE_SHOT)

## Endless gentle heartbeat for the thing the player should press.
static func pulse(c: Control, amount: float = 1.04, seconds: float = 0.7) -> void:
	c.ready.connect(func():
		c.resized.connect(func(): c.pivot_offset = c.size * 0.5)
		c.pivot_offset = c.size * 0.5
		var tw := c.create_tween().set_loops()
		tw.tween_property(c, "scale", Vector2.ONE * amount, seconds).set_delay(0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(c, "scale", Vector2.ONE, seconds).set_trans(Tween.TRANS_SINE)
		, CONNECT_ONE_SHOT)

static func panel(color: Color = PANEL, radius: int = 32) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, radius))
	return p

static func vbox(sep: int = 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func margin(child: Control, m: int = 24) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	c.add_child(child)
	return c

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

static func progress(value: float, max_value: float, color: Color, height: int = 22) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.max_value = max_value
	p.value = value
	p.custom_minimum_size = Vector2(0, height)
	p.add_theme_stylebox_override("background", box(Color(0, 0, 0, 0.45), height / 2))
	p.add_theme_stylebox_override("fill", box(color, height / 2))
	for s in ["background", "fill"]:
		var sb: StyleBoxFlat = p.get_theme_stylebox(s)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		sb.content_margin_left = 0
		sb.content_margin_right = 0
	return p

static func icon(kind: String, size: float, color: Color = GOLD, count: int = 1, filled: int = 1) -> Control:
	var i := Icon.new()
	i.kind = kind
	i.color = color
	i.count = count
	i.filled = filled
	i.custom_minimum_size = Vector2(size * count, size)
	return i

static func stars(n: int, size: float = 40.0) -> Control:
	return icon("star", size, GOLD, 3, n)

## Vector icons drawn in code (the fonts have no symbol glyphs).
class Icon:
	extends Control
	var kind := "star"
	var color := Color.WHITE
	var count := 1
	var filled := 1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s := minf(size.x / count, size.y)
		var origin := Vector2((size.x - s * count) * 0.5, size.y * 0.5)
		for i in count:
			var c := origin + Vector2(s * (i + 0.5), 0)
			var col := color if i < filled else Color(0, 0, 0, 0.45)
			var w := s * 0.11
			match kind:
				"play":
					draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.28, -s * 0.38), c + Vector2(s * 0.4, 0), c + Vector2(-s * 0.28, s * 0.38)]), col)
				"infinity":
					draw_arc(c + Vector2(-s * 0.22, 0), s * 0.21, 0, TAU, 20, col, w, true)
					draw_arc(c + Vector2(s * 0.22, 0), s * 0.21, 0, TAU, 20, col, w, true)
				"castle":
					draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.05), Vector2(s * 0.72, s * 0.45)), col)
					for k in 3:
						draw_rect(Rect2(c + Vector2(-s * 0.36 + k * s * 0.28, -s * 0.38), Vector2(s * 0.16, s * 0.34)), col)
					draw_circle(c + Vector2(0, s * 0.3), s * 0.1, INK)
				"cards":
					draw_set_transform(c, -0.28)
					draw_rect(Rect2(Vector2(-s * 0.34, -s * 0.34), Vector2(s * 0.42, s * 0.62)), col.darkened(0.25))
					draw_set_transform(c, 0.18)
					draw_rect(Rect2(Vector2(-s * 0.12, -s * 0.34), Vector2(s * 0.44, s * 0.66)), col)
					draw_set_transform(Vector2.ZERO)
				"flag":
					draw_line(c + Vector2(-s * 0.26, -s * 0.42), c + Vector2(-s * 0.26, s * 0.42), col, w, true)
					draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.22, -s * 0.4), c + Vector2(s * 0.38, -s * 0.22), c + Vector2(-s * 0.22, s * 0.02)]), col)
				"swords":
					for side: float in [-1.0, 1.0]:
						draw_line(c + Vector2(side * s * 0.36, -s * 0.38), c + Vector2(-side * s * 0.3, s * 0.32), col, w, true)
						draw_line(c + Vector2(-side * s * 0.34, s * 0.12), c + Vector2(-side * s * 0.1, s * 0.36), col, w, true)
				"target":
					draw_arc(c, s * 0.36, 0, TAU, 24, col, w, true)
					draw_circle(c, s * 0.13, col)
				"gear":
					draw_arc(c, s * 0.22, 0, TAU, 24, col, s * 0.16, true)
					for k in 8:
						var a := k * TAU / 8.0
						draw_line(c + Vector2(cos(a), sin(a)) * s * 0.25, c + Vector2(cos(a), sin(a)) * s * 0.44, col, w * 1.3, true)
				"gift":
					draw_rect(Rect2(c + Vector2(-s * 0.34, -s * 0.06), Vector2(s * 0.68, s * 0.44)), col)
					draw_rect(Rect2(c + Vector2(-s * 0.4, -s * 0.22), Vector2(s * 0.8, s * 0.14)), col)
					draw_rect(Rect2(c + Vector2(-s * 0.06, -s * 0.22), Vector2(s * 0.12, s * 0.6)), INK)
					for side: float in [-1.0, 1.0]:
						draw_arc(c + Vector2(side * s * 0.13, -s * 0.31), s * 0.11, 0, TAU, 14, col, w * 0.7, true)
				"star":
					var pts := PackedVector2Array()
					for k in 10:
						var a := -PI / 2 + k * PI / 5
						pts.append(c + Vector2(cos(a), sin(a)) * s * (0.48 if k % 2 == 0 else 0.21))
					draw_colored_polygon(pts, col)
					pts.append(pts[0])
					draw_polyline(pts, INK, s * 0.06, true)
				"coin":
					draw_circle(c, s * 0.46, INK)
					draw_circle(c, s * 0.4, col)
					draw_circle(c, s * 0.24, col.darkened(0.2))
					draw_circle(c, s * 0.17, col.lightened(0.25))
				"lock":
					draw_arc(c + Vector2(0, -s * 0.1), s * 0.2, PI, TAU, 16, col, s * 0.1, true)
					draw_rect(Rect2(c + Vector2(-s * 0.3, -s * 0.1), Vector2(s * 0.6, s * 0.45)), col)
				"sun":
					draw_circle(c, s * 0.2, col)
					for k in 8:
						var a := k * TAU / 8.0
						draw_line(c + Vector2(cos(a), sin(a)) * s * 0.28, c + Vector2(cos(a), sin(a)) * s * 0.44, col, w, true)
				"crown":
					draw_colored_polygon(PackedVector2Array([
						c + Vector2(-s * 0.4, s * 0.28), c + Vector2(-s * 0.4, -s * 0.18), c + Vector2(-s * 0.18, s * 0.02),
						c + Vector2(0, -s * 0.34), c + Vector2(s * 0.18, s * 0.02), c + Vector2(s * 0.4, -s * 0.18),
						c + Vector2(s * 0.4, s * 0.28)]), col)
					for k in 3:
						draw_circle(c + Vector2((k - 1) * s * 0.24, s * 0.34), s * 0.05, INK)
				"flame":
					draw_colored_polygon(PackedVector2Array([
						c + Vector2(0, -s * 0.44), c + Vector2(s * 0.26, 0), c + Vector2(0, s * 0.42),
						c + Vector2(-s * 0.26, 0)]), col)
					draw_colored_polygon(PackedVector2Array([
						c + Vector2(0, -s * 0.1), c + Vector2(s * 0.11, s * 0.12), c + Vector2(0, s * 0.3),
						c + Vector2(-s * 0.11, s * 0.12)]), INK)
