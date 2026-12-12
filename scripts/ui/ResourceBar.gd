class_name ResourceBar
extends PanelContainer

const CHIP := {
	"food": Color(0.28, 0.55, 0.18),
	"wood": Color(0.45, 0.30, 0.12),
	"stone": Color(0.50, 0.50, 0.48),
	"iron": Color(0.42, 0.46, 0.52),
	"gold": Color(0.78, 0.62, 0.16),
	"gems": Color(0.42, 0.22, 0.55),
}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = 6
	offset_right = -6
	offset_top = 6
	offset_bottom = 64
	# This is a display-only overlay; do not swallow taps intended for the 3D world.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.resources_changed.connect(refresh)
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	var hb := UIKit.hbox(5)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)
	for k in EconomyMath.RES_KEYS:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.07, 0.10, 0.10, 0.92)
		st.border_color = CHIP.get(k, UIKit.GOLD)
		st.set_border_width_all(2)
		st.set_corner_radius_all(10)
		st.content_margin_left = 8
		st.content_margin_right = 8
		st.content_margin_top = 4
		st.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", st)
		var lab := UIKit.label("%s  %s" % [Loc.t(k), _short(int(GameState.resources.get(k, 0)))], 13, UIKit.CREAM)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(lab)
		hb.add_child(chip)


func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fم" % (n / 1000000.0)
	if n >= 1000:
		return "%.1fأ" % (n / 1000.0)
	return str(n)
