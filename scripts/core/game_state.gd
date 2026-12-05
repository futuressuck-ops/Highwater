class_name GameState
extends RefCounted

const _Hex = preload("res://scripts/core/hex.gd")
const _Map = preload("res://scripts/core/game_map.gd")
const _Unit = preload("res://scripts/core/units.gd")
const _Cities = preload("res://scripts/core/cities.gd")
const _Tech = preload("res://scripts/core/tech.gd")
const _Diplomacy = preload("res://scripts/core/diplomacy.gd")
const _Habits = preload("res://scripts/core/habits.gd")

## One match. Pure and deterministic for a given seed.
## Player 0 is the human seat (an auto player may act for them in tests).
## Players 1 and 2 are AI rivals.
##
## Turn: the seat sets a research target and one order per city, moves, then
## the cities collect. Conquest is every rival capital. Trade is a running
## score from income, Markets, and befriended Harbor Holds. Turn 80 scores.

const TURN_LIMIT := 80
const PLAYER_COUNT := 3
## Short match. High enough that a Trade Fair coast does not end the game by turn 50.
const TRADE_TARGET := 1750
const CAPITAL_HP := 34
const CAPITAL_DEF := 6
const TOWN_HP := 18
const TOWN_DEF := 4
const HOLD_HP := 18
const HOLD_DEF := 4
const WALL_HP := 10
const WALL_DEF := 3
const GIFT_COST := 8
const GIFT_GAIN := 14
const NEIGHBOR_GAIN := 4
const STRIKE_LOSS := 30
const HOLD_GRUDGE := 25
const CAPITAL_NAMES: Array[String] = ["Saltmere", "Highwatch", "Cairn Reach"]
const HOLD_NAMES: Array[String] = ["Gull Hold", "Lantern Hold"]
const TOWN_NAMES: Array[String] = [
	"Reed Bank", "Kiln Point", "Salt Step", "Gray Haven",
	"Tide Camp", "Wreck Bar", "Loom Hill", "Barley Cut",
]

var seed_value: int = 0
var map
var rng := RandomNumberGenerator.new()
var players: Array = []
var cities: Array = []
var units: Array = []
var turn: int = 1
var active_player: int = 0
var match_over: bool = false
var events: Array[String] = []
var stats: Dictionary = {}
var result: Dictionary = {}
var next_unit_id: int = 1
var next_city_id: int = 3
var influence: Dictionary = {}
var hold_struck: Dictionary = {}
var grudge: Array = []
var diplomacy
var habits
var habits_path: String = ""
## Auto player: "rush", "trade", or "balanced". Set before start_match.
var auto_style: String = "balanced"
var opening_bias: Dictionary = {}
## Short lines for the rivals panel toasts. Separate from the full match log.
var event_feed: Array[String] = []
var eliminated_note: Array = [false, false, false]
var _diplo_once: Dictionary = {}
var _border_fed: Dictionary = {}
var _ai_script: Script


func start_match(match_seed: int, habit_file: String = "") -> void:
	seed_value = match_seed
	habits_path = habit_file
	rng.seed = match_seed
	map = _Map.new()
	map.generate(match_seed, PLAYER_COUNT)
	turn = 1
	active_player = 0
	match_over = false
	events = []
	event_feed.clear()
	eliminated_note = [false, false, false]
	_diplo_once = {}
	_border_fed = {}
	cities = []
	units = []
	influence = {}
	hold_struck = {}
	grudge = []
	next_unit_id = 1
	next_city_id = 3
	result = {}
	stats = {
		"seed": match_seed,
		"combats": 0,
		"captures": 0,
		"hold_captures": 0,
		"gifts": 0,
		"kills": {0: 0, 1: 0, 2: 0},
		"losses": {0: 0, 1: 0, 2: 0},
		"player_turns": 0,
		"first_combat_turn": -1,
		"first_war_turn": -1,
		"first_war_by_player": {0: -1, 1: -1, 2: -1},
		"army_history": {0: [], 1: [], 2: []},
		"victory": "",
		"winner": -1,
	}
	_init_players()
	_place_starts()
	_place_holds()
	_boot_diplomacy()
	refresh_vision()
	log_event("The tide is out. Seed %d. Three capitals stand on separate islands." % match_seed)
	_begin_player_turn(0)


func player_name(pid: int) -> String:
	if pid < 0 or pid >= players.size():
		return "someone"
	return str(players[pid]["name"])


func knows(pid: int, tech_id: String) -> bool:
	if pid < 0 or pid >= players.size():
		return false
	return (players[pid]["tech_set"] as Dictionary).has(tech_id)


func units_of(pid: int) -> Array:
	var out: Array = []
	for unit in units:
		if unit.owner == pid and unit.hp > 0:
			out.append(unit)
	out.sort_custom(func(a, b):
		return a.id < b.id
	)
	return out


func count_units(pid: int, type_id: String) -> int:
	var total := 0
	for unit in units:
		if unit.owner == pid and unit.hp > 0 and unit.type_id == type_id:
			total += 1
	return total


func unit_at(pos: Vector2i):
	for unit in units:
		if unit.hp > 0 and unit.pos == pos:
			return unit
	return null


func city_at(pos: Vector2i):
	for city in cities:
		if city.pos == pos:
			return city
	return null


func cities_of(pid: int) -> Array:
	var out: Array = []
	for city in cities:
		if city.owner == pid:
			out.append(city)
	out.sort_custom(func(a, b):
		return a.id < b.id
	)
	return out


func hold_cities() -> Array:
	var out: Array = []
	for city in cities:
		if city.is_hold and city.owner < 0:
			out.append(city)
	out.sort_custom(func(a, b):
		return a.id < b.id
	)
	return out


func influence_of(pid: int, hold_id: int) -> int:
	if not influence.has(hold_id):
		return 0
	return int(influence[hold_id].get(pid, 0))


func was_hold_struck(pid: int, hold_id: int) -> bool:
	if not hold_struck.has(hold_id):
		return false
	return bool(hold_struck[hold_id].get(pid, false))


func can_gift(pid: int) -> bool:
	return int(players[pid]["trade_stock"]) >= GIFT_COST


