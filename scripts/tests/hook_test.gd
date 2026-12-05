extends SceneTree

const _Diplomacy = preload("res://scripts/core/diplomacy.gd")
const _Habits = preload("res://scripts/core/habits.gd")

## Headless checks for diplomacy and habits.
##   godot --headless --path . --script res://scripts/tests/hook_test.gd

const WATCHDOG_MS := 60000
const HABIT_PATH := "user://hw_hook_habits.json"

var _done := false
var _watchdog: Thread


func _init() -> void:
	_arm_watchdog()
	var code := 1
	var err := _run()
	if err == "":
		print("HOOK OK")
		code = 0
	else:
		print("HOOK FAIL %s" % err)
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
	print("HOOK FAIL timeout")
	quit(1)
	OS.delay_msec(1000)
	if not _done:
		OS.kill(OS.get_process_id())


func _finish(code: int) -> void:
	_done = true
	if _watchdog != null and _watchdog.is_started():
		_watchdog.wait_to_finish()
	quit(code)


func _run() -> String:
	var dip_err := _test_diplomacy()
	if dip_err != "":
		return dip_err
	return _test_habits()


func _test_diplomacy() -> String:
	var book = _Diplomacy.new()
	var pact: Dictionary = book.propose_pact(0, 1, 5)
	if not bool(pact.get("accepted", false)):
		return "pact refused %s" % str(pact)
	if book.pair_state(0, 1) != "pact":
		return "pair state %s" % book.pair_state(0, 1)
	var broke: Dictionary = book.declare_war(0, 1, 12, false)
	if not bool(broke.get("betrayal", false)):
		return "break was not a betrayal %s" % str(broke)
	if book.grudge_of(1, 0) < 40.0:
		return "grudge spike %s" % str(book.grudge_of(1, 0))
	var wanted := "Turn 12: You broke our pact. Marshal Kask will not forget."
	if not _has_line(book.memory_of(1), wanted):
		return "memory missing %s" % str(book.memory_of(1))
	var blob: Dictionary = book.to_dict()
	var mem: Dictionary = blob["memory"]
	if not _has_line(mem["1"], wanted):
		return "to_dict memory missing"
	var before := book.trust_of(2, 0)
	var gifted: Dictionary = book.gift(0, 2, 10)
	if book.trust_of(2, 0) <= before:
		return "gift did not raise trust %s -> %s" % [str(before), str(book.trust_of(2, 0))]
	if float(gifted.get("gain", 0.0)) <= 0.0:
		return "gift gain missing"
	for step in 10:
		book.tick(13 + step)
	if book.grudge_of(1, 0) < 40.0:
		return "grudge floor dropped to %s" % str(book.grudge_of(1, 0))
	return ""


func _test_habits() -> String:
	if _Habits.DEFAULT_PATH != "user://habits.json":
		return "default path %s" % _Habits.DEFAULT_PATH
	_wipe(HABIT_PATH)
	var fresh = _Habits.new(HABIT_PATH)
	if fresh.matches_played != 0:
		return "habits file was not fresh"
	if fresh.early_rush > 1.0 or fresh.early_rush < 0.0:
		return "fresh early_rush out of range"
	var before: Dictionary = fresh.opening_bias()
	var rush := {
		"early_rush": 4.0,
		"first_war_turn": 6,
		"victory": "conquest",
		"mid_army": 6,
		"trade_lean": 0.2,
		"scout_aggression": 0.4,
		"treaty_breaker": 0.2,
	}
	fresh.update(rush)
	fresh.update(rush)
	if fresh.early_rush <= 0.5:
		return "early_rush did not rise (%s)" % str(fresh.early_rush)
	if fresh.early_rush > 1.0:
		return "early_rush uncapped (%s)" % str(fresh.early_rush)
	if fresh.matches_played != 2:
		return "matches_played %d" % fresh.matches_played
	var after: Dictionary = fresh.opening_bias()
	if int(after["builder_wall_turn"]) == int(before["builder_wall_turn"]):
		return "opening_bias wall unchanged %s" % str(after)
	if int(after["warlord_muster_turn"]) == int(before["warlord_muster_turn"]):
		return "opening_bias muster unchanged %s" % str(after)
	var lines: Array = fresh.learned_lines()
	if lines.size() < 2 or lines.size() > 5:
		return "learned_lines count %d" % lines.size()
	var wanted := "Warden Marrow noticed you rush early - she will raise walls by turn 8 next time."
	if not _has_line(lines, wanted):
		return "learned line missing %s" % str(lines)
	var loaded = _Habits.new(HABIT_PATH)
	if loaded.matches_played != 2:
		return "reload matches %d" % loaded.matches_played
	if absf(loaded.early_rush - fresh.early_rush) > 0.001:
		return "reload early_rush %s vs %s" % [str(loaded.early_rush), str(fresh.early_rush)]
	_wipe(HABIT_PATH)
	return ""


func _has_line(lines: Array, wanted: String) -> bool:
	for line in lines:
		if str(line) == wanted:
			return true
	return false


func _wipe(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
