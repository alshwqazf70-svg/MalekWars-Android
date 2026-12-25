extends RefCounted
## Static unit catalogue. Index = type id stored in the unit pool.
## hp/dmg are per single soldier; a pooled agent may stand for `count` soldiers.

const SPRITE := 0      # player basic
const GUARDIAN := 1    # player tank
const DASHER := 2      # player runner
const CHAMP_TITAN := 3 # player champion: melee cleave
const CHAMP_ARCHER := 4 # player champion: ranged splash
const IMP := 5         # enemy basic
const BRUTE := 6       # enemy tough
const SPRINTER := 7    # enemy fast
const GOLEM := 8       # enemy heavy
const HEXER := 9       # enemy ranged
const WARLORD := 10    # enemy boss
const BOMBER := 11     # enemy: explodes when killed or on reaching the base
const SUMMONER := 12   # enemy: keeps calling imps until killed
const CHAMP_DINO := 13   # player champion: flame breath
const CHAMP_MECHA := 14  # player champion: fast melee
const GIANT := 15        # player heavy ally fired by the Bertha cannon
const SHIELDER := 16     # enemy: tower shield, only a flank or a back hurts it
const SPLITTER := 17     # enemy: breaks into two halves when it dies
const TOTEM := 18        # enemy: a stationary idol that heals the line
const LANCER := 19       # player: long reach, hits two ranks deep
const SHADE := 20        # player: fast and fragile, arrives before the line
const CHAMP_DJINN := 21  # player champion: ranged fire over the whole lane
const CHAMP_COLOSSUS := 22 # player champion: hammer, the widest cleave
const COUNT := 23

const TEAM_BLUE := 0
const TEAM_RED := 1

## name, team, hp, dmg, attack_cooldown, speed, radius, range, tower_dmg, cleave_radius, cleave_targets, scale
const TABLE := [
	["sprite", 0, 1.0, 1.0, 0.35, 3.7, 0.23, 0.45, 1.0, 0.0, 1, 1.0],
	["guardian", 0, 4.0, 1.5, 0.45, 3.0, 0.27, 0.55, 2.0, 0.0, 1, 1.3],
	["dasher", 0, 0.8, 1.0, 0.30, 6.0, 0.18, 0.45, 1.0, 0.0, 1, 0.9],
	["champ_titan", 0, 90.0, 6.0, 0.60, 2.6, 0.75, 1.20, 25.0, 1.6, 8, 3.4],
	["champ_archer", 0, 45.0, 3.0, 0.50, 2.4, 0.55, 5.50, 15.0, 1.2, 5, 2.4],
	["imp", 1, 1.0, 1.0, 0.35, 2.3, 0.23, 0.45, 1.0, 0.0, 1, 1.0],
	["brute", 1, 5.0, 2.0, 0.55, 1.8, 0.30, 0.60, 3.0, 0.0, 1, 1.45],
	["sprinter", 1, 1.0, 1.0, 0.30, 4.4, 0.18, 0.45, 1.0, 0.0, 1, 0.85],
	["golem", 1, 30.0, 4.0, 0.90, 1.2, 0.60, 0.90, 10.0, 1.1, 4, 2.6],
	["hexer", 1, 2.0, 1.0, 1.20, 1.6, 0.24, 4.50, 1.0, 0.0, 1, 1.15],
	["warlord", 1, 260.0, 8.0, 0.80, 0.55, 1.10, 1.60, 40.0, 2.2, 10, 4.6],
	["bomber", 1, 3.0, 0.0, 1.00, 2.9, 0.26, 0.40, 6.0, 0.0, 1, 1.4],
	["summoner", 1, 16.0, 1.0, 1.00, 0.9, 0.34, 0.60, 8.0, 0.0, 1, 1.7],
	["champ_dino", 0, 130.0, 5.0, 0.70, 1.9, 0.80, 3.80, 22.0, 1.7, 10, 3.6],
	["champ_mecha", 0, 70.0, 4.5, 0.28, 3.4, 0.65, 1.00, 14.0, 1.2, 6, 3.0],
	["giant", 0, 24.0, 3.0, 0.50, 2.8, 0.45, 0.80, 8.0, 0.9, 3, 2.2],
	["shielder", 1, 9.0, 2.0, 0.70, 1.5, 0.34, 0.60, 4.0, 0.0, 1, 1.5],
	["splitter", 1, 4.0, 1.5, 0.50, 2.6, 0.28, 0.50, 2.0, 0.0, 1, 1.1],
	["totem", 1, 14.0, 0.0, 1.00, 0.0, 0.40, 0.00, 0.0, 0.0, 1, 1.6],
	["lancer", 0, 1.6, 1.6, 0.55, 3.2, 0.24, 1.30, 1.4, 0.35, 3, 1.15],
	["shade", 0, 0.7, 1.2, 0.26, 6.8, 0.17, 0.50, 1.0, 0.0, 1, 0.88],
	["champ_djinn", 0, 60.0, 4.0, 0.45, 2.5, 0.62, 6.50, 16.0, 1.3, 6, 2.9],
	["champ_colossus", 0, 140.0, 8.0, 0.85, 1.8, 0.90, 1.45, 34.0, 2.4, 14, 3.8],
]

static func type_name(t: int) -> String:
	return TABLE[t][0]

static func id_of(n: String) -> int:
	for i in COUNT:
		if TABLE[i][0] == n:
			return i
	return -1

static func team_of(t: int) -> int:
	return TABLE[t][1]

static func is_champion(t: int) -> bool:
	return t == CHAMP_TITAN or t == CHAMP_ARCHER or t == CHAMP_DINO or t == CHAMP_MECHA \
		or t == CHAMP_DJINN or t == CHAMP_COLOSSUS

static func is_big(t: int) -> bool:
	return is_champion(t) or t == GOLEM or t == WARLORD or t == GIANT

static func is_ranged(t: int) -> bool:
	return t == CHAMP_ARCHER or t == HEXER or t == CHAMP_DINO or t == CHAMP_DJINN

## The tower shield only covers the way the shielder is facing: a hit from the
## side or from behind is a hit.
static func is_shielded(t: int) -> bool:
	return t == SHIELDER

static func is_totem(t: int) -> bool:
	return t == TOTEM

## A lancer reaches over the first rank, so it is drawn with a longer shaft.
static func is_lancer(t: int) -> bool:
	return t == LANCER
