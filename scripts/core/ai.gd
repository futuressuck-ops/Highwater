class_name RivalAI
extends RefCounted

const _Hex = preload("res://scripts/core/hex.gd")
const _Unit = preload("res://scripts/core/units.gd")

## Rival brain for both AI seats and the headless auto player.
## Plans research, one city order, and Harbor Hold gifts, then moves.
##
## Personality keys, all 0..1:
##   aggression  hunt capitals and siege
##   explore     prefer fog over a known target
##   economy     found and grow
##   diplomacy   gifts and peaceful hold contact
##   wall_bias   raise walls once Masonry is known
##   muster      keep training levies
##   trade       Trade Fairs, Markets, befriend holds
##   caution     garrison and come home when a city is threatened

func personality_for(pid: int, style: String = "") -> Dictionary:
	if pid == 1:
		return {
			"name": "Marshal Oren Kask",
			"style": "",
			"aggression": 0.88,
			"explore": 0.22,
			"economy": 0.28,
			"diplomacy": 0.05,
			"wall_bias": 0.12,
			"muster": 0.92,
			"trade": 0.08,
			"caution": 0.15,
		}
	if pid == 2:
		return {
			"name": "Warden Ilse Marrow",
			"style": "",
			"aggression": 0.2,
			"explore": 0.48,
			"economy": 0.86,
			"diplomacy": 0.34,
			"wall_bias": 0.92,
			"muster": 0.36,
			"trade": 0.4,
			"caution": 0.74,
		}
	return _auto_style(style)


func _auto_style(style: String) -> Dictionary:
	if style == "rush":
		return {
			"name": "Harbor Pilot",
			"style": "rush",
			"aggression": 0.72,
			"explore": 0.22,
			"economy": 0.3,
			"diplomacy": 0.06,
			"wall_bias": 0.1,
			"muster": 0.84,
			"trade": 0.12,
			"caution": 0.16,
		}
	if style == "balanced":
		return {
			"name": "Harbor Pilot",
			"style": "balanced",
			"aggression": 0.48,
			"explore": 0.5,
			"economy": 0.62,
			"diplomacy": 0.45,
			"wall_bias": 0.4,
			"muster": 0.5,
			"trade": 0.5,
			"caution": 0.45,
		}
	return {
		"name": "Harbor Pilot",
		"style": "trade" if style == "trade" else "",
		"aggression": 0.3,
		"explore": 0.58,
		"economy": 0.6,
		"diplomacy": 0.84,
		"wall_bias": 0.16,
		"muster": 0.24,
		"trade": 0.9,
		"caution": 0.5,
	}


func take_turn(state, pid: int, personality: Dictionary) -> void:
	var profile := _profile(personality if not personality.is_empty() else personality_for(pid))
	_plan_diplomacy(state, pid, profile)
	_plan_research(state, pid, profile)
	_plan_cities(state, pid, profile)
	_plan_holds(state, pid, profile)
	for unit in state.units_of(pid):
		if state.match_over:
			return
		_act_with_unit(state, unit, pid, profile)


func _profile(personality: Dictionary) -> Dictionary:
	return {
		"name": str(personality.get("name", "Rival")),
		"style": str(personality.get("style", "")),
		"aggression": clampf(float(personality.get("aggression", 0.5)), 0.0, 1.0),
		"explore": clampf(float(personality.get("explore", 0.5)), 0.0, 1.0),
		"economy": clampf(float(personality.get("economy", 0.4)), 0.0, 1.0),
		"diplomacy": clampf(float(personality.get("diplomacy", 0.2)), 0.0, 1.0),
		"wall_bias": clampf(float(personality.get("wall_bias", 0.2)), 0.0, 1.0),
		"muster": clampf(float(personality.get("muster", 0.4)), 0.0, 1.0),
		"trade": clampf(float(personality.get("trade", 0.2)), 0.0, 1.0),
		"caution": clampf(float(personality.get("caution", 0.3)), 0.0, 1.0),
	}


func _plan_diplomacy(state, pid: int, profile: Dictionary) -> void:
	if state.diplomacy == null or state.match_over:
		return
	if pid == 0:
		_auto_talk(state, profile)
	elif pid == 1:
		_warlord_talk(state)
	elif pid == 2:
		_builder_talk(state)


