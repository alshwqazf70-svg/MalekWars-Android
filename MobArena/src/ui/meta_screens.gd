extends RefCounted
## Collection and base-building screens: packs, card reveal and the keep.

const UIKit := preload("res://src/ui/ui_kit.gd")
const BaseArt := preload("res://src/ui/base_art.gd")
const Loadout := preload("res://src/gameplay/loadout.gd")

const RARITY_COLORS := [Color(0.3, 0.55, 0.95), Color(0.95, 0.6, 0.1), Color(0.65, 0.3, 0.95)]
const PACK_COLORS := {"bronze": Color(0.7, 0.45, 0.25), "silver": Color(0.55, 0.62, 0.75),
	"gold": Color(0.9, 0.66, 0.1)}

static func item_key(id: String) -> String:
	if id.begins_with("champ_"):
		return id
	if Loadout.CANNONS.has(id):
		return "cannon_" + id
	return ("mob_" if Loadout.MOBS.has(id) else "ult_") + id

static func pack_list(list: VBoxContainer, nav: Callable) -> void:
	for type in Profile.PACKS:
		var held := int(Profile.data["packs"][type])
		var b := UIKit.button("%s  •  %s\n%s" % [Loc.t("pack_" + type), Loc.tf("held", held), Loc.t("open")],
			PACK_COLORS[type], 34, Vector2(0, 150))
		b.disabled = held <= 0
		b.pressed.connect(func(): nav.call("open_pack", type))
		list.add_child(b)

## Cards pop in one after another.
static func reveal(results: Array, close: Callable) -> Control:
	var root := Control.new()
	UIKit.full(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.1, 0.92)
	UIKit.full(dim)
	root.add_child(dim)
	var col := UIKit.vbox(20)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var m := UIKit.margin(col, 40)
	UIKit.full(m)
	root.add_child(m)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	col.add_child(grid)
	for i in results.size():
		var id: String = results[i]["id"]
		var rarity: int = Loadout.RARITY[id]
		var card := UIKit.panel(RARITY_COLORS[rarity], 28)
		card.custom_minimum_size = Vector2(300, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UIKit.vbox(2)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(v)
		v.add_child(UIKit.label(Loc.t(item_key(id)), 30))
		v.add_child(UIKit.label(Loc.t("rare_%d" % rarity), 22))
		if results[i]["new"]:
			v.add_child(UIKit.label(Loc.t("new_item"), 34, UIKit.GOLD))
		card.modulate.a = 0.0
		grid.add_child(card)
		card.ready.connect(func():
			var tw := card.create_tween()
			tw.tween_interval(0.18 * i)
			tw.tween_property(card, "modulate:a", 1.0, 0.25))
	var ok := UIKit.button(Loc.t("great"), UIKit.GREEN, 40, Vector2(0, 100))
	ok.pressed.connect(close)
	col.add_child(ok)
	return root

static func base(list: VBoxContainer, nav: Callable) -> void:
	var art := BaseArt.new()
	art.levels = Profile.data["buildings"]
	list.add_child(art)
	list.add_child(UIKit.label(Loc.tf("bricks", int(Profile.data["bricks"])), 36, UIKit.GOLD))
	var raid := UIKit.button(Loc.t("raid"), UIKit.RED, 42, Vector2(0, 120))
	raid.pressed.connect(func(): nav.call("raid", null))
	list.add_child(raid)
	for key in Profile.BUILDINGS:
		var lv := Profile.building(key)
		var card := UIKit.panel(UIKit.CARD, 28)
		var h := UIKit.hbox(12)
		card.add_child(h)
		var v := UIKit.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UIKit.label("%s  •  %s" % [Loc.t("b_" + key), Loc.tf("lv", lv)], 30))
		v.add_child(UIKit.label(Loc.t("b_%s_d" % key), 22, Color(0.75, 0.8, 1.0)))
		v.add_child(UIKit.progress(lv, Profile.MAX_BUILDING, UIKit.GOLD, 12))
		var cost := Profile.building_cost(key)
		var maxed := lv >= Profile.MAX_BUILDING
		var b := UIKit.button(Loc.t("max") if maxed else Loc.tf("build", cost), UIKit.GREEN, 28, Vector2(200, 84))
		b.disabled = maxed or int(Profile.data["bricks"]) < cost
		b.pressed.connect(func():
			if Profile.build(key):
				Audio.play("coin")
				nav.call("base", null))
		h.add_child(b)
		list.add_child(card)
	var tier := Profile.league()
	list.add_child(UIKit.label("%s: %s" % [Loc.t("league"), Loc.t("tier_%d" % tier)], 40, UIKit.GOLD))
	list.add_child(UIKit.label(Loc.t("league_line") % [int(Profile.data["league_stars"]), Profile.league_rank()], 28))
