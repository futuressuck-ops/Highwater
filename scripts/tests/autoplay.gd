extends SceneTree

const _Hex = preload("res://scripts/core/hex.gd")
const _State = preload("res://scripts/core/game_state.gd")
const _AI = preload("res://scripts/core/ai.gd")
const _Tech = preload("res://scripts/core/tech.gd")
const _Habits = preload("res://scripts/core/habits.gd")

## Headless match runner. No autoloads.
##   godot --headless --path . --script res://scripts/tests/autoplay.gd

const SEEDS: Array[int] = [1001, 2002, 3003, 4004]
const RUSH_SEEDS: Array[int] = [5005, 6006]
const FRESH_PATH := "user://hw_auto_fresh.json"
const RUSH_PATH := "user://hw_auto_rush.json"
const BASE_PATH := "user://hw_auto_baseline.json"
const ELIM_PATH := "user://hw_auto_elim.json"
const WATCHDOG_MS := 240000

var _brain
var _done := false
var _watchdog: Thread


func _init() -> void:
	_arm_watchdog()
	var code := 1
	if not _core_ready():
		print("AUTOPLAY FAIL core scripts failed to compile")
	else:
		code = _run_matches()
	_finish(code)


func _arm_watchdog() -> void:
	_watchdog = Thread.new()
	_watchdog.start(_watch)


func _watch() -> void:
	var elapsed := 0
	while elapsed < WATCHDOG_MS and not _done:
		OS.delay_msec(250)
		elapsed += 250
	if _done:
		return
	print("AUTOPLAY FAIL timeout")
	quit(1)
	OS.delay_msec(1000)
	if not _done:
		OS.kill(OS.get_process_id())


func _core_ready() -> bool:
	var state_script: Script = load("res://scripts/core/game_state.gd")
	var hex_script: Script = load("res://scripts/core/hex.gd")
	var city_script: Script = load("res://scripts/core/cities.gd")
	var tech_script: Script = load("res://scripts/core/tech.gd")
	if state_script == null or hex_script == null or city_script == null or tech_script == null:
		return false
	return state_script.can_instantiate() and hex_script.can_instantiate() and city_script.can_instantiate() and tech_script.can_instantiate()


func _finish(code: int) -> void:
	_done = true
	if _watchdog != null and _watchdog.is_started():
		_watchdog.wait_to_finish()
	quit(code)


func _personality(pid: int, style: String = "") -> Dictionary:
	if _brain == null:
		_brain = _AI.new()
	if pid == 0:
		return _brain.personality_for(0, style)
	return _brain.personality_for(pid)


func _run_matches() -> int:
	var failed := false
	var hex_err := _check_hex()
	if hex_err != "":
		print("AUTOPLAY FAIL hex %s" % hex_err)
		return 1
	var first_result: Dictionary = {}
	var first_events := PackedStringArray()
	var decisive := 0
	var kinds := {}
	for index in SEEDS.size():
		var seed := SEEDS[index]
		var outcome: Dictionary = _play(seed, "", FRESH_PATH, true)
		var state = outcome.get("state", null)
		if state != null and (state.result as Dictionary).size() > 0:
			_print_summary(state)
		if str(outcome.get("error", "missing")) != "":
			print("AUTOPLAY FAIL seed=%d %s" % [seed, str(outcome.get("error", "missing"))])
			failed = true
			continue
		if index == 0:
			first_result = (state.result as Dictionary).duplicate(true)
			first_events = PackedStringArray(state.events)
		var kind := str(state.result["victory"])
		kinds[kind] = true
		if kind == "conquest" or kind == "trade":
			decisive += 1
	if failed:
		return 1
	if kinds.size() < 2:
		print("AUTOPLAY FAIL expected a mix of victory types, saw %s" % str(kinds.keys()))
		return 1
	if decisive < 1:
		print("AUTOPLAY FAIL no match ended by conquest or trade")
		return 1
	var again: Dictionary = _play(SEEDS[0], "", FRESH_PATH, true)
	if str(again.get("error", "missing")) != "":
		print("AUTOPLAY FAIL determinism rerun %s" % str(again.get("error", "missing")))
		return 1
	var state_again = again["state"]
	if not _same_result(first_result, state_again.result):
		print("AUTOPLAY FAIL seed %d diverged on rerun" % SEEDS[0])
		return 1
	if PackedStringArray(state_again.events) != first_events:
		print("AUTOPLAY FAIL seed %d event log diverged" % SEEDS[0])
		return 1
	var elim_err := _check_elimination_rule()
	if elim_err != "":
		print("AUTOPLAY FAIL %s" % elim_err)
		return 1
	var habit_err := _check_habit_learning()
	if habit_err != "":
		print("AUTOPLAY FAIL %s" % habit_err)
		return 1
	print("AUTOPLAY OK")
	return 0


