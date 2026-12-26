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
## Three liveries every unit type can wear. They are earned with campaign stars,
## cost nothing, and only change the colour of that one type in the crowd.
const LIVERIES := [
	{"id": "ember", "stars": 0, "color": Color(1.0, 0.45, 0.18), "ar": "جمري", "en": "Ember"},
	{"id": "jade", "stars": 18, "color": Color(0.25, 0.92, 0.55), "ar": "يشمي", "en": "Jade"},
	{"id": "frost", "stars": 45, "color": Color(0.55, 0.86, 1.0), "ar": "صقيعي", "en": "Frost"},
]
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
const BUILDINGS := {"logistics": 0.06, "defense": 0.05, "arsenal": 0.03}
const MAX_BUILDING := 30
const MAX_CARD := 20
const PACKS := {"bronze": {"cards": 3, "weights": [85, 14, 1]}, "silver": {"cards": 5, "weights": [65, 30, 5]},
	"gold": {"cards": 8, "weights": [45, 38, 17]}}
const LEAGUES := [0, 30, 80, 160, 300, 500]
const BOTS := [12, 25, 44, 70, 105, 150, 210, 290, 420, 640]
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
		"attempts": {},
		"best_endless": 0,
		"bricks": 0,
		"raids": 0,
		"best_daily": 0,
		"best_weekly": 0,
		"win_streak": 0,
		"league_stars": 0,
		"buildings": {"logistics": 0, "defense": 0, "arsenal": 0},
		"packs": {"bronze": 1, "silver": 0, "gold": 0},
		"card_lv": {},
		"card_n": {},
		"owned": {"cannon": ["basic"], "mob": ["sprite"], "champion": ["champ_titan"], "ultimate": ["meteor", "dragon"], "skin": ["azure"]},
		"equipped": {"cannon": "basic", "mob": "sprite", "champion": "champ_titan", "ultimate": "dragon", "skin": "azure"},
		"upgrades": {"fire_rate": 0, "mob_power": 0, "mob_hp": 0, "champ_power": 0, "ult_power": 0, "base_hp": 0},
		"specs": {"champion": {}, "ultimate": {}},
		"spec_owned": [],
		"totals": {"kills": 0, "gates": 0, "wins": 0, "champions": 0, "towers": 0, "ultimates": 0, "bosses": 0, "battles": 0},
		"daily": {"date": "", "missions": []},
		"gift": {"date": "", "streak": 0},
		"achievements": {},
		"history": [],
		"settings": {"lang": "ar", "music": true, "sfx": true, "haptics": true, "quality": 1, "perf": false, "heroic": false},
		"livery": {},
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
		# Free items added by an update reach existing saves too.
		for id in defaults()["owned"][kind]:
			if not id in data["owned"][kind]:
				data["owned"][kind].append(id)
		if not data["equipped"][kind] in data["owned"][kind]:
			data["equipped"][kind] = defaults()["equipped"][kind]
	for m in data["daily"]["missions"]:
		m["progress"] = int(m["progress"])
		m["target"] = int(m["target"])
		m["reward"] = int(m["reward"])
	refresh_daily(today())
	Loc.set_lang(data["settings"]["lang"])

## The on-screen performance readout, for judging a real phone.
func perf_on() -> bool:
	return bool(data["settings"].get("perf", false))

## Heroic is a voluntary difficulty: the same stage with a heavier enemy line,
## paying half again as much. Nothing is locked behind it and nothing is lost
## by leaving it off.
func is_heroic() -> bool:
	return bool(data["settings"].get("heroic", false))

func set_heroic(on: bool) -> void:
	data["settings"]["heroic"] = on
	save()
	changed.emit()

func toggle_perf() -> bool:
	data["settings"]["perf"] = not bool(data["settings"].get("perf", false))
	save()
	changed.emit()
	return bool(data["settings"]["perf"])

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

## Day and week numbers straight from the device clock: the daily stage and the
## weekly boss are the same for everybody without a single network request.
static func day_number() -> int:
	return int(floor(Time.get_unix_time_from_system() / 86400.0))

static func week_number() -> int:
	return int(floor(Time.get_unix_time_from_system() / 604800.0))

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
	d["fire_rate"] *= 1.0 + 0.015 * (card_level(eq["cannon"]) - 1)
	var mob_bonus := 1.0 + 0.03 * (card_level(eq["mob"]) - 1)
	d["mob_power"] *= mob_bonus * (1.0 + BUILDINGS["arsenal"] * building("arsenal"))
	d["mob_hp"] *= mob_bonus
	d["champ_power"] *= 1.0 + 0.06 * (card_level(eq["champion"]) - 1)
	d["ult_power"] *= 1.0 + 0.04 * (card_level(eq["ultimate"]) - 1)
	d["base_hp"] *= 1.0 + BUILDINGS["defense"] * building("defense")
	_apply_spec(d, "champion", eq["champion"])
	_apply_spec(d, "ultimate", eq["ultimate"])
	for key: String in Loadout.CHAMPION_PASSIVES.get(eq["champion"], {}):
		d["passive_" + key] = float(Loadout.CHAMPION_PASSIVES[eq["champion"]][key])
	return d