func _auto_talk(state, profile: Dictionary) -> void:
	var style := str(profile.get("style", ""))
	if style == "rush":
		for other in [1, 2]:
			if state.diplomacy.pair_state(0, other) == "peace":
				state.ai_declare_war(0, other)
		return
	if style != "trade" and style != "balanced":
		return
	if int(state.turn) == 3:
		state.ai_propose_pact(0, 2)
	if style == "trade" and int(state.turn) == 5:
		state.ai_trade_deal(0, 2)
		state.ai_trade_deal(0, 1)
	if style == "trade" and int(state.turn) == 8:
		state.ai_gift(0, 2, 8)


func _warlord_talk(state) -> void:
	var muster := int(state.opening_bias.get("warlord_muster_turn", 8))
	if int(state.turn) < muster:
		return
	if state.diplomacy.pair_state(1, 0) == "peace":
		state.ai_declare_war(1, 0)
	if state.diplomacy.grudge_of(1, 2) >= 35.0 and state.diplomacy.pair_state(1, 2) == "peace":
		state.ai_declare_war(1, 2)


func _builder_talk(state) -> void:
	if int(state.turn) >= 2 and state.diplomacy.pair_state(2, 0) == "peace":
		state.ai_propose_pact(2, 0)
	if bool(state.opening_bias.get("markets_early", false)) and int(state.turn) == 6:
		state.ai_trade_deal(2, 0)


func _plan_research(state, pid: int, profile: Dictionary) -> void:
	if str(state.players[pid]["researching"]) != "":
		return
	for tech_id in _research_order(state, pid, profile):
		if not state.knows(pid, tech_id):
			state.players[pid]["researching"] = tech_id
			return


func _research_order(state, pid: int, profile: Dictionary) -> Array[String]:
	var order: Array[String] = []
	if float(profile["trade"]) >= 0.65:
		order = ["markets", "farming", "hulls", "surveying", "masonry", "mustering", "smithing"]
	elif float(profile["aggression"]) >= 0.7:
		order = ["hulls", "mustering", "smithing", "surveying", "farming", "masonry", "markets"]
	elif float(profile["wall_bias"]) >= 0.6:
		order = ["farming", "masonry", "surveying", "hulls", "markets", "mustering", "smithing"]
	else:
		order = ["surveying", "farming", "hulls", "mustering", "masonry", "markets", "smithing"]
	if pid != 0 and bool(state.opening_bias.get("markets_early", false)):
		order = _pull_front(order, "markets")
	if pid == 2 and int(state.opening_bias.get("builder_wall_turn", 20)) <= 10:
		order = _pull_front(order, "masonry")
	return order


func _pull_front(order: Array[String], tech_id: String) -> Array[String]:
	var next: Array[String] = []
	next.append(tech_id)
	for item in order:
		if str(item) != tech_id:
			next.append(str(item))
	return next


func _plan_cities(state, pid: int, profile: Dictionary) -> void:
	for city in state.cities_of(pid):
		if _keep_order(state, pid, city):
			continue
		city.order = _choose_order(state, city, pid, profile)


func _keep_order(state, pid: int, city) -> bool:
	var order := str(city.order)
	if order == "" or order == "grow" or order == "fair":
		return false
	if int(city.prod_store) <= 0:
		return false
	if not _order_allowed(state, pid, city, order):
		return false
	return true


func _order_allowed(state, pid: int, city, order: String) -> bool:
	if order == "levy":
		return true
	if order == "skiff":
		return state.knows(pid, "hulls")
	if order == "marine":
		return state.knows(pid, "smithing")
	if order == "wall":
		return state.knows(pid, "masonry") and not city.wall
	if order == "found":
		return int(city.pop) >= 2 and state.has_founding_site(city)
	return false


