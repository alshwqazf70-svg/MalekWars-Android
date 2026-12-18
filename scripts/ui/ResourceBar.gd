class_name ResourceBar
extends PanelContainer

const CHIP := {"food": Color(0.42, 0.72, 0.22), "wood": Color(0.55, 0.36, 0.16), "stone": Color(0.62, 0.62, 0.58), "iron": Color(0.55, 0.58, 0.64), "gold": Color(0.90, 0.74, 0.22), "gems": Color(0.62, 0.32, 0.78)}
const NAMES := {"food": "غذاء", "wood": "خشب", "stone": "حجر", "iron": "حديد", "gold": "ذهب", "gems": "جواهر"}
var _grid: GridContainer
var _labels := {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	offset_left = 8
	offset_top = 8
	offset_right = -88
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 2)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)
	var keys: Array = ["name", "army"]
	keys.append_array(EconomyMath.RES_KEYS)
	for key in keys:
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0, 38)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.13, 0.14, 0.94)
		style.border_color = CHIP.get(key, UIKit.GOLD)
		style.set_border_width_all(1)
		style.set_corner_radius_all(7)
		style.content_margin_left = 4
		style.content_margin_right = 4
		chip.add_theme_stylebox_override("panel", style)
		var text := Label.new()
		text.clip_text = true
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.add_theme_font_size_override("font_size", 13)
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(text)
		_grid.add_child(chip)
		_labels[key] = text
	GameState.resources_changed.connect(refresh)
	GameState.army_changed.connect(refresh)
	GameState.buildings_changed.connect(refresh)
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_layout)
	_layout()
	refresh()

func _layout() -> void:
	var viewport := get_viewport()
	var viewport_width: float = viewport.get_visible_rect().size.x if viewport != null else 720.0
	_grid.columns = 8 if viewport_width >= 980.0 else 4
	offset_bottom = 50 if _grid.columns == 8 else 90

func refresh() -> void:
	if _labels.is_empty():
		return
	_labels.name.text = "%s · %d" % [GameState.player_name, maxi(1, GameState.building_level("castle"))]
	_labels.army.text = "جيش %s" % _short(GameState.total_army())
	for key in EconomyMath.RES_KEYS:
		_labels[key].text = "%s %s" % [NAMES[key], _short(int(GameState.resources.get(key, 0)))]
		_labels[key].tooltip_text = "%s: %d" % [NAMES[key], int(GameState.resources.get(key, 0))]

func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fM" % (n / 1000000.0)
	if n >= 1000:
		return "%dK" % int(n / 1000)
	return str(n)