func _play(seed: int, style: String = "", habit_path: String = "", wipe_habits: bool = false) -> Dictionary:
	if wipe_habits and habit_path != "":
		_wipe(habit_path)
	var state = _State.new()
	if style != "":
		state.auto_style = style
	else:
		state.auto_style = "classic"
	if habit_path != "":
		state.start_match(seed, habit_path)
	else:
		state.start_match(seed)
	var setup_err := _check_setup(state)
	if setup_err != "":
		return {"error": setup_err, "state": state}
	var guard := 0
	while not state.match_over and guard < 400:
		guard += 1
		var pid: int = state.active_player
		var use_style := style if pid == 0 else ""
		state.run_ai_turn(pid, _personality(pid, use_style))
	if not state.match_over:
		return {"error": "exceeded turn guard", "state": state}
	var end_err := _check_result(state)
	if end_err != "":
		return {"error": end_err, "state": state}
	return {"error": "", "state": state}


func _print_summary(state) -> void:
	var row: Dictionary = state.result
	var city_counts: Array = []
	var tech_lists: Array = []
	var trade_scores: Array = []
	for entry in row["players"]:
		city_counts.append(int(entry["cities"]))
		tech_lists.append(entry["techs"])
		trade_scores.append(int(entry["trade_score"]))
	print("Match seed=%d winner=%s (p%d) victory=%s turn=%d cities=%s techs=%s trade=%s" % [
		int(row["seed"]),
		str(row["winner_name"]),
		int(row["winner"]),
		str(row["victory"]),
		int(row["turns"]),
		str(city_counts),
		str(tech_lists),
		str(trade_scores),
	])


func _check_hex() -> String:
	if _Hex.neighbors(Vector2i.ZERO).size() != 6:
		return "neighbor count"
	if _Hex.distance(Vector2i.ZERO, Vector2i(1, -1)) != 1:
		return "neighbor distance"
	if _Hex.distance(Vector2i.ZERO, Vector2i(3, -1)) != 3:
		return "axial distance"
	if _Hex.disk(Vector2i.ZERO, 10).size() != 331:
		return "disk size"
	if _Hex.ring(Vector2i.ZERO, 6).size() != 36:
		return "ring size"
	for sample in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-2, 3), Vector2i(4, -3)]:
		var back := _Hex.pixel_to_axial(_Hex.axial_to_pixel(sample, 16.0), 16.0)
		if back != sample:
			return "pixel roundtrip %s -> %s" % [sample, back]
	return ""


func _check_setup(state) -> String:
	if state.map.island_centers.size() < 3:
		return "fewer than 3 islands"
	if state.map.hold_sites.size() != 2:
		return "expected 2 harbor holds, saw %d" % state.map.hold_sites.size()
	var capitals := 0
	var holds := 0
	var owners := {}
	var sites := {}
	for city in state.cities:
		if sites.has(city.pos):
			return "cities share a tile"
		sites[city.pos] = true
		if state.map.terrain_at(city.pos) != "land":
			return "city %s is not on land" % city.name
		if city.is_capital:
			capitals += 1
			if city.is_hold:
				return "capital is marked as a hold"
			owners[city.owner] = true
		elif city.is_hold:
			holds += 1
			if city.owner != -1:
				return "hold does not start neutral"
		else:
			return "unexpected starting city"
	if capitals != 3:
		return "expected 3 capitals"
	if holds != 2:
		return "expected 2 hold cities"
	if owners.size() != 3:
		return "capitals are not split across players"
	for a in state.cities:
		for b in state.cities:
			if a.id < b.id and _Hex.distance(a.pos, b.pos) < 2:
				return "cities are adjacent at start"
	if state.units.size() != 3:
		return "expected one starting levy each, saw %d" % state.units.size()
	for pid in 3:
		if state.count_units(pid, "levy") != 1:
			return "player %d is missing a starting levy" % pid
	for unit in state.units:
		if unit.type_id != "levy":
			return "starting unit is not a levy"
	if _stacked(state):
		return "units stacked at start"
	return ""