func _choose_order(state, city, pid: int, profile: Dictionary) -> String:
	var pop := int(city.pop)
	var army: int = state.units_of(pid).size()
	var towns: int = state.cities_of(pid).size()
	var levies: int = state.count_units(pid, "levy")
	var marines: int = state.count_units(pid, "marine")
	var skiffs: int = state.count_units(pid, "skiff")
	var hulls: bool = state.knows(pid, "hulls")
	var smithing: bool = state.knows(pid, "smithing")
	var masonry: bool = state.knows(pid, "masonry")
	var wall_turn := int(state.opening_bias.get("builder_wall_turn", 20))
	var early_walls := pid == 2 and wall_turn <= 10
	if not city.wall and masonry and float(profile["wall_bias"]) >= 0.55:
		if pid != 2 or int(state.turn) >= wall_turn:
			return "wall"
	if early_walls and levies < 2:
		return "levy"
	if float(profile["aggression"]) >= 0.7:
		var muster_turn := 1
		if pid == 1:
			muster_turn = int(state.opening_bias.get("warlord_muster_turn", 1))
		if int(state.turn) < muster_turn:
			if pop < 2:
				return "grow"
			return "fair"
		if army >= 5:
			return "grow"
		if smithing and marines < 2 and levies >= 2:
			return "marine"
		return "levy"
	if float(profile["trade"]) >= 0.6:
		if hulls and skiffs < 1:
			return "skiff"
		if pop >= 3 and towns < 2 and state.has_founding_site(city):
			return "found"
		if pop < 2:
			return "grow"
		if army < 2:
			return "levy"
		return "fair"
	if pop >= 3 and towns < 3 and float(profile["economy"]) >= 0.5 and state.has_founding_site(city):
		return "found"
	if hulls and skiffs < 1 and army < 4 and float(profile["explore"]) >= 0.45:
		return "skiff"
	if pop < 3:
		return "grow"
	if army < 3 and (city.is_capital or army < 2):
		return "levy"
	return "grow"


func _plan_holds(state, pid: int, profile: Dictionary) -> void:
	var contest := _wants_hold(state, pid, profile)
	var friendly := float(profile["trade"]) >= 0.45 or float(profile["diplomacy"]) >= 0.45
	if not contest and not friendly:
		return
	if float(profile["aggression"]) >= 0.7:
		return
	if not state.can_gift(pid):
		return
	var best = null
	var best_d := 999999
	var origin := _home_pos(state, pid)
	for hold in state.hold_cities():
		if not state.map.explored[pid].has(hold.pos):
			continue
		if state.influence_of(pid, hold.id) >= 100:
			continue
		if state.was_hold_struck(pid, hold.id):
			continue
		var dist := _Hex.distance(origin, hold.pos)
		if best == null or dist < best_d or (dist == best_d and hold.id < best.id):
			best = hold
			best_d = dist
	if best != null:
		state.gift_hold(pid, best.id)


func _act_with_unit(state, unit, pid: int, profile: Dictionary) -> void:
	var safety := 0
	while unit.hp > 0 and unit.moves_left > 0 and not state.match_over and safety < 8:
		safety += 1
		var foes: Array = _adjacent_foes(state, unit, pid)
		if foes.size() > 0 and _wants_attack(state, unit, foes[0], profile):
			if not state.try_attack(unit, foes[0]):
				break
			continue
		var city = _adjacent_city_target(state, unit, pid)
		if city != null and _wants_city(state, unit, city, profile):
			if not state.try_attack_city(unit, city):
				break
			continue
		var goal := _pick_goal(state, unit, pid, profile)
		if goal == unit.pos:
			break
		var chain: Array = _Unit.path_toward(unit, state.map, state.blocked_tiles(unit), goal)
		if chain.is_empty():
			break
		if not state.move_along(unit, chain):
			break


func _adjacent_foes(state, unit, pid: int) -> Array:
	var foes: Array = []
	for n in _Hex.neighbors(unit.pos):
		var other = state.unit_at(n)
		if other != null and other.owner != pid and other.hp > 0:
			foes.append(other)
	foes.sort_custom(func(a, b):
		if a.hp == b.hp:
			return a.id < b.id
		return a.hp < b.hp
	)
	return foes


func _wants_attack(state, unit, enemy, profile: Dictionary) -> bool:
	if _pact_with(state, unit.owner, enemy.owner):
		return false
	if not _on_campaign(state, unit.owner) and not state.enemy_threatens_city(unit.owner, enemy):
		return false
	if state.enemy_threatens_city(unit.owner, enemy):
		return true
	var mine: int = unit.hp * (_Unit.attack_stat(unit.type_id) + int(unit.bonus_strength))
	var theirs: int = enemy.hp * _Unit.defense_stat(enemy.type_id)
	if mine >= theirs:
		return true
	return state.rng.randf() < float(profile["aggression"])


func _adjacent_city_target(state, unit, pid: int):
	var best = null
	for n in _Hex.neighbors(unit.pos):
		var city = state.city_at(n)
		if city == null or city.owner == pid or city.hp <= 0:
			continue
		var occupant = state.unit_at(n)
		if occupant != null and occupant.hp > 0:
			continue
		if best == null or city.id < best.id:
			best = city
	return best