## The active specialisation node of an item, folded into the loadout as
## `spec_*` multipliers. No node chosen yet means the plain champion.
func _apply_spec(d: Dictionary, kind: String, id: String) -> void:
	var sid := spec_of(kind, id)
	if sid.is_empty():
		return
	var table: Dictionary = Loadout.CHAMPION_SPECS if kind == "champion" else Loadout.ULTIMATE_SPECS
	for spec: Dictionary in table.get(id, []):
		if str(spec.get("id", "")) == sid:
			for key: String in spec:
				if key != "id":
					d["spec_" + key] = float(spec[key])
			return


func spec_of(kind: String, id: String) -> String:
	return str((data.get("specs", {}) as Dictionary).get(kind, {}).get(id, ""))


func spec_owned(kind: String, id: String, spec_id: String) -> bool:
	return ("%s:%s:%s" % [kind, id, spec_id]) in (data.get("spec_owned", []) as Array)


func spec_cost(kind: String, id: String, spec_id: String) -> int:
	var table: Dictionary = Loadout.CHAMPION_SPECS if kind == "champion" else Loadout.ULTIMATE_SPECS
	var costs := [300, 600, 1000] if kind == "champion" else [400, 800]
	var nodes: Array = table.get(id, [])
	for i in nodes.size():
		if str(nodes[i].get("id", "")) == spec_id:
			return costs[mini(i, costs.size() - 1)]
	return 0


## Buys (once) and equips a specialisation node. Switching between owned
## nodes is free; the coins only ever buy the node itself.
func buy_spec(kind: String, id: String, spec_id: String) -> bool:
	if spec_of(kind, id) == spec_id:
		return true
	if not owns(kind, id):
		return false
	var table: Dictionary = Loadout.CHAMPION_SPECS if kind == "champion" else Loadout.ULTIMATE_SPECS
	var known := false
	for spec: Dictionary in table.get(id, []):
		known = known or str(spec.get("id", "")) == spec_id
	if not known:
		return false
	if not spec_owned(kind, id, spec_id):
		var cost := spec_cost(kind, id, spec_id)
		if coins() < cost:
			return false
		add_coins(-cost)
		data["spec_owned"].append("%s:%s:%s" % [kind, id, spec_id])
	data["specs"][kind][id] = spec_id
	save()
	changed.emit()
	return true

# ------------------------------------------------------------------- cards

func card_level(id: String) -> int:
	return int(data["card_lv"].get(id, 1))

func card_count(id: String) -> int:
	return int(data["card_n"].get(id, 0))

func card_need(id: String) -> int:
	return card_level(id) * 2

func card_cost(id: String) -> int:
	var lv := card_level(id)
	return 60 + lv * lv * 30

func can_level_card(id: String) -> bool:
	return card_level(id) < MAX_CARD and card_count(id) >= card_need(id) and coins() >= card_cost(id)

func level_card(id: String) -> bool:
	if not can_level_card(id):
		return false
	add_coins(-card_cost(id))
	data["card_n"][id] = card_count(id) - card_need(id)
	data["card_lv"][id] = card_level(id) + 1
	save()
	changed.emit()
	return true

func kind_of(id: String) -> String:
	for kind in ["cannon", "mob", "champion", "ultimate"]:
		if id in catalog(kind):
			return kind
	return ""

## Opens one pack. A card for a locked item unlocks it; extras level it up.
## Returns [{id, new}] (empty when no pack of that type is held).
func open_pack(type: String, rng: RandomNumberGenerator = null) -> Array:
	if int(data["packs"].get(type, 0)) <= 0:
		return []
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	data["packs"][type] -= 1
	var weights: Array = PACKS[type]["weights"]
	var out: Array = []
	for i in int(PACKS[type]["cards"]):
		var roll := rng.randi_range(1, 100)
		var rarity := 0 if roll <= weights[0] else (1 if roll <= weights[0] + weights[1] else 2)
		var pool: Array = []
		for id in Loadout.RARITY:
			if Loadout.RARITY[id] == rarity:
				pool.append(id)
		var id: String = pool[rng.randi_range(0, pool.size() - 1)]
		var kind := kind_of(id)
		var fresh := not owns(kind, id)
		if fresh:
			data["owned"][kind].append(id)
		else:
			data["card_n"][id] = card_count(id) + 1
		out.append({"id": id, "new": fresh})
	save()
	changed.emit()
	return out

# -------------------------------------------------------- base and league

func building(key: String) -> int:
	return int(data["buildings"][key])

func building_cost(key: String) -> int:
	return 40 + building(key) * 35

func build(key: String) -> bool:
	if building(key) >= MAX_BUILDING or int(data["bricks"]) < building_cost(key):
		return false
	data["bricks"] -= building_cost(key)
	data["buildings"][key] += 1
	data["league_stars"] += 1
	save()
	changed.emit()
	return true

func league() -> int:
	var tier := 0
	for i in LEAGUES.size():
		if int(data["league_stars"]) >= LEAGUES[i]:
			tier = i
	return tier

