extends Node

## Tunable game data. Logic reads this; balance lives here.

var units: Dictionary = {}
var heroes: Dictionary = {}
var buildings: Dictionary = {}
var stages: Dictionary = {}
var chapters: Array = []
var research: Dictionary = {}
var equipment: Dictionary = {}
var world_nodes: Array = []


func _ready() -> void:
	_init_units()
	_init_heroes()
	_init_buildings()
	_init_research()
	_init_equipment()
	_init_campaign()
	_init_world()


func unit_name(id: String, lang: String = "ar") -> String:
	var u: Dictionary = units.get(id, {})
	return str(u.get("name_ar", u.get("name_%s" % lang, id)))


func hero_name(id: String, lang: String = "ar") -> String:
	var h: Dictionary = heroes.get(id, {})
	return str(h.get("name_ar", h.get("name_%s" % lang, id)))


func building_name(id: String, lang: String = "ar") -> String:
	var b: Dictionary = buildings.get(id, {})
	return str(b.get("name_ar", b.get("name_%s" % lang, id)))


func stage(id: String) -> Dictionary:
	return stages.get(id, {})


func _u(id: String, name_ar: String, name_en: String, role: String, hp: int, atk: int, defense: int, speed: float, rng: float, train: float, cost: Dictionary, visual: String) -> void:
	units[id] = {
		"id": id, "name_ar": name_ar, "name_en": name_en, "role": role,
		"hp": hp, "atk": atk, "def": defense, "speed": speed, "range": rng,
		"train_time": train, "cost": cost, "visual": visual,
	}


func _init_units() -> void:
	_u("swordsman", "سياف", "Swordsman", "infantry", 130, 18, 12, 3.3, 1.25, 3.0, {"food": 40, "iron": 8, "gold": 4}, "swordsman")
	_u("spearman", "رمّاح", "Spearman", "infantry", 120, 16, 11, 3.2, 1.35, 3.2, {"food": 38, "wood": 10, "gold": 4}, "spearman")
	_u("shieldguard", "حارس الدرع", "Shield Guard", "infantry", 180, 12, 20, 2.6, 1.15, 4.5, {"food": 55, "iron": 16, "gold": 8}, "shield")
	_u("archer", "رامٍ", "Archer", "archer", 85, 20, 6, 3.1, 7.5, 3.4, {"food": 36, "wood": 14, "gold": 5}, "archer")
	_u("crossbow", "قوّاس ثقيل", "Crossbow", "archer", 95, 24, 8, 2.7, 6.8, 4.2, {"food": 42, "iron": 12, "gold": 7}, "crossbow")
	_u("rider", "فارس خفيف", "Outrider", "cavalry", 110, 19, 8, 5.2, 1.3, 4.0, {"food": 50, "gold": 10}, "rider")
	_u("knight", "فارس ثقيل", "Knight", "cavalry", 160, 22, 14, 4.4, 1.35, 5.5, {"food": 70, "iron": 18, "gold": 14}, "knight")
	_u("catapult", "منجنيق", "Catapult", "siege", 90, 36, 6, 1.8, 11.0, 8.0, {"wood": 40, "iron": 20, "gold": 16}, "catapult")
	_u("ballista", "قوس حصار", "Ballista", "siege", 125, 32, 12, 1.9, 9.5, 9.5, {"wood": 55, "iron": 32, "gold": 20}, "ballista")
	_u("ram", "كبش حصار", "Battering Ram", "siege", 260, 28, 24, 1.45, 1.55, 12.0, {"wood": 110, "iron": 45, "gold": 24}, "ram")
	_u("trebuchet", "منجنيق ثقيل", "Trebuchet", "siege", 105, 48, 7, 1.25, 13.5, 14.0, {"wood": 130, "iron": 35, "gold": 32}, "trebuchet")
	_u("mage", "ساحر", "Battle Mage", "magic", 80, 28, 5, 2.9, 6.5, 6.0, {"food": 30, "gold": 18}, "mage")
	_u("wolf", "ذئب ظلال", "Shadow Wolf", "monster", 140, 22, 8, 4.6, 1.3, 0.0, {}, "wolf")
	_u("spider", "عنكبوت ويب", "Web Spider", "monster", 110, 18, 7, 3.8, 1.2, 0.0, {}, "spider")
	_u("giant", "عملاق الحجر", "Stone Giant", "monster", 420, 34, 18, 2.1, 2.0, 0.0, {}, "giant")
	_u("dragon", "تنين الجمر", "Ember Drake", "monster", 520, 40, 16, 3.0, 6.0, 0.0, {}, "dragon")
	_u("bandit", "قاطع طريق", "Bandit", "infantry", 100, 15, 8, 3.4, 1.2, 0.0, {}, "bandit")
	_u("ghost", "شبح أبيض", "White Ghost", "monster", 70, 12, 4, 3.6, 1.1, 0.0, {}, "ghost")
	# Recruitment grades are explicit progression, not just cosmetic labels.
	# Keep the first campaign's swordsmen/archers/spearmen at grade one.
	var grade_two := ["shieldguard", "crossbow", "rider", "ballista", "ram"]
	var grade_three := ["knight", "mage", "trebuchet"]
	for unit_id in units:
		var definition: Dictionary = units[unit_id]
		if float(definition.get("train_time", 0.0)) <= 0.0:
			continue
		var tier := 3 if unit_id in grade_three else (2 if unit_id in grade_two else 1)
		var requirements := {"barracks": tier}
		if str(definition.get("role", "")) == "siege":
			requirements["workshop"] = maxi(1, tier - 1)
		if unit_id == "mage":
			requirements["academy"] = 1
		definition["tier"] = tier
		definition["training_requires"] = requirements
		units[unit_id] = definition
	# Boss abilities are data-driven so large monsters use distinct combat patterns.
	units["giant"]["skill"] = {"id": "stone_slam", "name_ar": "ضربة العملاق", "kind": "aoe", "power": 1.55, "cooldown": 10.0, "radius": 4.2}
	units["dragon"]["skill"] = {"id": "ember_breath", "name_ar": "نَفَس الجمر", "kind": "aoe", "power": 1.85, "cooldown": 11.0, "radius": 5.0}