func _wants_city(state, unit, city, profile: Dictionary) -> bool:
	if unit.type_id == "skiff" or unit.hp <= 4:
		return false
	if int(city.owner) >= 0 and _pact_with(state, unit.owner, int(city.owner)):
		return false
	if not _on_campaign(state, unit.owner):
		return false
	var chasing_capital: bool = float(profile["aggression"]) >= 0.7 and state.known_enemy_capitals(unit.owner).size() > 0
	if city.owner < 0:
		if state.influence_of(unit.owner, city.id) >= 100:
			return false
		if chasing_capital and not state.was_hold_struck(unit.owner, city.id):
			return false
		if state.was_hold_struck(unit.owner, city.id):
			return true
		return float(profile["aggression"]) >= 0.75 and float(profile["trade"]) < 0.6
	if not city.is_capital and chasing_capital:
		return false
	return float(profile["aggression"]) >= 0.5


func _pick_goal(state, unit, pid: int, profile: Dictionary) -> Vector2i:
	var home = _home_city(state, pid)
	if _is_senior_guard(state, unit, pid, profile) and home != null:
		return home.pos
	var threat = _threatened_city(state, pid)
	if threat != null and (float(profile["caution"]) >= 0.3 or float(profile["aggression"]) < 0.75):
		return threat.pos
	if _contests_coasts(state, pid, profile):
		var contested := _hold_staging(state, unit, pid)
		if contested.x < 9000:
			return contested
	if not _on_campaign(state, pid):
		return _home_explore(state, pid, unit.pos)
	var capitals: Array = _open_capitals(state, pid)
	var enemies: Array = _open_enemies(state, pid, state.visible_enemy_units(pid))
	var aggression := float(profile["aggression"])
	var marching := _on_campaign(state, pid)
	if marching and aggression >= 0.6 and capitals.size() > 0:
		return _nearest_capital(unit.pos, capitals)
	if marching and enemies.size() > 0 and aggression >= 0.45:
		return _nearest_contact(unit.pos, enemies, capitals)
	if float(profile["trade"]) >= 0.55 or float(profile["diplomacy"]) >= 0.55:
		var stage := _hold_staging(state, unit, pid)
		if stage.x < 9000:
			return stage
	if capitals.size() > 0 and aggression >= 0.4 and state.rng.randf() > float(profile["explore"]):
		return _nearest_capital(unit.pos, capitals)
	return state.nearest_unexplored(pid, unit.pos)


func _is_senior_guard(state, unit, pid: int, profile: Dictionary) -> bool:
	if unit.type_id == "skiff":
		return false
	var extra := _extra_defenders(state, pid)
	if float(profile["aggression"]) >= 0.75 and not extra:
		return false
	var wants_guard := float(profile["wall_bias"]) >= 0.4 or float(profile["caution"]) >= 0.35 or float(profile["trade"]) >= 0.6 or extra
	if not wants_guard:
		return false
	var slots := 2 if extra else 1
	var ranked: Array = []
	for other in state.units_of(pid):
		if other.type_id == "skiff":
			continue
		ranked.append(other)
	if ranked.is_empty():
		return false
	var rank := 0
	var found := false
	for other in ranked:
		if other.id == unit.id:
			found = true
			break
		rank += 1
	if not found or rank >= slots:
		return false
	if ranked.size() >= slots + 1 or state.count_units(pid, "skiff") >= 1:
		return true
	if extra and ranked.size() >= slots:
		return true
	return _threatened_city(state, pid) != null


func _extra_defenders(state, pid: int) -> bool:
	return pid == 2 and int(state.opening_bias.get("builder_wall_turn", 20)) <= 10


## Builder and trader rivals sail for Harbor Holds once they have a boat.
## The warlord keeps marching on capitals instead of gifting the coast.
func _wants_hold(state, pid: int, profile: Dictionary) -> bool:
	if pid == 0 or float(profile["aggression"]) >= 0.7:
		return false
	if bool(state.opening_bias.get("contest_holds", false)):
		return true
	return float(profile["economy"]) >= 0.7 or float(profile["trade"]) >= 0.35


func _contests_coasts(state, pid: int, profile: Dictionary) -> bool:
	if not _wants_hold(state, pid, profile):
		return false
	return state.knows(pid, "hulls") or state.count_units(pid, "skiff") > 0


## Fresh habits muster on turn 7, so the warlord stays home until the midgame.
## A rush habit lowers that turn and the march starts sooner.
func _on_campaign(state, pid: int) -> bool:
	if pid != 1:
		return true
	var muster := int(state.opening_bias.get("warlord_muster_turn", 7))
	return int(state.turn) >= muster + 16


