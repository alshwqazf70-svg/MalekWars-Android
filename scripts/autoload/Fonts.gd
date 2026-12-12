extends Node

## Load imported font resources through ResourceLoader. Godot exports imported
## TTF files as .fontdata resources inside APKs; the original source TTF path is
## not guaranteed to exist as a raw FileAccess file in an exported PCK.

var regular: FontFile
var bold: FontFile
var title: FontFile
var ok := false


func _ready() -> void:
	ensure()


func ensure() -> void:
	if ok and regular != null and bold != null and title != null:
		return
	regular = _load("res://assets/fonts/NotoSansArabic-Regular.ttf")
	bold = _load("res://assets/fonts/NotoSansArabic-Bold.ttf")
	title = _load("res://assets/fonts/NotoNaskhArabic-Bold.ttf")
	ok = regular != null and bold != null and title != null
	if not ok:
		push_error("فشل تحميل الخط العربي المضمّن.")


func _load(path: String) -> FontFile:
	if not ResourceLoader.exists(path):
		push_error("مورد الخط غير موجود: %s" % path)
		return null
	var font := ResourceLoader.load(path) as FontFile
	if font == null:
		push_error("تعذر تحميل مورد الخط: %s" % path)
		return null
	font.allow_system_fallback = true
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.hinting = TextServer.HINTING_LIGHT
	return font
