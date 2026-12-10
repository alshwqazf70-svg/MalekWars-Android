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
	"name_kingdom_hint": "اختر اسماً عربياً لمملكتك.",
	"kingdom_placeholder": "مملكة المالك",
	"intro_1": "بعد سقوط حصن النور، تفرّق الحراس وعمّت الأرض ظلمة.",
	"intro_2": "الشعب يحتاج قائداً يعيد راية العدل فوق الأسوار.",
	"intro_3": "ابنِ المزرعة، اجمع الطعام، ودرّب أول سياف.",
	"intro_4": "مملكة مالك وورز تبدأ من هذه الأرض. أنت قائدها.",
	"tut_welcome": "أهلاً بك في مملكتك. المس القلعة في الوسط.",
	"tut_tap_castle": "المس القلعة لمعرفة مستواها ومتطلبات الترقية.",
	"tut_build_farm": "المس قطعة المزرعة وابنِها. انتظر حتى يكتمل البناء.",
	"tut_open_farm": "افتح المزرعة مجدداً لترى إنتاج الطعام في الساعة.",
	"tut_build_barracks": "ابنِ الثكنات لتدريب الجيش.",
	"tut_open_army": "افتح تبويب الجيش من الشريط السفلي.",
	"tut_train_swords": "درّب خمسة سيافين من الثكنات.",
	"tut_open_campaign": "افتح الحملة وخض أول أمر.",
	"tut_win_first": "انتصر في مرحلة «أول أمر» لتتعلم القتال والمكافآت.",
	"tut_open_heroes": "افتح الأبطال. الملك الناصر يقود جيشك.",
	"tut_equip_gear": "جهّز سيفاً أو درعاً على بطل.",
	"tut_upgrade_castle": "ارفع القلعة إلى المستوى 2 لفتح الأكاديمية والعالم.",
	"tut_build_academy": "ابنِ الأكاديمية لفتح الأبحاث.",
	"tut_start_research": "ابدأ بحثاً اقتصادياً أو عسكرياً.",
	"tut_open_world": "افتح خريطة العالم. أرسل المسيرات من هناك.",
	"tut_need_barracks": "ابنِ الثكنات لفتح الجيش.",
	"tut_need_train": "درّب جنوداً ثم افتح الحملة.",
	"tut_need_intro": "أكمل التعليم لفتح الحملة.",
	"tut_need_first_win": "انتصر في أول مرحلة حملة لفتح الأبطال.",
	"tut_need_castle2": "ارفع القلعة إلى المستوى 2.",
	"tut_need_academy": "ابنِ الأكاديمية لفتح الأبحاث.",
	"tut_need_world": "انتصر في الحملة وارفع القلعة إلى 2 لفتح العالم.",
	"locked_feature": "هذه الميزة مقفلة",
	"need_building": "يلزم",
	"skill_lv": "مستوى المهارة",
	"upgrade_skill": "تطوير المهارة",
	"quests": "المهام",
	"quest_farm": "ابنِ المزرعة",
	"quest_barracks": "ابنِ الثكنات",
	"quest_train": "درّب جنوداً",
	"quest_c1s1": "انتصر في أول أمر",
	"daily_train": "تدريب يومي",
	"daily_upgrade": "ترقية يومية",
	"daily_battle": "انتصار يومي",
	"claimed": "تم الاستلام",
	"preview_note": "معاينة تصميم — ليست اللعبة المحفوظة",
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