func pop_of(pid: int) -> int:
	var total := 0
	for city in cities:
		if city.owner == pid:
			total += int(city.pop)
	return total


func has_founding_site(city) -> bool:
	return _Cities.founding_site(city.pos, map, cities, _occupied_tiles()).x < 9000


func blocked_tiles(except) -> Dictionary:
	var blocked := {}
	for unit in units:
		if unit == except or unit.hp <= 0:
			continue
		blocked[unit.pos] = true
	var owner := -999
	if except != null:
		owner = int(except.owner)
	for city in cities:
		if city.hp > 0 and city.owner != owner:
			blocked[city.pos] = true
	return blocked


func visible_enemy_units(pid: int) -> Array:
	var live: Dictionary = map.visible[pid]
	var out: Array = []
	for unit in units:
		if unit.owner == pid or unit.hp <= 0:
			continue
		if live.has(unit.pos):
			out.append(unit)
	out.sort_custom(func(a, b):
		return a.id < b.id
	)
	return out


func known_enemy_capitals(pid: int) -> Array:
	var seen: Dictionary = map.explored[pid]
	var out: Array = []
	for city in cities:
		if city.is_capital and city.owner != pid and city.owner >= 0 and seen.has(city.pos):
			out.append(city)
	out.sort_custom(func(a, b):
		return a.id < b.id
	)
	return out


func nearest_unexplored(pid: int, origin: Vector2i) -> Vector2i:
	var best := origin
	var best_d := 999999
	var found := false
	var seen: Dictionary = map.explored[pid]
	for key in map.tiles.keys():
		var coord := key as Vector2i
		if seen.has(coord):
			continue
		var dist := _Hex.distance(origin, coord)
		if not found or dist < best_d or (dist == best_d and _Hex.less(coord, best)):
			found = true
			best_d = dist
			best = coord
	return best


func enemy_threatens_city(pid: int, enemy) -> bool:
	for city in cities:
		if city.owner == pid and _Hex.distance(city.pos, enemy.pos) <= 1:
			return true
	return false


func score_of(pid: int) -> int:
	var total := int(players[pid]["trade_score"])
	for city in cities:
		if city.owner != pid:
			continue
		total += 120 if city.is_capital else 40
		if city.wall:
			total += 15
		total += int(city.pop) * 4
	for unit in units:
		if unit.owner == pid and unit.hp > 0:
			total += int(unit.hp)
	total += int(stats["kills"].get(pid, 0)) * 2
	total += (players[pid]["techs"] as Array).size() * 8
	return total


func gift_hold(pid: int, hold_id: int) -> bool:
	var hold = _hold_by_id(hold_id)
	if hold == null or not hold.is_hold or hold.owner >= 0:
		return false
	if influence_of(pid, hold_id) >= 100:
		return false
	if int(players[pid]["trade_stock"]) < GIFT_COST:
		return false
	players[pid]["trade_stock"] = int(players[pid]["trade_stock"]) - GIFT_COST
	var next := mini(100, influence_of(pid, hold_id) + GIFT_GAIN)
	influence[hold_id][pid] = next
	stats["gifts"] = int(stats["gifts"]) + 1
	log_event("%s sends a gift to %s." % [player_name(pid), hold.name])
	if next >= 100:
		log_event("%s is welcomed at %s." % [player_name(pid), hold.name])
	return true


func is_eliminated(pid: int) -> bool:
	if pid < 0 or pid >= PLAYER_COUNT:
		return true
	return cities_of(pid).size() == 0


## Rival's view of the human seat: trust, grudge, treaty state, memory, last spoken line.
func diplomacy_view(rival_id: int) -> Dictionary:
	var trust_v := 0.0
	var grudge_v := 0.0
	var state_name := "peace"
	var lines: Array = []
	var last := ""
	if diplomacy != null and rival_id > 0 and rival_id < PLAYER_COUNT:
		trust_v = diplomacy.trust_of(rival_id, 0)
		grudge_v = diplomacy.grudge_of(rival_id, 0)
		state_name = diplomacy.pair_state(0, rival_id)
		lines = diplomacy.memory_of(rival_id)
		if diplomacy.dialogue.size() > 0:
			last = str(diplomacy.dialogue[diplomacy.dialogue.size() - 1])
	return {
		"trust": trust_v,
		"grudge": grudge_v,
		"state": state_name,
		"memory": lines,
		"last_dialogue": last,
	}


func player_propose_pact(rid: int) -> Dictionary:
	return ai_propose_pact(0, rid)


func player_gift(rid: int, amount: int) -> Dictionary:
	return ai_gift(0, rid, amount)


func player_trade_deal(rid: int) -> Dictionary:
	return ai_trade_deal(0, rid)


func player_declare_war(rid: int) -> Dictionary:
	if not _talk_ok(0, rid):
		return {"ok": false, "state": "peace"}
	if diplomacy.pair_state(0, rid) == "war":
		return {"ok": true, "already": true, "state": "war"}
	var mark: int = diplomacy.dialogue.size()
	var res: Dictionary = diplomacy.declare_war(0, rid, turn, false)
	_drain_dialogue(mark)
	_note_war(0, rid)
	log_event("%s declares war on %s." % [player_name(0), player_name(rid)])
	return res


func ai_propose_pact(a: int, b: int) -> Dictionary:
	if not _talk_ok(a, b):
		return {"accepted": false, "reason": "invalid", "state": "peace"}
	if diplomacy.pair_state(a, b) != "peace":
		return {"accepted": false, "state": diplomacy.pair_state(a, b)}
	if not _mark_once("pact:%d>%d" % [a, b]):
		return {"accepted": false, "reason": "once", "state": diplomacy.pair_state(a, b)}
	var mark: int = diplomacy.dialogue.size()
	var res: Dictionary = diplomacy.propose_pact(a, b, turn)
	_drain_dialogue(mark)
	if bool(res.get("accepted", false)):
		log_event("%s and %s swear a pact." % [player_name(a), player_name(b)])
	else:
		log_event("%s refuses a pact with %s." % [player_name(b), player_name(a)])
	return res


