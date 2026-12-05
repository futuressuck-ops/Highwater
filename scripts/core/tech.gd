class_name Tech
extends RefCounted

## Short-match tech list. One research at a time.
## Cost rises with each discovery so a player who keeps a coast and a growing
## population finishes about 5–7 of these in 60 turns.
## Research points per turn = trade * 0.5 + total population (applied by the match).
##
## Surveying  +1 vision
## Farming    +1 food in each of your cities
## Hulls      unlocks the Skiff and cuts the coastal embark cost
## Mustering  Levy costs 25% less and fights at +1 strength
## Masonry    unlocks the wall
## Smithing   unlocks the Marine
## Markets    +25% trade income

const IDS: Array[String] = [
	"surveying",
	"farming",
	"hulls",
	"mustering",
	"masonry",
	"smithing",
	"markets",
]

const _NAMES := {
	"surveying": "Surveying",
	"farming": "Farming",
	"hulls": "Hulls",
	"mustering": "Mustering",
	"masonry": "Masonry",
	"smithing": "Smithing",
	"markets": "Markets",
}

## Indexed by how many techs that player already knows.
const COST_BY_COUNT: Array[int] = [44, 60, 80, 104, 136, 176, 220]


static func is_tech(tech_id: String) -> bool:
	return _NAMES.has(tech_id)


static func display_name(tech_id: String) -> String:
	if _NAMES.has(tech_id):
		return str(_NAMES[tech_id])
	return tech_id


static func cost_for_known(known_count: int) -> int:
	var index := known_count
	if index < 0:
		index = 0
	if index >= COST_BY_COUNT.size():
		index = COST_BY_COUNT.size() - 1
	return int(COST_BY_COUNT[index])


static func unit_allowed(type_id: String, known: Dictionary) -> bool:
	if type_id == "levy":
		return true
	if type_id == "skiff":
		return known.has("hulls")
	if type_id == "marine":
		return known.has("smithing")
	return false
