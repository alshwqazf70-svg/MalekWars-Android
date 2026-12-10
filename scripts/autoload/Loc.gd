extends Node

## Arabic-only string table for this build.

var lang: String = "ar"

var _t: Dictionary = {
	"app_title": "مالك وورز",
	"subtitle": "مملكة. جيش. مجد.",
	"play": "ادخل المملكة",
	"kingdom": "المملكة",
	"campaign": "الحملة",
	"world": "العالم",
	"army": "الجيش",
	"heroes": "الأبطال",
	"research": "الأبحاث",
	"settings": "الإعدادات",
	"back": "رجوع",
	"close": "إغلاق",
	"build": "بناء",
	"upgrade": "ترقية",
	"train": "تدريب",
	"heal": "علاج",
	"craft": "تصنيع",
	"equip": "تجهيز",
	"unequip": "إزالة",
	"march": "إرسال الجيش",
	"attack": "هجوم",
	"start_battle": "ابدأ المعركة",
	"victory": "نصر",
	"defeat": "هزيمة",
	"continue": "متابعة",
	"retry": "إعادة",
	"paused": "إيقاف",
	"speed": "السرعة",
	"quality": "الجودة",
	"quality_low": "منخفضة",
	"quality_med": "متوسطة",
	"quality_high": "عالية",
	"music": "الموسيقى",
	"sfx": "المؤثرات",
	"food": "طعام",
	"wood": "خشب",
	"stone": "حجر",
	"iron": "حديد",
	"gold": "ذهب",
	"gems": "جواهر",
	"level": "مستوى",
	"locked": "مقفل",
	"coming": "قريبًا — اللعب الجماعي غير مفعّل",
	"not_enough": "الموارد لا تكفي",
	"busy": "المبنى مشغول",
	"complete": "اكتمل",
	"in_progress": "جارٍ",
	"tap_move": "المس الأرض لتحريك الجيش",
	"tap_skill": "المهارات",
	"stars": "نجوم",
	"rewards": "المكافآت",
	"wounded": "جرحى",
	"idle": "جاهز",
	"chapter": "فصل",
	"stage": "مرحلة",
	"objective": "الهدف",
	"defeat_all": "اهزم كل الأعداء",
	"new_game_hint": "ابنِ مملكتك، درّب جيشك، وحرّر الأرض.",
	"save_ok": "تم الحفظ",
	"alliance": "التحالف",
	"inventory": "المخزون",
	"workshop": "الورشة",
	"hospital": "المستشفى",
	"barracks": "الثكنات",
	"select_heroes": "اختر الأبطال",
	"deploy": "انشر الجيش",
	"no_army": "لا يوجد جنود. درّب جيشًا في الثكنات.",
	"arrived": "وصل الجيش",
	"offline": "إنتاج أثناء الغياب",
	"hp": "صحة",
	"atk": "هجوم",
	"def": "دفاع",
	"slot_weapon": "سلاح",
	"slot_armor": "درع",
	"slot_helm": "خوذة",
	"slot_boots": "حذاء",
	"slot_acc": "تميمة",
	"empty_slot": "فارغ",
	"marching": "في الطريق",
	"eta": "الوصول بعد",
	"seconds": "ث",
	"send": "إرسال",
	"occupied": "محتل",
	"neutral": "محايد",
	"confirm": "تأكيد",
	"cancel": "إلغاء",
	"stats": "إحصاءات",
	"gear": "المعدات",
	"xp": "خبرة",
	"choose": "اختيار",
	"selected": "مختار",
	"max_heroes": "ثلاثة أبطال كحد أقصى",
	"no_march": "لا يمكن إرسال الجيش الآن",
	"army_away": "الجيش في مهمة",
	"wait_arrive": "انتظر وصول الجيش قبل المعركة",
	"prod_hour": "في الساعة",
	"cost": "التكلفة",
	"available": "المتاح",
	"none": "لا شيء",
	"troops": "الجنود",
	"all": "الكل",
	"plus": "+",
	"minus": "−",
	"power": "القوة",
	"rarity_common": "شائع",
	"rarity_rare": "نادر",
	"rarity_epic": "ملحمي",
	"rarity_legendary": "أسطوري",
	"on": "تشغيل",
	"off": "إيقاف",
	"infantry": "مشاة",
	"archer": "رماة",
	"cavalry": "فرسان",
	"siege": "حصار",
	"magic": "سحر",
	"monster": "وحش",
	"gather": "جمع الموارد",
	"gathered": "تم الجمع",
	"heal_now": "علاج فوري",
	"no_wounded": "لا جرحى",
	"craft_ok": "تم التصنيع",
	"loading": "جاري التحميل…",
	"skip": "تخطي",
	"skip_tutorial": "تجاوز التعليم",
	"name_kingdom": "اسم مملكتك",
	"name_kingdom_hint": "اختر اسماً عربياً لمملكتك. يمكنك تغييره لاحقاً من الإعدادات.",
	"kingdom_placeholder": "مملكة المالك",
	"intro_1": "بعد سقوط حصن النور، تفرّق الحراس وعمّت الأرض ظلمة.",
	"intro_2": "الشعب يحتاج قائداً يعيد راية العدل فوق الأسوار.",
	"intro_3": "ابنِ المزرعة، اجمع الطعام، ودرّب أول سياف.",
	"intro_4": "مملكة مالك وورز تبدأ من هذه الأرض. أنت قائدها.",
	"tut_welcome": "أهلاً بك في مملكتك. المس «متابعة» ثم المس القلعة في الوسط.",
	"tut_tap_castle": "المس القلعة لمعرفة مستواها ومتطلبات الترقية.",
	"tut_build_farm": "المس قطعة المزرعة وابنِها. الطعام ينتج بعد اكتمال البناء.",
	"tut_see_food": "شريط الموارد أعلى الشاشة يعرض الطعام والخشب والحجر.",
	"tut_done": "أحسنت. أكمل بناء الثكنات عندما تصبح جاهزاً لتدريب الجيش.",
	"tut_need_barracks": "ابنِ الثكنات لفتح الجيش.",
	"tut_need_intro": "أكمل التعليم لفتح الحملة.",
	"tut_need_castle2": "ارفع القلعة إلى المستوى 2 لفتح الأبطال.",
	"tut_need_academy": "ابنِ الأكاديمية لفتح الأبحاث.",
	"tut_need_world": "أكمل التعليم وارفع القلعة لفتح خريطة العالم.",
	"locked_feature": "هذه الميزة مقفلة",
}


func t(key: String) -> String:
	if _t.has(key):
		return str(_t[key])
	return key


func unit_name(id: String) -> String:
	return Catalog.unit_name(id, "ar")


func hero_name(id: String) -> String:
	return Catalog.hero_name(id, "ar")


func building_name(id: String) -> String:
	return Catalog.building_name(id, "ar")


func rarity_name(r: String) -> String:
	return t("rarity_%s" % r) if _t.has("rarity_%s" % r) else r


func is_rtl() -> bool:
	return true


func apply_tree(root: Node) -> void:
	if root is Control:
		(root as Control).layout_direction = Control.LAYOUT_DIRECTION_RTL
	for c in root.get_children():
		apply_tree(c)