func ai_gift(a: int, b: int, amount: int) -> Dictionary:
	if not _talk_ok(a, b) or amount <= 0:
		return {"ok": false}
	if int(players[a]["trade_stock"]) < amount:
		return {"ok": false, "reason": "funds"}
	players[a]["trade_stock"] = int(players[a]["trade_stock"]) - amount
	players[b]["trade_stock"] = int(players[b]["trade_stock"]) + amount
	var mark: int = diplomacy.dialogue.size()
	var res: Dictionary = diplomacy.gift(a, b, amount)
	_drain_dialogue(mark)
	log_event("%s sends a gift of %d to %s." % [player_name(a), amount, player_name(b)])
	return res


func ai_trade_deal(a: int, b: int) -> Dictionary:
	if not _talk_ok(a, b):
		return {"ok": false, "accepted": false}
	if not _mark_once("trade:%d:%d" % [mini(a, b), maxi(a, b)]):
		return {"ok": false, "reason": "once"}
	var mark: int = diplomacy.dialogue.size()
	var res: Dictionary = diplomacy.trade_deal(a, b)
	_drain_dialogue(mark)
	if bool(res.get("accepted", false)):
		log_event("%s and %s keep a fair trade." % [player_name(a), player_name(b)])
	else:
		log_event("%s refuses a trade with %s." % [player_name(b), player_name(a)])
	return res


## Rivals declare in the open. A live pact is kept; the human seat can still break one.
func ai_declare_war(a: int, b: int) -> Dictionary:
	if not _talk_ok(a, b):
		return {"ok": false, "state": "peace"}
	var state_name: String = diplomacy.pair_state(a, b)
	if state_name == "war":
		return {"ok": true, "already": true, "state": "war"}
	if state_name == "pact":
		return {"ok": false, "reason": "pact", "state": "pact"}
	var mark: int = diplomacy.dialogue.size()
	var res: Dictionary = diplomacy.declare_war(a, b, turn, false)
	_drain_dialogue(mark)
	if bool(res.get("ok", false)) and not bool(res.get("already", false)):
		_note_war(a, b)
		log_event("%s declares war on %s." % [player_name(a), player_name(b)])
	return res


func log_event(text: String) -> void:
	events.append("T%d %s" % [turn, text])


func refresh_vision() -> void:
	map.clear_visible()
	for city in cities:
		if city.owner < 0:
			continue
		var bonus := 1 if knows(city.owner, "surveying") else 0
		map.reveal(city.owner, city.pos, 2 + bonus)
	for unit in units:
		if unit.hp <= 0:
			continue
		var bonus := 1 if knows(unit.owner, "surveying") else 0
		map.reveal(unit.owner, unit.pos, _Unit.vision_of(unit.type_id) + bonus)


func player_report(pid: int) -> Dictionary:
	var friends := 0
	for hold in hold_cities():
		if influence_of(pid, hold.id) >= 100:
			friends += 1
	return {
		"id": pid,
		"name": player_name(pid),
		"techs": (players[pid]["techs"] as Array).duplicate(),
		"cities": cities_of(pid).size(),
		"trade_score": int(players[pid]["trade_score"]),
		"trade_stock": int(players[pid]["trade_stock"]),
		"army_size_over_time": (stats["army_history"][pid] as Array).duplicate(),
		"first_war_turn": int(stats["first_war_by_player"][pid]),
		"kills": int(stats["kills"][pid]),
		"losses": int(stats["losses"][pid]),
		"befriended_holds": friends,
		"grudge_against": (grudge[pid] as Dictionary).duplicate(),
	}


## Plays one AI (or auto-player) seat, then advances the turn clock.
func run_ai_turn(pid: int, personality: Dictionary = {}) -> void:
	if match_over:
		return
	if pid != active_player:
		push_error("run_ai_turn for %d while active is %d" % [pid, active_player])
		return
	if is_eliminated(pid):
		end_player_turn()
		return
	if _ai_script == null:
		_ai_script = load("res://scripts/core/ai.gd")
	var ai = _ai_script.new()
	var profile := personality
	if profile.is_empty():
		var style := auto_style if pid == 0 else ""
		profile = ai.personality_for(pid, style)
	ai.take_turn(self, pid, profile)
	end_player_turn()


func end_player_turn() -> void:
	if match_over:
		return
	var pid := active_player
	if not is_eliminated(pid):
		_hold_influence(pid)
		_run_economy(pid)
		refresh_vision()
	stats["player_turns"] = int(stats["player_turns"]) + 1
	if check_victory():
		return
	var next := -1
	var cursor := pid
	for _hop in PLAYER_COUNT:
		cursor = (cursor + 1) % PLAYER_COUNT
		if not is_eliminated(cursor):
			next = cursor
			break
	if next < 0:
		if cities_of(0).size() == 0:
			_finish("defeat", _best_survivor())
		else:
			_finish_by_score()
		return
	if next <= pid:
		_sync_diplomacy_turn()
		turn += 1
		if turn > TURN_LIMIT:
			_finish_by_score()
			return
		if check_victory():
			return
	active_player = next
	_begin_player_turn(active_player)


func check_victory() -> bool:
	if match_over:
		return true
	_note_eliminations()
	if cities_of(0).size() == 0:
		_finish("defeat", _best_survivor())
		return true
	var owners := {}
	var capitals := 0
	for city in cities:
		if city.is_capital and city.owner >= 0:
			owners[city.owner] = true
			capitals += 1
	if capitals > 0 and owners.size() == 1:
		var winner := int(owners.keys()[0])
		_finish("conquest", winner)
		return true
	var best := -1
	var best_score := TRADE_TARGET - 1
	for pid in PLAYER_COUNT:
		if cities_of(pid).size() == 0:
			continue
		var trade_score := int(players[pid]["trade_score"])
		if trade_score >= TRADE_TARGET and trade_score > best_score:
			best = pid
			best_score = trade_score
	if best >= 0:
		_finish("trade", best)
		return true
	return false


