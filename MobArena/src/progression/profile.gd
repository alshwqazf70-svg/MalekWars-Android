extends Node
## Player progression: coins, unlocks, upgrades, stars, daily missions,
## achievements and battle history. Everything is earned by playing; there are
## no purchases, ads or paid advantages.

signal changed

const Loadout := preload("res://src/gameplay/loadout.gd")
const LevelData := preload("res://src/levels/level_data.gd")

const UPGRADES := {
	"fire_rate": 0.05,
	"mob_power": 0.06,
	"mob_hp": 0.06,
	"champ_power": 0.08,
	"ult_power": 0.07,
	"base_hp": 0.08,
}
const MAX_UPGRADE := 15
const SKINS := {
	"azure": {"cost": 0, "color": Color(0.18, 0.62, 1.0)},
	"emerald": {"cost": 800, "color": Color(0.12, 0.8, 0.5)},
	"gold": {"cost": 2400, "color": Color(1.0, 0.72, 0.12)},
	"violet": {"cost": 1600, "color": Color(0.62, 0.38, 1.0)},
}
const ITEM_KINDS := ["cannon", "mob", "champion", "ultimate", "skin"]
const MISSIONS := [
	{"id": "kills", "target": 150, "reward": 150},
	{"id": "gates", "target": 300, "reward": 150},
	{"id": "wins", "target": 3, "reward": 200},
	{"id": "champions", "target": 3, "reward": 120},
	{"id": "towers", "target": 4, "reward": 150},
	{"id": "ultimates", "target": 3, "reward": 120},
]
const ACHIEVEMENTS := {
	"kills": [200, 2000, 10000],
	"towers": [5, 30, 100],
	"stars": [10, 36, 72],
	"bosses": [1, 3, 10],
	"gates": [500, 5000, 25000],
}
const DAILY_GIFTS := [100, 125, 150, 175, 200, 250, 350]
const HISTORY_SIZE := 20

var data: Dictionary = {}
var autosave := true

func _ready() -> void:
	load_profile()

static func defaults() -> Dictionary:
	return {
		"coins": 0,
		"stars": {},
		"best_endless": 0,
		"owned": {"cannon": ["basic"], "mob": ["sprite"], "champion": ["champ_titan"], "ultimate": ["meteor"], "skin": ["azure"]},
		"equipped": {"cannon": "basic", "mob": "sprite", "champion": "champ_titan", "ultimate": "meteor", "skin": "azure"},
		"upgrades": {"fire_rate": 0, "mob_power": 0, "mob_hp": 0, "champ_power": 0, "ult_power": 0, "base_hp": 0},
		"totals": {"kills": 0, "gates": 0, "wins": 0, "champions": 0, "towers": 0, "ultimates": 0, "bosses": 0, "battles": 0},
		"daily": {"date": "", "missions": []},
		"gift": {"date": "", "streak": 0},
		"achievements": {},
		"history": [],
		"settings": {"lang": "ar", "music": true, "sfx": true, "haptics": true, "quality": 1},
	}

## Merge saved values over defaults so old saves survive new fields. JSON turns
## integers into floats, so numbers are cast back to the default's type.
static func merge_typed(base, saved):
	if base is Dictionary:
		if not saved is Dictionary:
			return base
		var out := {}
		for k in base:
			out[k] = merge_typed(base[k], saved[k]) if saved.has(k) else base[k]
		# Open dictionaries (stars, achievements) keep extra keys.
		if base.is_empty():
			for k in saved:
				out[k] = int(saved[k]) if saved[k] is float else saved[k]
		return out
	if base is int:
		return int(saved) if (saved is float or saved is int) else base
	if base is bool:
		return saved if saved is bool else base
	if base is String:
		return saved if saved is String else base
	if base is Array:
		return saved if saved is Array else base
	return saved

