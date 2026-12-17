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
	if not GameState.army_changed.is_connected(refresh):
		GameState.army_changed.connect(refresh)
	if not GameState.buildings_changed.is_connected(refresh):
		GameState.buildings_changed.connect(refresh)
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 6)
	add_child(hb)

	var portrait := PanelContainer.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size = Vector2(148, 42)
	var pst := StyleBoxFlat.new()
	pst.bg_color = Color(0.10, 0.18, 0.22, 0.94)
	pst.border_color = UIKit.GOLD
	pst.set_border_width_all(2)
	pst.set_corner_radius_all(10)
	pst.content_margin_left = 8
	pst.content_margin_right = 8
	pst.content_margin_top = 4
	pst.content_margin_bottom = 4
	portrait.add_theme_stylebox_override("panel", pst)
	var pv := VBoxContainer.new()
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_theme_constant_override("separation", 0)
	var name_l := Label.new()
	name_l.text = "👑  %s" % str(GameState.player_name)
	name_l.add_theme_font_size_override("font_size", 13)
	name_l.add_theme_color_override("font_color", UIKit.GOLD)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.clip_text = true
	pv.add_child(name_l)
	var lvl := Label.new()
	lvl.text = "Lv %d" % maxi(1, GameState.building_level("castle"))
	lvl.add_theme_font_size_override("font_size", 11)
	lvl.add_theme_color_override("font_color", UIKit.CREAM)
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(lvl)
	portrait.add_child(pv)
	hb.add_child(portrait)

	var army_panel := PanelContainer.new()
	army_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ast := StyleBoxFlat.new()
	ast.bg_color = Color(0.07, 0.10, 0.10, 0.92)
	ast.border_color = UIKit.GOLD
	ast.set_border_width_all(1)
	ast.set_corner_radius_all(8)
	ast.content_margin_left = 8
	ast.content_margin_right = 8
	ast.content_margin_top = 4
	ast.content_margin_bottom = 4
	army_panel.add_theme_stylebox_override("panel", ast)
	var army_l := Label.new()
	army_l.text = "جيش %s" % _short(GameState.total_army())
	army_l.add_theme_font_size_override("font_size", 13)
	army_l.add_theme_color_override("font_color", UIKit.CREAM)
	army_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	army_panel.add_child(army_l)
	hb.add_child(army_panel)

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
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		chip.add_child(row)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.color = CHIP.get(k, UIKit.GOLD)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(swatch)
		var lab := Label.new()
		lab.text = _short(int(GameState.resources.get(k, 0)))
		lab.add_theme_font_size_override("font_size", 14)
		lab.add_theme_color_override("font_color", UIKit.CREAM)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lab)
		hb.add_child(chip)


func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fM" % (n / 1000000.0)
	if n >= 1000:
		return "%dK" % int(n / 1000)
	return str(n)
