class_name ResourceBar
extends PanelContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_right = -8
	offset_top = 8
	offset_bottom = 62
	mouse_filter = Control.MOUSE_FILTER_STOP
	GameState.resources_changed.connect(refresh)
	refresh()


func refresh() -> void:
	for c in get_children():
		c.queue_free()
	var hb := UIKit.hbox(6)
	add_child(hb)
	for k in EconomyMath.RES_KEYS:
		var v := int(GameState.resources.get(k, 0))
		var l := UIKit.label("%s %s" % [Loc.t(k), _short(v)], 13, UIKit.CREAM)
		hb.add_child(l)


func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fم" % (n / 1000000.0)
	if n >= 1000:
		return "%.1fأ" % (n / 1000.0)
	return str(n)
