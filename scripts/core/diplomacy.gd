class_name Diplomacy
extends RefCounted

## Trust and grudge between the human seat and both rivals, and between the rivals.
## Pair state is peace, war, or a timed non-aggression pact.
## Callers preload this file. It does not preload the match.

const PLAYERS := 3
const TRUST_START := 50.0
const TRUST_TARGET := 25.0
const GRUDGE_DECAY := 0.5
const BETRAYAL := 40.0
const FLOOR_TURNS := 15
const PACT_LENGTH := 12
const REFUSE_AT := 60.0
const WARN_FRACTION := 0.15

const NAMES: PackedStringArray = ["You", "Marshal Kask", "Warden Marrow"]
const PERSONALITIES: PackedStringArray = ["human", "warlord", "builder"]

var trust: Array = []
var grudge: Array = []
var floor_value: Array = []
var floor_until: Array = []
var threat: Array = []
var relations: Dictionary = {}
var memory: Dictionary = {}
var dialogue: Array[String] = []
var warned: Dictionary = {}
var border_seen: Dictionary = {}
var border_logged: Dictionary = {}
var broken_by: Array = [0, 0, 0]
var now_turn: int = 1
## "accept" lets the human seat take deals. "refuse" is the rush auto player.
var human_policy: String = "accept"


func _init() -> void:
	trust = _matrix(TRUST_START)
	grudge = _matrix(0.0)
	floor_value = _matrix(0.0)
	floor_until = _matrix(0.0)
	threat = _matrix(0.0)
	memory = {0: [], 1: [], 2: []}


func propose_pact(a: int, b: int, turn: int) -> Dictionary:
	now_turn = turn
	if not _valid_pair(a, b):
		return {"accepted": false, "reason": "invalid", "state": "peace"}
	var rel := _relation(a, b)
	if str(rel.get("state", "peace")) == "pact" and turn < int(rel.get("expires", 0)):
		return {
			"accepted": true,
			"already": true,
			"state": "pact",
			"expires": int(rel.get("expires", 0)),
		}
	if not _will_accept(b, a, "pact"):
		var refused := _refuse_line(b, "pact")
		_say(refused)
		_remember(b, turn, refused)
		return {"accepted": false, "reason": "refused", "state": str(rel.get("state", "peace")), "line": refused}
	rel["state"] = "pact"
	rel["expires"] = turn + PACT_LENGTH
	var line := _accept_line(b, "pact")
	_say(line)
	_remember(a, turn, line)
	_remember(b, turn, "A pact with %s holds until turn %d." % [NAMES[a], int(rel["expires"])])
	return {"accepted": true, "state": "pact", "expires": int(rel["expires"]), "line": line}


func declare_war(a: int, b: int, turn: int, surprise: bool = false) -> Dictionary:
	now_turn = turn
	if not _valid_pair(a, b):
		return {"ok": false, "betrayal": false, "state": "peace"}
	var rel := _relation(a, b)
	var state_name := str(rel.get("state", "peace"))
	if state_name == "war":
		return {"ok": true, "already": true, "betrayal": false, "state": "war", "surprise": surprise}
	var pact_live := state_name == "pact" and turn < int(rel.get("expires", 0))
	rel["state"] = "war"
	rel["expires"] = 0
	threat[b][a] = 1.0
	var betrayal := false
	if pact_live:
		betrayal = true
		broken_by[a] = int(broken_by[a]) + 1
		_add_grudge(b, a, BETRAYAL)
		_set_floor(b, a, turn)
		_add_trust(b, a, -20.0)
		_remember(b, turn, "%s broke our pact. %s will not forget." % [NAMES[a], NAMES[b]])
		if PERSONALITIES[a] != "human":
			_remember(a, turn, "We broke the pact with %s." % NAMES[b])
		_say(_break_line(b))
	elif surprise:
		_add_grudge(b, a, 15.0)
		_add_trust(b, a, -10.0)
		_remember(b, turn, "%s attacked without warning." % NAMES[a])
		_say(_surprise_line(b))
	else:
		_add_grudge(b, a, 6.0)
		_add_trust(b, a, -6.0)
		_remember(b, turn, "%s declared war." % NAMES[a])
		_say(_open_war_line(b))
	if surprise and betrayal:
		_add_grudge(b, a, 12.0)
		_set_floor(b, a, turn)
		_remember(b, turn, "The attack was a surprise on top of a broken pact.")
	return {
		"ok": true,
		"betrayal": betrayal,
		"surprise": surprise,
		"state": "war",
		"grudge": grudge_of(b, a),
		"line": dialogue[dialogue.size() - 1] if dialogue.size() > 0 else "",
	}