func move_along(unit, chain: Array) -> bool:
	if match_over or unit.hp <= 0:
		return false
	var origin: Vector2i = unit.pos
	var moved := false
	for step in chain:
		if match_over:
			break
		var dest: Vector2i = step
		if _Hex.distance(unit.pos, dest) != 1:
			break
		if unit_at(dest) != null:
			break
		if _hostile_city(unit.owner, dest):
			break
		var cost := _Unit.enter_cost(unit, map, unit.pos, dest)
		if cost < 0 or cost > unit.moves_left:
			break
		unit.pos = dest
		unit.moves_left -= cost
		unit.embarked = _Unit.embarked_on(unit.type_id, map, dest)
		moved = true
	if moved:
		refresh_vision()
		log_event("%s %s moved %s -> %s" % [
			player_name(unit.owner), _label(unit), _coord(origin), _coord(unit.pos),
		])
	return moved


func try_attack(attacker, defender) -> bool:
	if match_over or attacker.hp <= 0 or defender.hp <= 0:
		return false
	if attacker.moves_left <= 0:
		return false
	if attacker.owner == defender.owner:
		return false
	if _Hex.distance(attacker.pos, defender.pos) != 1:
		return false
	var wall := _wall_bonus(defender.pos)
	var rolled := _Unit.roll_damage(attacker, defender, map, rng, wall)
	var to_def := int(rolled["to_defender"])
	var to_atk := int(rolled["to_attacker"])
	defender.hp -= to_def
	attacker.hp -= to_atk
	attacker.moves_left = 0
	stats["combats"] = int(stats["combats"]) + 1
	if int(stats["first_combat_turn"]) < 0:
		stats["first_combat_turn"] = turn
	_note_war(attacker.owner, defender.owner)
	if diplomacy != null:
		var spoken: int = diplomacy.dialogue.size()
		diplomacy.note_attack(attacker.owner, defender.owner, turn)
		_drain_dialogue(spoken)
	var def_pos: Vector2i = defender.pos
	var def_owner: int = defender.owner
	log_event("%s %s strikes %s %s (%d dmg, %d back)" % [
		player_name(attacker.owner), _label(attacker),
		player_name(def_owner), _label(defender), to_def, to_atk,
	])
	var attacker_alive: bool = attacker.hp > 0
	var defender_alive: bool = defender.hp > 0
	if not defender_alive:
		_kill(defender, attacker.owner)
	if not attacker_alive:
		_kill(attacker, def_owner)
	elif not defender_alive and unit_at(def_pos) == null and not _hostile_city(attacker.owner, def_pos):
		if _Unit.can_stand(attacker.type_id, map, def_pos):
			attacker.pos = def_pos
			attacker.embarked = _Unit.embarked_on(attacker.type_id, map, def_pos)
	refresh_vision()
	check_victory()
	return true


## Land units only. The city must already be empty of enemy soldiers.
func try_attack_city(unit, city) -> bool:
	if match_over or unit == null or city == null:
		return false
	if unit.hp <= 0 or unit.moves_left <= 0 or city.hp <= 0:
		return false
	if unit.type_id != "levy" and unit.type_id != "marine":
		return false
	if city.owner == unit.owner:
		return false
	if _Hex.distance(unit.pos, city.pos) != 1:
		return false
	var occupant = unit_at(city.pos)
	if occupant != null and occupant.hp > 0:
		return false
	var rolled := _Unit.strike_city(unit, map, city.pos, int(city.defense), rng)
	var to_city := int(rolled["to_city"])
	var to_atk := int(rolled["to_attacker"])
	city.hp -= to_city
	unit.hp -= to_atk
	unit.moves_left = 0
	stats["combats"] = int(stats["combats"]) + 1
	if int(stats["first_combat_turn"]) < 0:
		stats["first_combat_turn"] = turn
	if city.owner >= 0:
		_note_war(unit.owner, city.owner)
		if diplomacy != null:
			var spoken: int = diplomacy.dialogue.size()
			diplomacy.note_attack(unit.owner, city.owner, turn)
			_drain_dialogue(spoken)
	elif city.is_hold:
		_punish_hold(unit.owner, city)
	log_event("%s %s besieges %s (%d dmg, %d back, %d hp)" % [
		player_name(unit.owner), _label(unit), city.name, to_city, to_atk, maxi(city.hp, 0),
	])
	if unit.hp <= 0:
		var killer: int = city.owner if city.owner >= 0 else -1
		_kill(unit, killer)
		refresh_vision()
		return true
	if city.hp <= 0:
		_take_city(unit, city)
		if unit_at(city.pos) == null and _Unit.can_stand(unit.type_id, map, city.pos):
			unit.pos = city.pos
			unit.embarked = _Unit.embarked_on(unit.type_id, map, city.pos)
		refresh_vision()
		check_victory()
		return true
	refresh_vision()
	return true


## Read-only combat card. Same formulas as try_attack / try_attack_city.
## Does not change HP, moves, diplomacy, or the match rng.
## The strike is forecast from the adjacent hex the attacker can reach and still swing from.
func preview_attack(attacker_id: int, target_coord: Vector2i) -> Dictionary:
	var attacker = _unit_by_id(attacker_id)
	if attacker == null:
		return {"ok": false}
	var stand := _attack_stand(attacker, target_coord)
	if not bool(stand.get("ok", false)):
		return {"ok": false}
	var ghost = _Unit.new()
	ghost.type_id = attacker.type_id
	ghost.owner = attacker.owner
	ghost.hp = attacker.hp
	ghost.max_hp = attacker.max_hp
	ghost.bonus_strength = attacker.bonus_strength
	ghost.hulls = attacker.hulls
	ghost.pos = stand["pos"]
	var foe = unit_at(target_coord)
	if foe != null and int(foe.hp) > 0 and int(foe.owner) != int(attacker.owner):
		var fight: Dictionary = _Unit.forecast_melee(ghost, foe, map, _wall_bonus(foe.pos))
		fight["ok"] = true
		fight["kind"] = "unit"
		fight["title"] = "%s (%s) vs %s (%s)" % [
			_Unit.display_name(attacker.type_id), _who_short(int(attacker.owner)),
			_Unit.display_name(foe.type_id), _who_short(int(foe.owner)),
		]
		fight["stand"] = ghost.pos
		return fight
	var city = city_at(target_coord)
	if city == null or int(city.hp) <= 0 or int(city.owner) == int(attacker.owner):
		return {"ok": false}
	if attacker.type_id != "levy" and attacker.type_id != "marine":
		return {"ok": false}
	var occupant = unit_at(city.pos)
	if occupant != null and int(occupant.hp) > 0:
		return {"ok": false}
	var siege: Dictionary = _Unit.forecast_city(ghost, map, city.pos, int(city.defense), bool(city.wall))
	siege["ok"] = true
	siege["kind"] = "city"
	siege["title"] = "%s (%s) vs %s (%s)" % [
		_Unit.display_name(attacker.type_id), _who_short(int(attacker.owner)),
		str(city.name), _who_short(int(city.owner)),
	]
	siege["stand"] = ghost.pos
	return siege


