extends RefCounted
## Picks the simulation that plays a given level.

const BattleSim := preload("res://src/gameplay/battle_sim.gd")
const LadderSim := preload("res://src/gameplay/ladder_sim.gd")

static func make(level: Dictionary):
	return LadderSim.new() if str(level.get("mode", "")) == "ladder" else BattleSim.new()