func load_profile() -> void:
	data = merge_typed(defaults(), SaveSystem.load_data())
	for kind in ITEM_KINDS:
		if not data["equipped"][kind] in data["owned"][kind]:
			data["equipped"][kind] = defaults()["equipped"][kind]
	for m in data["daily"]["missions"]:
		m["progress"] = int(m["progress"])
		m["target"] = int(m["target"])
		m["reward"] = int(m["reward"])
	refresh_daily(today())
	Loc.set_lang(data["settings"]["lang"])

func save() -> void:
	if autosave:
		SaveSystem.save_data(data)

func reset() -> void:
	var settings: Dictionary = data["settings"]
	SaveSystem.erase()
	data = defaults()
	data["settings"] = settings
	refresh_daily(today())
	save()
	changed.emit()

static func today() -> String:
	return Time.get_date_string_from_system()

# ----------------------------------------------------------------- economy

func coins() -> int:
	return data["coins"]

func add_coins(n: int) -> void:
	data["coins"] = maxi(0, int(data["coins"]) + n)

func item_cost(kind: String, id: String) -> int:
	match kind:
		"cannon":
			return Loadout.CANNONS[id]["cost"]
		"mob":
			return Loadout.MOBS[id]["cost"]
		"champion":
			return Loadout.CHAMPIONS[id]["cost"]
		"ultimate":
			return Loadout.ULTIMATES[id]["cost"]
		"skin":
			return SKINS[id]["cost"]
	return 0

func catalog(kind: String) -> Array:
	match kind:
		"cannon":
			return Loadout.CANNONS.keys()
		"mob":
			return Loadout.MOBS.keys()
		"champion":
			return Loadout.CHAMPIONS.keys()
		"ultimate":
			return Loadout.ULTIMATES.keys()
		"skin":
			return SKINS.keys()
	return []

func owns(kind: String, id: String) -> bool:
	return id in data["owned"][kind]

## Buy (if needed) and equip. Returns false when the player cannot afford it.
func select_item(kind: String, id: String) -> bool:
	if not owns(kind, id):
		var cost := item_cost(kind, id)
		if coins() < cost:
			return false
		add_coins(-cost)
		data["owned"][kind].append(id)
	data["equipped"][kind] = id
	save()
	changed.emit()
	return true

func upgrade_level(key: String) -> int:
	return data["upgrades"][key]

func upgrade_cost(key: String) -> int:
	var lv := upgrade_level(key)
	return 100 + lv * 90 + lv * lv * 15

func buy_upgrade(key: String) -> bool:
	if upgrade_level(key) >= MAX_UPGRADE or coins() < upgrade_cost(key):
		return false
	add_coins(-upgrade_cost(key))
	data["upgrades"][key] += 1
	save()
	changed.emit()
	return true

func loadout() -> Dictionary:
	var d := Loadout.default_loadout()
	var eq: Dictionary = data["equipped"]
	for k in ["cannon", "mob", "champion", "ultimate"]:
		d[k] = eq[k]
	for k in UPGRADES:
		d[k] = 1.0 + UPGRADES[k] * upgrade_level(k)
	return d

func skin_color() -> Color:
	return SKINS[data["equipped"]["skin"]]["color"]

# ------------------------------------------------------------------ levels

func stars_for(level_id: int) -> int:
	return int(data["stars"].get(str(level_id), 0))

func total_stars() -> int:
	var n := 0
	for k in data["stars"]:
		n += int(data["stars"][k])
	return n

func is_unlocked(level_id: int) -> bool:
	return level_id <= 1 or stars_for(level_id - 1) > 0

func next_level() -> int:
	var n := LevelData.count()
	for i in range(1, n + 1):
		if stars_for(i) == 0:
			return i
	return maxi(1, n)

