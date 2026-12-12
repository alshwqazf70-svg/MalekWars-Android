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
	offset_left = 8
	offset_top = 8
	offset_right = -88
	offset_bottom = 64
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
	portrait.custom_minimum_size = Vector2(88, 44)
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
	var pv := UIKit.vbox(0)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(pv)
	var name_l := UIKit.label(GameState.player_name, 12, UIKit.GOLD)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(name_l)
	var lv_l := UIKit.label("%s %d" % [Loc.t("district_%d" % GameState.districts_unlocked), maxi(1, GameState.building_level("castle"))], 12, UIKit.CREAM)
	lv_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(lv_l)
	hb.add_child(portrait)
	for k in EconomyMath.RES_KEYS:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.custom_minimum_size = Vector2(78, 44)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.07, 0.10, 0.10, 0.92)
		st.border_color = CHIP.get(k, UIKit.GOLD)
		st.set_border_width_all(2)
		st.set_corner_radius_all(10)
		st.content_margin_left = 8
		st.content_margin_right = 8
		st.content_margin_top = 6
		st.content_margin_bottom = 6
		chip.add_theme_stylebox_override("panel", st)
		var lab := UIKit.label("%s %s" % [Loc.t(k), _short(int(GameState.resources.get(k, 0)))], 13, UIKit.CREAM)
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