func _check_result(state) -> String:
	var row: Dictionary = state.result
	var winner := int(row.get("winner", -1))
	if winner < 0 or winner > 2:
		return "bad winner"
	var victory := str(row.get("victory", ""))
	if victory != "conquest" and victory != "trade" and victory != "score" and victory != "defeat":
		return "bad victory type"
	if victory == "defeat":
		if winner == 0:
			return "human won a defeat"
		if state.cities_of(0).size() != 0:
			return "defeat while the human still holds a city"
	elif state.cities_of(winner).size() == 0:
		return "cityless player won"
	var turns := int(row.get("turns", 0))
	if turns < 40 or turns > 80:
		return "turn %d outside 40-80" % turns
	if _stacked(state):
		return "units stacked at end"
	for unit in state.units:
		if unit.hp <= 0:
			return "dead unit still listed"
		if state.map.terrain_at(unit.pos) == "":
			return "unit off the map"
		if unit.moves_left < 0:
			return "negative movement"
	if victory == "conquest":
		var owners := {}
		for city in state.cities:
			if city.is_capital:
				owners[city.owner] = true
		if owners.size() != 1 or not owners.has(winner):
			return "conquest owner mismatch"
	var reports: Array = row["players"]
	if reports.size() != 3:
		return "missing player stats"
	var learned := 0
	for entry in reports:
		var techs: Array = entry["techs"]
		learned += techs.size()
		for tech_id in techs:
			if not _Tech.is_tech(str(tech_id)):
				return "unknown tech %s" % str(tech_id)
		if int(entry["trade_score"]) < 0:
			return "negative trade score"
		if typeof(entry["army_size_over_time"]) != TYPE_ARRAY:
			return "army history missing"
		if not entry.has("first_war_turn") or not entry.has("kills"):
			return "habit stats missing"
	if turns >= 25 and learned < 1:
		return "nobody researched"
	if victory == "trade":
		var score := int(reports[winner]["trade_score"])
		if score < int(row["trade_target"]):
			return "trade score below target"
	return ""


func _stacked(state) -> bool:
	var seen := {}
	for unit in state.units:
		if seen.has(unit.pos):
			return true
		seen[unit.pos] = true
	return false


func _same_result(a: Dictionary, b: Dictionary) -> bool:
	return int(a["winner"]) == int(b["winner"]) \
		and str(a["victory"]) == str(b["victory"]) \
		and int(a["turns"]) == int(b["turns"]) \
		and str(a["scores"]) == str(b["scores"]) \
		and str(a["trade_scores"]) == str(b["trade_scores"]) \
		and int(a["combats"]) == int(b["combats"]) \
		and int(a["captures"]) == int(b["captures"])


func _check_elimination_rule() -> String:
	_wipe(ELIM_PATH)
	var state = _State.new()
	state.start_match(1001, ELIM_PATH)
	for city in state.cities:
		if city.owner == 0:
			city.owner = 1
	if not state.check_victory():
		return "zero-city human did not end the match"
	if str(state.result.get("victory", "")) != "defeat":
		return "expected defeat, got %s" % str(state.result.get("victory", ""))
	if int(state.result["winner"]) == 0:
		return "eliminated human won"
	if state.cities_of(0).size() != 0:
		return "human still has cities"
	var other = _State.new()
	other.start_match(1001, ELIM_PATH)
	for city in other.cities:
		if city.owner == 2:
			city.owner = 1
	other.turn = 80
	other.active_player = 2
	other.end_player_turn()
	if not other.match_over:
		return "score finish did not end"
	if str(other.result.get("victory", "")) != "score":
		return "expected score, got %s" % str(other.result.get("victory", ""))
	var champ := int(other.result["winner"])
	if other.cities_of(champ).size() == 0:
		return "cityless player won on score"
	if champ == 2:
		return "eliminated rival won on score"
	print("Elimination: a human with no cities is defeated; a cityless rival cannot win on score.")
	return ""