func _init_heroes() -> void:
	heroes["malik"] = {
		"id": "malik", "name_ar": "الملك الناصر", "name_en": "Malik Al-Nasr",
		"role": "infantry_lead", "rarity": "legendary",
		"lore_ar": "ملك يعيد بناء راية العدل بعد سقوط الحصن القديم.",
		"lore_en": "A king restoring the banner of justice after the old keep fell.",
		"hp": 260, "atk": 32, "def": 18, "speed": 3.5, "range": 1.4, "visual": "hero_malik",
		"skill": {"id": "royal_rally", "name_ar": "نداء الملك", "name_en": "Royal Rally", "kind": "buff", "atk_mul": 1.28, "duration": 7.0, "cooldown": 14.0, "radius": 8.0},
	}
	heroes["layla"] = {
		"id": "layla", "name_ar": "ليلى السهم", "name_en": "Layla Al-Sahm",
		"role": "archer_lead", "rarity": "epic",
		"lore_ar": "صائدة لا تخطئ عينها في غابات الظل.",
		"lore_en": "A huntress whose eye never fails in the shadow woods.",
		"hp": 170, "atk": 36, "def": 8, "speed": 3.2, "range": 8.0, "visual": "hero_layla",
		"skill": {"id": "arrow_rain", "name_ar": "مطر السهام", "name_en": "Arrow Rain", "kind": "aoe", "power": 1.6, "duration": 0.0, "cooldown": 12.0, "radius": 4.5},
	}
	heroes["faris"] = {
		"id": "faris", "name_ar": "فارس الريح", "name_en": "Faris Al-Rih",
		"role": "cavalry_lead", "rarity": "epic",
		"lore_ar": "يخترق الصفوف كعاصفة على سرج ذهب.",
		"lore_en": "He breaks lines like a storm on a gilt saddle.",
		"hp": 220, "atk": 34, "def": 14, "speed": 5.0, "range": 1.4, "visual": "hero_faris",
		"skill": {"id": "thunder_charge", "name_ar": "الشحنة الرعدية", "name_en": "Thunder Charge", "kind": "charge", "power": 1.8, "duration": 0.0, "cooldown": 13.0, "radius": 3.0},
	}
	heroes["zahra"] = {
		"id": "zahra", "name_ar": "زهرة الواحة", "name_en": "Zahra of the Oasis",
		"role": "support", "rarity": "epic",
		"lore_ar": "حامية الينابيع، تردّ الأرواح إلى الصف.",
		"lore_en": "Keeper of springs who calls the wounded back to rank.",
		"hp": 160, "atk": 18, "def": 10, "speed": 3.0, "range": 6.0, "visual": "hero_zahra",
		"skill": {"id": "oasis_light", "name_ar": "نور الواحة", "name_en": "Oasis Light", "kind": "heal", "power": 0.22, "duration": 0.0, "cooldown": 11.0, "radius": 7.0},
	}
	heroes["wardun"] = {
		"id": "wardun", "name_ar": "وردان السور", "name_en": "Wardun the Wall",
		"role": "defense", "rarity": "rare",
		"lore_ar": "درع المملكة حين تنهار الأبواب.",
		"lore_en": "The kingdom's shield when gates begin to fail.",
		"hp": 340, "atk": 16, "def": 28, "speed": 2.5, "range": 1.3, "visual": "hero_wardun",
		"skill": {"id": "iron_wall", "name_ar": "السور الحديدي", "name_en": "Iron Wall", "kind": "shield", "power": 0.35, "duration": 6.0, "cooldown": 15.0, "radius": 6.0},
	}
	heroes["rami"] = {
		"id": "rami", "name_ar": "رامي النار", "name_en": "Rami Al-Nar",
		"role": "magic_lead", "rarity": "legendary",
		"lore_ar": "يستدعي لهب القلاع القديمة إلى كفّه.",
		"lore_en": "He pulls the fire of old keeps into his palm.",
		"hp": 150, "atk": 40, "def": 7, "speed": 2.8, "range": 7.0, "visual": "hero_rami",
		"skill": {"id": "fire_nova", "name_ar": "نوفا الجمر", "name_en": "Ember Nova", "kind": "aoe", "power": 2.1, "duration": 0.0, "cooldown": 16.0, "radius": 5.0},
	}