func _unit_by_id(uid: int):
	for unit in units:
		if int(unit.id) == uid and int(unit.hp) > 0:
			return unit
	return null


func _who_short(pid: int) -> String:
	if pid == 0:
		return "you"
	if pid == 1:
		return "Marshal Kask"
	if pid == 2:
		return "Warden Marrow"
	return "neutral"


## Cheapest adjacent hex the unit can reach and still spend a move to strike.
func _attack_stand(attacker, target: Vector2i) -> Dictionary:
	if attacker == null or int(attacker.moves_left) <= 0:
		return {"ok": false}
	var blocked: Dictionary = blocked_tiles(attacker)
	var cost := {attacker.pos: 0}
	var queue: Array[Vector2i] = [attacker.pos]
	var head := 0
	var budget: int = int(attacker.moves_left)
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		var base: int = int(cost[current])
		for neighbor in _Hex.neighbors(current):
			if blocked.has(neighbor):
				continue
			var step: int = _Unit.enter_cost(attacker, map, current, neighbor)
			if step < 0:
				continue
			var next_cost := base + step
			if next_cost > budget:
				continue
			if cost.has(neighbor) and next_cost >= int(cost[neighbor]):
				continue
			cost[neighbor] = next_cost
			queue.append(neighbor)
	var best: Vector2i = attacker.pos
	var best_cost := 999999
	var found := false
	for neighbor in _Hex.neighbors(target):
		if not cost.has(neighbor):
			continue
		var paid: int = int(cost[neighbor])
		if paid >= budget:
			continue
		if not found or paid < best_cost or (paid == best_cost and _Hex.less(neighbor, best)):
			found = true
			best = neighbor
			best_cost = paid
	if not found:
		return {"ok": false}
	return {"ok": true, "pos": best}


func _boot_diplomacy() -> void:
	habits = _Habits.new(habits_path)
	opening_bias = habits.opening_bias()
	diplomacy = _Diplomacy.new()
	diplomacy.human_policy = "accept" if auto_style == "trade" or auto_style == "balanced" else "refuse"
	diplomacy.apply_opening(opening_bias)


func _sync_diplomacy_turn() -> void:
	if diplomacy == null:
		return
	_note_border_contacts()
	_note_kept_pacts()
	var spoken: int = diplomacy.dialogue.size()
	diplomacy.tick(turn)
	_drain_dialogue(spoken)


func _note_kept_pacts() -> void:
	if diplomacy == null:
		return
	var spoken: int = diplomacy.dialogue.size()
	for a in PLAYER_COUNT:
		for b in range(a + 1, PLAYER_COUNT):
			diplomacy.note_pact_kept(a, b, turn)
	_drain_dialogue(spoken)


func _note_border_contacts() -> void:
	if diplomacy == null:
		return
	var live: Array = []
	for unit in units:
		if unit.hp > 0:
			live.append(unit)
	for i in live.size():
		for j in range(i + 1, live.size()):
			var left = live[i]
			var right = live[j]
			if left.owner == right.owner:
				continue
			if _Hex.distance(left.pos, right.pos) == 1:
				diplomacy.note_border(left.owner, right.owner, turn)
				var key := "%d-%d" % [mini(left.owner, right.owner), maxi(left.owner, right.owner)]
				if not _border_fed.has(key):
					_border_fed[key] = true
					_toast("Units of %s and %s stand on a shared border." % [
						player_name(left.owner), player_name(right.owner),
					])


func _write_habits() -> void:
	if habits == null:
		habits = _Habits.new(habits_path)
	habits.update(_habits_report())
	var lines: Array = habits.learned_lines()
	result["learned_lines"] = lines
	result["learned"] = lines
	result["opening_bias"] = opening_bias.duplicate()
	result["opening_bias_next"] = habits.opening_bias()
	if diplomacy != null:
		result["diplomacy"] = diplomacy.to_dict()


func _habits_report() -> Dictionary:
	var war := int(stats["first_war_by_player"][0])
	if war < 0:
		war = int(stats["first_war_turn"])
	var hist: Array = stats["army_history"][0]
	var mid := 0.0
	if hist.size() > 0:
		var start := int(float(hist.size()) / 3.0)
		var stop := int(float(hist.size()) * 2.0 / 3.0)
		if stop <= start:
			stop = hist.size()
		var total := 0.0
		var count := 0
		for i in range(start, stop):
			total += float(hist[i])
			count += 1
		if count > 0:
			mid = total / float(count)
	var trade := float(players[0]["trade_score"])
	var kills := float(stats["kills"][0])
	var lean := trade / maxf(1.0, trade + kills * 50.0)
	var breaker := 0.0
	if diplomacy != null and int(diplomacy.broken_by[0]) > 0:
		breaker = 1.0
	return {
		"early_rush": _early_rush_sample(war),
		"first_war_turn": war if war >= 0 else 40,
		"victory": str(result.get("victory", "score")),
		"mid_army": mid,
		"trade_lean": lean,
		"scout_aggression": 0.5,
		"treaty_breaker": breaker,
	}


func _early_rush_sample(war: int) -> float:
	if war < 0:
		return 0.35
	return clampf((32.0 - float(war)) / 32.0, 0.0, 1.0)


