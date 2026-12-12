class_name PerformanceMeter
extends Label

## On-screen FPS / quality readout. Cheap; samples a few times per second.

var _acc := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 12
	offset_top = 66
	offset_right = 280
	offset_bottom = 94
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", Color(0.92, 0.86, 0.62, 0.88))
	z_index = 80
	_refresh()


func _process(delta: float) -> void:
	var show := true
	if GameState:
		show = bool(GameState.settings.get("show_fps", false))
	visible = show
	if not show:
		return
	_acc += delta
	if _acc < 0.25:
		return
	_acc = 0.0
	_refresh()


func _refresh() -> void:
	var q := "med"
	if GameState:
		q = GameState.quality()
	var qn := q
	if Loc:
		if q == "low":
			qn = Loc.t("quality_low")
		elif q == "high":
			qn = Loc.t("quality_high")
		else:
			qn = Loc.t("quality_med")
	var title := "FPS"
	if Loc:
		title = Loc.t("fps")
	text = "%s  %d    %s" % [title, Engine.get_frames_per_second(), qn]
