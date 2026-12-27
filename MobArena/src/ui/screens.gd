extends RefCounted
## Menu screens. Each builder returns a full-screen Control; navigation goes
## through the `nav` callable: nav.call(screen_name, argument).

const UIKit := preload("res://src/ui/ui_kit.gd")
const LevelData := preload("res://src/levels/level_data.gd")
const MetaScreens := preload("res://src/ui/meta_screens.gd")
const Wheel := preload("res://src/ui/wheel.gd")

static func _root(with_background := true) -> Control:
	var c := Control.new()
	UIKit.full(c)
	if with_background:
		var bg := ColorRect.new()
		bg.color = UIKit.INK
		UIKit.full(bg)
		c.add_child(bg)
	return c

static func _page(root: Control, title: String, nav: Callable, back_to := "menu") -> VBoxContainer:
	var col := UIKit.vbox(16)
	var m := UIKit.margin(col, 24)
	UIKit.full(m)
	root.add_child(m)
	var head := UIKit.hbox()
	col.add_child(head)
	var back := UIKit.button(Loc.t("back"), UIKit.GREY, 28, Vector2(150, 76))
	back.pressed.connect(func(): nav.call(back_to, null))
	head.add_child(back)
	var t := UIKit.label(title, 46, UIKit.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(coin_chip())
	return col

static func coin_chip() -> Control:
	var p := UIKit.panel(UIKit.CARD, 40)
	p.custom_minimum_size = Vector2(150, 64)
	var h := UIKit.hbox(8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(h)
	h.add_child(UIKit.icon("coin", 40))
	h.add_child(UIKit.label(str(Profile.coins()), 32))
	return p

static func _scroll(parent: Control) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	var v := UIKit.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v

# ---------------------------------------------------------------- main menu

static func menu(nav: Callable) -> Control:
	var root := _root(false)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.06, 0.15, 0.35)
	UIKit.full(shade)
	root.add_child(shade)
	var col := UIKit.vbox(18)
	var m := UIKit.margin(col, 48)
	UIKit.full(m)
	root.add_child(m)
	var top := UIKit.hbox()
	top.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(coin_chip())
	col.add_child(top)
	var title := UIKit.label(Loc.t("title"), 86, UIKit.GOLD)
	title.add_theme_constant_override("outline_size", 22)
	UIKit.pulse(title, 1.05, 1.1)
	col.add_child(title)
	col.add_child(UIKit.label(Loc.t("tagline"), 30))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var next := Profile.next_level()
	var play := UIKit.button("%s\n%s" % [Loc.t("play"), Loc.tf("level", next)], UIKit.GREEN, 44, Vector2(0, 150))
	play.pressed.connect(func(): nav.call("battle", next))
	UIKit.with_icon(play, "play", 72)
	UIKit.pulse(play, 1.035)
	col.add_child(play)
	var endless := UIKit.button("%s\n%s" % [Loc.t("endless"), Loc.tf("best", int(Profile.data["best_endless"]))], UIKit.RED.darkened(0.15), 32, Vector2(0, 110))
	endless.pressed.connect(func(): nav.call("endless", null))
	UIKit.with_icon(endless, "infinity", 64)
	UIKit.pop_in(endless, 0.08)
	col.add_child(endless)
	# The two timed stages sit right under the campaign: no server, no clock
	# beyond the phone's own, the whole challenge is derived from the date.
	var timed := UIKit.hbox()
	col.add_child(timed)
	var day := UIKit.button("%s\n%s" % [Loc.t("daily_stage"), Loc.tf("level", Profile.day_number() % 1000)], UIKit.PURPLE, 30, Vector2(0, 104))
	day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day.pressed.connect(func(): nav.call("battle", -2))
	UIKit.with_icon(day, "sun", 48)
	UIKit.pop_in(day, 0.1)
	timed.add_child(day)
	var week_id := UIKit.button("%s\n%s" % [Loc.t("weekly_boss"), Loc.tf("level", Profile.week_number() % 1000)], UIKit.RED, 30, Vector2(0, 104))
	week_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	week_id.pressed.connect(func(): nav.call("battle", -3))
	UIKit.with_icon(week_id, "crown", 48)
	UIKit.pop_in(week_id, 0.12)
	timed.add_child(week_id)
	var meta := UIKit.hbox()
	col.add_child(meta)
	var keep := UIKit.button(Loc.t("base_screen"), UIKit.BLUE.darkened(0.1), 34, Vector2(0, 96))
	keep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keep.pressed.connect(func(): nav.call("base", null))
	UIKit.with_icon(keep, "castle", 46)
	UIKit.pop_in(keep, 0.14)
	meta.add_child(keep)
	var held := 0
	for type in Profile.PACKS:
		held += int(Profile.data["packs"][type])
	var packs := UIKit.button("%s (%d)" % [Loc.t("packs"), held], UIKit.GOLD.darkened(0.25), 34, Vector2(0, 96))
	packs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	packs.pressed.connect(func(): nav.call("armory", "packs"))
	UIKit.with_icon(packs, "cards", 46)
	UIKit.pop_in(packs, 0.18)
	meta.add_child(packs)
	var row := UIKit.hbox()
	col.add_child(row)
	for spec in [["levels", UIKit.BLUE], ["armory", UIKit.PURPLE]]:
		row.add_child(_nav_button(spec[0], spec[1], nav))
	var row2 := UIKit.hbox()
	col.add_child(row2)
	for spec in [["missions", UIKit.RED], ["settings", UIKit.GREY]]:
		row2.add_child(_nav_button(spec[0], spec[1], nav))
	var date := Profile.today()
	if Profile.gift_available(date):
		var gift := UIKit.button("%s — %s" % [Loc.t("daily_reward"), Loc.tf("claim", Profile.gift_amount(date))], UIKit.GOLD.darkened(0.2), 32)
		gift.pressed.connect(func():
			Profile.claim_gift(date)
			Audio.play("coin")
			nav.call("menu", null))
		UIKit.with_icon(gift, "gift", 46)
		UIKit.pop_in(gift, 0.4)
		col.add_child(gift)
	return root

static func _nav_button(key: String, color: Color, nav: Callable) -> Button:
	var b := UIKit.button(Loc.t(key), color, 34, Vector2(0, 96))
	var icons := {"levels": ["flag", 0.22], "armory": ["swords", 0.26], "missions": ["target", 0.3], "settings": ["gear", 0.34]}
	if icons.has(key): # the result screen reuses this for "menu"
		UIKit.with_icon(b, icons[key][0], 46)
		UIKit.pop_in(b, icons[key][1])
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): nav.call(key, null))
	return b

