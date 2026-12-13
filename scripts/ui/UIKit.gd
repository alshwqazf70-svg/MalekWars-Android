class_name UIKit
extends RefCounted

const GOLD := Color(0.83, 0.65, 0.18)
const TEAL := Color(0.06, 0.22, 0.22)
const TEAL_DEEP := Color(0.05, 0.14, 0.15, 0.94)
const BURG := Color(0.42, 0.12, 0.18)
const CREAM := Color(0.96, 0.91, 0.78)
const INK := Color(0.10, 0.08, 0.06)
const TOUCH_MIN := 56.0

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	Fonts.ensure()
	var t := Theme.new()
	if Fonts.regular:
		t.default_font = Fonts.regular
	t.default_font_size = 18
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.16, 0.11, 0.05)
	btn.border_color = GOLD
	btn.set_border_width_all(2)
	btn.set_corner_radius_all(12)
	btn.content_margin_left = 16
	btn.content_margin_right = 16
	btn.content_margin_top = 10
	btn.content_margin_bottom = 10
	var btn_h := btn.duplicate()
	btn_h.bg_color = Color(0.32, 0.22, 0.08)
	var panel := StyleBoxFlat.new()
	panel.bg_color = TEAL_DEEP
	panel.border_color = GOLD
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(14)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_h)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_color", "Label", CREAM)
	if Fonts.bold:
		t.set_font("font", "Button", Fonts.bold)
	_theme = t
	return t


static func apply(root: Control) -> void:
	root.theme = theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL


static func gold_button(text: String, min_w := 200) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(maxf(float(min_w), TOUCH_MIN), TOUCH_MIN)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	# Autowrap on a zero-width HBox child stacks Arabic glyphs into a vertical column.
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_direction = Control.TEXT_DIRECTION_AUTO
	b.clip_text = false
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


static func bind_tap(b: BaseButton, cb: Callable) -> void:
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.focus_mode = Control.FOCUS_NONE
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	if not b.pressed.is_connected(cb):
		b.pressed.connect(cb)


static func icon_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(72, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = false
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


static func label(text: String, size := 18, color := CREAM, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if Fonts.regular:
		l.add_theme_font_override("font", Fonts.regular)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.text_direction = Control.TEXT_DIRECTION_AUTO
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if wrap:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func title(text: String) -> Label:
	var l := label(text, 28, GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if Fonts.title:
		l.add_theme_font_override("font", Fonts.title)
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
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b