func _b(id: String, name_ar: String, name_en: String, category: String, cost: Dictionary, desc_ar: String, desc_en: String) -> void:
	buildings[id] = {
		"id": id, "name_ar": name_ar, "name_en": name_en, "category": category,
		"base_cost": cost, "desc_ar": desc_ar, "desc_en": desc_en, "max_level": 10,
	}


func _init_buildings() -> void:
	_b("castle", "القلعة", "Keep", "core", {"wood": 80, "stone": 120, "gold": 40}, "ترفع حد المباني الأخرى.", "Raises the cap of other buildings.")
	_b("barracks", "الثكنات", "Barracks", "army", {"wood": 60, "food": 40}, "تدريب المشاة والرماة.", "Train infantry and archers.")
	_b("training_grounds", "ساحة التدريب", "Training Yard", "army", {"wood": 50, "iron": 20}, "تعزيز قدرات الجنود.", "Boosts trained troop stats.")
	_b("hero_hall", "قاعة الأبطال", "Hero Hall", "army", {"stone": 70, "gold": 40}, "إدارة الأبطال ومعداتهم؛ تزيد الخبرة المكتسبة 5٪ لكل مستوى.", "Manage heroes and gear; +5% experience per level.")
	_b("academy", "الأكاديمية", "Academy", "tech", {"wood": 40, "stone": 80, "gold": 30}, "شجرة الأبحاث.", "Research tree.")
	_b("farm", "المزرعة", "Farm", "res", {"wood": 30}, "إنتاج الطعام.", "Produces food.")
	_b("lumber", "المنشرة", "Lumber Mill", "res", {"wood": 20, "stone": 15}, "إنتاج الخشب.", "Produces wood.")
	_b("quarry", "المحجر", "Quarry", "res", {"wood": 25, "food": 10}, "إنتاج الحجر.", "Produces stone.")
	_b("iron_mine", "منجم الحديد", "Iron Mine", "res", {"wood": 30, "stone": 30}, "إنتاج الحديد.", "Produces iron.")
	_b("gold_mine", "منجم الذهب", "Gold Mine", "res", {"wood": 35, "stone": 35}, "إنتاج الذهب.", "Produces gold.")
	_b("warehouse", "المخزن", "Warehouse", "res", {"wood": 40, "stone": 40}, "سعة التخزين.", "Storage capacity.")
	_b("hospital", "المستشفى", "Hospital", "army", {"wood": 40, "stone": 30, "gold": 20}, "يعالج الجرحى.", "Heals wounded troops.")
	_b("workshop", "ورشة السلاح", "Workshop", "tech", {"wood": 45, "iron": 25, "gold": 25}, "تصنيع المعدات.", "Crafts equipment.")
	_b("walls", "الأسوار", "Walls", "def", {"stone": 90, "iron": 20}, "دفاع المملكة.", "Kingdom defense.")
	_b("watchtower", "برج المراقبة", "Watchtower", "def", {"wood": 40, "stone": 50}, "يسرّع المسيرات.", "Speeds world marches.")
	_b("alliance", "دار التحالف", "Alliance Hall", "social", {"stone": 100, "gold": 80}, "اتفاقيات وتجارة مع إمارات يتحكم بها الذكاء الاصطناعي فقط.", "Pacts and trade with computer-controlled factions only.")
	buildings["barracks"]["requires"] = {"farm": 1}
	buildings["training_grounds"]["requires"] = {"barracks": 1}
	buildings["hero_hall"]["requires"] = {"castle": 2}
	buildings["academy"]["requires"] = {"castle": 2}
	buildings["warehouse"]["requires"] = {"castle": 1}
	buildings["hospital"]["requires"] = {"barracks": 1}
	buildings["workshop"]["requires"] = {"academy": 1}
	buildings["watchtower"]["requires"] = {"castle": 2}
	buildings["walls"]["requires"] = {"castle": 1}