# ------------------------------------------------------------------ levels

static func levels(nav: Callable) -> Control:
	var root := _root()
	var col := _page(root, Loc.t("levels"), nav)
	var list := _scroll(col)
	list.add_child(UIKit.label(Loc.t("campaign_name"), 34, UIKit.GOLD))
	list.add_child(_level_grid(1, mini(LevelData.CAMPAIGN_COUNT, LevelData.count()), nav))
	if LevelData.count() > LevelData.CAMPAIGN_COUNT:
		list.add_child(UIKit.label(Loc.t("veteran_name"), 34, UIKit.PURPLE))
		list.add_child(_level_grid(LevelData.CAMPAIGN_COUNT + 1, LevelData.count(), nav))
	return root

## One run of stage tiles: the campaign's sixty, then the veteran stages.
## Both runs keep every save, star and variant exactly as it was.
static func _level_grid(first: int, last: int, nav: Callable) -> Control:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in range(first, last + 1):
		var level: Dictionary = LevelData.load_level(id)
		var unlocked := Profile.is_unlocked(id)
		var color := UIKit.BLUE
		var tag := ""
		if level.has("boss"):
			color = UIKit.RED
			tag = Loc.t("boss")
		elif level.get("mode", "siege") == "bonus":
			color = UIKit.GOLD.darkened(0.25)
			tag = Loc.t("bonus")
		elif level.get("mode", "siege") == "ladder":
			color = UIKit.PURPLE
		var b := UIKit.button("", color, 40, Vector2(0, 176))
		# Locked tiles keep a dim hint of their kind, so bosses can be seen coming.
		b.add_theme_stylebox_override("disabled", UIKit.box(color.lerp(Color(0.2, 0.21, 0.3), 0.68), 26, Color(0, 0, 0, 0), 8))
		var next: bool = unlocked and Profile.stars_for(id) == 0
		if next:
			for state in ["normal", "hover"]:
				b.add_theme_stylebox_override(state, UIKit.box(color.lightened(0.1), 26, UIKit.GOLD))
			UIKit.pulse(b, 1.05)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not unlocked
		var v := UIKit.vbox(2)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.full(v)
		v.add_child(UIKit.label(str(id), 44))
		if tag != "":
			v.add_child(UIKit.label(tag, 22, UIKit.GOLD))
		if unlocked and Profile.variant_attempt(id) > 0:
			v.add_child(UIKit.label(Loc.tf("variant", Profile.variant_attempt(id)), 20, UIKit.PURPLE.lightened(0.3)))
		if unlocked:
			v.add_child(UIKit.stars(Profile.stars_for(id), 30))
		else:
			v.add_child(UIKit.icon("lock", 34, Color(1, 1, 1, 0.6)))
		b.add_child(v)
		b.pressed.connect(func(): nav.call("battle", id))
		grid.add_child(b)
	return grid

