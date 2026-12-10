extends Node

## Loads bundled Arabic fonts from disk bytes so the game never depends
## on a generated .import cache or on a font installed on the phone.

var regular: FontFile
var bold: FontFile
var title: FontFile
var ok := false


func _ready() -> void:
	ensure()


func ensure() -> void:
	if ok and regular != null:
		return
	regular = _load("res://assets/fonts/NotoSansArabic-Regular.ttf")
	bold = _load("res://assets/fonts/NotoSansArabic-Bold.ttf")
	title = _load("res://assets/fonts/NotoNaskhArabic-Bold.ttf")
	ok = regular != null
	if not ok:
		push_error("فشل تحميل الخط العربي المضمّن.")


func _load(path: String) -> FontFile:
	if not FileAccess.file_exists(path):
		push_error("ملف الخط غير موجود: %s" % path)
		return null
	var f := FontFile.new()
	var err := f.load_dynamic_font(path)
	if err != OK:
		# Fallback: raw bytes
		f.data = FileAccess.get_file_as_bytes(path)
		if f.data.is_empty():
			push_error("تعذر قراءة الخط: %s (%s)" % [path, err])
			return null
	f.allow_system_fallback = false
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	return f
