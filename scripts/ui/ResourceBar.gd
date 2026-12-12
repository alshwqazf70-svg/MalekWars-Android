class_name ResourceBar
extends PanelContainer

const CHIP := {
	"food": Color(0.42, 0.72, 0.22),
	"wood": Color(0.55, 0.36, 0.16),
	"stone": Color(0.62, 0.62, 0.58),
	"iron": Color(0.55, 0.58, 0.64),
	"gold": Color(0.90, 0.74, 0.22),
	"gems": Color(0.62, 0.32, 0.78),
}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_top = 8
	offset_right = -88
	offset_bottom = 58
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.resources_changed.connect(refresh)
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	var hb := UIKit.hbox(6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(hb)
	var portrait := PanelContainer.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size = Vector2(96, 42)
	var pst := StyleBoxFlat.new()
	pst.bg_color = Color(0.10, 0.22, 0.28, 0.94)
	pst.border_color = UIKit.GOLD
	pst.set_border_width_all(2)
	pst.set_corner_radius_all(10)
	pst.content_margin_left = 8
	pst.content_margin_right = 8
	pst.content_margin_top = 4
	pst.content_margin_bottom = 4
	portrait.add_theme_stylebox_override("panel", pst)
	var name_l := UIKit.label("%s  %d" % [GameState.player_name, maxi(1, GameState.building_level("castle"))], 13, UIKit.GOLD)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(name_l)
	hb.add_child(portrait)
	for k in EconomyMath.RES_KEYS:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.custom_minimum_size = Vector2(70, 42)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.07, 0.10, 0.10, 0.92)
		st.border_color = CHIP.get(k, UIKit.GOLD)
		st.set_border_width_all(2)
		st.set_corner_radius_all(10)
		st.content_margin_left = 6
		st.content_margin_right = 8
		st.content_margin_top = 4
		st.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", st)
		var row := UIKit.hbox(6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(row)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.color = CHIP.get(k, UIKit.GOLD)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(swatch)
		var lab := UIKit.label(_short(int(GameState.resources.get(k, 0))), 14, UIKit.CREAM)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lab)
		hb.add_child(chip)


func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fم" % (n / 1000000.0)
	if n >= 1000:
		return "%.1fأ" % (n / 1000.0)
	return str(n)
