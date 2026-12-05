class_name Unit
extends RefCounted

const _Hex = preload("res://scripts/core/hex.gd")
const _Map = preload("res://scripts/core/game_map.gd")

## Unit data plus movement and combat rules.
## Land units auto-embark. Without Hulls, stepping onto ocean (and, for a Levy,
## onto shallows) costs 3, which is more than a full move of 2, so they stay
## on their island. Hulls drops that embark cost to 2. Marines still wade
## shallows at cost 1. Skiffs stay on water and coast.
## `hulls` and `bonus_strength` are filled by the match from the owner's techs.

const TYPES := {
	"skiff": {
		"name": "Skiff",
		"moves": 4,
		"hp": 10,
		"attack": 4,
		"defense": 2,
		"vision": 3,
	},
	"levy": {
		"name": "Levy",
		"moves": 2,
		"hp": 14,
		"attack": 6,
		"defense": 5,
		"vision": 2,
	},
	"marine": {
		"name": "Marine",
		"moves": 2,
		"hp": 18,
		"attack": 9,
		"defense": 7,
		"vision": 2,
	},
}

var id: int = 0
var type_id: String = ""
var owner: int = -1
var pos: Vector2i = Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var moves_left: int = 0
var embarked: bool = false
var hulls: bool = false
var bonus_strength: int = 0

static func type_ids() -> Array[String]:
	return ["skiff", "levy", "marine"]


static func display_name(type_id: String) -> String:
	if TYPES.has(type_id):
		return str(TYPES[type_id]["name"])
	return type_id


static func max_moves(type_id: String) -> int:
	return int(TYPES[type_id]["moves"])


## Movement a unit can spend on a fresh turn, including the Hulls skiff bonus.
static func travel_budget(unit) -> int:
	var budget := max_moves(unit.type_id)
	if unit.type_id == "skiff" and unit.hulls:
		budget += 1
	return budget


static func embark_cost(unit) -> int:
	if unit.hulls:
		return 2
	return 3


static func max_hp_of(type_id: String) -> int:
	return int(TYPES[type_id]["hp"])


static func vision_of(type_id: String) -> int:
	return int(TYPES[type_id]["vision"])


static func attack_stat(type_id: String) -> int:
	return int(TYPES[type_id]["attack"])


static func defense_stat(type_id: String) -> int:
	return int(TYPES[type_id]["defense"])


static func can_stand(type_id: String, map, pos: Vector2i) -> bool:
	var terrain: String = map.terrain_at(pos)
	if terrain == "":
		return false
	if type_id == "skiff":
		if _Map.is_water(terrain):
			return true
		return _Map.is_solid(terrain) and map.is_coastal(pos)
	# Levy and Marine may end a move embarked on water. Marines also wade shallows.
	return true


static func embarked_on(type_id: String, map, pos: Vector2i) -> bool:
	var terrain: String = map.terrain_at(pos)
	if not _Map.is_water(terrain):
		return false
	if type_id == "skiff":
		return false
	if type_id == "marine" and terrain == "shallows":
		return false
	return true


## Movement cost to step from -> to, or -1 if the unit cannot enter.
static func enter_cost(unit, map, from_pos: Vector2i, to_pos: Vector2i) -> int:
	var from_t: String = map.terrain_at(from_pos)
	var to_t: String = map.terrain_at(to_pos)
	if from_t == "" or to_t == "":
		return -1
	if unit.type_id == "skiff":
		if _Map.is_water(to_t):
			return 1
		if _Map.is_solid(to_t) and map.is_coastal(to_pos):
			return 1
		return -1
	if unit.type_id == "levy":
		if _Map.is_solid(to_t):
			return 1
		if _Map.is_water(to_t) and _can_embark_from(map, from_pos, from_t):
			return embark_cost(unit)
		return -1
	if unit.type_id == "marine":
		if _Map.is_solid(to_t) or to_t == "shallows":
			return 1
		if to_t == "ocean" and _can_embark_from(map, from_pos, from_t):
			return embark_cost(unit)
		return -1
	return -1


static func _can_embark_from(map, from_pos: Vector2i, from_t: String) -> bool:
	if _Map.is_water(from_t):
		return true
	return _Map.is_solid(from_t) and map.is_coastal(from_pos)


static func attack_power(unit, defender, map) -> float:
	var power := float(attack_stat(unit.type_id) + int(unit.bonus_strength))
	power *= 0.5 + 0.5 * (float(unit.hp) / float(maxi(unit.max_hp, 1)))
	if unit.type_id == "marine":
		var from_water := _Map.is_water(map.terrain_at(unit.pos))
		var def_water := _Map.is_water(map.terrain_at(defender.pos))
		# Coastal raid: striking from the water, or into a shore / shallows.
		if from_water or def_water or map.is_coastal(defender.pos):
			power += 3.0
	return power