func _home_explore(state, pid: int, origin: Vector2i) -> Vector2i:
	var home = _home_city(state, pid)
	var anchor: Vector2i = home.pos if home != null else origin
	var seen: Dictionary = state.map.explored[pid]
	var best := anchor
	var best_d := 999999
	var found := false
	for key in state.map.tiles.keys():
		var coord := key as Vector2i
		if seen.has(coord):
			continue
		if _Hex.distance(anchor, coord) > 5:
			continue
		var dist := _Hex.distance(origin, coord)
		if not found or dist < best_d or (dist == best_d and _Hex.less(coord, best)):
			found = true
			best_d = dist
			best = coord
	return best


func _pact_with(state, pid: int, other: int) -> bool:
	if other < 0 or state.diplomacy == null:
		return false
	return state.diplomacy.pair_state(pid, other) == "pact"


func _open_capitals(state, pid: int) -> Array:
	var out: Array = []
	for city in state.known_enemy_capitals(pid):
		if _pact_with(state, pid, int(city.owner)):
			continue
		out.append(city)
	return out


func _open_enemies(state, pid: int, enemies: Array) -> Array:
	var out: Array = []
	for enemy in enemies:
		if _pact_with(state, pid, int(enemy.owner)):
			continue
		out.append(enemy)
	return out


func _threatened_city(state, pid: int):
	var best = null
	for city in state.cities_of(pid):
		for enemy in state.visible_enemy_units(pid):
			if _Hex.distance(city.pos, enemy.pos) <= 3:
				if best == null or city.is_capital:
					best = city
				break
	return best


func _home_city(state, pid: int):
	var best = null
	for city in state.cities_of(pid):
		if city.is_capital:
			return city
		if best == null or city.id < best.id:
			best = city
	return best


func _home_pos(state, pid: int) -> Vector2i:
	var home = _home_city(state, pid)
	if home != null:
		return home.pos
	var owned: Array = state.units_of(pid)
	if owned.size() > 0:
		return owned[0].pos
	return Vector2i.ZERO


func _hold_staging(state, unit, pid: int) -> Vector2i:
	var best = null
	var best_d := 999999
	for hold in state.hold_cities():
		if not state.map.explored[pid].has(hold.pos):
			continue
		if state.influence_of(pid, hold.id) >= 100:
			continue
		if state.was_hold_struck(pid, hold.id):
			continue
		var dist := _Hex.distance(unit.pos, hold.pos)
		if best == null or dist < best_d or (dist == best_d and hold.id < best.id):
			best = hold
			best_d = dist
	if best == null:
		return Vector2i(99999, 99999)
	return _best_neighbor(state, unit, best.pos)


func _best_neighbor(state, unit, target: Vector2i) -> Vector2i:
	var best: Vector2i = unit.pos
	var best_d := 999999
	var found := false
	for n in _Hex.neighbors(target):
		var occupant = state.unit_at(n)
		if occupant != null and occupant != unit:
			continue
		if not _Unit.can_stand(unit.type_id, state.map, n):
			continue
		var dist := _Hex.distance(unit.pos, n)
		if not found or dist < best_d or (dist == best_d and _Hex.less(n, best)):
			found = true
			best_d = dist
			best = n
	if not found:
		return target
	return best


func _nearest_capital(origin: Vector2i, capitals: Array) -> Vector2i:
	var best: Vector2i = capitals[0].pos
	var best_d := 999999
	var best_id := 999999
	for city in capitals:
		var dist := _Hex.distance(origin, city.pos)
		if dist < best_d or (dist == best_d and city.id < best_id):
			best_d = dist
			best_id = city.id
			best = city.pos
	return best


func _nearest_contact(origin: Vector2i, enemies: Array, capitals: Array) -> Vector2i:
	var best := origin
	var best_d := 999999
	var found := false
	for enemy in enemies:
		var dist := _Hex.distance(origin, enemy.pos)
		if not found or dist < best_d or (dist == best_d and _Hex.less(enemy.pos, best)):
			found = true
			best_d = dist
			best = enemy.pos
	for city in capitals:
		var dist := _Hex.distance(origin, city.pos)
		if not found or dist < best_d or (dist == best_d and _Hex.less(city.pos, best)):
			found = true
			best_d = dist
			best = city.pos
	return best