func _init_research() -> void:
	var items := [
		["inf_atk", "قوة المشاة", "Infantry Attack", "combat"],
		["inf_hp", "صحة المشاة", "Infantry Health", "combat"],
		["arch_atk", "قوة الرماة", "Archer Attack", "combat"],
		["cav_atk", "قوة الفرسان", "Cavalry Attack", "combat"],
		["siege_atk", "قوة آلات الحصار", "Siege Attack", "combat"],
		["siege_hp", "متانة آلات الحصار", "Siege Durability", "combat"],
		["def_all", "الدروع", "Army Defense", "combat"],
		["hp_all", "صلابة الجيش", "Army Health", "combat"],
		["train_spd", "سرعة التدريب", "Training Speed", "army"],
		["food_prod", "خصب الأرض", "Food Output", "eco"],
		["wood_prod", "قطع الخشب", "Wood Output", "eco"],
		["stone_prod", "قطع الحجر", "Stone Output", "eco"],
		["gold_prod", "عرق الذهب", "Gold Output", "eco"],
		["storage", "سعة المخازن", "Storage", "eco"],
		["build_spd", "سرعة البناء", "Build Speed", "eco"],
		["march_spd", "سرعة المسير", "March Speed", "world"],
	]
	for it in items:
		research[it[0]] = {"id": it[0], "name_ar": it[1], "name_en": it[2], "group": it[3], "max_level": 10, "base_cost": {"gold": 40, "food": 30}}


