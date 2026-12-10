class_name UIKit
extends RefCounted

const GOLD := Color(0.83, 0.65, 0.18)
const TEAL := Color(0.06, 0.22, 0.22)
const TEAL_DEEP := Color(0.04, 0.12, 0.13, 0.94)
const BURG := Color(0.42, 0.12, 0.18)
const CREAM := Color(0.96, 0.91, 0.78)
const INK := Color(0.10, 0.08, 0.06)


static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var font := load("res://assets/fonts/NotoSansArabic-Regular.ttf")
	var font_b := load("res://assets/fonts/NotoSansArabic-Bold.ttf")
	var latin := load("res://assets/fonts/NotoSans-Regular.ttf")
	if font is FontFile and latin is FontFile:
		(font as FontFile).fallbacks = [latin]
	if font_b is FontFile and latin is FontFile:
		(font_b as FontFile).fallbacks = [latin]
	if font:
		t.default_font = font
	t.default_font_size = 18
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.18, 0.12, 0.05)
	btn.border_color = GOLD
	btn.set_border_width_all(2)
	btn.set_corner_radius_all(10)
	btn.content_margin_left = 14
	btn.content_margin_right = 14
	btn.content_margin_top = 8
	btn.content_margin_bottom = 8
	var btn_h := btn.duplicate()
	btn_h.bg_color = Color(0.32, 0.22, 0.08)
	var panel := StyleBoxFlat.new()
	panel.bg_color = TEAL_DEEP
	panel.border_color = GOLD
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(12)
	panel.content_margin_left = 12
	panel.content_margin_right = 12
	panel.content_margin_top = 10
	panel.content_margin_bottom = 10
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_h)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_color", "Label", CREAM)
	if font_b:
		t.set_font("font", "Button", font_b)
	_theme = t
	return t


static func apply(root: Control) -> void:
	root.theme = theme()


static func gold_button(text: String, min_w := 200) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 48)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func icon_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(72, 56)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func label(text: String, size := 18, color := CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func title(text: String) -> Label:
	var l := label(text, 28, GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var f := load("res://assets/fonts/NotoNaskhArabic-Bold.ttf")
	if f:
		l.add_theme_font_override("font", f)
	return l


static func panel() -> PanelContainer:
	return PanelContainer.new()


static func dimmer() -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0, 0, 0, 0.55)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


static func hbox(sep := 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b
