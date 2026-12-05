class_name City
extends RefCounted

const _Hex = preload("res://scripts/core/hex.gd")
const _Map = preload("res://scripts/core/game_map.gd")

## A city, capital, or Harbor Hold.
## Worked tiles: the pop + 1 best tiles in radius 1, or radius 2 once pop >= 3.
## Land, ridge, ruins, and shallows each yield different food / production / trade.
## A city with water inside radius 2 is coastal and earns flat trade.
## One order at a time. Grow and Trade Fair spend this turn's production immediately.
## Levy, Skiff, Marine, Wall, and Found Settlement bank production until the cost is met.
## Found Settlement also spends 1 population and plants a city on the best free land
## hex within 4 that is not adjacent to any city.

const MAX_POP := 6
const COASTAL_TRADE := 1
const RADIUS_WIDENS_AT := 3
const FOUND_RANGE := 4

var id: int = -1
var owner: int = -1
var pos: Vector2i = Vector2i.ZERO
var is_capital: bool = false
var is_hold: bool = false
var name: String = ""
var wall: bool = false
var pop: int = 1
var food_store: int = 0
var prod_store: int = 0
var order: String = ""
var hp: int = 1
var max_hp: int = 1
var defense: int = 1


static func base_yield(terrain: String) -> Vector3i:
	match terrain:
		"land":
			return Vector3i(2, 1, 0)
		"ridge":
			return Vector3i(1, 2, 0)
		"ruins":
			return Vector3i(1, 1, 1)
		"shallows":
			return Vector3i(1, 0, 1)
		_:
			return Vector3i.ZERO


static func growth_threshold(pop: int) -> int:
	return 6 + pop * 2


static func order_cost(order: String, mustering: bool) -> int:
	match order:
		"levy":
			if mustering:
				return int((18 * 3) / 4)
			return 18
		"skiff":
			return 16
		"marine":
			return 30
		"wall":
			return 24
		"found":
			return 28
		_:
			return 0


static func is_project(order: String) -> bool:
	return order == "levy" or order == "skiff" or order == "marine" or order == "wall" or order == "found"


static func workable_radius(pop: int) -> int:
	if pop >= RADIUS_WIDENS_AT:
		return 2
	return 1


static func is_coastal_site(map, pos: Vector2i) -> bool:
	for coord in _Hex.disk(pos, 2):
		if _Map.is_water(map.terrain_at(coord)):
			return true
	return false


## food / prod / trade from the tiles this city works right now.
static func collect(city, map, farming: bool) -> Dictionary:
	var radius := workable_radius(city.pop)
	var candidates: Array[Vector2i] = []
	for coord in _Hex.disk(city.pos, radius):
		var terrain: String = map.terrain_at(coord)
		if terrain == "" or terrain == "ocean":
			continue
		if base_yield(terrain) == Vector3i.ZERO:
			continue
		candidates.append(coord)
	var slots := mini(city.pop + 1, candidates.size())
	var picked := _pick_tiles(map, candidates, slots)
	var food := 0
	var prod := 0
	var trade := 0
	for coord in picked:
		var y := base_yield(map.terrain_at(coord))
		food += y.x
		prod += y.y
		trade += y.z
	if is_coastal_site(map, city.pos):
		trade += COASTAL_TRADE
	if farming:
		food += 1
	return {"food": food, "prod": prod, "trade": trade}


static func apply_food(city, food_yield: int) -> void:
	var surplus: int = food_yield - int(city.pop)
	if surplus >= 0:
		city.food_store += surplus
		var cap := growth_threshold(city.pop)
		if city.pop >= MAX_POP:
			city.food_store = mini(city.food_store, cap)
			return
		if city.food_store >= cap:
			city.food_store -= cap
			city.pop += 1
		return
	city.food_store += surplus
	while city.food_store < 0 and city.pop > 1:
		city.pop -= 1
		city.food_store += growth_threshold(city.pop)
	if city.food_store < 0:
		city.food_store = 0


## Best land hex within 4, or (99999, 99999) when nothing qualifies.
## occupied maps a tile to anything truthy when a unit or city already stands there.
static func founding_site(origin: Vector2i, map, cities: Array, occupied: Dictionary) -> Vector2i:
	var best := Vector2i(99999, 99999)
	var best_score := -1
	var found := false
	for coord in _Hex.disk(origin, FOUND_RANGE):
		if map.terrain_at(coord) != "land":
			continue
		if occupied.has(coord):
			continue
		if _Hex.distance(origin, coord) < 2:
			continue
		if _near_city(coord, cities):
			continue
		var score := _site_score(map, coord)
		if not found or score > best_score or (score == best_score and _Hex.less(coord, best)):
			found = true
			best_score = score
			best = coord
	return best


static func _near_city(coord: Vector2i, cities: Array) -> bool:
	for city in cities:
		if _Hex.distance(coord, city.pos) < 2:
			return true
	return false


static func _site_score(map, coord: Vector2i) -> int:
	var food := 0
	var prod := 0
	var trade := 0
	for n in _Hex.disk(coord, 1):
		var y := base_yield(map.terrain_at(n))
		food += y.x
		prod += y.y
		trade += y.z
	var score := food * 3 + prod * 2 + trade * 2
	if is_coastal_site(map, coord):
		score += 3
	return score


static func _pick_tiles(map, candidates: Array[Vector2i], slots: int) -> Array[Vector2i]:
	var pool: Array[Vector2i] = []
	for coord in candidates:
		pool.append(coord)
	var picked: Array[Vector2i] = []
	while picked.size() < slots and pool.size() > 0:
		var best_i := 0
		for i in range(1, pool.size()):
			if _better_tile(map, pool[i], pool[best_i]):
				best_i = i
		picked.append(pool[best_i])
		pool.remove_at(best_i)
	return picked


static func _better_tile(map, a: Vector2i, b: Vector2i) -> bool:
	var sa := _tile_score(map, a)
	var sb := _tile_score(map, b)
	if sa == sb:
		return _Hex.less(a, b)
	return sa > sb


static func _tile_score(map, coord: Vector2i) -> int:
	var y := base_yield(map.terrain_at(coord))
	return y.x * 3 + y.y * 2 + y.z * 2
