class_name GameMap
extends RefCounted

const _Hex = preload("res://scripts/core/hex.gd")

## Seeded island-cluster map. Tiles are dictionaries keyed by axial Vector2i.
## terrain: "ocean" | "shallows" | "land" | "ridge" | "ruins"
## owner: player id or -1. city_id: city id or -1.
## Fog: explored[player] and visible[player] are sets of Vector2i.

const RADIUS := 10

var seed_value: int = 0
var tiles: Dictionary = {}
var island_centers: Array[Vector2i] = []
var hold_sites: Array[Vector2i] = []
var explored: Array = []
var visible: Array = []

static func is_solid(terrain: String) -> bool:
	return terrain == "land" or terrain == "ridge" or terrain == "ruins"


static func is_water(terrain: String) -> bool:
	return terrain == "ocean" or terrain == "shallows"


func generate(match_seed: int, player_count: int) -> void:
	seed_value = match_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	tiles.clear()
	island_centers.clear()
	hold_sites.clear()
	for coord in _Hex.disk(Vector2i.ZERO, RADIUS):
		tiles[coord] = {
			"terrain": "ocean",
			"owner": -1,
			"city_id": -1,
		}
	var island_count := 3 + rng.randi_range(0, 2)
	_place_islands(island_count, rng)
	_decorate(rng)
	_place_hold_islands()
	_fill_shallows()
	_init_fog(player_count)


func terrain_at(coord: Vector2i) -> String:
	if not tiles.has(coord):
		return ""
	return str(tiles[coord]["terrain"])


func is_coastal(coord: Vector2i) -> bool:
	if not is_solid(terrain_at(coord)):
		return false
	for n in _Hex.neighbors(coord):
		if is_water(terrain_at(n)):
			return true
	return false


func reveal(pid: int, origin: Vector2i, radius: int) -> void:
	if pid < 0 or pid >= explored.size():
		return
	var seen: Dictionary = explored[pid]
	var live: Dictionary = visible[pid]
	for coord in _Hex.disk(origin, radius):
		if not tiles.has(coord):
			continue
		seen[coord] = true
		live[coord] = true


func clear_visible() -> void:
	for cell in visible:
		(cell as Dictionary).clear()


func solid_components() -> Array:
	var seen := {}
	var components: Array = []
	var solids: Array[Vector2i] = []
	for key in tiles.keys():
		var coord: Vector2i = key
		if is_solid(terrain_at(coord)):
			solids.append(coord)
	_Hex.sort_coords(solids)
	for origin in solids:
		if seen.has(origin):
			continue
		var component: Array[Vector2i] = []
		var stack: Array[Vector2i] = [origin]
		seen[origin] = true
		while stack.size() > 0:
			var current: Vector2i = stack.pop_back()
			component.append(current)
			for n in _Hex.neighbors(current):
				if seen.has(n) or not is_solid(terrain_at(n)):
					continue
				seen[n] = true
				stack.append(n)
		_Hex.sort_coords(component)
		components.append(component)
	return components


func _place_islands(island_count: int, rng: RandomNumberGenerator) -> void:
	# Centers sit on the radius-6 ring, evenly spaced, then rotated by the seed.
	# Pairwise distance is at least 7, so a radius-2 stamp cannot bridge islands.
	var ring := _Hex.ring(Vector2i.ZERO, 6)
	var step := int(float(ring.size()) / float(island_count))
	var offset := rng.randi_range(0, step - 1)
	for i in island_count:
		var center: Vector2i = ring[(offset + i * step) % ring.size()]
		island_centers.append(center)
		_stamp_island(center, rng)


func _stamp_island(center: Vector2i, rng: RandomNumberGenerator) -> void:
	for coord in _Hex.disk(center, 1):
		if tiles.has(coord):
			tiles[coord]["terrain"] = "land"
	for coord in _Hex.ring(center, 2):
		if tiles.has(coord) and rng.randf() < 0.62:
			tiles[coord]["terrain"] = "land"


