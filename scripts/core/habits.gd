class_name Habits
extends RefCounted

## Cross-match memory. Scores are 0..1 except matches_played.
## first_war_turn_avg is the war turn divided by 80.
## mid_army_avg is army size divided by 8.
## Callers preload this file.

const DEFAULT_PATH := "user://habits.json"
const ALPHA := 0.35
const DECAY := 0.10
const NEUTRAL := 0.5

var path: String = DEFAULT_PATH
var early_rush: float = NEUTRAL
var first_war_turn_avg: float = NEUTRAL
var victory_conquest: float = NEUTRAL
var victory_trade: float = NEUTRAL
var mid_army_avg: float = NEUTRAL
var trade_lean: float = NEUTRAL
var scout_aggression: float = NEUTRAL
var treaty_breaker: float = NEUTRAL
var matches_played: int = 0


func _init(file_path: String = "") -> void:
	path = file_path if file_path != "" else DEFAULT_PATH
	_load()


func update(report: Dictionary) -> Dictionary:
	var early_s := _pick_unit(report, "early_rush", early_rush)
	var war_s := _pick_war(report, first_war_turn_avg)
	var mid_s := _pick_army(report, mid_army_avg)
	var lean_s := _pick_unit(report, "trade_lean", trade_lean)
	var scout_s := _pick_unit(report, "scout_aggression", scout_aggression)
	var break_s := _pick_unit(report, "treaty_breaker", treaty_breaker)
	var conquest_s := victory_conquest
	var trade_s := victory_trade
	if report.has("victory_path") and report["victory_path"] is Dictionary:
		var path_row: Dictionary = report["victory_path"]
		conquest_s = clampf(float(path_row.get("conquest", conquest_s)), 0.0, 1.0)
		trade_s = clampf(float(path_row.get("trade", trade_s)), 0.0, 1.0)
	elif report.has("victory"):
		var kind := str(report["victory"])
		if kind == "conquest":
			conquest_s = 1.0
			trade_s = 0.0
		elif kind == "trade":
			conquest_s = 0.0
			trade_s = 1.0
		elif kind == "score":
			conquest_s = NEUTRAL
			trade_s = NEUTRAL
	early_rush = _ema(early_rush, early_s)
	first_war_turn_avg = _ema(first_war_turn_avg, war_s)
	mid_army_avg = _ema(mid_army_avg, mid_s)
	trade_lean = _ema(trade_lean, lean_s)
	scout_aggression = _ema(scout_aggression, scout_s)
	treaty_breaker = _ema(treaty_breaker, break_s)
	victory_conquest = _ema(victory_conquest, conquest_s)
	victory_trade = _ema(victory_trade, trade_s)
	matches_played += 1
	_save()
	return to_dict()


func opening_bias() -> Dictionary:
	var rush := clampf(early_rush, 0.0, 1.0)
	var lean := clampf(trade_lean, 0.0, 1.0)
	var breaker := clampf(treaty_breaker, 0.0, 1.0)
	var trade_w := clampf(victory_trade, 0.0, 1.0)
	var wall := clampi(int(round(20.0 - rush * 16.0)), 6, 20)
	var muster := clampi(int(round(12.0 - rush * 10.0)), 2, 12)
	var excess := maxf(0.0, breaker - NEUTRAL)
	return {
		"builder_wall_turn": wall,
		"warlord_muster_turn": muster,
		"contest_holds": lean >= 0.62 or trade_w >= 0.62,
		"markets_early": lean >= 0.58 or trade_w >= 0.60,
		"base_trust_penalty": int(round(excess * 40.0)),
	}