func _init_players() -> void:
	var names := ["You", "Marshal Oren Kask", "Warden Ilse Marrow"]
	var kinds := ["human", "ai", "ai"]
	players = []
	grudge = []
	for pid in PLAYER_COUNT:
		players.append({
			"id": pid,
			"name": names[pid],
			"kind": kinds[pid],
			"techs": [],
			"tech_set": {},
			"research": 0.0,
			"researching": "",
			"trade_stock": 0,
			"trade_score": 0,
		})
		var row := {}
		for other in PLAYER_COUNT:
			row[other] = 0
		grudge.append(row)


func _place_starts() -> void:
	var ranked: Array[Vector2i] = []
	for center in map.island_centers:
		ranked.append(center)
	ranked.sort_custom(func(a, b):
		var size_a := _component_size(a)
		var size_b := _component_size(b)
		if size_a == size_b:
			return _Hex.less(a, b)
		return size_a > size_b
	)
	for pid in PLAYER_COUNT:
		var site: Vector2i = ranked[pid]
		var city = _Cities.new()
		city.id = pid
		city.owner = pid
		city.pos = site
		city.is_capital = true
		city.is_hold = false
		city.name = CAPITAL_NAMES[pid]
		city.wall = false
		city.pop = 1
		city.order = "grow"
		city.hp = CAPITAL_HP
		city.max_hp = CAPITAL_HP
		city.defense = CAPITAL_DEF
		cities.append(city)
		map.tiles[site]["owner"] = pid
		map.tiles[site]["city_id"] = city.id
		_spawn("levy", pid, site)
		log_event("%s holds %s at %s." % [player_name(pid), city.name, _coord(site)])


func _place_holds() -> void:
	var index := 0
	for site in map.hold_sites:
		var city = _Cities.new()
		city.id = next_city_id
		next_city_id += 1
		city.owner = -1
		city.pos = site
		city.is_capital = false
		city.is_hold = true
		city.name = HOLD_NAMES[mini(index, HOLD_NAMES.size() - 1)]
		city.wall = false
		city.pop = 1
		city.order = ""
		city.hp = HOLD_HP
		city.max_hp = HOLD_HP
		city.defense = HOLD_DEF
		cities.append(city)
		map.tiles[site]["owner"] = -1
		map.tiles[site]["city_id"] = city.id
		influence[city.id] = {0: 0, 1: 0, 2: 0}
		hold_struck[city.id] = {0: false, 1: false, 2: false}
		log_event("%s keeps its own shore at %s." % [city.name, _coord(site)])
		index += 1


func _component_size(origin: Vector2i) -> int:
	for component in map.solid_components():
		if component.has(origin):
			return component.size()
	return 0


func _spawn(type_id: String, pid: int, pos: Vector2i):
	var unit = _Unit.new()
	unit.id = next_unit_id
	next_unit_id += 1
	unit.type_id = type_id
	unit.owner = pid
	unit.pos = pos
	unit.max_hp = _Unit.max_hp_of(type_id)
	unit.hp = unit.max_hp
	unit.moves_left = 0
	unit.embarked = _Unit.embarked_on(type_id, map, pos)
	_apply_unit_mods(unit)
	units.append(unit)
	return unit


func _begin_player_turn(pid: int) -> void:
	_refresh_modifiers()
	for unit in units:
		if unit.owner == pid and unit.hp > 0:
			unit.moves_left = _Unit.travel_budget(unit)
	if pid == 0:
		_record_army()
	log_event("%s begins." % player_name(pid))


func _record_army() -> void:
	for pid in PLAYER_COUNT:
		(stats["army_history"][pid] as Array).append(units_of(pid).size())


func _refresh_modifiers() -> void:
	for unit in units:
		if unit.hp > 0:
			_apply_unit_mods(unit)


func _apply_unit_mods(unit) -> void:
	unit.hulls = knows(unit.owner, "hulls")
	if unit.type_id == "levy" and knows(unit.owner, "mustering"):
		unit.bonus_strength = 1
	else:
		unit.bonus_strength = 0


func _hold_influence(pid: int) -> void:
	for hold in hold_cities():
		if was_hold_struck(pid, hold.id):
			continue
		var bonus := 0
		for n in _Hex.neighbors(hold.pos):
			var unit = unit_at(n)
			if unit != null and unit.owner == pid:
				bonus += NEIGHBOR_GAIN
		if bonus <= 0:
			continue
		var before := influence_of(pid, hold.id)
		var next := mini(100, before + bonus)
		influence[hold.id][pid] = next
		if before < 100 and next >= 100:
			log_event("%s is welcomed at %s." % [player_name(pid), hold.name])


func _run_economy(pid: int) -> void:
	var farming := knows(pid, "farming")
	var mustering := knows(pid, "mustering")
	var markets := knows(pid, "markets")
	var raw_trade := 0
	for city in cities_of(pid):
		var got: Dictionary = _Cities.collect(city, map, farming)
		var food := int(got["food"])
		var prod := int(got["prod"])
		var trade := int(got["trade"])
		# A city with no order grows. Production is not left in a queue that never finishes.
		var order := str(city.order)
		if order == "":
			order = "grow"
			city.order = "grow"
		if order == "grow":
			food += prod
		elif order == "fair":
			# A small city only banks half its production as trade, so the
			# opening fair cannot race the score alone.
			if int(city.pop) < 3:
				raw_trade += int(prod / 2)
			else:
				raw_trade += prod
		else:
			city.prod_store += prod
		_Cities.apply_food(city, food)
		raw_trade += trade
		if order != "grow" and order != "fair":
			_try_complete_order(pid, city, mustering)
	var friends := 0
	var hold_trade := 0
	for hold in hold_cities():
		if influence_of(pid, hold.id) < 100:
			continue
		friends += 1
		var hy: Dictionary = _Cities.collect(hold, map, false)
		hold_trade += int(hy["trade"])
	raw_trade += friends * 3
	var income := raw_trade
	if markets and income > 0:
		income += int(income / 4)
	players[pid]["trade_stock"] = int(players[pid]["trade_stock"]) + income
	players[pid]["trade_score"] = int(players[pid]["trade_score"]) + income + hold_trade * 2
	var gained := float(income) * 0.5 + float(pop_of(pid))
	players[pid]["research"] = float(players[pid]["research"]) + gained
	_try_complete_research(pid)