func _init_equipment() -> void:
	equipment["iron_sword"] = {"id": "iron_sword", "slot": "weapon", "name_ar": "سيف حديد", "name_en": "Iron Sword", "rarity": "common", "atk": 6, "def": 0, "hp": 0, "craft": {"iron": 40, "gold": 30, "wood": 20}}
	equipment["royal_blade"] = {"id": "royal_blade", "slot": "weapon", "name_ar": "نصل الملك", "name_en": "Royal Blade", "rarity": "rare", "atk": 14, "def": 0, "hp": 10, "craft": {"iron": 80, "gold": 90, "stone": 20}}
	equipment["oak_bow"] = {"id": "oak_bow", "slot": "weapon", "name_ar": "قوس سنديان", "name_en": "Oak Bow", "rarity": "common", "atk": 8, "def": 0, "hp": 0, "craft": {"wood": 50, "gold": 25, "iron": 10}}
	equipment["scale_mail"] = {"id": "scale_mail", "slot": "armor", "name_ar": "درع قشور", "name_en": "Scale Mail", "rarity": "common", "atk": 0, "def": 6, "hp": 20, "craft": {"iron": 50, "gold": 30, "stone": 15}}
	equipment["crown_helm"] = {"id": "crown_helm", "slot": "helm", "name_ar": "خوذة التاج", "name_en": "Crown Helm", "rarity": "epic", "atk": 4, "def": 8, "hp": 30, "craft": {"iron": 70, "gold": 110, "stone": 40}}
	equipment["wind_boots"] = {"id": "wind_boots", "slot": "boots", "name_ar": "حذاء الريح", "name_en": "Wind Boots", "rarity": "rare", "atk": 2, "def": 2, "hp": 8, "craft": {"wood": 35, "gold": 40, "iron": 15}}
	equipment["oasis_charm"] = {"id": "oasis_charm", "slot": "acc", "name_ar": "تميمة الواحة", "name_en": "Oasis Charm", "rarity": "rare", "atk": 0, "def": 0, "hp": 40, "craft": {"gold": 80, "food": 40, "gems": 1}}


func _st(id: String, chapter: int, name_ar: String, name_en: String, biome: String, player: Dictionary, enemy: Dictionary, enemy_heroes: Array, reward: Dictionary, par: float, unlock_hero: String = "") -> void:
	stages[id] = {
		"id": id, "chapter": chapter, "name_ar": name_ar, "name_en": name_en, "biome": biome,
		"player": player, "enemy": enemy, "enemy_heroes": enemy_heroes, "reward": reward,
		"par_time": par, "unlock_hero": unlock_hero,
		"objective_ar": "اهزم كل الأعداء", "objective_en": "Defeat all enemies",
	}