func _decorate(rng: RandomNumberGenerator) -> void:
	for center in island_centers:
		var neighs := _Hex.neighbors(center)
		var ridge_at: Vector2i = neighs[rng.randi_range(0, neighs.size() - 1)]
		if terrain_at(ridge_at) == "land":
			tiles[ridge_at]["terrain"] = "ridge"
	var lands: Array[Vector2i] = []
	for key in tiles.keys():
		var coord: Vector2i = key
		if terrain_at(coord) != "land":
			continue
		if island_centers.has(coord):
			continue
		lands.append(coord)
	_Hex.sort_coords(lands)
	var ruin_budget := mini(2, lands.size())
	for _i in ruin_budget:
		var idx := rng.randi_range(0, lands.size() - 1)
		var pos: Vector2i = lands[idx]
		lands.remove_at(idx)
		tiles[pos]["terrain"] = "ruins"


## Two single-hex islets in the channels, far enough from other land that they
## stay their own islands once the shallows ring is poured.
func _place_hold_islands() -> void:
	hold_sites.clear()
	var solids: Array[Vector2i] = []
	for key in tiles.keys():
		var coord := key as Vector2i
		if is_solid(terrain_at(coord)):
			solids.append(coord)
	var candidates: Array[Vector2i] = []
	for key in tiles.keys():
		var coord := key as Vector2i
		if terrain_at(coord) != "ocean":
			continue
		if not _ring_on_map(coord):
			continue
		var open := true
		for n in _Hex.neighbors(coord):
			if terrain_at(n) != "ocean":
				open = false
				break
		if not open:
			continue
		if _nearest_solid(coord, solids) < 2:
			continue
		candidates.append(coord)
	if candidates.size() < 2:
		return
	var best_a: Vector2i = candidates[0]
	var best_b: Vector2i = candidates[1]
	var best_d := -1
	for i in candidates.size():
		for j in range(i + 1, candidates.size()):
			var dist := _Hex.distance(candidates[i], candidates[j])
			var take := false
			if dist > best_d:
				take = true
			elif dist == best_d and _pair_before(candidates[i], candidates[j], best_a, best_b):
				take = true
			if take:
				best_d = dist
				best_a = candidates[i]
				best_b = candidates[j]
	if best_d < 4:
		return
	tiles[best_a]["terrain"] = "land"
	tiles[best_b]["terrain"] = "land"
	hold_sites.append(best_a)
	hold_sites.append(best_b)
	_Hex.sort_coords(hold_sites)


func _ring_on_map(coord: Vector2i) -> bool:
	for n in _Hex.neighbors(coord):
		if not tiles.has(n):
			return false
	return true


func _nearest_solid(coord: Vector2i, solids: Array[Vector2i]) -> int:
	var best := 99
	for solid in solids:
		var dist := _Hex.distance(coord, solid)
		if dist < best:
			best = dist
	return best


func _pair_before(a: Vector2i, b: Vector2i, c: Vector2i, d: Vector2i) -> bool:
	var a1 := a if _Hex.less(a, b) else b
	var a2 := b if _Hex.less(a, b) else a
	var b1 := c if _Hex.less(c, d) else d
	var b2 := d if _Hex.less(c, d) else c
	if a1 == b1:
		return _Hex.less(a2, b2)
	return _Hex.less(a1, b1)


func _fill_shallows() -> void:
	var shore: Array[Vector2i] = []
	for key in tiles.keys():
		var coord: Vector2i = key
		if terrain_at(coord) != "ocean":
			continue
		var touches_land := false
		for n in _Hex.neighbors(coord):
			if is_solid(terrain_at(n)):
				touches_land = true
				break
		if touches_land:
			shore.append(coord)
	for coord in shore:
		tiles[coord]["terrain"] = "shallows"


func _init_fog(player_count: int) -> void:
	explored = []
	visible = []
	for _i in player_count:
		explored.append({})
		visible.append({})