func _try_complete_order(pid: int, city, mustering: bool) -> void:
	var order := str(city.order)
	if not _Cities.is_project(order):
		return
	if order == "levy" or order == "skiff" or order == "marine":
		if not _Tech.unit_allowed(order, players[pid]["tech_set"]):
			return
	elif order == "wall":
		if not knows(pid, "masonry") or city.wall:
			return
	elif order == "found":
		if int(city.pop) < 2:
			return
	var cost := _Cities.order_cost(order, mustering)
	if cost <= 0 or int(city.prod_store) < cost:
		return
	if order == "levy" or order == "skiff" or order == "marine":
		var spawned = _spawn_near(order, pid, city.pos)
		if spawned == null:
			return
		city.prod_store -= cost
		city.order = "grow"
		log_event("%s trains a %s at %s." % [player_name(pid), _Unit.display_name(order), city.name])
		return
	if order == "wall":
		city.prod_store -= cost
		city.wall = true
		city.defense += WALL_DEF
		city.max_hp += WALL_HP
		city.hp += WALL_HP
		city.order = "grow"
		log_event("%s raises a wall at %s." % [player_name(pid), city.name])
		return
	if order == "found":
		var site: Vector2i = _Cities.founding_site(city.pos, map, cities, _occupied_tiles())
		if site.x > 9000:
			return
		city.prod_store -= cost
		city.pop -= 1
		city.order = "grow"
		_found_city(pid, site, city.name)


func _try_complete_research(pid: int) -> void:
	var target := str(players[pid]["researching"])
	if target == "" or knows(pid, target):
		return
	var cost := _Tech.cost_for_known((players[pid]["techs"] as Array).size())
	if float(players[pid]["research"]) < float(cost):
		return
	players[pid]["research"] = float(players[pid]["research"]) - float(cost)
	(players[pid]["techs"] as Array).append(target)
	players[pid]["tech_set"][target] = true
	players[pid]["researching"] = ""
	_refresh_modifiers()
	log_event("%s discovers %s." % [player_name(pid), _Tech.display_name(target)])


func _spawn_near(type_id: String, pid: int, origin: Vector2i):
	var taken := _unit_tiles()
	var solid_only := type_id != "skiff"
	var pos: Vector2i = _find_spawn(type_id, origin, taken, solid_only)
	if pos.x > 9000:
		return null
	return _spawn(type_id, pid, pos)


func _found_city(pid: int, site: Vector2i, from_name: String) -> void:
	var city = _Cities.new()
	city.id = next_city_id
	next_city_id += 1
	city.owner = pid
	city.pos = site
	city.is_capital = false
	city.is_hold = false
	city.name = TOWN_NAMES[(city.id) % TOWN_NAMES.size()]
	city.wall = false
	city.pop = 1
	city.order = "grow"
	city.hp = TOWN_HP
	city.max_hp = TOWN_HP
	city.defense = TOWN_DEF
	cities.append(city)
	map.tiles[site]["owner"] = pid
	map.tiles[site]["city_id"] = city.id
	log_event("%s founds %s from %s." % [player_name(pid), city.name, from_name])


func _find_spawn(type_id: String, origin: Vector2i, taken: Dictionary, solid_only: bool) -> Vector2i:
	var water_best := Vector2i(99999, 99999)
	var any_best := Vector2i(99999, 99999)
	for radius in range(0, 5):
		var ring: Array[Vector2i] = _Hex.ring(origin, radius)
		_Hex.sort_coords(ring)
		for coord in ring:
			if taken.has(coord) or not _Unit.can_stand(type_id, map, coord):
				continue
			if city_at(coord) != null:
				continue
			var terrain: String = map.terrain_at(coord)
			if solid_only and not _Map.is_solid(terrain):
				continue
			if any_best.x > 9000:
				any_best = coord
			if type_id == "skiff" and _Map.is_water(terrain) and water_best.x > 9000:
				water_best = coord
		if solid_only and any_best.x < 9000:
			return any_best
		if type_id == "skiff" and water_best.x < 9000:
			return water_best
	return any_best


func _occupied_tiles() -> Dictionary:
	var taken := _unit_tiles()
	for city in cities:
		taken[city.pos] = true
	return taken


func _unit_tiles() -> Dictionary:
	var taken := {}
	for unit in units:
		if unit.hp > 0:
			taken[unit.pos] = true
	return taken


func _hold_by_id(hold_id: int):
	for city in cities:
		if city.id == hold_id:
			return city
	return null


func _hostile_city(owner: int, pos: Vector2i) -> bool:
	var city = city_at(pos)
	if city == null:
		return false
	if city.owner == owner:
		return false
	return city.hp > 0


func _punish_hold(pid: int, city) -> void:
	if not hold_struck.has(city.id):
		return
	hold_struck[city.id][pid] = true
	var left := maxi(0, influence_of(pid, city.id) - STRIKE_LOSS)
	influence[city.id][pid] = left


func _take_city(unit, city) -> void:
	var previous := int(city.owner)
	var was_hold := bool(city.is_hold) or previous < 0
	city.owner = unit.owner
	city.is_hold = false
	city.order = "grow"
	city.prod_store = 0
	city.hp = maxi(8, int(city.max_hp / 2))
	map.tiles[city.pos]["owner"] = unit.owner
	map.tiles[city.pos]["city_id"] = city.id
	stats["captures"] = int(stats["captures"]) + 1
	if previous >= 0:
		log_event("%s takes %s from %s." % [player_name(unit.owner), city.name, player_name(previous)])
	else:
		log_event("%s takes %s." % [player_name(unit.owner), city.name])
	if was_hold:
		stats["hold_captures"] = int(stats["hold_captures"]) + 1
		for other in PLAYER_COUNT:
			if other == unit.owner:
				continue
			grudge[other][unit.owner] = int(grudge[other][unit.owner]) + HOLD_GRUDGE
			log_event("%s nurses a grudge against %s for seizing %s." % [
				player_name(other), player_name(unit.owner), city.name,
			])
		if diplomacy != null:
			var spoken: int = diplomacy.dialogue.size()
			diplomacy.note_harbor_captured(unit.owner, turn, str(city.name))
			if diplomacy.dialogue.size() == spoken:
				_toast("%s seized %s." % [player_name(unit.owner), str(city.name)])
			else:
				_drain_dialogue(spoken)