## Apply a finished battle. Returns the coins awarded.
func record_battle(level: Dictionary, result: String, stars: int, stats: Dictionary, bonus_score: int) -> int:
	var id := int(level["id"])
	var won := result == "win"
	var reward := 0
	if level.get("mode", "") == "endless":
		var kills := int(stats.get("kills", 0))
		data["best_endless"] = maxi(int(data["best_endless"]), kills)
		reward = mini(600, 20 + kills / 5)
	elif won:
		reward = 60 + id * 8 + stars * 20
		if stars_for(id) == 0:
			reward += 80
			if level.has("boss"):
				reward += 200
		if level.get("mode", "siege") == "bonus":
			reward = 80 + mini(bonus_score, 600)
		data["stars"][str(id)] = maxi(stars_for(id), stars)
	else:
		# Partial progress is never wasted.
		reward = mini(40 + id * 2, 10 + int(stats.get("kills", 0)) / 4)
	add_coins(reward)
	var gains := {
		"kills": int(stats.get("kills", 0)),
		"gates": int(stats.get("gate_passes", 0)),
		"wins": 1 if won else 0,
		"champions": int(stats.get("champions", 0)),
		"towers": int(stats.get("towers", 0)),
		"ultimates": int(stats.get("ultimates", 0)),
		"bosses": int(stats.get("bosses", 0)),
		"battles": 1,
	}
	for k in gains:
		data["totals"][k] += gains[k]
	refresh_daily(today())
	for m in data["daily"]["missions"]:
		m["progress"] = mini(m["target"], m["progress"] + gains.get(m["id"], 0))
	data["history"].push_front({"level": id, "result": result, "stars": stars, "coins": reward, "date": today()})
	if data["history"].size() > HISTORY_SIZE:
		data["history"].resize(HISTORY_SIZE)
	save()
	changed.emit()
	return reward

# ------------------------------------------------------------------ daily

## Three missions chosen deterministically from the date.
func refresh_daily(date: String) -> void:
	if data["daily"]["date"] == date and not data["daily"]["missions"].is_empty():
		return
	var start := absi(date.hash()) % MISSIONS.size()
	var list := []
	for k in 3:
		var m: Dictionary = MISSIONS[(start + k) % MISSIONS.size()]
		list.append({"id": m["id"], "target": m["target"], "reward": m["reward"], "progress": 0, "claimed": false})
	data["daily"] = {"date": date, "missions": list}

func claim_mission(i: int) -> int:
	var m: Dictionary = data["daily"]["missions"][i]
	if m["claimed"] or m["progress"] < m["target"]:
		return 0
	m["claimed"] = true
	add_coins(m["reward"])
	save()
	changed.emit()
	return m["reward"]

func gift_available(date: String) -> bool:
	return str(data["gift"]["date"]) < date

func gift_amount(date: String) -> int:
	var streak: int = data["gift"]["streak"]
	var last := str(data["gift"]["date"])
	if last != "" and Time.get_unix_time_from_datetime_string(date) - Time.get_unix_time_from_datetime_string(last) > 86400 * 1.5:
		streak = 0
	return DAILY_GIFTS[streak % DAILY_GIFTS.size()]

func claim_gift(date: String) -> int:
	if not gift_available(date):
		return 0
	var amount := gift_amount(date)
	var idx := DAILY_GIFTS.find(amount)
	data["gift"] = {"date": date, "streak": idx + 1}
	add_coins(amount)
	save()
	changed.emit()
	return amount

# ------------------------------------------------------------ achievements

func achievement_value(key: String) -> int:
	return total_stars() if key == "stars" else int(data["totals"][key])

## Next unclaimed tier index for an achievement (== size when all claimed).
func achievement_tier(key: String) -> int:
	return int(data["achievements"].get(key, 0))

func achievement_reward(tier: int) -> int:
	return [150, 400, 1000][tier]

func claim_achievement(key: String) -> int:
	var tier := achievement_tier(key)
	if tier >= ACHIEVEMENTS[key].size() or achievement_value(key) < ACHIEVEMENTS[key][tier]:
		return 0
	data["achievements"][key] = tier + 1
	add_coins(achievement_reward(tier))
	save()
	changed.emit()
	return achievement_reward(tier)

func set_setting(key: String, value) -> void:
	data["settings"][key] = value
	if key == "lang":
		Loc.set_lang(value)
	save()
	changed.emit()

func setting(key: String):
	return data["settings"][key]
