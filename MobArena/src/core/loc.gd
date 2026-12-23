extends Node
## Two-language string table (Arabic default, English). Arabic switches the
## whole UI to right-to-left layout.

signal changed

var lang := "ar"

const S := {
	"title": ["طوفان الفيلق", "Surge Legion"],
	"tagline": ["ادفع الموجة… واهدم القلاع", "Drive the wave. Break the keeps."],
	"play": ["العب", "PLAY"],
	"levels": ["المراحل", "Levels"],
	"armory": ["الترسانة", "Armory"],
	"missions": ["المهام", "Missions"],
	"settings": ["الإعدادات", "Settings"],
	"back": ["رجوع", "Back"],
	"level": ["المرحلة %d", "Level %d"],
	"boss": ["زعيم", "BOSS"],
	"bonus": ["مكافأة", "BONUS"],
	"locked": ["مقفلة", "Locked"],
	"hint_hold": ["اضغط مطوّلاً للإطلاق واسحب للتوجيه", "Hold to fire, drag to steer"],
	"champion": ["البطل", "Champion"],
	"ultimate": ["القدرة", "Ultimate"],
	"ready": ["جاهز!", "READY!"],
	"army": ["الجيش", "Army"],
	"base": ["القاعدة", "Base"],
	"time_left": ["الوقت %d", "Time %d"],
	"pause": ["إيقاف مؤقت", "Paused"],
	"resume": ["متابعة", "Resume"],
	"restart": ["إعادة المرحلة", "Restart"],
	"quit_level": ["الخروج من المرحلة", "Leave level"],
	"victory": ["انتصار!", "VICTORY!"],
	"defeat": ["سقطت القاعدة", "BASE LOST"],
	"reward": ["المكافأة", "Reward"],
	"next": ["التالية", "Next"],
	"retry": ["حاول مجدداً", "Retry"],
	"menu": ["القائمة", "Menu"],
	"kills": ["أعداء مهزومون: %d", "Enemies defeated: %d"],
	"survivors_hp": ["صحة القاعدة: %d%%", "Base health: %d%%"],
	"score": ["النقاط: %d", "Score: %d"],
	"tip_defeat": ["طوّر أسلحتك من الترسانة أو جرّب مدفعاً آخر", "Upgrade in the Armory or try another cannon"],
	"cannons": ["المدافع", "Cannons"],
	"mobs": ["الجنود", "Soldiers"],
	"champions": ["الأبطال", "Champions"],
	"ultimates": ["القدرات", "Ultimates"],
	"upgrades": ["الترقيات", "Upgrades"],
	"skins": ["الألوان", "Skins"],
	"equip": ["تجهيز", "Equip"],
	"equipped": ["مُجهّز", "Equipped"],
	"buy": ["شراء %d", "Buy %d"],
	"upgrade": ["ترقية %d", "Upgrade %d"],
	"max": ["الحد الأقصى", "MAX"],
	"lv": ["مستوى %d", "Lv %d"],
	"cannon_basic": ["مدفع الصقر", "Falcon Cannon"],
	"cannon_basic_d": ["طلقة واحدة بإيقاع ثابت", "Single steady stream"],
	"cannon_twin": ["المدفع التوأم", "Twin Barrel"],
	"cannon_twin_d": ["صفّان متوازيان", "Two parallel streams"],
	"cannon_scatter": ["مدفع العاصفة", "Gale Scatter"],
	"cannon_scatter_d": ["ثلاثة اتجاهات تغطي الممر", "Three wide streams"],
	"cannon_rapid": ["المدفع السريع", "Rapid Spitter"],
	"cannon_rapid_d": ["إطلاق أسرع على خط واحد", "Much faster single stream"],
	"mob_sprite": ["الفتى الأزرق", "Sprite"],
	"mob_sprite_d": ["متوازن", "Balanced"],
	"mob_dasher": ["العدّاء", "Dasher"],
	"mob_dasher_d": ["أسرع وأكثر عدداً وأضعف", "Fast, numerous, fragile"],
	"mob_guardian": ["الحارس", "Guardian"],
	"mob_guardian_d": ["أبطأ وصامد بأربعة أضعاف الصحة", "Slow, four times tougher"],
	"champ_titan": ["العملاق", "Titan"],
	"champ_titan_d": ["يسحق المجموعات عن قرب", "Smashes crowds up close"],
	"champ_archer": ["رامي النجوم", "Star Archer"],
	"champ_archer_d": ["سهام متفجرة من بعيد", "Explosive shots from range"],
	"ult_meteor": ["النيزك", "Meteor"],
	"ult_meteor_d": ["يضرب أكبر تجمع ويجرح الأبراج", "Hits the densest group and towers"],
	"ult_sandstorm": ["العاصفة الرملية", "Sandstorm"],
	"ult_sandstorm_d": ["تشلّ الأعداء لثوانٍ", "Freezes enemies for seconds"],
	"ult_portal": ["البوابة ×3", "×3 Portal"],
	"ult_portal_d": ["بوابة مضاعفة مؤقتة أمام المدفع", "Temporary multiplier gate"],
	"up_fire_rate": ["سرعة الإطلاق", "Fire rate"],
	"up_mob_power": ["قوة الجنود", "Soldier power"],
	"up_mob_hp": ["صلابة الجنود", "Soldier toughness"],
	"up_champ_power": ["قوة البطل", "Champion power"],
	"up_ult_power": ["قوة القدرة", "Ultimate power"],
	"up_base_hp": ["تحصين القاعدة", "Base fortification"],
	"skin_azure": ["سماوي", "Azure"],
	"skin_emerald": ["زمردي", "Emerald"],
	"skin_gold": ["ذهبي", "Gold"],
	"skin_violet": ["بنفسجي", "Violet"],
	"daily_reward": ["هدية اليوم", "Daily gift"],
	"claim": ["استلم %d", "Claim %d"],
	"claimed": ["تم الاستلام", "Claimed"],
	"daily_missions": ["مهام اليوم", "Daily missions"],
	"achievements": ["الإنجازات", "Achievements"],
	"history": ["سجل المعارك", "Battle log"],
	"m_kills": ["اهزم %d عدواً", "Defeat %d enemies"],
	"m_gates": ["مرّر %d جندياً عبر البوابات", "Send %d soldiers through gates"],
	"m_wins": ["اربح %d مراحل", "Win %d levels"],
	"m_champions": ["أطلق البطل %d مرات", "Release your champion %d times"],
	"m_towers": ["اهدم %d أبراج", "Destroy %d towers"],
	"m_ultimates": ["استخدم القدرة %d مرات", "Use an ultimate %d times"],
	"a_kills": ["صائد الجموع: %d عدو", "Crowd breaker: %d enemies"],
	"a_towers": ["هادم القلاع: %d برج", "Keep wrecker: %d towers"],
	"a_stars": ["جامع النجوم: %d نجمة", "Star collector: %d stars"],
	"a_bosses": ["قاهر الزعماء: %d", "Boss slayer: %d"],
	"a_gates": ["سيد البوابات: %d", "Gate master: %d"],
	"language": ["اللغة", "Language"],
	"music": ["الموسيقى", "Music"],
	"sfx": ["المؤثرات", "Sound effects"],
	"haptics": ["الاهتزاز", "Haptics"],
	"quality": ["جودة الرسوم", "Graphics"],
	"q_low": ["اقتصادية", "Battery saver"],
	"q_high": ["عالية", "High"],
	"on": ["مفعّل", "On"],
	"off": ["متوقف", "Off"],
	"reset": ["مسح التقدم", "Reset progress"],
	"reset_confirm": ["اضغط مرة أخرى للتأكيد", "Tap again to confirm"],
	"gw_guardian": ["حارس", "GUARD"],
	"gw_dasher": ["عدّاء", "DASH"],
	"gw_shield": ["درع", "SHIELD"],
	"gw_fire": ["نار", "FIRE"],
	"gw_haste": ["سرعة", "SPEED"],
	"endless": ["التحدي اللانهائي", "Endless Siege"],
	"wave": ["الموجة %d", "Wave %d"],
	"best": ["أفضل رقم: %d", "Best: %d"],
	"endless_over": ["صمدت ببسالة", "A brave stand"],
	"fever": ["طوفان!", "SURGE!"],
	"warn_boss": ["الزعيم قادم!", "Warlord incoming!"],
	"crate_soldiers": ["دعم +%d", "Reinforcements +%d"],
	"crate_charge": ["شحن كامل!", "Fully charged!"],
	"crate_heal": ["ترميم +%d", "Repaired +%d"],
	"crate_fever": ["طوفان!", "SURGE!"],
	"coins": ["العملات", "Coins"],
	"no_coins": ["العملات غير كافية", "Not enough coins"],
}

func t(key: String) -> String:
	var row: Array = S.get(key, [])
	if row.is_empty():
		push_warning("Missing string: " + key)
		return key
	return row[0] if lang == "ar" else row[1]

func tf(key: String, value) -> String:
	return t(key) % value

func gate_words() -> Dictionary:
	var out := {}
	for k in ["guardian", "dasher", "shield", "fire", "haste"]:
		out[k] = t("gw_" + k)
	return out

func is_rtl() -> bool:
	return lang == "ar"

func set_lang(v: String) -> void:
	lang = "en" if v == "en" else "ar"
	TranslationServer.set_locale(lang)
	changed.emit()