func _wall_bonus(pos: Vector2i) -> int:
	var city = city_at(pos)
	if city != null and city.wall:
		return WALL_DEF
	return 0


func _note_war(a: int, b: int) -> void:
	if a < 0 or b < 0 or a == b:
		return
	if int(stats["first_war_turn"]) < 0:
		stats["first_war_turn"] = turn
	for pid in [a, b]:
		if int(stats["first_war_by_player"][pid]) < 0:
			stats["first_war_by_player"][pid] = turn


func _kill(unit, killer: int) -> void:
	if unit.hp > 0:
		unit.hp = 0
	if killer >= 0 and killer < PLAYER_COUNT:
		stats["kills"][killer] = int(stats["kills"][killer]) + 1
	stats["losses"][unit.owner] = int(stats["losses"][unit.owner]) + 1
	log_event("%s %s is destroyed." % [player_name(unit.owner), _label(unit)])
	units.erase(unit)


func _finish_by_score() -> void:
	turn = TURN_LIMIT
	var best_pid := -1
	var best_score := -1
	for pid in PLAYER_COUNT:
		if is_eliminated(pid):
			continue
		var score := score_of(pid)
		if score > best_score:
			best_score = score
			best_pid = pid
	if best_pid < 0:
		_finish("defeat", _best_survivor())
		return
	_finish("score", best_pid)


## Used by screenshot mode if a match is still open after the turn limit.
func force_finish() -> void:
	if match_over:
		return
	if not check_victory():
		_finish_by_score()


func _best_survivor() -> int:
	var best_pid := -1
	var best_score := -1
	for pid in PLAYER_COUNT:
		if is_eliminated(pid):
			continue
		var score := score_of(pid)
		if best_pid < 0 or score > best_score:
			best_score = score
			best_pid = pid
	if best_pid < 0:
		return 1 if PLAYER_COUNT > 1 else 0
	return best_pid


func _note_eliminations() -> void:
	var removed := false
	for pid in PLAYER_COUNT:
		if cities_of(pid).size() > 0:
			continue
		if bool(eliminated_note[pid]):
			continue
		eliminated_note[pid] = true
		log_event("%s has no cities left and is eliminated." % player_name(pid))
		_toast("%s is eliminated." % player_name(pid))
		if pid != 0 and _dismiss_rival_units(pid):
			removed = true
	if removed:
		refresh_vision()


## A rival with no cities left does not keep an army on the water.
func _dismiss_rival_units(pid: int) -> bool:
	var gone: Array = []
	for unit in units:
		if int(unit.owner) == pid and int(unit.hp) > 0:
			gone.append(unit)
	if gone.is_empty():
		return false
	for unit in gone:
		unit.hp = 0
		units.erase(unit)
	var noun := "unit" if gone.size() == 1 else "units"
	_toast("%s's %d %s leave the map." % [player_name(pid), gone.size(), noun])
	return true


func _talk_ok(a: int, b: int) -> bool:
	if diplomacy == null or match_over:
		return false
	if a == b or a < 0 or b < 0 or a >= PLAYER_COUNT or b >= PLAYER_COUNT:
		return false
	if is_eliminated(a) or is_eliminated(b):
		return false
	return true


func _mark_once(key: String) -> bool:
	if _diplo_once.has(key):
		return false
	_diplo_once[key] = true
	return true


func _toast(line: String) -> void:
	if line == "":
		return
	event_feed.append(line)
	log_event(line)


func _drain_dialogue(mark: int) -> void:
	if diplomacy == null:
		return
	for i in range(mark, diplomacy.dialogue.size()):
		_toast(str(diplomacy.dialogue[i]))


func _finish(victory: String, winner: int) -> void:
	if match_over:
		return
	# A seat with no cities is out. The human seat ends the match as a defeat.
	# A cityless rival cannot take a score, trade, or conquest win.
	if cities_of(0).size() == 0:
		victory = "defeat"
	if victory != "defeat" and is_eliminated(winner):
		winner = _best_survivor()
	if victory == "defeat" and (winner == 0 or is_eliminated(winner)):
		winner = _best_survivor()
	if winner == 0 and cities_of(0).size() == 0:
		winner = _best_survivor()
	if is_eliminated(winner):
		winner = 1 if PLAYER_COUNT > 1 else 0
	match_over = true
	var scores: Array[int] = []
	var trade_scores: Array[int] = []
	var city_counts: Array[int] = []
	var roster: Array = []
	for pid in PLAYER_COUNT:
		scores.append(score_of(pid))
		trade_scores.append(int(players[pid]["trade_score"]))
		city_counts.append(cities_of(pid).size())
		roster.append(player_report(pid))
	var grudge_copy: Array = []
	for row in grudge:
		grudge_copy.append((row as Dictionary).duplicate())
	result = {
		"seed": seed_value,
		"winner": winner,
		"winner_name": player_name(winner),
		"victory": victory,
		"turns": mini(turn, TURN_LIMIT),
		"scores": scores,
		"trade_scores": trade_scores,
		"city_counts": city_counts,
		"trade_target": TRADE_TARGET,
		"players": roster,
		"combats": int(stats["combats"]),
		"captures": int(stats["captures"]),
		"hold_captures": int(stats["hold_captures"]),
		"kills": (stats["kills"] as Dictionary).duplicate(),
		"first_war_turn": int(stats["first_war_turn"]),
		"grudge": grudge_copy,
		"islands": map.island_centers.size(),
		"holds": map.hold_sites.size(),
	}
	stats["victory"] = victory
	stats["winner"] = winner
	stats["turns"] = result["turns"]
	stats["scores"] = scores
	stats["players"] = roster
	_write_habits()
	log_event("Match ends: %s victory for %s." % [victory, player_name(winner)])


func _label(unit) -> String:
	return "%s#%d" % [_Unit.display_name(unit.type_id), unit.id]


func _coord(coord: Vector2i) -> String:
	return "(%d,%d)" % [coord.x, coord.y]