static func defense_power(unit, map, wall_bonus: int) -> float:
	var power := float(defense_stat(unit.type_id) + int(unit.bonus_strength))
	power *= 0.5 + 0.5 * (float(unit.hp) / float(maxi(unit.max_hp, 1)))
	var terrain: String = map.terrain_at(unit.pos)
	if terrain == "ridge":
		power += 3.0
	elif terrain == "ruins":
		power += 1.5
	elif _Map.is_water(terrain) and unit.type_id != "skiff":
		power -= 1.0
	power += float(wall_bonus)
	return maxf(power, 1.0)


## Seeded combat roll. Both sides are wounded; caller applies HP and removal.
static func roll_damage(attacker, defender, map, rng: RandomNumberGenerator, wall_bonus: int) -> Dictionary:
	var atk := attack_power(attacker, defender, map) * rng.randf_range(0.85, 1.15)
	var dfn := defense_power(defender, map, wall_bonus) * rng.randf_range(0.85, 1.15)
	var to_def := maxi(1, roundi(atk * 5.0 / dfn))
	var to_atk := maxi(1, roundi(dfn * 4.0 / atk))
	return {"to_defender": to_def, "to_attacker": to_atk}


## Siege power before the roll. Same pieces strike_city multiplies by the rng.
static func city_attack_power(unit, map, city_pos: Vector2i) -> float:
	var power := float(attack_stat(unit.type_id) + int(unit.bonus_strength))
	power *= 0.5 + 0.5 * (float(unit.hp) / float(maxi(unit.max_hp, 1)))
	if unit.type_id == "marine":
		if _Map.is_water(map.terrain_at(unit.pos)) or map.is_coastal(city_pos):
			power += 3.0
	return power


## Siege roll against a city. City defense already includes a wall, if any.
## Marines keep their coastal raid when they strike a shore or stand in the water.
static func strike_city(unit, map, city_pos: Vector2i, city_defense: int, rng: RandomNumberGenerator) -> Dictionary:
	var power := city_attack_power(unit, map, city_pos)
	var atk := power * rng.randf_range(0.85, 1.15)
	var dfn := float(maxi(city_defense, 1)) * rng.randf_range(0.85, 1.15)
	var to_city := maxi(1, roundi(atk * 4.0 / maxf(dfn, 1.0)))
	var to_unit := maxi(0, roundi(dfn * 0.8 / maxf(atk, 1.0)) - 1)
	return {"to_city": to_city, "to_attacker": to_unit}


## Read-only melee forecast. Same ratios as roll_damage, with the rng held at 1.0
## for the expected hit and at 0.85 / 1.15 for the range. Does not touch the rng.
static func forecast_melee(attacker, defender, map, wall_bonus: int) -> Dictionary:
	var atk := attack_power(attacker, defender, map)
	var dfn := defense_power(defender, map, wall_bonus)
	var dealt := _damage_band(atk, dfn, true)
	var taken := _damage_band(atk, dfn, false)
	return {
		"attack": atk,
		"defense": dfn,
		"modifiers": melee_modifiers(attacker, defender, map, wall_bonus),
		"dealt": int(dealt["expect"]),
		"dealt_min": int(dealt["min"]),
		"dealt_max": int(dealt["max"]),
		"taken": int(taken["expect"]),
		"taken_min": int(taken["min"]),
		"taken_max": int(taken["max"]),
	}


## Read-only siege forecast. Same ratios as strike_city, no rng draw.
static func forecast_city(unit, map, city_pos: Vector2i, city_defense: int, walled: bool) -> Dictionary:
	var atk := city_attack_power(unit, map, city_pos)
	var dfn := float(maxi(city_defense, 1))
	var dealt := _siege_band(atk, dfn, true)
	var taken := _siege_band(atk, dfn, false)
	var lines: Array = []
	if int(unit.bonus_strength) != 0:
		lines.append("Tech bonus %+d" % int(unit.bonus_strength))
	if unit.type_id == "marine":
		if _Map.is_water(map.terrain_at(unit.pos)) or map.is_coastal(city_pos):
			lines.append("Coastal raid +3")
	if walled:
		lines.append("Wall +3")
	return {
		"attack": atk,
		"defense": dfn,
		"modifiers": lines,
		"dealt": int(dealt["expect"]),
		"dealt_min": int(dealt["min"]),
		"dealt_max": int(dealt["max"]),
		"taken": int(taken["expect"]),
		"taken_min": int(taken["min"]),
		"taken_max": int(taken["max"]),
	}


