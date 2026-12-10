extends Node

## Bilingual string table. Default Arabic; English is a first-class toggle.

var lang: String = "ar"

var _t: Dictionary = {
	"app_title": {"ar": "مالك وورز", "en": "MALEK WARS"},
	"subtitle": {"ar": "مملكة. جيش. مجد.", "en": "Kingdom. Army. Glory."},
	"play": {"ar": "ادخل المملكة", "en": "Enter Kingdom"},
	"kingdom": {"ar": "المملكة", "en": "Kingdom"},
	"campaign": {"ar": "الحملة", "en": "Campaign"},
	"world": {"ar": "العالم", "en": "World"},
	"army": {"ar": "الجيش", "en": "Army"},
	"heroes": {"ar": "الأبطال", "en": "Heroes"},
	"research": {"ar": "الأبحاث", "en": "Research"},
	"settings": {"ar": "الإعدادات", "en": "Settings"},
	"back": {"ar": "رجوع", "en": "Back"},
	"close": {"ar": "إغلاق", "en": "Close"},
	"build": {"ar": "بناء", "en": "Build"},
	"upgrade": {"ar": "ترقية", "en": "Upgrade"},
	"train": {"ar": "تدريب", "en": "Train"},
	"heal": {"ar": "علاج", "en": "Heal"},
	"craft": {"ar": "تصنيع", "en": "Craft"},
	"equip": {"ar": "تجهيز", "en": "Equip"},
	"march": {"ar": "مسير", "en": "March"},
	"attack": {"ar": "هجوم", "en": "Attack"},
	"start_battle": {"ar": "ابدأ المعركة", "en": "Start Battle"},
	"victory": {"ar": "نصر", "en": "Victory"},
	"defeat": {"ar": "هزيمة", "en": "Defeat"},
	"continue": {"ar": "متابعة", "en": "Continue"},
	"retry": {"ar": "إعادة", "en": "Retry"},
	"paused": {"ar": "إيقاف", "en": "Paused"},
	"speed": {"ar": "السرعة", "en": "Speed"},
	"language": {"ar": "اللغة", "en": "Language"},
	"quality": {"ar": "الجودة", "en": "Quality"},
	"quality_low": {"ar": "منخفضة", "en": "Low"},
	"quality_med": {"ar": "متوسطة", "en": "Medium"},
	"quality_high": {"ar": "عالية", "en": "High"},
	"music": {"ar": "الموسيقى", "en": "Music"},
	"sfx": {"ar": "المؤثرات", "en": "Sound"},
	"food": {"ar": "طعام", "en": "Food"},
	"wood": {"ar": "خشب", "en": "Wood"},
	"stone": {"ar": "حجر", "en": "Stone"},
	"iron": {"ar": "حديد", "en": "Iron"},
	"gold": {"ar": "ذهب", "en": "Gold"},
	"gems": {"ar": "جواهر", "en": "Gems"},
	"level": {"ar": "مستوى", "en": "Lv"},
	"locked": {"ar": "مقفل", "en": "Locked"},
	"coming": {"ar": "قريباً — اللعب الجماعي غير مفعّل", "en": "Coming later — no multiplayer yet"},
	"not_enough": {"ar": "الموارد لا تكفي", "en": "Not enough resources"},
	"busy": {"ar": "المبنى مشغول", "en": "Building busy"},
	"complete": {"ar": "اكتمل", "en": "Complete"},
	"in_progress": {"ar": "جارٍ", "en": "In progress"},
	"tap_move": {"ar": "المس الأرض لتحريك الجيش", "en": "Tap ground to rally the army"},
	"tap_skill": {"ar": "المهارات", "en": "Skills"},
	"stars": {"ar": "نجوم", "en": "Stars"},
	"rewards": {"ar": "المكافآت", "en": "Rewards"},
	"wounded": {"ar": "جرحى", "en": "Wounded"},
	"idle": {"ar": "جاهز", "en": "Ready"},
	"chapter": {"ar": "فصل", "en": "Chapter"},
	"stage": {"ar": "مرحلة", "en": "Stage"},
	"objective": {"ar": "الهدف", "en": "Objective"},
	"defeat_all": {"ar": "اهزم كل الأعداء", "en": "Defeat all enemies"},
	"new_game_hint": {"ar": "ابنِ مملكتك، درّب جيشك، وحرّر الأرض.", "en": "Build your kingdom, train an army, free the land."},
	"save_ok": {"ar": "تم الحفظ", "en": "Saved"},
	"alliance": {"ar": "التحالف", "en": "Alliance"},
	"inventory": {"ar": "المخزون", "en": "Inventory"},
	"workshop": {"ar": "الورشة", "en": "Workshop"},
	"hospital": {"ar": "المستشفى", "en": "Hospital"},
	"barracks": {"ar": "الثكنات", "en": "Barracks"},
	"select_heroes": {"ar": "اختر الأبطال", "en": "Select heroes"},
	"deploy": {"ar": "انشر الجيش", "en": "Deploy"},
	"no_army": {"ar": "لا يوجد جنود. درّب جيشاً في الثكنات.", "en": "No troops. Train an army at the barracks."},
	"arrived": {"ar": "وصل الجيش", "en": "Army arrived"},
	"offline": {"ar": "إنتاج أثناء الغياب", "en": "Offline production"},
}

signal language_changed(code: String)


func t(key: String) -> String:
	var row: Variant = _t.get(key)
	if row is Dictionary:
		return str(row.get(lang, row.get("en", key)))
	return key


func unit_name(id: String) -> String:
	return Catalog.unit_name(id, lang)


func hero_name(id: String) -> String:
	return Catalog.hero_name(id, lang)


func building_name(id: String) -> String:
	return Catalog.building_name(id, lang)


func set_lang(code: String) -> void:
	lang = code
	language_changed.emit(code)
	SaveSystem.save_game()


func is_rtl() -> bool:
	return lang == "ar"


func apply_tree(root: Node) -> void:
	if root is Control:
		(root as Control).layout_direction = Control.LAYOUT_DIRECTION_RTL if is_rtl() else Control.LAYOUT_DIRECTION_LTR
	for c in root.get_children():
		apply_tree(c)