func gift(a: int, b: int, amount: int) -> Dictionary:
	if not _valid_pair(a, b) or amount <= 0:
		return {"ok": false, "trust": 0.0, "gain": 0.0}
	var gain := clampf(float(amount) * 0.5, 4.0, 16.0)
	_add_trust(b, a, gain)
	if grudge_of(b, a) > 0.0:
		_add_grudge(b, a, -minf(6.0, float(amount) * 0.25))
	var line := _gift_line(b)
	_say(line)
	_remember(b, now_turn, "%s sent a gift worth %d." % [NAMES[a], amount])
	return {"ok": true, "trust": trust_of(b, a), "gain": gain, "line": line}


func trade_deal(a: int, b: int) -> Dictionary:
	if not _valid_pair(a, b):
		return {"ok": false, "accepted": false}
	var blocked := grudge_of(a, b) > REFUSE_AT or grudge_of(b, a) > REFUSE_AT
	if blocked or not _will_accept(a, b, "trade") or not _will_accept(b, a, "trade"):
		var refused := _refuse_line(b, "trade")
		_say(refused)
		_remember(b, now_turn, refused)
		return {"ok": false, "accepted": false, "line": refused}
	_add_trust(a, b, 5.0)
	_add_trust(b, a, 5.0)
	var line := "The scales balance. We can call that fair."
	_say(line)
	_remember(a, now_turn, "A fair trade was kept with %s." % NAMES[b])
	_remember(b, now_turn, "A fair trade was kept with %s." % NAMES[a])
	return {"ok": true, "accepted": true, "line": line}


func note_border(a: int, b: int, turn: int) -> void:
	if not _valid_pair(a, b):
		return
	now_turn = turn
	var key := _pair_key(a, b)
	if int(border_seen.get(key, -1)) == turn:
		return
	border_seen[key] = turn
	_add_grudge(a, b, 3.0)
	_add_grudge(b, a, 3.0)
	threat[a][b] = 1.0
	threat[b][a] = 1.0
	if not border_logged.has(key):
		border_logged[key] = true
		_remember(a, turn, "Units of %s stand on our border." % NAMES[b])
		_remember(b, turn, "Units of %s stand on our border." % NAMES[a])


func note_attack(attacker: int, defender: int, turn: int, surprise: bool = false) -> Dictionary:
	now_turn = turn
	if not _valid_pair(attacker, defender):
		return {"ok": false}
	threat[defender][attacker] = 1.0
	var rel := _relation(attacker, defender)
	var state_name := str(rel.get("state", "peace"))
	var pact_live := state_name == "pact" and turn < int(rel.get("expires", 0))
	if pact_live or state_name != "war":
		return declare_war(attacker, defender, turn, true)
	var hit := 8.0
	if surprise:
		hit += 12.0
	_add_grudge(defender, attacker, hit)
	_add_trust(defender, attacker, -4.0)
	return {"ok": true, "state": "war", "grudge": grudge_of(defender, attacker)}


## A live pact that survives the turn. Memory is written every fourth turn so the log stays short.
func note_pact_kept(a: int, b: int, turn: int) -> void:
	if not _valid_pair(a, b):
		return
	if pair_state(a, b) != "pact":
		return
	now_turn = turn
	if turn % 4 != 0:
		return
	_remember(a, turn, "The pact with %s held." % NAMES[b])
	_remember(b, turn, "The pact with %s held." % NAMES[a])
	_say("The pact between %s and %s held." % [NAMES[a], NAMES[b]])


func note_harbor_captured(captor: int, turn: int, hold_name: String) -> void:
	if captor < 0 or captor >= PLAYERS:
		return
	now_turn = turn
	for other in PLAYERS:
		if other == captor:
			continue
		_add_grudge(other, captor, 16.0)
		var sentence := "%s seized %s. The coast will not call that fair." % [NAMES[captor], hold_name]
		_remember(other, turn, sentence)
		if PERSONALITIES[other] != "human":
			_say("%s: %s" % [NAMES[other], sentence])