static func melee_modifiers(attacker, defender, map, wall_bonus: int) -> Array:
	var lines: Array = []
	if int(attacker.bonus_strength) != 0:
		lines.append("Tech bonus %+d" % int(attacker.bonus_strength))
	if attacker.type_id == "marine":
		var from_water := _Map.is_water(map.terrain_at(attacker.pos))
		var def_water := _Map.is_water(map.terrain_at(defender.pos))
		if from_water or def_water or map.is_coastal(defender.pos):
			lines.append("Coastal raid +3")
	if int(defender.bonus_strength) != 0:
		lines.append("Defender tech bonus %+d" % int(defender.bonus_strength))
	var terrain: String = map.terrain_at(defender.pos)
	if terrain == "ridge":
		lines.append("Ridge +3")
	elif terrain == "ruins":
		lines.append("Ruins +1.5")
	elif _Map.is_water(terrain) and defender.type_id != "skiff":
		lines.append("In the water -1")
	if wall_bonus != 0:
		lines.append("Wall %+d" % wall_bonus)
	return lines


static func _melee_hit(atk: float, dfn: float, against_defender: bool) -> int:
	if against_defender:
		return maxi(1, roundi(atk * 5.0 / dfn))
	return maxi(1, roundi(dfn * 4.0 / atk))


static func _siege_hit(atk: float, dfn: float, against_defender: bool) -> int:
	if against_defender:
		return maxi(1, roundi(atk * 4.0 / maxf(dfn, 1.0)))
	return maxi(0, roundi(dfn * 0.8 / maxf(atk, 1.0)) - 1)


static func _damage_band(atk: float, dfn: float, against_defender: bool) -> Dictionary:
	return _band(atk, dfn, against_defender, false)


static func _siege_band(atk: float, dfn: float, against_defender: bool) -> Dictionary:
	return _band(atk, dfn, against_defender, true)


static func _band(atk: float, dfn: float, against_defender: bool, siege: bool) -> Dictionary:
	var expect := _siege_hit(atk, dfn, against_defender) if siege else _melee_hit(atk, dfn, against_defender)
	var lo := expect
	var hi := expect
	for af in [0.85, 1.15]:
		for df in [0.85, 1.15]:
			var n := _siege_hit(atk * af, dfn * df, against_defender) if siege else _melee_hit(atk * af, dfn * df, against_defender)
			lo = mini(lo, n)
			hi = maxi(hi, n)
	return {"expect": expect, "min": lo, "max": hi}


## Shortest walk toward the tile this unit can reach that is closest to goal.
## Blocked tiles (other units) are not entered. Empty result means stay put.
static func path_toward(unit, map, blocked: Dictionary, goal: Vector2i) -> Array[Vector2i]:
	var start: Vector2i = unit.pos
	if start == goal:
		return []
	var cost_at := {start: 0}
	var parent := {}
	var queue: Array[Vector2i] = [start]
	var in_q := {start: true}
	while queue.size() > 0:
		var current := queue.pop_front() as Vector2i
		in_q.erase(current)
		var base := int(cost_at[current])
		for n in _Hex.neighbors(current):
			if blocked.has(n):
				continue
			var step := enter_cost(unit, map, current, n)
			if step < 0 or step > travel_budget(unit):
				continue
			var next_c := base + step
			if cost_at.has(n) and next_c >= int(cost_at[n]):
				continue
			cost_at[n] = next_c
			parent[n] = current
			if not in_q.has(n):
				queue.append(n)
				in_q[n] = true
	var target := start
	var best_d := _Hex.distance(start, goal)
	var best_cost := 0
	for key in cost_at.keys():
		var pos := key as Vector2i
		var dist := _Hex.distance(pos, goal)
		var cost := int(cost_at[pos])
		var better := false
		if dist < best_d:
			better = true
		elif dist == best_d and cost < best_cost:
			better = true
		elif dist == best_d and cost == best_cost and _Hex.less(pos, target):
			better = true
		if better:
			best_d = dist
			best_cost = cost
			target = pos
	if target == start:
		return []
	var chain: Array[Vector2i] = []
	var cursor := target
	var guard := 0
	while cursor != start and guard < 400:
		guard += 1
		chain.append(cursor)
		if not parent.has(cursor):
			return []
		cursor = parent[cursor] as Vector2i
	if cursor != start:
		return []
	chain.reverse()
	return chain
