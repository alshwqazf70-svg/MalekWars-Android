class_name CombatMath
extends RefCounted

## Type chart: attacker -> defender multiplier.
const ADV: Dictionary = {
	"infantry": {"cavalry": 1.28, "archer": 0.82, "siege": 1.10, "magic": 0.95, "monster": 1.05, "infantry": 1.00},
	"archer": {"infantry": 1.26, "cavalry": 0.78, "siege": 0.90, "magic": 1.00, "monster": 1.18, "archer": 1.00},
	"cavalry": {"archer": 1.32, "infantry": 0.80, "siege": 1.18, "magic": 0.88, "monster": 1.00, "cavalry": 1.00},
	"siege": {"infantry": 0.72, "cavalry": 0.70, "siege": 1.00, "magic": 0.84, "monster": 1.40, "archer": 0.95},
	"magic": {"infantry": 1.12, "cavalry": 1.10, "siege": 1.22, "magic": 1.00, "monster": 1.25, "archer": 1.08},
	"monster": {"infantry": 1.10, "cavalry": 1.08, "siege": 0.90, "magic": 0.82, "monster": 1.00, "archer": 1.05},
}


static func type_mul(attacker_type: String, defender_type: String) -> float:
	var row: Dictionary = ADV.get(attacker_type, {})
	return float(row.get(defender_type, 1.0))


static func mitigation(defense: float) -> float:
	return 100.0 / (100.0 + maxf(0.0, defense))


static func roll_damage(atk: float, defense: float, attacker_type: String, defender_type: String, rng: RandomNumberGenerator, skill_mul: float = 1.0) -> float:
	var raw: float = atk * type_mul(attacker_type, defender_type) * mitigation(defense) * skill_mul
	var variance: float = 0.88 + rng.randf() * 0.24
	return maxf(1.0, raw * variance)


## Assign a bounded number of battlefield actors without dropping small unit
## types. The remaining soldiers are represented by these actors as squads.
static func allocate_squads(plan: Dictionary, visual_cap: int) -> Dictionary:
	var keys: Array = []
	var total := 0
	for key in plan.keys():
		var count := maxi(0, int(plan[key]))
		if count > 0:
			keys.append(str(key))
			total += count
	keys.sort()
	var result := {}
	for key in keys:
		result[key] = 1
	var slots := mini(total, maxi(maxi(visual_cap, 0), keys.size()))
	var used := keys.size()
	while used < slots:
		var best := ""
		var best_score := -1.0
		for key in keys:
			var count := int(plan[key])
			var assigned := int(result[key])
			if assigned >= count:
				continue
			var score := float(count) / float(assigned + 1)
			if score > best_score:
				best_score = score
				best = key
		if best == "":
			break
		result[best] = int(result[best]) + 1
		used += 1
	return result


static func squad_members(total: int, squads: int, index: int) -> int:
	if total <= 0 or squads <= 0 or index < 0 or index >= squads:
		return 0
	return int(total / squads) + (1 if index < total % squads else 0)


## Positional attack modifier: rear attacks are decisive, flanks are useful.
static func positional_mul(defender_forward: Vector3, attacker_direction: Vector3) -> float:
	var forward := Vector2(defender_forward.x, defender_forward.z)
	var incoming := Vector2(attacker_direction.x, attacker_direction.z)
	if forward.length_squared() < 0.001 or incoming.length_squared() < 0.001:
		return 1.0
	var alignment := forward.normalized().dot(incoming.normalized())
	if alignment <= -0.55:
		return 1.25
	if absf(alignment) <= 0.45:
		return 1.10
	return 1.0


static func remaining_ratio(alive: int, total: int) -> float:
	if total <= 0:
		return 0.0
	return float(alive) / float(total)


## Map battlefield deaths onto the army that was actually sent.
## Spawn cap may show fewer actors than troops in the march.
static func scale_losses(sent: int, spawned: int, dead: int) -> int:
	if sent <= 0 or spawned <= 0:
		return 0
	var fallen := clampi(dead, 0, spawned)
	var lost := int(round(float(fallen) / float(spawned) * float(sent)))
	return clampi(lost, 0, sent)


static func star_rating(win: bool, remaining: float, duration: float, par_time: float) -> int:
	if not win:
		return 0
	var stars := 1
	if remaining >= 0.5:
		stars = 2
	if remaining >= 0.8 and duration <= par_time * 1.15:
		stars = 3
	return stars