func learned_lines() -> Array:
	var bias := opening_bias()
	var wall := int(bias["builder_wall_turn"])
	var muster := int(bias["warlord_muster_turn"])
	var lines: Array = []
	if early_rush >= 0.62:
		lines.append("Warden Marrow noticed you rush early - she will raise walls by turn %d next time." % wall)
		lines.append("Marshal Kask will muster by turn %d. He expects the first boats early." % muster)
	elif early_rush <= 0.38:
		lines.append("Warden Marrow saw a slow open. Walls can wait until turn %d." % wall)
		lines.append("Marshal Kask will not muster until turn %d." % muster)
	else:
		lines.append("Warden Marrow has not pinned your opening. Walls stay planned for turn %d." % wall)
		lines.append("Marshal Kask musters on turn %d until you show a rush." % muster)
	if trade_lean >= 0.60 or bool(bias["contest_holds"]):
		lines.append("Your trade lean is remembered. Both rivals will contest the Harbor Holds sooner.")
	if treaty_breaker >= 0.62:
		lines.append("They count you a treaty breaker. Opening trust drops by %d." % int(bias["base_trust_penalty"]))
	if scout_aggression >= 0.62:
		lines.append("Scout skiffs on their shores will be answered faster next match.")
	if matches_played > 0 and victory_conquest > victory_trade + 0.08:
		lines.append("Recent wars ended in conquest. Marshal Kask leans harder into the march.")
	elif matches_played > 0 and victory_trade > victory_conquest + 0.08:
		lines.append("Trade victories stuck. Markets will be chased earlier.")
	while lines.size() < 2:
		lines.append("The rivals are still learning the shape of your wars.")
	if lines.size() > 5:
		lines = lines.slice(0, 5)
	return lines


func to_dict() -> Dictionary:
	return {
		"early_rush": early_rush,
		"first_war_turn_avg": first_war_turn_avg,
		"victory_path": {"conquest": victory_conquest, "trade": victory_trade},
		"mid_army_avg": mid_army_avg,
		"trade_lean": trade_lean,
		"scout_aggression": scout_aggression,
		"treaty_breaker": treaty_breaker,
		"matches_played": matches_played,
		"path": path,
	}


func _pick_unit(report: Dictionary, key: String, current: float) -> float:
	if not report.has(key):
		return current
	return clampf(float(report[key]), 0.0, 1.0)


func _pick_war(report: Dictionary, current: float) -> float:
	if report.has("first_war_turn"):
		var war_turn := float(report["first_war_turn"])
		if war_turn < 0.0:
			return current
		return clampf(war_turn / 80.0, 0.0, 1.0)
	if report.has("first_war_turn_avg"):
		var avg := float(report["first_war_turn_avg"])
		if avg > 1.0:
			return clampf(avg / 80.0, 0.0, 1.0)
		return clampf(avg, 0.0, 1.0)
	return current


func _pick_army(report: Dictionary, current: float) -> float:
	if report.has("mid_army"):
		return clampf(float(report["mid_army"]) / 8.0, 0.0, 1.0)
	if report.has("mid_army_avg"):
		var avg := float(report["mid_army_avg"])
		if avg > 1.0:
			return clampf(avg / 8.0, 0.0, 1.0)
		return clampf(avg, 0.0, 1.0)
	return current


func _ema(current: float, sample: float) -> float:
	var mixed := current * (1.0 - ALPHA) + sample * ALPHA
	var decayed := mixed + DECAY * (NEUTRAL - mixed)
	return snapped(clampf(decayed, 0.0, 1.0), 0.0001)


func _payload() -> Dictionary:
	return {
		"early_rush": early_rush,
		"first_war_turn_avg": first_war_turn_avg,
		"victory_path": {"conquest": victory_conquest, "trade": victory_trade},
		"mid_army_avg": mid_army_avg,
		"trade_lean": trade_lean,
		"scout_aggression": scout_aggression,
		"treaty_breaker": treaty_breaker,
		"matches_played": matches_played,
	}


func _apply(saved: Dictionary) -> void:
	early_rush = _kept(saved, "early_rush", early_rush)
	first_war_turn_avg = _kept(saved, "first_war_turn_avg", first_war_turn_avg)
	mid_army_avg = _kept(saved, "mid_army_avg", mid_army_avg)
	trade_lean = _kept(saved, "trade_lean", trade_lean)
	scout_aggression = _kept(saved, "scout_aggression", scout_aggression)
	treaty_breaker = _kept(saved, "treaty_breaker", treaty_breaker)
	matches_played = maxi(0, int(saved.get("matches_played", matches_played)))
	if saved.has("victory_path") and saved["victory_path"] is Dictionary:
		var path_row: Dictionary = saved["victory_path"]
		victory_conquest = clampf(float(path_row.get("conquest", victory_conquest)), 0.0, 1.0)
		victory_trade = clampf(float(path_row.get("trade", victory_trade)), 0.0, 1.0)


func _kept(saved: Dictionary, key: String, fallback: float) -> float:
	if not saved.has(key):
		return fallback
	return clampf(float(saved[key]), 0.0, 1.0)


func _load() -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_apply(parsed)


func _save() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("habits: cannot write %s" % path)
		return
	file.store_string(JSON.stringify(_payload(), "\t"))
	file.close()