# -------------------------------------------------------------------- base

static func base(nav: Callable) -> Control:
	var root := _root()
	var col := _page(root, Loc.t("base_screen"), nav)
	MetaScreens.base(_scroll(col), nav)
	return root

# ------------------------------------------------------------------ armory

static func armory(nav: Callable, tab = null) -> Control:
	var current: String = tab if tab is String else "upgrades"
	var root := _root()
	var col := _page(root, Loc.t("armory"), nav)
	var tabs := GridContainer.new()
	tabs.columns = 4
	tabs.add_theme_constant_override("h_separation", 10)
	tabs.add_theme_constant_override("v_separation", 10)
	col.add_child(tabs)
	var names := {"upgrades": "upgrades", "cannon": "cannons", "mob": "mobs", "champion": "champions", "ultimate": "ultimates", "skin": "skins", "packs": "packs"}
	for k in names:
		var b := UIKit.button(Loc.t(names[k]), UIKit.PURPLE if k == current else UIKit.CARD, 28, Vector2(0, 84))
		if k == current:
			b.add_theme_stylebox_override("normal", UIKit.box(UIKit.PURPLE, 26, UIKit.GOLD))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): nav.call("armory", k))
		tabs.add_child(b)
	var list := _scroll(col)
	if current == "packs":
		MetaScreens.pack_list(list, nav)
	elif current == "upgrades":
		# The global fire rate is the one upgrade that lifts every soldier, the
		# champion and the cannon speed at once, so it leads the list.
		var order := ["fire_rate"]
		for key in Profile.UPGRADES:
			if key != "fire_rate":
				order.append(key)
		for i in order.size():
			var card := _upgrade_card(order[i], nav)
			UIKit.pop_in(card, 0.04 * i)
			list.add_child(card)
	else:
		var ids: Array = Profile.catalog(current)
		for i in ids.size():
			var card := _item_card(current, ids[i], nav)
			UIKit.pop_in(card, 0.035 * i)
			list.add_child(card)
	return root