func _init_campaign() -> void:
	chapters = [
		{"id": 1, "name_ar": "بداية المملكة", "name_en": "The First Keep"},
		{"id": 2, "name_ar": "توسيع الأرض", "name_en": "Widening Lands"},
		{"id": 3, "name_ar": "الغابات المظلمة", "name_en": "Dark Woods"},
		{"id": 4, "name_ar": "حصون العدو", "name_en": "Enemy Forts"},
		{"id": 5, "name_ar": "حرب الممالك", "name_en": "War of Kings"},
	]
	_st("c1s1", 1, "أول أمر", "First Command", "meadow", {"swordsman": 6}, {"bandit": 4}, [], {"food": 200, "wood": 120, "gold": 40, "xp": 40}, 45.0, "malik")
	_st("c1s2", 1, "راية القلعة", "Raise the Banner", "meadow", {"swordsman": 8}, {"bandit": 7}, [], {"food": 220, "stone": 80, "gold": 50, "xp": 50}, 50.0)
	_st("c1s3", 1, "أول دم", "First Blood", "meadow", {"swordsman": 6, "archer": 4}, {"bandit": 8, "archer": 2}, [], {"wood": 160, "iron": 40, "gold": 60, "xp": 70}, 55.0, "layla")
	_st("c1s4", 1, "قافلة الطعام", "Grain Caravan", "meadow", {"swordsman": 8, "archer": 4}, {"bandit": 10, "rider": 2}, [], {"food": 400, "gold": 80, "xp": 80}, 60.0)
	_st("c1s5", 1, "تجميع الصف", "Rally the Line", "meadow", {"swordsman": 8, "spearman": 4, "archer": 4}, {"bandit": 10, "spearman": 4, "archer": 3}, [], {"iron": 80, "gold": 100, "xp": 100}, 70.0)
	_st("c2s1", 2, "تحرير القرية", "Free the Village", "meadow", {"swordsman": 10, "archer": 6}, {"bandit": 12, "archer": 4}, [], {"food": 300, "wood": 200, "xp": 110}, 70.0, "wardun")
	_st("c2s2", 2, "قطاع الطرق", "Road Wolves", "forest", {"spearman": 8, "archer": 6, "rider": 4}, {"bandit": 10, "wolf": 6}, [], {"wood": 280, "gold": 90, "xp": 120}, 75.0)
	_st("c2s3", 2, "منجم الحدود", "Border Mine", "desert", {"swordsman": 10, "shieldguard": 4, "archer": 4}, {"bandit": 12, "crossbow": 4}, [], {"iron": 160, "stone": 120, "xp": 130}, 80.0)
	_st("c2s4", 2, "حماية القافلة", "Escort", "desert", {"rider": 8, "archer": 6, "swordsman": 6}, {"bandit": 10, "rider": 6, "archer": 3}, [], {"gold": 180, "food": 200, "xp": 140}, 80.0)
	_st("c3s1", 3, "عواء الظل", "Shadow Howl", "forest", {"swordsman": 10, "archer": 8, "spearman": 4}, {"wolf": 10, "spider": 6}, [], {"wood": 300, "gold": 120, "xp": 150}, 85.0, "zahra")
	_st("c3s2", 3, "معسكر العنكبوت", "Web Camp", "forest", {"archer": 10, "mage": 4, "shieldguard": 6}, {"spider": 14, "bandit": 6}, [], {"gold": 160, "iron": 80, "xp": 160}, 90.0)
	_st("c3s3", 3, "قلب الغابة", "Heartwood", "forest", {"swordsman": 12, "archer": 8, "mage": 4}, {"wolf": 8, "spider": 8, "giant": 1}, ["wardun"], {"gold": 220, "gems": 5, "xp": 200}, 100.0, "faris")
	_st("c4s1", 4, "بوابة الحصن", "Fort Gate", "fortress", {"knight": 6, "shieldguard": 8, "archer": 8}, {"bandit": 14, "crossbow": 6, "spearman": 6}, [], {"stone": 260, "iron": 120, "xp": 210}, 100.0)
	_st("c4s2", 4, "قائد الحامية", "Garrison Lord", "fortress", {"knight": 8, "archer": 8, "mage": 4, "swordsman": 8}, {"knight": 6, "crossbow": 8, "shieldguard": 8}, ["faris"], {"gold": 280, "iron": 140, "xp": 230}, 110.0)
	_st("c5s1", 5, "تنين الجمر", "Ember Drake", "cave", {"knight": 8, "mage": 6, "archer": 8, "shieldguard": 6}, {"dragon": 1, "wolf": 8, "spider": 6}, ["rami"], {"gold": 400, "gems": 15, "xp": 320}, 130.0, "rami")