func _check_habit_learning() -> String:
	_wipe(RUSH_PATH)
	_wipe(BASE_PATH)
	var fresh_book = _Habits.new(BASE_PATH)
	var fresh_open: Dictionary = fresh_book.opening_bias()
	print("Habits fresh: %s" % str(fresh_book.to_dict()))
	print("Opening fresh: %s" % str(fresh_open))
	var last_state = null
	for seed in RUSH_SEEDS:
		var outcome: Dictionary = _play(seed, "rush", RUSH_PATH, false)
		var state = outcome.get("state", null)
		if state != null and (state.result as Dictionary).size() > 0:
			_print_summary(state)
			_print_diplomacy(state)
		if str(outcome.get("error", "missing")) != "":
			return "rush seed=%d %s" % [seed, str(outcome.get("error", "missing"))]
		last_state = state
	var learned_book = _Habits.new(RUSH_PATH)
	var learned_open: Dictionary = learned_book.opening_bias()
	print("Habits learned: %s" % str(learned_book.to_dict()))
	print("Opening learned: %s" % str(learned_open))
	if learned_book.matches_played < 2:
		return "habits matches_played %d" % learned_book.matches_played
	if absf(learned_book.early_rush - fresh_book.early_rush) < 0.0001 and str(learned_open) == str(fresh_open):
		return "habits did not change"
	if not _knobs_differ(fresh_open, learned_open):
		return "opening knobs matched the fresh baseline %s" % str(learned_open)
	var nxt = _State.new()
	nxt.auto_style = "rush"
	nxt.start_match(7007, RUSH_PATH)
	var base = _State.new()
	base.start_match(7007, BASE_PATH)
	print("Next match opening: %s" % str(nxt.opening_bias))
	print("Baseline match opening: %s" % str(base.opening_bias))
	if not _knobs_differ(base.opening_bias, nxt.opening_bias):
		return "next match opening matched the fresh baseline"
	if last_state == null:
		return "rush match missing"
	var lines: Array = last_state.result.get("learned_lines", [])
	if lines.size() < 2:
		return "learned_lines missing %s" % str(lines)
	var mem_n := 0
	for rid in [1, 2]:
		mem_n += (last_state.diplomacy_view(rid)["memory"] as Array).size()
	if mem_n < 1:
		return "diplomacy memory empty"
	return ""


func _knobs_differ(fresh_open: Dictionary, learned_open: Dictionary) -> bool:
	if int(learned_open["builder_wall_turn"]) != int(fresh_open["builder_wall_turn"]):
		return true
	if int(learned_open["warlord_muster_turn"]) != int(fresh_open["warlord_muster_turn"]):
		return true
	if bool(learned_open["contest_holds"]) != bool(fresh_open["contest_holds"]):
		return true
	if bool(learned_open["markets_early"]) != bool(fresh_open["markets_early"]):
		return true
	if int(learned_open["base_trust_penalty"]) != int(fresh_open["base_trust_penalty"]):
		return true
	return false


func _print_diplomacy(state) -> void:
	for rid in [1, 2]:
		var view: Dictionary = state.diplomacy_view(rid)
		var lines: Array = view["memory"]
		var excerpt: Array = []
		var count := mini(4, lines.size())
		for i in count:
			excerpt.append(lines[i])
		print("Diplomacy p%d state=%s trust=%s grudge=%s last=%s" % [
			rid,
			str(view["state"]),
			str(view["trust"]),
			str(view["grudge"]),
			str(view["last_dialogue"]),
		])
		print("  memory: %s" % str(excerpt))
	print("Learned lines: %s" % str(state.result.get("learned_lines", [])))
	var feed: Array = state.event_feed
	var shown := mini(6, feed.size())
	var head: Array = []
	for i in shown:
		head.append(feed[i])
	print("Event feed (%d): %s" % [feed.size(), str(head)])


func _wipe(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