func tick(turn: int) -> void:
	now_turn = turn
	for a in PLAYERS:
		for b in PLAYERS:
			if a == b:
				continue
			var next_trust := float(trust[a][b])
			if next_trust > TRUST_TARGET:
				next_trust -= 1.0
			elif next_trust < TRUST_TARGET:
				next_trust += 1.0
			trust[a][b] = clampf(next_trust, 0.0, 100.0)
			var next_grudge := float(grudge[a][b]) - GRUDGE_DECAY
			if turn <= int(floor_until[a][b]):
				next_grudge = maxf(next_grudge, float(floor_value[a][b]))
			grudge[a][b] = clampf(next_grudge, 0.0, 100.0)
	var keys: Array = relations.keys()
	for key in keys:
		var rel: Dictionary = relations[key]
		if str(rel.get("state", "")) != "pact":
			continue
		var parts: PackedStringArray = str(key).split("-")
		if parts.size() != 2:
			continue
		var pa := int(parts[0])
		var pb := int(parts[1])
		if turn >= int(rel.get("expires", 0)):
			rel["state"] = "peace"
			rel["expires"] = 0
			_remember(pa, turn, "The pact with %s lapsed." % NAMES[pb])
			_remember(pb, turn, "The pact with %s lapsed." % NAMES[pa])
		else:
			_add_trust(pa, pb, 2.0)
			_add_trust(pb, pa, 2.0)
	_consider_wars(turn)


func apply_opening(bias: Dictionary) -> void:
	var pen := float(bias.get("base_trust_penalty", 0.0))
	if pen <= 0.0:
		return
	for a in PLAYERS:
		if PERSONALITIES[a] == "human":
			continue
		for b in PLAYERS:
			if a == b:
				continue
			_add_trust(a, b, -pen)


func trust_of(holder: int, target: int) -> float:
	if holder < 0 or target < 0 or holder >= PLAYERS or target >= PLAYERS:
		return 0.0
	return float(trust[holder][target])


func grudge_of(holder: int, target: int) -> float:
	if holder < 0 or target < 0 or holder >= PLAYERS or target >= PLAYERS:
		return 0.0
	return float(grudge[holder][target])


func memory_of(pid: int) -> Array:
	if not memory.has(pid):
		return []
	return (memory[pid] as Array).duplicate()


func pair_state(a: int, b: int) -> String:
	return str(_peek_relation(a, b).get("state", "peace"))


func to_dict() -> Dictionary:
	var trust_out: Array = []
	var grudge_out: Array = []
	for a in PLAYERS:
		var trust_row: Array = []
		var grudge_row: Array = []
		for b in PLAYERS:
			trust_row.append(snapped(float(trust[a][b]), 0.1))
			grudge_row.append(snapped(float(grudge[a][b]), 0.1))
		trust_out.append(trust_row)
		grudge_out.append(grudge_row)
	var pairs: Array = []
	pairs.append(_pair_row(0, 1))
	pairs.append(_pair_row(0, 2))
	pairs.append(_pair_row(1, 2))
	var mem_out := {}
	for pid in PLAYERS:
		mem_out[str(pid)] = (memory[pid] as Array).duplicate()
	return {
		"trust": trust_out,
		"grudge": grudge_out,
		"pairs": pairs,
		"memory": mem_out,
		"dialogue": dialogue.duplicate(),
		"names": ["You", "Marshal Kask", "Warden Marrow"],
		"personalities": ["human", "warlord", "builder"],
		"broken_by": broken_by.duplicate(),
	}


func _consider_wars(turn: int) -> void:
	for holder in PLAYERS:
		if PERSONALITIES[holder] == "human":
			continue
		for offender in PLAYERS:
			if offender == holder:
				continue
			if grudge_of(holder, offender) <= REFUSE_AT:
				continue
			_warn_friends(holder, offender, turn)
			if pair_state(holder, offender) == "war":
				continue
			var strike := false
			if PERSONALITIES[holder] == "warlord":
				strike = true
			elif PERSONALITIES[holder] == "builder" and float(threat[holder][offender]) > 0.0:
				strike = true
			if strike:
				declare_war(holder, offender, turn, false)


func _warn_friends(holder: int, offender: int, turn: int) -> void:
	if PERSONALITIES[holder] == "human":
		return
	var mark := "%d>%d" % [holder, offender]
	if bool(warned.get(mark, false)):
		return
	warned[mark] = true
	var bump := maxf(2.0, grudge_of(holder, offender) * WARN_FRACTION)
	for other in PLAYERS:
		if other == holder or other == offender:
			continue
		if PERSONALITIES[other] == "human":
			continue
		_add_grudge(other, offender, bump)
		var sentence := "%s warns %s. Grudge toward %s rises." % [NAMES[holder], NAMES[other], NAMES[offender]]
		_remember(holder, turn, sentence)
		_remember(other, turn, sentence)
		_say(sentence)


func _will_accept(listener: int, speaker: int, kind: String) -> bool:
	var felt := grudge_of(listener, speaker)
	if felt > REFUSE_AT:
		return false
	var faith := trust_of(listener, speaker)
	var pers := PERSONALITIES[listener]
	if pers == "human":
		return human_policy != "refuse"
	if pers == "warlord":
		if kind == "pact":
			return faith >= 42.0 and felt < 28.0
		return faith >= 36.0
	if pers == "builder":
		if kind == "pact":
			return faith >= 30.0 and felt <= 48.0
		return faith >= 24.0
	return true