func _init_world() -> void:
	world_nodes = [
		{"id": "home", "kind": "castle", "name_ar": "مملكة المالك", "name_en": "Malek Hold", "pos": Vector2(0, 0)},
		{"id": "village_a", "kind": "village", "name_ar": "قرية السهل", "name_en": "Plain Village", "pos": Vector2(18, -6), "stage": "c2s1"},
		{"id": "mine_a", "kind": "resource", "name_ar": "منجم الحديد", "name_en": "Iron Vein", "pos": Vector2(-16, 12), "stage": "c2s3"},
		{"id": "camp_a", "kind": "enemy", "name_ar": "معسكر قطاع الطرق", "name_en": "Bandit Camp", "pos": Vector2(22, 14), "stage": "c2s2", "bounty": {"food": 60, "wood": 40}, "bounty_seconds": 21600.0},
		{"id": "woods", "kind": "monster", "name_ar": "الغابة المظلمة", "name_en": "Dark Woods", "pos": Vector2(-8, -20), "stage": "c3s1", "bounty": {"wood": 70, "gold": 20}, "bounty_seconds": 21600.0},
		{"id": "fort", "kind": "fort", "name_ar": "حصن الغرب", "name_en": "West Fort", "pos": Vector2(30, -18), "stage": "c4s1"},
		{"id": "drake", "kind": "boss", "name_ar": "وكر الجمر", "name_en": "Ember Lair", "pos": Vector2(-28, -8), "stage": "c5s1", "bounty": {"gold": 90, "iron": 40}, "bounty_seconds": 43200.0},
		{"id": "oasis", "kind": "resource", "name_ar": "واحة الذهب", "name_en": "Gold Oasis", "pos": Vector2(8, 22), "visual": "gold_mine", "reward": {"gold": 80}},
		{"id": "wild_fields", "kind": "resource", "name_ar": "حقول السهل", "name_en": "Wild Fields", "pos": Vector2(16, 5), "visual": "farm", "reward": {"food": 120}},
		{"id": "cedar_grove", "kind": "resource", "name_ar": "غابة الأرز", "name_en": "Cedar Grove", "pos": Vector2(-12, -11), "visual": "lumber", "reward": {"wood": 120}},
		{"id": "stone_ridge", "kind": "resource", "name_ar": "حافة الحجر", "name_en": "Stone Ridge", "pos": Vector2(5, -15), "visual": "quarry", "reward": {"stone": 100}},
		{"id": "iron_outcrop", "kind": "resource", "name_ar": "عرق الحديد", "name_en": "Iron Outcrop", "pos": Vector2(-27, 5), "visual": "iron_mine", "reward": {"iron": 80}},
		{"id": "moonpack", "kind": "monster", "name_ar": "عرين الذئاب", "name_en": "Moonpack Den", "pos": Vector2(-20, -25), "encounter": true, "unlock_stage": "c2s1", "biome": "forest", "enemy": {"wolf": 8, "spider": 3}, "bounty": {"food": 90, "wood": 60}, "bounty_seconds": 14400.0},
		{"id": "ember_camp", "kind": "enemy", "name_ar": "معسكر الرماد", "name_en": "Ash Camp", "pos": Vector2(30, 23), "encounter": true, "unlock_stage": "c3s1", "biome": "desert", "enemy": {"bandit": 12, "archer": 5, "rider": 2}, "bounty": {"gold": 65, "iron": 35}, "bounty_seconds": 21600.0},
		{"id": "ancient_giant", "kind": "boss", "visual": "giant", "name_ar": "وادي العملاق", "name_en": "Giant Hollow", "pos": Vector2(-36, 17), "encounter": true, "unlock_stage": "c4s1", "biome": "forest", "enemy": {"giant": 1, "wolf": 10}, "bounty": {"stone": 150, "gold": 80}, "bounty_seconds": 43200.0},
	]


func stage_ids_in_order() -> Array:
	var ids: Array = []
	for ch in range(1, 6):
		var chapter_ids: Array[String] = []
		for key in stages.keys():
			if int(stages[key]["chapter"]) == ch:
				chapter_ids.append(str(key))
		chapter_ids.sort_custom(func(a: String, b: String) -> bool:
			return int(a.get_slice("s", 1)) < int(b.get_slice("s", 1))
		)
		ids.append_array(chapter_ids)
	return ids


func next_stage(current_id: String) -> String:
	var ids := stage_ids_in_order()
	var i := ids.find(current_id)
	if i >= 0 and i + 1 < ids.size():
		return str(ids[i + 1])
	return ""