## 1-based position among the offline rivals.
func league_rank() -> int:
	var rank := 1
	for stars in BOTS:
		if stars > int(data["league_stars"]):
			rank += 1
	return rank

## Extra coins won on the result wheel.
func add_bonus(n: int) -> void:
	add_coins(n)
	save()
	changed.emit()

func livery_unlocked(i: int) -> bool:
	if i < 0 or i >= LIVERIES.size():
		return false
	return total_stars() >= int(LIVERIES[i]["stars"])

## The chosen livery of one type: type name -> index in LIVERIES.
func livery_of(type_name: String) -> int:
	return int(data["livery"].get(type_name, 0))

func set_livery(type_name: String, i: int) -> bool:
	if not livery_unlocked(i):
		return false
	data["livery"][type_name] = i
	save()
	changed.emit()
	return true

## Every owned, equipped army type with its colour, as the crowd view wants it.
func livery_colors() -> Dictionary:
	var out := {}
	for kind in ["mob", "champion"]:
		var id := str(data["equipped"][kind])
		var i := livery_of(id)
		if livery_unlocked(i):
			out[id] = LIVERIES[i]["color"]
	return out

func skin_color() -> Color:
	return SKINS[data["equipped"]["skin"]]["color"]

# ------------------------------------------------------------------ levels

## How many times this stage has been played to the end; the next battle is
## the seeded remix with this index (0 = the authored stage).
func variant_attempt(level_id: int) -> int:
	return int((data.get("attempts", {}) as Dictionary).get(str(level_id), 0))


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
	var streak_bonus := 0
	if won:
		data["win_streak"] = int(data.get("win_streak", 0)) + 1
		streak_bonus = mini(int(data["win_streak"]), 25) * 2
	else:
		data["win_streak"] = 0
	var reward := 0
	if level.get("mode", "") == "endless":
		var kills := int(stats.get("kills", 0))
		data["best_endless"] = maxi(int(data["best_endless"]), kills)
		reward = mini(600, 20 + kills / 5)
	elif level.has("daily_day"):
		# The daily stage is worth more than a raid, and the first win of the day
		# pays a bonus so a busy day is never a lost day.
		var day := int(level["daily_day"])
		var fresh: bool = int(data.get("best_daily", 0)) != day
		if won:
			reward = 180 + stars * 25 + (300 if fresh else 0)
			data["best_daily"] = day
			data["packs"]["silver"] += 1
		else:
			reward = 25
	elif level.has("weekly_week"):
		var week := int(level["weekly_week"])
		if won:
			var first: bool = int(data.get("best_weekly", 0)) != week
			reward = 400 + stars * 40 + (500 if first else 0)
			data["best_weekly"] = week
			data["packs"]["gold"] += 1
			data["bricks"] += 120
		else:
			reward = 40
	elif level.has("raid"):
		var stage := int(level["raid"])
		if won:
			reward = 120 + stage * 15
			data["bricks"] += 60 + stage * 8 + stars * 10
			data["league_stars"] += 3 + stars
			data["raids"] = stage + 1
			data["packs"]["silver" if stage % 3 == 2 else "bronze"] += 1
		else:
			reward = 20
			data["bricks"] += 10 + int(stats.get("kills", 0)) / 20
	elif won:
		reward = 60 + id * 8 + stars * 20
		# Kills inside the loot window pay double on the spot.
		reward += int(stats.get("loot", 0)) * 2
		if stars_for(id) == 0:
			reward += 80
			if level.has("boss"):
				reward += 200
		if level.get("mode", "siege") == "bonus":
			reward = 80 + mini(bonus_score, 600)
		data["league_stars"] += maxi(0, stars - stars_for(id))
		data["bricks"] += 15 + stars * 5
		var pack := "bronze"
		if level.has("boss") and stars_for(id) == 0:
			pack = "gold"
		elif stars == 3 and stars_for(id) < 3:
			pack = "silver"
		data["packs"][pack] += 1
		data["stars"][str(id)] = maxi(stars_for(id), stars)
	else:
		# Partial progress is never wasted.
		reward = mini(40 + id * 2, 10 + int(stats.get("kills", 0)) / 4)
	# Coins won at the forks are banked whatever the outcome — capped,
	# so no road can be farmed for more than its bounty is worth.
	reward += mini(int(stats.get("gold", 0)), 900)
	# Momentum pays: back-to-back wins beat a lonely one.
	reward += streak_bonus
	if level.get("heroic", false):
		reward = int(round(reward * 1.5))
	# A harder remix pays a little more; an easier one never pays less.
	var vd := float(level.get("variant_difficulty", 1.0))
	if vd > 1.0:
		reward = int(round(reward * (1.0 + 0.6 * (vd - 1.0))))
	reward = int(round(reward * (1.0 + BUILDINGS["logistics"] * building("logistics"))))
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
	if id > 0:
		# Each finished attempt feeds the next replay variant of this stage.
		data["attempts"][str(id)] = variant_attempt(id) + 1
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