static func _card(title: String, detail: String) -> Array:
	var p := UIKit.panel(UIKit.CARD, 28)
	var h := UIKit.hbox(16)
	p.add_child(h)
	var v := UIKit.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var t := UIKit.label(title, 34, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	v.add_child(t)
	var d := UIKit.label(detail, 24, Color(0.75, 0.8, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	return [p, h, v]

static func _upgrade_card(key: String, nav: Callable) -> Control:
	var lv := Profile.upgrade_level(key)
	var current_bonus := int(round(Profile.UPGRADES[key] * lv * 100))
	var next_level := mini(lv + 1, Profile.MAX_UPGRADE)
	var next_bonus := int(round(Profile.UPGRADES[key] * next_level * 100))
	var detail := "%s  •  %s %s | %s %s" % [Loc.tf("lv", lv), Loc.t("current"), Loc.num("%+d%%" % current_bonus), Loc.t("next"), Loc.num("%+d%%" % next_bonus)]
	var c := _card(Loc.t("up_" + key), detail)
	if key == "fire_rate":
		# Gold frame and a plain-language line: this one is army-wide.
		c[0].add_theme_stylebox_override("panel", UIKit.box(UIKit.CARD.lerp(UIKit.GOLD, 0.18), 28, UIKit.GOLD))
		var note := UIKit.label(Loc.t("up_global"), 22, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c[2].add_child(note)
	c[2].add_child(UIKit.progress(lv, Profile.MAX_UPGRADE, UIKit.GOLD, 14))
	var b: Button
	if lv >= Profile.MAX_UPGRADE:
		b = UIKit.button(Loc.t("max"), UIKit.GREY, 28, Vector2(210, 84))
		b.disabled = true
	else:
		var cost := Profile.upgrade_cost(key)
		b = UIKit.button(Loc.tf("upgrade", cost), UIKit.GREEN if Profile.coins() >= cost else UIKit.GREY, 28, Vector2(210, 84))
		b.pressed.connect(func():
			if Profile.buy_upgrade(key):
				Audio.play("coin")
				nav.call("armory", "upgrades"))
	c[1].add_child(b)
	return c[0]

static func _item_card(kind: String, id: String, nav: Callable) -> Control:
	var key := ("skin_" + id) if kind == "skin" else (id if kind == "champion" else ("%s_%s" % [{"cannon": "cannon", "mob": "mob", "ultimate": "ult"}[kind], id]))
	var detail := "" if kind == "skin" else Loc.t(key + "_d")
	if kind != "skin":
		detail += "\n%s  •  %s" % [Loc.tf("lv", Profile.card_level(id)), Loc.t("cards") % [Profile.card_count(id), Profile.card_need(id)]]
	var c := _card(Loc.t(key), detail)
	var equipped: bool = Profile.data["equipped"][kind] == id
	var mine: bool = equipped or Profile.owns(kind, id)
	if kind != "skin":
		# Three earnable liveries per type: ember from the start, jade and frost
		# for campaign stars. Only the owned types show the dots.
		var livery_row := UIKit.hbox(10)
		livery_row.alignment = BoxContainer.ALIGNMENT_END
		for i in Profile.LIVERIES.size():
			var spec: Dictionary = Profile.LIVERIES[i]
			var open: bool = Profile.livery_unlocked(i)
			var worn: bool = Profile.livery_of(id) == i
			var dot := UIKit.button("", spec["color"] if open else UIKit.GREY, 22, Vector2(52, 52))
			dot.add_theme_stylebox_override("normal", UIKit.box(spec["color"] if open else UIKit.GREY.darkened(0.4), 26, UIKit.GOLD if worn else Color(0, 0, 0, 0)))
			dot.tooltip_text = "%s%s" % [Loc.t("livery_" + str(spec["id"])), "" if open else "  (%s)" % Loc.tf("stars", int(spec["stars"]))]
			dot.pressed.connect(func():
				if Profile.set_livery(id, i):
					Audio.play("coin")
					nav.call("armory", kind))
			livery_row.add_child(dot)
		c[2].add_child(livery_row)
		# Rarity frames the card and names it; locked cards are dimmed.
		var tint: Color = MetaScreens.RARITY_COLORS[Profile.Loadout.RARITY[id]]
		var face := UIKit.CARD.lerp(tint, 0.22) if mine else UIKit.CARD.darkened(0.35)
		c[0].add_theme_stylebox_override("panel", UIKit.box(face, 28, UIKit.GREEN.lightened(0.3) if equipped else tint.darkened(0.0 if mine else 0.45)))
		var rare := UIKit.label(Loc.t("rare_%d" % Profile.Loadout.RARITY[id]), 26, tint.lightened(0.35), HORIZONTAL_ALIGNMENT_LEFT)
		c[2].add_child(rare)
		c[2].move_child(rare, 1)
	if kind == "skin":
		var swatch := ColorRect.new()
		swatch.color = Profile.SKINS[id]["color"]
		swatch.custom_minimum_size = Vector2(72, 72)
		c[1].add_child(swatch)
		c[1].move_child(swatch, 0)
	var b: Button
	if Profile.data["equipped"][kind] == id:
		b = UIKit.button(Loc.t("equipped"), UIKit.GREEN, 28, Vector2(210, 84))
		b.disabled = true
		b.add_theme_stylebox_override("disabled", UIKit.box(UIKit.GREEN.darkened(0.3), 26, UIKit.GREEN.lightened(0.3)))
		b.add_theme_color_override("font_disabled_color", Color.WHITE)
	else:
		var cost := Profile.item_cost(kind, id)
		var owned := Profile.owns(kind, id)
		var text := Loc.t("equip") if owned else Loc.tf("buy", cost)
		var color := UIKit.BLUE if owned else (UIKit.GREEN if Profile.coins() >= cost else UIKit.GREY)
		b = UIKit.button(text, color, 28, Vector2(210, 84))
		b.pressed.connect(func():
			if Profile.select_item(kind, id):
				Audio.play("coin")
				nav.call("armory", kind)
			else:
				b.text = Loc.t("no_coins"))
	var actions := UIKit.vbox(8)
	actions.add_child(b)
	if kind != "skin" and Profile.owns(kind, id) and Profile.card_level(id) < Profile.MAX_CARD:
		var up := UIKit.button(Loc.tf("card_up", Profile.card_cost(id)), UIKit.GREEN, 26, Vector2(210, 70))
		up.disabled = not Profile.can_level_card(id)
		up.pressed.connect(func():
			if Profile.level_card(id):
				Audio.play("coin")
				nav.call("armory", kind))
		actions.add_child(up)
	c[1].add_child(actions)
	if kind in ["champion", "ultimate"] and mine:
		c[2].add_child(_spec_row(kind, id, nav))
	return c[0]


## The talent tree: one active node per item. Owned nodes switch for free;
## unowned ones cost coins once. Built at card size, so kind is passed in.
## The bargain in numbers: every strength and its price, so no node
## reads as a mystery upgrade. Percentages carry their sign.
static func _spec_effects(spec: Dictionary) -> String:
	var parts: Array[String] = []
	for key: String in spec:
		if key == "id":
			continue
		var v := float(spec[key])
		var pct := "%+d%%" % int(round((v - 1.0) * 100.0))
		parts.append(Loc.num("%s %s" % [Loc.t("specstat_" + key), pct]))
	return "  •  ".join(PackedStringArray(parts))


static func _spec_row(kind: String, id: String, nav: Callable) -> Control:
	var table: Dictionary = Profile.Loadout.CHAMPION_SPECS if kind == "champion" else Profile.Loadout.ULTIMATE_SPECS
	var nodes: Array = table.get(id, [])
	var row := UIKit.hbox(8)
	var head := UIKit.label(Loc.t("specs"), 24, UIKit.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	row.add_child(head)
	for i in nodes.size():
		var spec: Dictionary = nodes[i]
		var sid := str(spec["id"])
		var active: bool = Profile.spec_of(kind, id) == sid
		var owned: bool = Profile.spec_owned(kind, id, sid)
		var txt := Loc.t("spec_" + sid) + "\n" + _spec_effects(spec)
		if owned and not active:
			txt = "✓ " + txt
		var b := UIKit.button(txt, UIKit.GREEN if active else (UIKit.BLUE if owned else UIKit.GREY), 22, Vector2(0, 92))
		b.add_theme_color_override("font_color", Color.WHITE)
		b.tooltip_text = txt if owned else "%s • %d" % [txt, Profile.spec_cost(kind, id, sid)]
		b.pressed.connect(func():
			if Profile.buy_spec(kind, id, sid):
				Audio.play("coin")
				nav.call("armory", kind))
		row.add_child(b)
	return row

# ---------------------------------------------------------------- missions

static func missions(nav: Callable) -> Control:
	Profile.refresh_daily(Profile.today())
	var root := _root()
	var col := _page(root, Loc.t("missions"), nav)
	var list := _scroll(col)
	list.add_child(UIKit.label(Loc.t("daily_missions"), 36, UIKit.GOLD))
	var daily: Array = Profile.data["daily"]["missions"]
	for i in daily.size():
		var m: Dictionary = daily[i]
		list.add_child(_goal_card(Loc.tf("m_" + m["id"], m["target"]), m["progress"], m["target"], m["reward"], m["claimed"],
			func():
				if Profile.claim_mission(i) > 0:
					Audio.play("coin")
					nav.call("missions", null)))
	list.add_child(UIKit.label(Loc.t("achievements"), 36, UIKit.GOLD))
	for key in Profile.ACHIEVEMENTS:
		var tiers: Array = Profile.ACHIEVEMENTS[key]
		var tier := Profile.achievement_tier(key)
		var done := tier >= tiers.size()
		var idx := mini(tier, tiers.size() - 1)
		list.add_child(_goal_card(Loc.tf("a_" + key, tiers[idx]), Profile.achievement_value(key), tiers[idx], Profile.achievement_reward(idx), done,
			func():
				if Profile.claim_achievement(key) > 0:
					Audio.play("coin")
					nav.call("missions", null)))
	var history: Array = Profile.data["history"]
	if not history.is_empty():
		list.add_child(UIKit.label(Loc.t("history"), 36, UIKit.GOLD))
		for h in history:
			var row := UIKit.hbox()
			var won: bool = h["result"] == "win"
			var name := UIKit.label("%s — %s" % [Loc.tf("level", int(h["level"])), Loc.t("victory" if won else "defeat")], 26,
				Color(0.6, 1.0, 0.7) if won else Color(1.0, 0.6, 0.55), HORIZONTAL_ALIGNMENT_LEFT)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name)
			row.add_child(UIKit.stars(int(h["stars"]), 26))
			row.add_child(UIKit.label(Loc.num("+%d" % int(h["coins"])), 26, UIKit.GOLD))
			list.add_child(row)
	return root

static func _goal_card(text: String, value: int, target: int, reward: int, claimed: bool, on_claim: Callable) -> Control:
	# Reached / target in an LTR isolate: Arabic must not read it as "300 / 0".
	var c := _card(text, Loc.num2(mini(value, target), target))
	c[2].add_child(UIKit.progress(mini(value, target), target, UIKit.GREEN, 16))
	var ready := value >= target and not claimed
	var b := UIKit.button(Loc.t("claimed") if claimed else Loc.tf("claim", reward), UIKit.GREEN if ready else UIKit.GREY, 26, Vector2(200, 84))
	b.disabled = not ready
	b.pressed.connect(on_claim)
	c[1].add_child(b)
	return c[0]

# ---------------------------------------------------------------- settings

static func settings(nav: Callable) -> Control:
	var root := _root()
	var col := _page(root, Loc.t("settings"), nav)
	var list := _scroll(col)
	var toggle := func(key: String, value):
		Profile.set_setting(key, value)
		nav.call("settings", null)
	list.add_child(_setting(Loc.t("language"), "العربية" if Loc.lang == "ar" else "English",
		func(): toggle.call("lang", "en" if Loc.lang == "ar" else "ar")))
	for key in ["music", "sfx", "haptics"]:
		var on: bool = Profile.setting(key)
		list.add_child(_setting(Loc.t(key), Loc.t("on" if on else "off"), func(): toggle.call(key, not on)))
	var q: int = Profile.setting("quality")
	list.add_child(_setting(Loc.t("quality"), Loc.t("q_high" if q > 0 else "q_low"), func(): toggle.call("quality", 0 if q > 0 else 1)))
	var hero: bool = Profile.is_heroic()
	list.add_child(_setting(Loc.t("heroic"), Loc.t("heroic_on" if hero else "heroic_off"),
		func():
			Profile.set_heroic(not hero)
			nav.call("settings", null)))
	var hero_note := UIKit.label(Loc.t("heroic_d"), 24, Color(0.75, 0.8, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	hero_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(hero_note)
	var day_note := UIKit.label(Loc.t("daily_d"), 24, Color(0.75, 0.8, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	day_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(day_note)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 40)
	list.add_child(spacer)
	var reset := UIKit.button(Loc.t("reset"), UIKit.RED, 30)
	var armed := [false]
	reset.pressed.connect(func():
		if armed[0]:
			Profile.reset()
			nav.call("menu", null)
		else:
			armed[0] = true
			reset.text = Loc.t("reset_confirm"))
	list.add_child(reset)
	return root

static func _setting(name: String, value: String, action: Callable) -> Control:
	var p := UIKit.panel(UIKit.CARD, 28)
	var h := UIKit.hbox()
	p.add_child(h)
	var l := UIKit.label(name, 34, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var b := UIKit.button(value, UIKit.BLUE, 30, Vector2(250, 80))
	b.pressed.connect(action)
	h.add_child(b)
	return p

# ------------------------------------------------------------ battle popups

static func pause_menu(on_resume: Callable, on_restart: Callable, on_quit: Callable) -> Control:
	var root := _popup()
	var v: VBoxContainer = root.get_meta("body")
	v.add_child(UIKit.label(Loc.t("pause"), 52, UIKit.GOLD))
	for spec in [["resume", UIKit.GREEN, on_resume], ["restart", UIKit.BLUE, on_restart], ["quit_level", UIKit.GREY, on_quit]]:
		var b := UIKit.button(Loc.t(spec[0]), spec[1], 36, Vector2(440, 100))
		b.pressed.connect(spec[2])
		v.add_child(b)
	# A toggle for the frame-time / memory readout, so a phone can be measured
	# without a build flag or a cable.
	var perf := UIKit.button(Loc.t("perf_hide" if Profile.perf_on() else "perf_show"), UIKit.PURPLE, 30, Vector2(440, 84))
	perf.pressed.connect(func():
		var on: bool = Profile.toggle_perf()
		perf.text = Loc.t("perf_hide" if on else "perf_show"))
	v.add_child(perf)
	return root

static func result(level: Dictionary, won: bool, stars: int, reward: int, stats: Dictionary, score: int, hp_fraction: float, nav: Callable) -> Control:
	var root := _popup()
	var v: VBoxContainer = root.get_meta("body")
	var id := int(level["id"])
	var endless: bool = level.get("mode", "") == "endless"
	var raid: bool = level.has("raid")
	var heading := "endless_over" if endless else ("victory" if won else "defeat")
	v.add_child(UIKit.label(Loc.t(heading), 64, UIKit.GOLD if won or endless else Color(1.0, 0.5, 0.45)))
	if won:
		v.add_child(UIKit.stars(stars, 96))
	if endless:
		v.add_child(UIKit.label(Loc.tf("kills", int(stats.get("kills", 0))), 34))
		v.add_child(UIKit.label(Loc.tf("best", int(Profile.data["best_endless"])), 30, UIKit.GOLD))
	elif level.get("mode", "siege") == "bonus":
		v.add_child(UIKit.label(Loc.tf("score", score), 32))
	else:
		v.add_child(UIKit.label(Loc.tf("kills", int(stats.get("kills", 0))), 30))
		if won:
			v.add_child(UIKit.label(Loc.tf("survivors_hp", int(round(hp_fraction * 100))), 30))
		else:
			var tip := UIKit.label(Loc.t("tip_defeat"), 28, Color(0.8, 0.85, 1.0))
			tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(tip)
	var row := UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UIKit.label("%s %s" % [Loc.t("reward"), Loc.num("+%d" % reward)], 40, UIKit.GOLD))
	row.add_child(UIKit.icon("coin", 48))
	v.add_child(row)
	if raid:
		v.add_child(UIKit.label(Loc.t("raid_of") % level["rival"], 30))
	if won:
		var wheel := Wheel.new()
		wheel.setup(reward)
		v.add_child(wheel)
	if won and raid:
		var home := UIKit.button(Loc.t("base_screen"), UIKit.GREEN, 40, Vector2(440, 100))
		home.pressed.connect(func(): nav.call("base", null))
		v.add_child(home)
	elif won and id > 0 and id < LevelData.count():
		var next := UIKit.button(Loc.t("next"), UIKit.GREEN, 42, Vector2(440, 110))
		next.pressed.connect(func(): nav.call("battle", id + 1))
		v.add_child(next)
	var retry := UIKit.button(Loc.t("retry" if not won else "restart"), UIKit.BLUE if won else UIKit.GREEN, 34, Vector2(440, 96))
	retry.pressed.connect(func():
		if raid:
			nav.call("raid", null)
		else:
			nav.call("endless" if endless else "battle", null if endless else id))
	v.add_child(retry)
	var row2 := UIKit.hbox()
	v.add_child(row2)
	for spec in [["armory", UIKit.PURPLE], ["menu", UIKit.GREY]]:
		var b := _nav_button(spec[0], spec[1], nav)
		row2.add_child(b)
	return root

static func _popup() -> Control:
	var root := _root(false)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.1, 0.6)
	UIKit.full(dim)
	root.add_child(dim)
	var center := CenterContainer.new()
	UIKit.full(center)
	root.add_child(center)
	var p := UIKit.panel(UIKit.PANEL, 40)
	p.custom_minimum_size = Vector2(600, 0)
	center.add_child(p)
	var v := UIKit.vbox(18)
	var m := UIKit.margin(v, 30)
	p.add_child(m)
	root.set_meta("body", v)
	return root