func _accept_line(listener: int, kind: String) -> String:
	if kind != "pact":
		return "The scales balance. We can call that fair."
	if PERSONALITIES[listener] == "warlord":
		return "Twelve quiet tides. Then my levies move."
	if PERSONALITIES[listener] == "builder":
		return "Keep your boats off my sand and the pact holds."
	return "Agreed. The channel stays open."


func _refuse_line(listener: int, kind: String) -> String:
	if grudge_of(listener, 0) > REFUSE_AT or grudge_of(listener, 1) > REFUSE_AT or grudge_of(listener, 2) > REFUSE_AT:
		return "Deals are shut. Come back when the blood is quieter."
	if kind == "trade":
		return "The market gate stays barred."
	if PERSONALITIES[listener] == "warlord":
		return "I do not swear peace while my drums are warm."
	return "No oath. Not while I still count the slight."


func _gift_line(listener: int) -> String:
	if PERSONALITIES[listener] == "warlord":
		return "Grain is not glory, but the camp will eat."
	if PERSONALITIES[listener] == "builder":
		return "The casks are in the storehouse. I remember who sent them."
	return "The gift is logged and the frost thins."


func _break_line(listener: int) -> String:
	if PERSONALITIES[listener] == "builder":
		return "The oath is broken. These walls will remember."
	if PERSONALITIES[listener] == "warlord":
		return "The pact is ash. Drums."
	return "You will answer for that broken pact."


func _surprise_line(listener: int) -> String:
	if PERSONALITIES[listener] == "warlord":
		return "Blades on a quiet tide. I will answer in kind."
	return "You came while the shore was open. That surprise will stick."


func _open_war_line(listener: int) -> String:
	if PERSONALITIES[listener] == "builder":
		return "War, then. The beacons are lit."
	return "War, then. No one will say they were not told."


func _add_trust(holder: int, target: int, amount: float) -> void:
	trust[holder][target] = clampf(float(trust[holder][target]) + amount, 0.0, 100.0)


func _add_grudge(holder: int, target: int, amount: float) -> void:
	var next := clampf(float(grudge[holder][target]) + amount, 0.0, 100.0)
	if amount < 0.0 and now_turn <= int(floor_until[holder][target]):
		next = maxf(next, float(floor_value[holder][target]))
	grudge[holder][target] = next


func _set_floor(holder: int, target: int, turn: int) -> void:
	floor_value[holder][target] = float(grudge[holder][target])
	floor_until[holder][target] = turn + FLOOR_TURNS


func _remember(pid: int, turn: int, sentence: String) -> void:
	if pid < 0 or pid >= PLAYERS:
		return
	var bucket: Array = memory[pid]
	bucket.append("Turn %d: %s" % [turn, sentence])
	if bucket.size() > 48:
		bucket.pop_front()


func _say(line: String) -> void:
	dialogue.append(line)
	if dialogue.size() > 32:
		dialogue.pop_front()


func _relation(a: int, b: int) -> Dictionary:
	var key := _pair_key(a, b)
	if not relations.has(key):
		relations[key] = {"state": "peace", "expires": 0}
	return relations[key]


func _peek_relation(a: int, b: int) -> Dictionary:
	var key := _pair_key(a, b)
	if relations.has(key):
		return relations[key]
	return {"state": "peace", "expires": 0}


func _pair_row(a: int, b: int) -> Dictionary:
	var rel := _peek_relation(a, b)
	return {
		"a": a,
		"b": b,
		"state": str(rel.get("state", "peace")),
		"expires": int(rel.get("expires", 0)),
		"trust_ab": snapped(trust_of(a, b), 0.1),
		"trust_ba": snapped(trust_of(b, a), 0.1),
		"grudge_ab": snapped(grudge_of(a, b), 0.1),
		"grudge_ba": snapped(grudge_of(b, a), 0.1),
	}


func _pair_key(a: int, b: int) -> String:
	return "%d-%d" % [mini(a, b), maxi(a, b)]


func _valid_pair(a: int, b: int) -> bool:
	return a != b and a >= 0 and b >= 0 and a < PLAYERS and b < PLAYERS


func _matrix(fill: float) -> Array:
	var out: Array = []
	for i in PLAYERS:
		var row: Array = []
		for j in PLAYERS:
			row.append(0.0 if i == j else fill)
		out.append(row)
	return out
