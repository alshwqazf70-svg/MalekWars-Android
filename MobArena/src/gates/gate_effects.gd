extends RefCounted
## Gate effect registry. A gate is a list of effects; adding a new effect type
## means adding one entry here (and a label/colour) — the crossing system,
## duplicate protection and level format stay untouched.
##
## Effects:
##   multiply  v  — every soldier that crosses becomes v soldiers.
##   add       v  — grants v bonus soldiers when crossed, then recharges.
##   subtract  v  — absorbs v soldiers in total, then breaks.
##   divide    v  — keeps 1 soldier out of every v that cross.
##   transform "guardian"|"dasher" — changes the soldier type.
##   shield / fire / haste — buffs the soldier.

const UT := preload("res://src/units/unit_types.gd")

const ADD_COOLDOWN := 3.0

static func is_valid(effect: Dictionary) -> bool:
	match effect.get("type", ""):
		"multiply", "divide":
			return int(effect.get("value", 0)) >= 2
		"add", "subtract":
			return int(effect.get("value", 0)) >= 1
		"transform":
			return UT.id_of(str(effect.get("value", ""))) >= 0
		"shield", "fire", "haste":
			return true
	return false

static func is_negative(effects: Array) -> bool:
	for e in effects:
		if e["type"] == "subtract" or e["type"] == "divide":
			return true
	return false

## `words` maps non-numeric effects (guardian, dasher, shield, fire, haste) to
## localized text; missing keys fall back to the English id.
static func label(effects: Array, words: Dictionary = {}) -> String:
	var parts := PackedStringArray()
	for e in effects:
		match e["type"]:
			"multiply": parts.append("×%d" % int(e["value"]))
			"add": parts.append("+%d" % int(e["value"]))
			"subtract": parts.append("-%d" % int(e["value"]))
			"divide": parts.append("÷%d" % int(e["value"]))
			"transform": parts.append(str(words.get(e["value"], e["value"])))
			_: parts.append(str(words.get(e["type"], e["type"])))
	return " ".join(parts)

## Apply `gate` (runtime dictionary) to a single agent. Mutates the store and
## the gate's runtime counters. The caller has already marked the gate bit.
static func apply(gate: Dictionary, store, i: int, now: float) -> void:
	for e in gate["effects"]:
		if not store.is_alive(i):
			return
		match e["type"]:
			"multiply":
				var v := int(e["value"])
				var extra: int = store.count[i] * (v - 1)
				_clone(store, i, extra)
			"add":
				if now >= float(gate.get("ready_at", 0.0)):
					gate["ready_at"] = now + ADD_COOLDOWN
					_clone(store, i, int(e["value"]))
			"subtract":
				var left: int = gate.get("pool", int(e["value"]))
				var taken: int = store.remove(i, left)
				left -= taken
				gate["pool"] = left
				if left <= 0:
					gate["broken"] = true
			"divide":
				var v := int(e["value"])
				var acc: int = gate.get("acc", 0) + store.count[i]
				var keep := acc / v
				gate["acc"] = acc % v
				store.remove(i, store.count[i] - keep)
			"transform":
				var t := UT.id_of(str(e["value"]))
				if UT.team_of(t) == UT.team_of(store.type[i]):
					store.type[i] = t
					store.hp[i] = UT.TABLE[t][2]
			"shield":
				if (store.flags[i] & store.F_SHIELD) == 0:
					store.flags[i] |= store.F_SHIELD
					store.hp[i] *= 2.0
			"fire":
				store.flags[i] |= store.F_FIRE
			"haste":
				store.flags[i] |= store.F_HASTE

## Spawn `extra` soldiers next to agent i, inheriting its gate history.
static func _clone(store, i: int, extra: int) -> void:
	if extra <= 0:
		return
	var t: int = store.type[i]
	var keep_flags: int = store.flags[i] & (store.F_SHIELD | store.F_FIRE | store.F_HASTE)
	var n_agents := mini(extra, 4)
	n_agents = mini(n_agents, store.free_slots(UT.team_of(t)))
	if n_agents <= 0:
		var team: int = UT.team_of(t)
		var add: int = maxi(0, mini(extra, store.MAX_LOGICAL - store.logical[team]))
		store.count[i] += add
		store.logical[team] += add
		return
	var per := extra / n_agents
	var rem := extra % n_agents
	for k in n_agents:
		var side := -1.0 if k % 2 == 0 else 1.0
		var ox := side * (0.22 + 0.18 * (k / 2))
		store.spawn(t, store.x[i] + ox, store.z[i] - 0.05 * k, per + (1 if k < rem else 0), store.gates[i], keep_flags)
