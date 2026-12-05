extends Node

## Title, map, and the short-match HUD. Core rules stay in scripts/core.

const _State = preload("res://scripts/core/game_state.gd")
const _Hex = preload("res://scripts/core/hex.gd")
const _Unit = preload("res://scripts/core/units.gd")
const _Cities = preload("res://scripts/core/cities.gd")
const _Tech = preload("res://scripts/core/tech.gd")
const _Habits = preload("res://scripts/core/habits.gd")
const _MapView = preload("res://scripts/ui/map_view.gd")
const _CityPanel = preload("res://scripts/ui/city_panel.gd")
const _TechPanel = preload("res://scripts/ui/tech_panel.gd")
const _RivalsPanel = preload("res://scripts/ui/rivals_panel.gd")
const _RecapPanel = preload("res://scripts/ui/recap_panel.gd")
const _HelpPanel = preload("res://scripts/ui/help_panel.gd")
const _Coach = preload("res://scripts/ui/coach.gd")
const _Minimap = preload("res://scripts/ui/minimap.gd")

const INK := Color(0.94, 0.95, 0.93)
const MUTED := Color(0.78, 0.82, 0.80)

var state
var map
var title_root: Control
var match_root: Control
var habits_label: Label
var turn_label: Label
var food_label: Label
var prod_label: Label
var trade_label: Label
var stock_label: Label
var research_label: Label
var score_label: Label
var goal_label: Label
var top_bar: PanelContainer
var research_button: Button
var end_button: Button
var end_ring: Panel
var end_note: Label
var next_button: Button
var tech_button: Button
var info_card: PanelContainer
var toast_panel: PanelContainer
var toast_box: VBoxContainer
var city_panel
var tech_panel: PanelContainer
var rivals_panel: PanelContainer
var recap_panel: PanelContainer
var help_panel: Control
var dimmer: ColorRect
var combat_popup: PanelContainer
var combat_label: Label
var hint_banner: PanelContainer
var hint_label: Label
var attack_card: PanelContainer
var attack_title: Label
var attack_vs: Label
var attack_mods: Label
var attack_dealt: Label
var attack_taken: Label
var attack_prompt: Label
var confirm_root: Control
var confirm_body: Label
var coach

var _seed_value := 0
var _selected
var _inspect
var _inspect_kind := ""
var _defer_recap := false
var _card_frame: PanelContainer
var _card_portrait: TextureRect
var _card_detail: VBoxContainer
var _card_name: Label
var _card_owner: Label
var _card_hp_bar: ProgressBar
var _card_hp: Label
var _card_stats: Label
var _card_can: Label
var _card_actions: Label
var _card_hint: Label
var _card_style: StyleBoxFlat
var _toasts: Array[String] = []
var _feed_cursor := 0
var _reach_cost := {}
var _reach_parent := {}
var _attack_units: Array = []
var _attack_cities: Array = []
var _popup_left := 0.0
var _armed := false
var _armed_coord := Vector2i.ZERO
var _hint_key := ""
var _hint_shown := {}
var _hint_skip := {}
var _warned_idle_turn := -1
var _warned_research_turn := -1
var _coach_step := -1
var _coach_saw_tech := false
var _shot_mode := false
var _cue_time := 0.0
var _ring_style: StyleBoxFlat
var _planted_unit
var _planted_home := Vector2i.ZERO

const COACH_TEXT: Array[String] = [
	"Select your Levy.",
	"Click the blue hex to move.",
	"Set the city order.",
	"Choose a study.",
	"End the turn.",
]


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.012, 0.018, 0.03))
	map = _MapView.new()
	map.name = "MapView"
	add_child(map)
	map.hex_clicked.connect(_on_hex_clicked)
	map.deselect_requested.connect(_on_deselect)
	map.set_active(false)

	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	_build_title(layer)
	_build_match(layer)
	_build_help(layer)
	set_process_unhandled_input(true)
	var shot_dir := _shot_directory()
	if shot_dir != "":
		_run_shots(shot_dir)
		return
	_show_title()


func _process(delta: float) -> void:
	_cue_time += delta
	if combat_popup != null and combat_popup.visible:
		_popup_left -= delta
		if _popup_left <= 0.0:
			combat_popup.visible = false
	if _ring_style != null and end_ring != null and end_ring.visible:
		var wave := 0.5 + 0.5 * sin(_cue_time * 5.2)
		_ring_style.border_color = Color(1.0, 0.72, 0.22, 0.35 + 0.65 * wave)
		_ring_style.shadow_color = Color(1.0, 0.55, 0.08, 0.12 + 0.5 * wave)
	_sync_attack_card()
	_aim_coach()


func _show_title() -> void:
	habits_label.text = "Matches played: %d" % _matches_played()
	title_root.visible = true
	match_root.visible = false
	_coach_step = -1
	if coach != null:
		coach.visible = false
	map.set_active(false)


func _matches_played() -> int:
	var habits = _Habits.new()
	return int(habits.matches_played)


func _on_new_match_pressed() -> void:
	randomize()
	var match_seed := randi_range(1000, 999999)
	state = _State.new()
	state.start_match(match_seed)
	_seed_value = match_seed
	_clear_selection()
	_toasts.clear()
	_feed_cursor = state.event_feed.size()
	_reach_cost = {}
	_reach_parent = {}
	_attack_units = []
	_attack_cities = []
	title_root.visible = false
	match_root.visible = true
	city_panel.hide_panel()
	tech_panel.visible = false
	rivals_panel.visible = false
	recap_panel.hide_panel()
	help_panel.visible = false
	combat_popup.visible = false
	_armed = false
	_hint_key = ""
	_hint_shown = {}
	_hint_skip = {}
	_warned_idle_turn = -1
	_warned_research_turn = -1
	_coach_step = -1
	_coach_saw_tech = false
	if hint_banner != null:
		hint_banner.visible = false
	if attack_card != null:
		attack_card.visible = false
	if confirm_root != null:
		confirm_root.visible = false
	map.clear_floats()
	_sync_dimmer()
	map.bind_state(state)
	map.set_active(true)
	map.reset_view(_capital_pos())
	_refresh_hud()
	if not _shot_mode and _matches_played() == 0:
		_open_coach()


func _capital_pos() -> Vector2i:
	for city in state.cities_of(0):
		if city.is_capital:
			return city.pos
	return Vector2i.ZERO


func _on_end_turn() -> void:
	if state == null or state.match_over or state.active_player != 0:
		return
	if confirm_root != null and confirm_root.visible:
		return
	var idle := _idle_names()
	var missing := _research_missing()
	var warn_idle: bool = not idle.is_empty() and _warned_idle_turn != int(state.turn)
	var warn_research: bool = missing and _warned_research_turn != int(state.turn)
	if warn_idle or warn_research:
		if warn_idle:
			_warned_idle_turn = state.turn
		if warn_research:
			_warned_research_turn = state.turn
		_show_end_confirm(idle, warn_research)
		return
	_commit_end_turn()


func _commit_end_turn() -> void:
	if _coach_step == 4:
		_coach_step = -1
		if coach != null:
			coach.visible = false
	_armed = false
	combat_popup.visible = false
	if confirm_root != null:
		confirm_root.visible = false
	var mark: int = state.events.size()
	state.end_player_turn()
	var guard := 0
	while not state.match_over and state.active_player != 0 and guard < 4:
		guard += 1
		state.run_ai_turn(state.active_player)
	_consume_events(mark)
	_refresh_hud()


func _on_next_unit() -> void:
	if state == null or state.match_over:
		return
	var own: Array = state.units_of(0)
	if own.is_empty():
		return
	var start := 0
	if _selected != null:
		for i in own.size():
			if own[i] == _selected:
				start = (i + 1) % own.size()
				break
	var pick = null
	for step in own.size():
		var unit = own[(start + step) % own.size()]
		if unit.hp > 0 and unit.moves_left > 0:
			pick = unit
			break
	if pick == null:
		pick = own[start]
	_selected = pick
	_inspect = pick
	_inspect_kind = "unit"
	_armed = false
	map.center_on(pick.pos)
	if _coach_step == 0 and str(pick.type_id) == "levy":
		_coach_advance()
	_refresh_hud()


func _on_research_pressed() -> void:
	if state == null or state.match_over or state.active_player != 0:
		return
	var options := _unknown_techs()
	if options.is_empty():
		state.players[0]["researching"] = ""
		_refresh_hud()
		return
	var current := str(state.players[0]["researching"])
	var idx := options.find(current)
	var next := options[0]
	if idx >= 0:
		next = options[(idx + 1) % options.size()]
	state.players[0]["researching"] = next
	if _coach_step == 3 and _coach_saw_tech and tech_panel != null and tech_panel.visible:
		_coach_advance()
	_refresh_hud()


func _on_tech_pressed() -> void:
	tech_panel.visible = not tech_panel.visible
	if tech_panel.visible:
		rivals_panel.visible = false
		help_panel.visible = false
		tech_panel.bind(state)
		if _coach_step == 3:
			_coach_saw_tech = true
	_sync_dimmer()
	_sync_coach()


func _on_rivals_pressed() -> void:
	rivals_panel.visible = not rivals_panel.visible
	if rivals_panel.visible:
		tech_panel.visible = false
		help_panel.visible = false
		rivals_panel.bind(state)
	_sync_dimmer()


func _on_help_pressed() -> void:
	_toggle_help()


func _on_hex_clicked(coord: Vector2i) -> void:
	if state == null or state.match_over or state.active_player != 0:
		return
	if state.map.terrain_at(coord) == "":
		return
	if _try_attack_unit(coord):
		return
	if _try_attack_city(coord):
		return
	if _try_move(coord):
		return
	_armed = false
	if not state.map.explored[0].has(coord):
		_clear_selection()
		_refresh_hud()
		return
	var unit = state.unit_at(coord)
	var city = state.city_at(coord)
	var unit_ok: bool = unit != null and int(unit.hp) > 0 and (int(unit.owner) == 0 or state.map.visible[0].has(coord))
	# A unit standing on a city shares the hex. The next click shows the city.
	if unit_ok and city != null and _inspect == unit:
		unit_ok = false
	if unit_ok:
		_inspect = unit
		_inspect_kind = "unit"
		if int(unit.owner) == 0:
			_selected = unit
			# The city on this hex opens on the next click, so the first click can still move.
			city_panel.hide_panel()
		else:
			_selected = null
			city_panel.hide_panel()
	elif city != null:
		_inspect = city
		_inspect_kind = "city"
		_selected = null
		if int(city.owner) == 0:
			city_panel.show_city(state, city)
		else:
			city_panel.hide_panel()
	else:
		_clear_selection()
	if _coach_step == 0 and _selected != null and str(_selected.type_id) == "levy" and int(_selected.owner) == 0:
		_coach_advance()
	_refresh_hud()


func _on_deselect() -> void:
	if state == null or match_root == null or not match_root.visible:
		return
	if _armed:
		_armed = false
		_refresh_hud()
		return
	if _inspect == null and _selected == null:
		return
	_clear_selection()
	_refresh_hud()


func _clear_selection() -> void:
	_selected = null
	_inspect = null
	_inspect_kind = ""
	_armed = false
	if city_panel != null:
		city_panel.hide_panel()


func _try_move(coord: Vector2i) -> bool:
	if _selected == null or _selected.hp <= 0:
		return false
	if not _reach_cost.has(coord) or coord == _selected.pos:
		return false
	var chain: Array = _chain(coord)
	if chain.is_empty():
		return false
	state.move_along(_selected, chain)
	_armed = false
	if _coach_step == 1:
		_coach_advance()
	var city = state.city_at(_selected.pos)
	if city != null and city.owner == 0:
		city_panel.show_city(state, city)
	_sync_feed()
	_refresh_hud()
	return true


func _try_attack_unit(coord: Vector2i) -> bool:
	if _selected == null or _selected.hp <= 0:
		return false
	var enemy = null
	for unit in _attack_units:
		if unit.pos == coord and unit.hp > 0:
			enemy = unit
			break
	if enemy == null:
		return false
	if not (_armed and _armed_coord == coord):
		_armed = true
		_armed_coord = coord
		_refresh_hud()
		return true
	if not _step_beside(coord):
		_refresh_hud()
		return true
	var atk_hp := int(_selected.hp)
	var def_hp := int(enemy.hp)
	var atk_pos: Vector2i = _selected.pos
	var def_pos: Vector2i = enemy.pos
	var before: int = state.events.size()
	if state.try_attack(_selected, enemy):
		_float_strike(def_pos, def_hp, int(enemy.hp), true)
		_float_strike(atk_pos, atk_hp, int(_selected.hp), false)
	_armed = false
	_popup_from(before)
	_refresh_hud()
	return true


func _try_attack_city(coord: Vector2i) -> bool:
	if _selected == null or _selected.hp <= 0:
		return false
	var city = null
	for candidate in _attack_cities:
		if candidate.pos == coord and candidate.hp > 0:
			city = candidate
			break
	if city == null:
		return false
	if not (_armed and _armed_coord == coord):
		_armed = true
		_armed_coord = coord
		_refresh_hud()
		return true
	if not _step_beside(coord):
		_refresh_hud()
		return true
	var atk_hp := int(_selected.hp)
	var city_hp := int(city.hp)
	var owner_before := int(city.owner)
	var atk_pos: Vector2i = _selected.pos
	var city_pos: Vector2i = city.pos
	var before: int = state.events.size()
	var struck: bool = state.try_attack_city(_selected, city)
	var fell: bool = int(city.owner) != owner_before or int(city.hp) <= 0
	var city_after := 0 if fell else int(city.hp)
	if struck:
		_float_strike(city_pos, city_hp, city_after, true)
		_float_strike(atk_pos, atk_hp, int(_selected.hp), false)
	_armed = false
	_popup_from(before)
	_refresh_hud()
	return true


func _step_beside(target: Vector2i) -> bool:
	var stand := _best_stand(target)
	if stand == _selected.pos:
		return _Hex.distance(_selected.pos, target) == 1
	var chain: Array = _chain(stand)
	if chain.is_empty():
		return false
	return state.move_along(_selected, chain)


func _best_stand(target: Vector2i) -> Vector2i:
	var best: Vector2i = _selected.pos
	var best_cost := 999999
	var found := false
	for neighbor in _Hex.neighbors(target):
		if not _reach_cost.has(neighbor):
			continue
		var cost := int(_reach_cost[neighbor])
		if cost >= int(_selected.moves_left):
			continue
		if not found or cost < best_cost or (cost == best_cost and _Hex.less(neighbor, best)):
			found = true
			best = neighbor
			best_cost = cost
	return best


func _chain(dest: Vector2i) -> Array:
	var chain: Array = []
	var cursor := dest
	var guard := 0
	while cursor != _selected.pos and guard < 64:
		guard += 1
		chain.append(cursor)
		if not _reach_parent.has(cursor):
			return []
		cursor = _reach_parent[cursor]
	chain.reverse()
	return chain


func _refresh_hud() -> void:
	if state == null:
		return
	_validate_inspect()
	_recompute()
	var totals := _yield_totals()
	turn_label.text = "Turn %d/%d" % [state.turn, state.TURN_LIMIT]
	turn_label.tooltip_text = "Seed %d" % _seed_value
	food_label.text = "Food %d" % totals.x
	prod_label.text = "Prod %d" % totals.y
	trade_label.text = "Trade income +%d this turn" % int(totals.z)
	if stock_label != null:
		stock_label.text = "Trade stockpile %d" % int(state.players[0]["trade_stock"])
	research_label.text = "Research %d" % int(state.players[0]["research"])
	score_label.text = "Trade victory %d/%d" % [int(state.players[0]["trade_score"]), state.TRADE_TARGET]
	score_label.tooltip_text = "Reach %d to win by trade." % int(state.TRADE_TARGET)
	_apply_goal()
	_refresh_research_button()
	_fill_card()
	var playing: bool = not state.match_over and state.active_player == 0
	end_button.disabled = not playing
	next_button.disabled = state.match_over or state.units_of(0).is_empty()
	city_panel.sync()
	_sync_feed()
	_rebuild_toasts()
	if tech_panel.visible:
		tech_panel.refresh()
	if rivals_panel.visible:
		rivals_panel.refresh()
	_show_result()
	_sync_dimmer()
	if _armed and not _attack_coord(_armed_coord):
		_armed = false
	_push_marks()
	_refresh_end_cue()
	_consider_hints()
	_sync_coach()
	_sync_map_chrome()
	map.queue_redraw()


func _refresh_research_button() -> void:
	var options := _unknown_techs()
	var target := str(state.players[0]["researching"])
	if options.is_empty():
		research_button.text = "Research complete"
		research_button.disabled = true
		return
	research_button.disabled = state.match_over or state.active_player != 0
	if target == "" or not _Tech.is_tech(target):
		research_button.text = "Choose research"
		return
	var cost := _Tech.cost_for_known((state.players[0]["techs"] as Array).size())
	research_button.text = "%s  %d/%d" % [_Tech.display_name(target), int(state.players[0]["research"]), cost]


func _unknown_techs() -> Array[String]:
	var out: Array[String] = []
	var known: Dictionary = state.players[0]["tech_set"]
	for tech_id in _Tech.IDS:
		if not known.has(tech_id):
			out.append(tech_id)
	return out


func _yield_totals() -> Vector3i:
	var food := 0
	var prod := 0
	var trade := 0
	var farming: bool = state.knows(0, "farming")
	for city in state.cities_of(0):
		var got: Dictionary = _Cities.collect(city, state.map, farming)
		food += int(got["food"])
		prod += int(got["prod"])
		trade += int(got["trade"])
	return Vector3i(food, prod, trade)


func _recompute() -> void:
	_reach_cost = {}
	_reach_parent = {}
	_attack_units = []
	_attack_cities = []
	if _selected == null or _selected.hp <= 0:
		return
	var start: Vector2i = _selected.pos
	_reach_cost[start] = 0
	if state.match_over or state.active_player != 0 or int(_selected.moves_left) <= 0:
		return
	var budget: int = int(_selected.moves_left)
	var blocked: Dictionary = state.blocked_tiles(_selected)
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		var base: int = int(_reach_cost[current])
		for neighbor in _Hex.neighbors(current):
			if blocked.has(neighbor):
				continue
			var step: int = _Unit.enter_cost(_selected, state.map, current, neighbor)
			if step < 0:
				continue
			var next_cost := base + step
			if next_cost > budget:
				continue
			if _reach_cost.has(neighbor) and next_cost >= int(_reach_cost[neighbor]):
				continue
			_reach_cost[neighbor] = next_cost
			_reach_parent[neighbor] = current
			queue.append(neighbor)
	_collect_attacks()


func _collect_attacks() -> void:
	var seen_units := {}
	var seen_cities := {}
	var budget: int = int(_selected.moves_left)
	for key in _reach_cost.keys():
		var pos := key as Vector2i
		if int(_reach_cost[pos]) >= budget:
			continue
		for neighbor in _Hex.neighbors(pos):
			var other = state.unit_at(neighbor)
			if other != null and other.hp > 0 and other.owner != _selected.owner:
				if state.map.visible[0].has(other.pos) and not seen_units.has(other.id):
					seen_units[other.id] = true
					_attack_units.append(other)
			var city = state.city_at(neighbor)
			if city == null or city.hp <= 0 or city.owner == _selected.owner:
				continue
			if _selected.type_id != "levy" and _selected.type_id != "marine":
				continue
			var occupant = state.unit_at(city.pos)
			if occupant != null and occupant.hp > 0:
				continue
			if not state.map.visible[0].has(city.pos):
				continue
			if seen_cities.has(city.id):
				continue
			seen_cities[city.id] = true
			_attack_cities.append(city)


func _push_marks() -> void:
	var attack: Array[Vector2i] = []
	var selected := Vector2i.ZERO
	var has_sel := false
	var budget := 0
	if _inspect != null:
		has_sel = true
		selected = _inspect.pos
	if _selected != null and int(_selected.hp) > 0:
		budget = int(_selected.moves_left)
		for unit in _attack_units:
			attack.append(unit.pos)
		for city in _attack_cities:
			attack.append(city.pos)
	map.set_marks(_reach_cost, attack, selected, has_sel, _reach_parent, budget)
	map.set_armed(_armed_coord, _armed and _selected != null)


func _consume_events(mark: int) -> void:
	var moves: Array[String] = []
	var important: Array[String] = []
	for i in range(mark, state.events.size()):
		var text := _strip_turn(str(state.events[i]))
		if text == "" or text.ends_with(" begins."):
			continue
		if text.find(" moved ") >= 0:
			moves.append(text)
		else:
			important.append(text)
	for line in moves:
		_push_toast(line)
	for line in important:
		_push_toast(line)
	_sync_feed()


func _popup_from(before: int) -> void:
	var lines: Array[String] = []
	for i in range(before, state.events.size()):
		var text := _strip_turn(str(state.events[i]))
		if text == "" or text.ends_with(" begins."):
			continue
		if text.find(" moved ") >= 0:
			continue
		lines.append(text)
		if lines.size() >= 3:
			break
	_sync_feed()
	if lines.is_empty():
		_show_popup("The strike does not land.")
		return
	var body := ""
	for line in lines:
		if body != "":
			body += "\n"
		body += line
	_show_popup(body)


func _show_popup(text: String) -> void:
	combat_label.text = text
	combat_popup.visible = true
	_popup_left = 4.0


func _sync_feed() -> void:
	if state == null:
		return
	while _feed_cursor < state.event_feed.size():
		_push_toast(str(state.event_feed[_feed_cursor]))
		_feed_cursor += 1


func _push_toast(text: String) -> void:
	if text == "":
		return
	var start := maxi(0, _toasts.size() - 16)
	for i in range(start, _toasts.size()):
		if _toasts[i] == text:
			return
	_toasts.append(text)
	while _toasts.size() > 48:
		_toasts.pop_front()


func _strip_turn(line: String) -> String:
	if not line.begins_with("T"):
		return line
	var sp := line.find(" ")
	if sp <= 1 or sp > 6:
		return line
	var num := line.substr(1, sp - 1)
	if not num.is_valid_int():
		return line
	return line.substr(sp + 1)


func _rebuild_toasts() -> void:
	var kids := toast_box.get_children()
	for kid in kids:
		toast_box.remove_child(kid)
		kid.free()
	if _toasts.is_empty():
		toast_box.add_child(_toast_label("Quiet water."))
		return
	var start := maxi(0, _toasts.size() - 6)
	for i in range(start, _toasts.size()):
		toast_box.add_child(_toast_label(_toasts[i]))


func _toast_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.88, 0.91, 0.88))
	return label


func _validate_inspect() -> void:
	if _inspect_kind == "unit":
		if _inspect == null or int(_inspect.hp) <= 0:
			_inspect = null
			_inspect_kind = ""
			_selected = null
		elif int(_inspect.owner) == 0:
			_selected = _inspect
		else:
			_selected = null
	elif _inspect_kind == "city":
		_selected = null
		if _inspect == null or not _city_listed(_inspect):
			_inspect = null
			_inspect_kind = ""
	else:
		_selected = null
		_inspect = null
		_inspect_kind = ""


func _city_listed(city) -> bool:
	for other in state.cities:
		if other == city:
			return true
	return false


func _hint_line() -> String:
	var own: Array = state.units_of(0)
	var ready := 0
	for unit in own:
		if int(unit.hp) > 0 and int(unit.moves_left) > 0:
			ready += 1
	if own.is_empty():
		return "No units. Set a city order, then End Turn."
	if ready == 0 and not state.match_over:
		return "No moves left. End Turn when the cities are set."
	return "Click a unit or a city. Right-click or Esc clears it."


func _fill_card() -> void:
	if info_card == null or state == null:
		return
	if _inspect == null:
		_show_card_hint(_hint_line())
		return
	if _inspect_kind == "unit":
		_fill_unit_card(_inspect)
	elif _inspect_kind == "city":
		_fill_city_card(_inspect)
	else:
		_show_card_hint(_hint_line())


func _show_card_hint(text: String) -> void:
	_card_frame.visible = false
	_card_detail.visible = false
	_card_hint.visible = true
	_card_hint.text = text
	_paint_card(Color(0.48, 0.60, 0.68))
	_layout_card(false)


func _fill_unit_card(unit) -> void:
	var pid := int(unit.owner)
	_card_frame.visible = true
	_card_detail.visible = true
	_card_hint.visible = false
	_card_portrait.texture = _portrait(str(unit.type_id), pid)
	_card_name.text = _Unit.display_name(str(unit.type_id))
	_card_owner.text = _owner_label(pid)
	_set_hp(int(unit.hp), int(unit.max_hp))
	var strength := _Unit.attack_stat(str(unit.type_id)) + int(unit.bonus_strength)
	var defense := _Unit.defense_stat(str(unit.type_id))
	var bits := "Move %d/%d    Strength %d    Defense %d" % [
		int(unit.moves_left), _Unit.travel_budget(unit), strength, defense,
	]
	var stood = state.city_at(unit.pos)
	if stood != null and bool(stood.wall):
		bits += "    City wall"
	_card_stats.text = bits
	_set_actions(_unit_actions(unit))
	_paint_card(_seat_color(pid))
	_layout_card(true)


func _fill_city_card(city) -> void:
	var pid := int(city.owner)
	_card_frame.visible = true
	_card_detail.visible = true
	_card_hint.visible = false
	_card_portrait.texture = _portrait("city", pid)
	var title := str(city.name)
	if bool(city.is_capital):
		title += " (Capital)"
	_card_name.text = title
	_card_owner.text = _owner_label(pid)
	_set_hp(int(city.hp), int(city.max_hp))
	var wall := "Walled" if bool(city.wall) else "No wall"
	if bool(city.is_hold) and pid < 0:
		_card_stats.text = "Defense %d    Influence %d/100" % [int(city.defense), state.influence_of(0, int(city.id))]
	else:
		_card_stats.text = "Pop %d    Defense %d    %s" % [int(city.pop), int(city.defense), wall]
	_set_actions(_city_actions(city))
	_paint_card(_seat_color(pid))
	_layout_card(true)


func _set_hp(hp: int, max_hp: int) -> void:
	var cap := maxi(max_hp, 1)
	_card_hp_bar.max_value = cap
	_card_hp_bar.value = clampi(hp, 0, cap)
	_card_hp.text = "%d/%d" % [maxi(hp, 0), max_hp]
	var ratio := clampf(float(hp) / float(cap), 0.0, 1.0)
	var fill := Color(0.32, 0.76, 0.38)
	if ratio < 0.35:
		fill = Color(0.82, 0.28, 0.22)
	elif ratio < 0.65:
		fill = Color(0.88, 0.64, 0.22)
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.corner_radius_top_left = 3
	box.corner_radius_top_right = 3
	box.corner_radius_bottom_right = 3
	box.corner_radius_bottom_left = 3
	_card_hp_bar.add_theme_stylebox_override("fill", box)


func _set_actions(lines: Array[String]) -> void:
	if lines.is_empty():
		_card_can.visible = false
		_card_actions.visible = false
		_card_actions.text = ""
		return
	_card_can.visible = true
	_card_actions.visible = true
	_card_can.text = "What it can do now:"
	_card_actions.text = "\n".join(lines)


func _unit_actions(unit) -> Array[String]:
	var lines: Array[String] = []
	if int(unit.owner) != 0:
		return lines
	if state.match_over or int(state.active_player) != 0:
		return lines
	if int(unit.moves_left) <= 0:
		lines.append("No moves left. End Turn, or press Next unit.")
		return lines
	var can_move := false
	for key in _reach_cost.keys():
		if key != unit.pos:
			can_move = true
			break
	if can_move:
		lines.append("Click a blue hex to move")
	if not _attack_units.is_empty() or not _attack_cities.is_empty():
		lines.append("Click a red hex to attack")
	if lines.is_empty():
		lines.append("No hex in reach this turn.")
	return lines


func _city_actions(city) -> Array[String]:
	var lines: Array[String] = []
	if int(city.owner) != 0:
		return lines
	if state.match_over or int(state.active_player) != 0:
		return lines
	var order := str(city.order)
	if order == "":
		lines.append("No order yet. Pick one in the city panel.")
		return lines
	if order == "grow":
		var cap := _Cities.growth_threshold(int(city.pop))
		lines.append("Order: Grow. Food %d/%d, then population rises." % [int(city.food_store), cap])
		return lines
	if order == "fair":
		lines.append("Trade fair: production becomes trade. A small city adds half.")
		return lines
	var label := _project_label(order)
	if label == "":
		return lines
	var need := _prod_left(city, order)
	if need <= 0:
		lines.append("%s: ready this turn" % label)
	else:
		lines.append("%s: needs %d prod" % [label, need])
	return lines


func _project_label(order: String) -> String:
	match order:
		"levy":
			return "Train levy"
		"skiff":
			return "Train skiff"
		"marine":
			return "Train marine"
		"wall":
			return "Build wall"
		"found":
			return "Found settlement"
		_:
			return ""


func _prod_left(city, order: String) -> int:
	var mustering := false
	if int(city.owner) >= 0:
		mustering = state.knows(int(city.owner), "mustering")
	var cost := _Cities.order_cost(order, mustering)
	return maxi(0, cost - int(city.prod_store))


func _owner_label(pid: int) -> String:
	if pid < 0:
		return "Neutral"
	return state.player_name(pid)


func _seat_color(pid: int) -> Color:
	if pid == 0:
		return Color(0.62, 0.78, 0.96)
	if pid == 1:
		return Color(0.82, 0.28, 0.32)
	if pid == 2:
		return Color(0.93, 0.68, 0.28)
	return Color(0.86, 0.72, 0.32)


func _paint_card(accent: Color) -> void:
	if _card_style == null:
		return
	_card_style.border_color = accent
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.08, 0.10, 0.13)
	frame.border_color = accent
	frame.border_width_left = 2
	frame.border_width_top = 2
	frame.border_width_right = 2
	frame.border_width_bottom = 2
	frame.corner_radius_top_left = 8
	frame.corner_radius_top_right = 8
	frame.corner_radius_bottom_right = 8
	frame.corner_radius_bottom_left = 8
	frame.content_margin_left = 3
	frame.content_margin_right = 3
	frame.content_margin_top = 3
	frame.content_margin_bottom = 3
	_card_frame.add_theme_stylebox_override("panel", frame)


func _layout_card(expanded: bool) -> void:
	if info_card == null:
		return
	if expanded:
		info_card.offset_top = -196.0
		if toast_panel != null:
			toast_panel.offset_bottom = -208.0
	else:
		info_card.offset_top = -78.0
		if toast_panel != null:
			toast_panel.offset_bottom = -90.0


func _show_result() -> void:
	if _defer_recap or state == null or not state.match_over:
		if recap_panel != null:
			recap_panel.hide_panel()
		return
	tech_panel.visible = false
	rivals_panel.visible = false
	city_panel.hide_panel()
	recap_panel.show_result(state)


func _build_title(layer: CanvasLayer) -> void:
	title_root = Control.new()
	title_root.name = "Title"
	title_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(title_root)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.07, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	title_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.custom_minimum_size = Vector2(460, 0)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "HIGHWATER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96))
	vbox.add_child(title)

	var tag := Label.new()
	tag.text = "Rivals who remember you."
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 22)
	tag.add_theme_color_override("font_color", MUTED)
	vbox.add_child(tag)

	habits_label = Label.new()
	habits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	habits_label.add_theme_font_size_override("font_size", 18)
	habits_label.add_theme_color_override("font_color", INK)
	vbox.add_child(habits_label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(spacer)

	var start := Button.new()
	start.text = "New Short Match"
	start.custom_minimum_size = Vector2(280, 56)
	start.add_theme_font_size_override("font_size", 20)
	start.add_theme_stylebox_override("normal", _flat(Color(0.78, 0.86, 0.92, 1.0), 8))
	start.add_theme_stylebox_override("hover", _flat(Color(0.88, 0.93, 0.97, 1.0), 8))
	start.add_theme_stylebox_override("pressed", _flat(Color(0.62, 0.74, 0.84, 1.0), 8))
	start.add_theme_color_override("font_color", Color(0.08, 0.12, 0.16))
	start.pressed.connect(_on_new_match_pressed)
	vbox.add_child(start)

	var how := Button.new()
	how.text = "?"
	how.tooltip_text = "How to play"
	how.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	how.custom_minimum_size = Vector2(56, 48)
	how.add_theme_font_size_override("font_size", 22)
	how.add_theme_color_override("font_color", Color(0.90, 0.94, 0.96))
	how.add_theme_stylebox_override("normal", _flat(Color(0.14, 0.20, 0.26), 8))
	how.add_theme_stylebox_override("hover", _flat(Color(0.22, 0.30, 0.36), 8))
	how.add_theme_stylebox_override("pressed", _flat(Color(0.10, 0.14, 0.18), 8))
	how.pressed.connect(_on_help_pressed)
	vbox.add_child(how)


func _build_match(layer: CanvasLayer) -> void:
	match_root = Control.new()
	match_root.name = "Match"
	match_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	match_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(match_root)

	top_bar = PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 118
	top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	top_bar.z_index = 9
	top_bar.add_theme_stylebox_override("panel", _flat(Color(0.06, 0.08, 0.12, 1.0), 0))
	match_root.add_child(top_bar)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_child(stack)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(hbox)

	turn_label = _bar_label("Turn 1/80")
	food_label = _bar_label("Food 0")
	prod_label = _bar_label("Prod 0")
	research_label = _bar_label("Research 0")
	hbox.add_child(turn_label)
	hbox.add_child(food_label)
	hbox.add_child(prod_label)
	hbox.add_child(research_label)

	var trade_row := HBoxContainer.new()
	trade_row.alignment = BoxContainer.ALIGNMENT_CENTER
	trade_row.add_theme_constant_override("separation", 22)
	stack.add_child(trade_row)
	trade_label = _bar_label("Trade income +0 this turn")
	stock_label = _bar_label("Trade stockpile 0")
	score_label = _bar_label("Trade victory 0/1750")
	trade_label.add_theme_font_size_override("font_size", 15)
	stock_label.add_theme_font_size_override("font_size", 15)
	score_label.add_theme_font_size_override("font_size", 15)
	trade_label.tooltip_text = "Added to the stockpile and the victory race at the end of the turn."
	stock_label.tooltip_text = "Gifts spend this. It is not the victory race."
	score_label.tooltip_text = "Reach the trade line to win by trade."
	trade_row.add_child(trade_label)
	trade_row.add_child(stock_label)
	trade_row.add_child(score_label)

	goal_label = _bar_label("")
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.add_theme_font_size_override("font_size", 15)
	goal_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	goal_label.visible = false
	stack.add_child(goal_label)

	research_button = Button.new()
	research_button.text = "Choose research"
	research_button.custom_minimum_size = Vector2(180, 40)
	research_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	research_button.pressed.connect(_on_research_pressed)
	hbox.add_child(research_button)

	tech_button = Button.new()
	tech_button.text = "Tech"
	tech_button.custom_minimum_size = Vector2(72, 40)
	tech_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tech_button.pressed.connect(_on_tech_pressed)
	hbox.add_child(tech_button)

	var rivals_button := Button.new()
	rivals_button.text = "Rivals"
	rivals_button.custom_minimum_size = Vector2(84, 40)
	rivals_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rivals_button.pressed.connect(_on_rivals_pressed)
	hbox.add_child(rivals_button)

	var help_button := Button.new()
	help_button.text = "?"
	help_button.tooltip_text = "How to play (H)"
	help_button.custom_minimum_size = Vector2(44, 40)
	help_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	help_button.add_theme_font_size_override("font_size", 18)
	help_button.pressed.connect(_on_help_pressed)
	hbox.add_child(help_button)

	var title_button := Button.new()
	title_button.text = "Title"
	title_button.custom_minimum_size = Vector2(72, 40)
	title_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_button.pressed.connect(_show_title)
	hbox.add_child(title_button)

	toast_panel = PanelContainer.new()
	toast_panel.anchor_left = 0.0
	toast_panel.anchor_top = 0.0
	toast_panel.anchor_bottom = 1.0
	toast_panel.offset_left = 12
	toast_panel.offset_top = 126
	toast_panel.offset_right = 340
	toast_panel.offset_bottom = -222
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.clip_contents = true
	toast_panel.add_theme_stylebox_override("panel", _flat(Color(0.05, 0.07, 0.10, 0.78), 8))
	match_root.add_child(toast_panel)
	var toast_col := VBoxContainer.new()
	toast_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toast_col.add_theme_constant_override("separation", 6)
	toast_panel.add_child(toast_col)
	var heard := Label.new()
	heard.text = "Heard on the water"
	heard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heard.add_theme_font_size_override("font_size", 15)
	heard.add_theme_color_override("font_color", Color(0.78, 0.84, 0.80))
	toast_col.add_child(heard)
	toast_box = VBoxContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toast_box.add_theme_constant_override("separation", 4)
	toast_col.add_child(toast_box)

	city_panel = _CityPanel.new()
	city_panel.anchor_left = 1.0
	city_panel.anchor_right = 1.0
	city_panel.anchor_top = 0.0
	city_panel.anchor_bottom = 1.0
	city_panel.offset_left = -352
	city_panel.offset_right = -12
	city_panel.offset_top = 126
	city_panel.offset_bottom = -96
	city_panel.changed.connect(_on_city_changed)
	match_root.add_child(city_panel)

	_build_info_card()

	next_button = Button.new()
	next_button.text = "Next unit"
	next_button.anchor_left = 1.0
	next_button.anchor_right = 1.0
	next_button.anchor_top = 1.0
	next_button.anchor_bottom = 1.0
	next_button.offset_left = -430
	next_button.offset_right = -242
	next_button.offset_top = -84
	next_button.offset_bottom = -16
	next_button.add_theme_font_size_override("font_size", 18)
	next_button.add_theme_color_override("font_color", Color(0.94, 0.96, 0.95))
	next_button.add_theme_color_override("font_hover_color", Color(0.98, 0.99, 0.98))
	next_button.add_theme_stylebox_override("normal", _flat(Color(0.16, 0.20, 0.26, 1.0), 8))
	next_button.add_theme_stylebox_override("hover", _flat(Color(0.22, 0.28, 0.34, 1.0), 8))
	next_button.add_theme_stylebox_override("pressed", _flat(Color(0.10, 0.13, 0.18, 1.0), 8))
	next_button.add_theme_stylebox_override("disabled", _flat(Color(0.12, 0.14, 0.16, 1.0), 8))
	next_button.pressed.connect(_on_next_unit)
	match_root.add_child(next_button)

	end_note = Label.new()
	end_note.anchor_left = 1.0
	end_note.anchor_right = 1.0
	end_note.anchor_top = 1.0
	end_note.anchor_bottom = 1.0
	end_note.offset_left = -440
	end_note.offset_right = -16
	end_note.offset_top = -134
	end_note.offset_bottom = -92
	end_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	end_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	end_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_note.visible = false
	end_note.add_theme_font_size_override("font_size", 13)
	end_note.add_theme_color_override("font_color", Color(1.0, 0.84, 0.38))
	match_root.add_child(end_note)

	end_ring = Panel.new()
	end_ring.anchor_left = 1.0
	end_ring.anchor_right = 1.0
	end_ring.anchor_top = 1.0
	end_ring.anchor_bottom = 1.0
	end_ring.offset_left = -234
	end_ring.offset_right = -8
	end_ring.offset_top = -96
	end_ring.offset_bottom = -4
	end_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_ring.visible = false
	_ring_style = StyleBoxFlat.new()
	_ring_style.bg_color = Color(0, 0, 0, 0)
	_ring_style.border_color = Color(1.0, 0.72, 0.22, 0.9)
	_ring_style.set_border_width_all(3)
	_ring_style.set_corner_radius_all(12)
	_ring_style.shadow_size = 10
	_ring_style.shadow_color = Color(1.0, 0.55, 0.08, 0.4)
	end_ring.add_theme_stylebox_override("panel", _ring_style)
	match_root.add_child(end_ring)

	end_button = Button.new()
	end_button.text = "End Turn"
	end_button.anchor_left = 1.0
	end_button.anchor_right = 1.0
	end_button.anchor_top = 1.0
	end_button.anchor_bottom = 1.0
	end_button.offset_left = -226
	end_button.offset_right = -16
	end_button.offset_top = -88
	end_button.offset_bottom = -12
	end_button.add_theme_font_size_override("font_size", 22)
	var end_style := _flat(Color(0.72, 0.48, 0.14, 1.0), 8)
	end_button.add_theme_stylebox_override("normal", end_style)
	end_button.add_theme_stylebox_override("hover", _flat(Color(0.82, 0.56, 0.18, 1.0), 8))
	end_button.add_theme_stylebox_override("pressed", _flat(Color(0.55, 0.36, 0.10, 1.0), 8))
	end_button.add_theme_stylebox_override("disabled", _flat(Color(0.28, 0.24, 0.18, 1.0), 8))
	end_button.add_theme_color_override("font_color", Color(0.12, 0.08, 0.04))
	end_button.add_theme_color_override("font_disabled_color", Color(0.55, 0.5, 0.42))
	end_button.pressed.connect(_on_end_turn)
	match_root.add_child(end_button)

	combat_popup = PanelContainer.new()
	combat_popup.anchor_left = 0.5
	combat_popup.anchor_right = 0.5
	combat_popup.anchor_top = 1.0
	combat_popup.anchor_bottom = 1.0
	combat_popup.offset_left = -280
	combat_popup.offset_right = 280
	combat_popup.offset_top = -268
	combat_popup.offset_bottom = -196
	combat_popup.z_index = 6
	combat_popup.visible = false
	combat_popup.add_theme_stylebox_override("panel", _flat(Color(0.12, 0.06, 0.06, 0.96), 8))
	combat_popup.gui_input.connect(_on_popup_input)
	match_root.add_child(combat_popup)
	combat_label = Label.new()
	combat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	combat_label.add_theme_font_size_override("font_size", 16)
	combat_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.9))
	combat_popup.add_child(combat_label)

	dimmer = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.012, 0.016, 0.024, 0.62)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	dimmer.visible = false
	dimmer.z_index = 7
	dimmer.gui_input.connect(_on_dimmer_input)
	match_root.add_child(dimmer)

	tech_panel = _TechPanel.new()
	_place_sheet(tech_panel, 300.0)
	tech_panel.z_index = 8
	tech_panel.changed.connect(_on_tech_changed)
	tech_panel.closed.connect(_sync_dimmer)
	match_root.add_child(tech_panel)

	rivals_panel = _RivalsPanel.new()
	_place_sheet(rivals_panel, 460.0)
	rivals_panel.z_index = 8
	rivals_panel.changed.connect(_refresh_hud)
	rivals_panel.closed.connect(_sync_dimmer)
	rivals_panel.show_on_map.connect(_on_show_hold)
	match_root.add_child(rivals_panel)

	recap_panel = _RecapPanel.new()
	_place_sheet(recap_panel, 480.0)
	recap_panel.z_index = 12
	recap_panel.play_again.connect(_on_new_match_pressed)
	recap_panel.back_to_title.connect(_on_back_to_title)
	match_root.add_child(recap_panel)

	_build_chart()
	_build_hint()
	_build_attack_card()
	_build_confirm()
	coach = _Coach.new()
	coach.skipped.connect(_on_coach_skip)
	match_root.add_child(coach)


func _on_popup_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		combat_popup.visible = false


func _build_help(layer: CanvasLayer) -> void:
	help_panel = _HelpPanel.new()
	help_panel.name = "Help"
	help_panel.guide_requested.connect(_on_guide_requested)
	layer.add_child(help_panel)


func _toggle_help() -> void:
	if help_panel == null:
		return
	help_panel.visible = not help_panel.visible
	if help_panel.visible:
		if tech_panel != null:
			tech_panel.visible = false
		if rivals_panel != null:
			rivals_panel.visible = false
	_sync_dimmer()


func _on_back_to_title() -> void:
	if recap_panel != null:
		recap_panel.hide_panel()
	_sync_dimmer()
	_show_title()


func _sync_dimmer() -> void:
	if dimmer == null or tech_panel == null:
		return
	var recap_on := recap_panel != null and recap_panel.visible
	var sheet := tech_panel.visible or rivals_panel.visible or recap_on
	dimmer.visible = sheet
	var hide_bar := sheet or (help_panel != null and help_panel.visible)
	if end_button != null:
		end_button.visible = not hide_bar
	if next_button != null:
		next_button.visible = not hide_bar
	if info_card != null:
		info_card.visible = not hide_bar
	if toast_panel != null:
		toast_panel.visible = not sheet
	if state != null:
		_refresh_end_cue()


func _on_dimmer_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if recap_panel != null and recap_panel.visible:
		return
	tech_panel.visible = false
	rivals_panel.visible = false
	_sync_dimmer()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_C and not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed:
		if match_root != null and match_root.visible and state != null and map != null:
			map.frame_wide(_capital_pos())
			get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_ESCAPE:
		if confirm_root != null and confirm_root.visible:
			confirm_root.visible = false
			get_viewport().set_input_as_handled()
			return
		var shut := false
		if help_panel != null and help_panel.visible:
			help_panel.visible = false
			shut = true
		if tech_panel != null and tech_panel.visible:
			tech_panel.visible = false
			shut = true
		if rivals_panel != null and rivals_panel.visible:
			rivals_panel.visible = false
			shut = true
		if shut:
			_sync_dimmer()
			_sync_coach()
			get_viewport().set_input_as_handled()
			return
		if _armed:
			_armed = false
			_refresh_hud()
			get_viewport().set_input_as_handled()
			return
		if match_root != null and match_root.visible and (_inspect != null or _selected != null):
			_clear_selection()
			_refresh_hud()
			get_viewport().set_input_as_handled()
		return
	if not _is_help_key(key):
		return
	_toggle_help()
	get_viewport().set_input_as_handled()


func _is_help_key(key: InputEventKey) -> bool:
	if key.keycode == KEY_H or key.keycode == KEY_QUESTION:
		return true
	if key.unicode == 63:
		return true
	return key.keycode == KEY_SLASH and key.shift_pressed


func _place_sheet(panel: Control, half_w: float) -> void:
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -half_w
	panel.offset_right = half_w
	panel.offset_top = 126.0
	panel.offset_bottom = -16.0


func _bar_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_FILL
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", INK)
	return label


func _on_city_changed() -> void:
	if _coach_step == 2 and city_panel != null and city_panel.showing_capital():
		_coach_advance()
	_refresh_hud()


func _on_tech_changed() -> void:
	if _coach_step == 3 and _coach_saw_tech:
		_coach_advance()
	_refresh_hud()


func _on_coach_skip() -> void:
	_coach_step = -1
	if coach != null:
		coach.visible = false


func _on_guide_requested() -> void:
	if state == null or match_root == null or not match_root.visible or state.match_over:
		return
	_coach_step = 0
	_coach_saw_tech = false
	_sync_dimmer()
	_sync_coach()


func _open_coach() -> void:
	_coach_step = 0
	_coach_saw_tech = false
	_sync_coach()


func _coach_advance() -> void:
	if _coach_step < 0:
		return
	_coach_step += 1
	if _coach_step >= COACH_TEXT.size():
		_coach_step = -1
	_sync_coach()


func _sync_coach() -> void:
	if coach == null:
		return
	var show := _coach_step >= 0 and state != null and match_root != null and match_root.visible
	if state != null and state.match_over:
		show = false
	if help_panel != null and help_panel.visible:
		show = false
	if confirm_root != null and confirm_root.visible:
		show = false
	if not show:
		coach.visible = false
		return
	coach.show_step(_coach_step, COACH_TEXT[_coach_step])
	_aim_coach()
	_sync_map_chrome()


func _aim_coach() -> void:
	if coach == null or not coach.visible or _coach_step < 0 or map == null:
		return
	coach.aim(_coach_point())


func _coach_point() -> Vector2:
	if _coach_step == 0:
		return map.hex_to_screen(_levy_pos())
	if _coach_step == 1:
		return map.hex_to_screen(_blue_hex())
	if _coach_step == 2:
		if city_panel != null and city_panel.visible and city_panel.showing_capital():
			return city_panel.guide_target().get_global_rect().get_center()
		return map.hex_to_screen(_capital_pos())
	if _coach_step == 3:
		if tech_panel != null and tech_panel.visible:
			return tech_panel.guide_target().get_global_rect().get_center()
		if tech_button != null:
			return tech_button.get_global_rect().get_center()
	if end_button != null and end_button.visible:
		return end_button.get_global_rect().get_center()
	return map.hex_to_screen(_capital_pos())


func _levy_pos() -> Vector2i:
	var fallback := _capital_pos()
	if state == null:
		return fallback
	for unit in state.units_of(0):
		if int(unit.hp) > 0 and str(unit.type_id) == "levy" and int(unit.moves_left) > 0:
			return unit.pos
	for unit in state.units_of(0):
		if int(unit.hp) > 0 and str(unit.type_id) == "levy":
			return unit.pos
	return fallback


func _blue_hex() -> Vector2i:
	var origin := _levy_pos()
	if _selected != null:
		origin = _selected.pos
	var best := origin
	var best_cost := -1
	for key in _reach_cost.keys():
		var cost := int(_reach_cost[key])
		if cost <= 0:
			continue
		if cost > best_cost:
			best = key
			best_cost = cost
	return best


func _idle_names() -> Array[String]:
	var names: Array[String] = []
	if state == null:
		return names
	for city in state.cities_of(0):
		if str(city.order) == "":
			names.append(str(city.name))
	return names


func _research_missing() -> bool:
	if state == null or state.match_over:
		return false
	if _unknown_techs().is_empty():
		return false
	var target := str(state.players[0]["researching"])
	return target == "" or not _Tech.is_tech(target)


func _ready_count() -> int:
	var count := 0
	if state == null:
		return 0
	for unit in state.units_of(0):
		if int(unit.hp) > 0 and int(unit.moves_left) > 0:
			count += 1
	return count


func _pending_summary() -> String:
	if state == null or state.match_over or state.active_player != 0:
		return ""
	var parts: Array[String] = []
	var idle := _idle_names().size()
	if idle == 1:
		parts.append("1 idle city")
	elif idle > 1:
		parts.append("%d idle cities" % idle)
	var moves := _ready_count()
	if moves == 1:
		parts.append("1 unit can move")
	elif moves > 1:
		parts.append("%d units can move" % moves)
	if _research_missing():
		parts.append("no research")
	return ", ".join(parts)


func _refresh_end_cue() -> void:
	if end_ring == null or end_note == null or end_button == null:
		return
	var summary := _pending_summary()
	var on := summary != "" and not end_button.disabled and end_button.visible
	end_ring.visible = on
	end_note.visible = on
	end_note.text = summary


func _hold_nearby() -> bool:
	if state == null:
		return false
	var origins: Array[Vector2i] = []
	for city in state.cities_of(0):
		origins.append(city.pos)
	for unit in state.units_of(0):
		if int(unit.hp) > 0:
			origins.append(unit.pos)
	for hold in state.hold_cities():
		if int(hold.owner) >= 0:
			continue
		if state.influence_of(0, int(hold.id)) >= 100:
			continue
		if not state.map.explored[0].has(hold.pos):
			continue
		for origin in origins:
			if _Hex.distance(origin, hold.pos) <= 4:
				return true
	return false


func _hint_options() -> Array:
	var out: Array = []
	if state.diplomacy != null:
		for rid in [1, 2]:
			if state.diplomacy.pair_state(0, rid) != "war":
				continue
			var who := "Marshal Kask" if rid == 1 else "Warden Marrow"
			out.append({"key": "war:%d" % rid, "text": "Rival %s has declared war" % who})
	var idle := _idle_names()
	if not idle.is_empty():
		out.append({
			"key": "idle:%s" % idle[0],
			"text": "%s has no order. Pick one." % idle[0],
		})
	if _research_missing():
		out.append({"key": "research", "text": "Pick a tech to research"})
	var moves := _ready_count()
	if moves > 0:
		var line := "%d units still have moves left" % moves
		if moves == 1:
			line = "1 unit still has moves left"
		out.append({"key": "moves", "text": line})
	if _hold_nearby():
		out.append({"key": "hold", "text": "A Harbor Hold is nearby: gift to befriend"})
	return out


func _consider_hints() -> void:
	if hint_banner == null or state == null:
		return
	if _shot_mode or state.match_over or state.active_player != 0 or match_root == null or not match_root.visible:
		hint_banner.visible = false
		_hint_key = ""
		return
	var options := _hint_options()
	if _hint_key != "":
		for opt in options:
			if str(opt["key"]) == _hint_key:
				hint_label.text = str(opt["text"])
				hint_banner.visible = true
				return
		_hint_key = ""
		hint_banner.visible = false
	for opt in options:
		var key := str(opt["key"])
		if int(_hint_shown.get(key, 0)) >= 2:
			continue
		if int(_hint_skip.get(key, -999)) == state.turn:
			continue
		_hint_key = key
		_hint_shown[key] = int(_hint_shown.get(key, 0)) + 1
		hint_label.text = str(opt["text"])
		hint_banner.visible = true
		return


func _dismiss_hint() -> void:
	if state != null and _hint_key != "":
		_hint_skip[_hint_key] = state.turn
	_hint_key = ""
	if hint_banner != null:
		hint_banner.visible = false
	_consider_hints()


func _attack_coord(coord: Vector2i) -> bool:
	for unit in _attack_units:
		if unit.pos == coord and int(unit.hp) > 0:
			return true
	for city in _attack_cities:
		if city.pos == coord and int(city.hp) > 0:
			return true
	return false


func _float_strike(pos: Vector2i, before_hp: int, after_hp: int, defender: bool) -> void:
	if map == null:
		return
	var lost := before_hp - maxi(after_hp, 0)
	if lost > 0:
		map.add_float(pos, "-%d HP" % lost, Color(1.0, 0.62, 0.45))
	if after_hp <= 0 and before_hp > 0:
		var line := "Defender destroyed" if defender else "Attacker destroyed"
		map.add_float(pos, line, Color(1.0, 0.88, 0.48))


func _sync_attack_card() -> void:
	if attack_card == null:
		return
	if state == null or _selected == null or match_root == null or not match_root.visible:
		attack_card.visible = false
		return
	if state.match_over or state.active_player != 0 or int(_selected.hp) <= 0:
		attack_card.visible = false
		return
	var coord := Vector2i.ZERO
	var armed_here := false
	var show := false
	if map != null and map.hovering() and _attack_coord(map.hover_hex()):
		coord = map.hover_hex()
		show = true
		armed_here = _armed and _armed_coord == coord
	elif _armed and _attack_coord(_armed_coord):
		coord = _armed_coord
		show = true
		armed_here = true
	if not show:
		attack_card.visible = false
		return
	var preview: Dictionary = state.preview_attack(int(_selected.id), coord)
	if not bool(preview.get("ok", false)):
		attack_card.visible = false
		return
	attack_title.text = str(preview.get("title", ""))
	attack_vs.visible = false
	var plain := _plain_bonus_lines(preview.get("modifiers", []))
	attack_mods.text = plain
	attack_mods.visible = plain != ""
	var dealt := int(preview["dealt"])
	var dealt_line := _about_line("They lose", dealt, int(preview["dealt_min"]), int(preview["dealt_max"]))
	if _would_destroy(coord, dealt):
		dealt_line += "\nThey would be destroyed."
	attack_dealt.text = dealt_line
	attack_taken.text = _about_line("You lose", int(preview["taken"]), int(preview["taken_min"]), int(preview["taken_max"]))
	if armed_here:
		attack_prompt.text = "Click the red hex again to strike."
		attack_prompt.add_theme_color_override("font_color", Color(1.0, 0.78, 0.32))
	else:
		attack_prompt.text = "Click the red hex once to preview, again to strike."
		attack_prompt.add_theme_color_override("font_color", Color(0.96, 0.90, 0.74))
	attack_card.visible = true
	var anchor: Vector2 = map.hex_to_screen(coord)
	_place_attack_card(anchor)


func _num(value: float) -> String:
	var tenths: float = snapped(value, 0.1)
	if is_equal_approx(tenths, round(tenths)):
		return str(int(round(tenths)))
	return "%.1f" % tenths


func _about_line(subject: String, expect: int, lo: int, hi: int) -> String:
	if lo == hi:
		return "%s about %d." % [subject, expect]
	return "%s about %d (%d–%d)." % [subject, expect, lo, hi]


func _would_destroy(coord: Vector2i, dealt: int) -> bool:
	if state == null or dealt <= 0:
		return false
	var unit = state.unit_at(coord)
	if unit != null and int(unit.hp) > 0:
		return dealt >= int(unit.hp)
	var city = state.city_at(coord)
	if city != null and int(city.hp) > 0:
		return dealt >= int(city.hp)
	return false


func _plain_bonus_lines(mods: Array) -> String:
	var lines: PackedStringArray = PackedStringArray()
	for raw in mods:
		var plain := _plain_bonus(str(raw))
		if plain != "":
			lines.append(plain)
	return "\n".join(lines)


func _plain_bonus(line: String) -> String:
	if line.begins_with("No terrain"):
		return ""
	if line.begins_with("Tech bonus"):
		return "Your training helps."
	if line.begins_with("Defender tech"):
		return "Their training helps."
	if line.begins_with("Coastal"):
		return "The strike comes from the coast."
	if line.begins_with("Ridge"):
		return "They hold the high ground."
	if line.begins_with("Ruins"):
		return "They hold the ruins."
	if line.begins_with("In the water"):
		return "They are in the water."
	if line.begins_with("Wall"):
		return "A wall stands in the way."
	return ""


func _place_attack_card(anchor: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var sz := attack_card.size
	if sz.y < 8.0:
		sz = attack_card.get_combined_minimum_size()
	var blocks: Array[Rect2] = [Rect2(anchor.x - 48.0, anchor.y - 60.0, 96.0, 116.0)]
	if _selected != null and map != null:
		var sel: Vector2 = map.hex_to_screen(_selected.pos)
		blocks.append(Rect2(sel.x - 48.0, sel.y - 60.0, 96.0, 116.0))
	var options: Array[Vector2] = [
		anchor + Vector2(70.0, -sz.y * 0.25),
		anchor + Vector2(-sz.x - 70.0, -sz.y * 0.25),
		anchor + Vector2(-sz.x * 0.5, -sz.y - 78.0),
		anchor + Vector2(-sz.x * 0.4, 84.0),
	]
	var pos := _clamp_card(options[0], sz, vp)
	var best := _card_overlap(pos, sz, blocks) + 1.0
	for cand in options:
		var trial := _clamp_card(cand, sz, vp)
		var overlap := _card_overlap(trial, sz, blocks)
		if overlap < best:
			best = overlap
			pos = trial
			if overlap <= 0.0:
				break
	attack_card.position = pos


func _clamp_card(pos: Vector2, sz: Vector2, vp: Vector2) -> Vector2:
	pos.x = clampf(pos.x, 8.0, maxf(8.0, vp.x - sz.x - 8.0))
	pos.y = clampf(pos.y, 70.0, maxf(70.0, vp.y - sz.y - 8.0))
	return pos


func _card_overlap(pos: Vector2, sz: Vector2, blocks: Array[Rect2]) -> float:
	var card := Rect2(pos, sz)
	var score := 0.0
	for block in blocks:
		if card.intersects(block):
			score += card.intersection(block).get_area()
	return score


func _show_end_confirm(idle: Array[String], research: bool) -> void:
	if confirm_root == null:
		_commit_end_turn()
		return
	var bits: Array[String] = []
	if idle.size() == 1:
		bits.append("%s is still idle" % idle[0])
	elif idle.size() > 1:
		bits.append("%d cities are still idle" % idle.size())
	if research:
		bits.append("no study is chosen")
	confirm_body.text = ", ".join(bits) + "."
	confirm_root.visible = true
	_sync_coach()


func _on_end_review() -> void:
	if confirm_root != null:
		confirm_root.visible = false
	var idle := _idle_names()
	if not idle.is_empty():
		for city in state.cities_of(0):
			if str(city.name) != idle[0]:
				continue
			_inspect = city
			_inspect_kind = "city"
			_selected = null
			_armed = false
			city_panel.show_city(state, city)
			map.center_on(city.pos)
			_refresh_hud()
			return
	if _research_missing():
		tech_panel.visible = true
		rivals_panel.visible = false
		help_panel.visible = false
		tech_panel.bind(state)
		if _coach_step == 3:
			_coach_saw_tech = true
		_sync_dimmer()
	_refresh_hud()


func _on_end_anyway() -> void:
	if confirm_root != null:
		confirm_root.visible = false
	_commit_end_turn()


func _build_chart() -> void:
	var center_button := Button.new()
	center_button.text = "Center on capital"
	center_button.tooltip_text = "Center on capital (C)"
	center_button.anchor_left = 0.0
	center_button.anchor_right = 0.0
	center_button.anchor_top = 1.0
	center_button.anchor_bottom = 1.0
	center_button.offset_left = 12
	center_button.offset_right = 214
	center_button.offset_top = -252
	center_button.offset_bottom = -214
	center_button.focus_mode = Control.FOCUS_NONE
	center_button.add_theme_font_size_override("font_size", 14)
	center_button.add_theme_color_override("font_color", Color(0.93, 0.95, 0.94))
	center_button.add_theme_stylebox_override("normal", _flat(Color(0.12, 0.16, 0.22, 0.94), 8))
	center_button.add_theme_stylebox_override("hover", _flat(Color(0.18, 0.24, 0.32, 0.96), 8))
	center_button.add_theme_stylebox_override("pressed", _flat(Color(0.08, 0.12, 0.16, 0.96), 8))
	center_button.pressed.connect(_on_center_capital)
	match_root.add_child(center_button)
	var chart = _Minimap.new()
	chart.name = "Minimap"
	chart.anchor_left = 0.0
	chart.anchor_right = 0.0
	chart.anchor_top = 1.0
	chart.anchor_bottom = 1.0
	chart.offset_left = 12
	chart.offset_right = 214
	chart.offset_top = -206
	chart.offset_bottom = -12
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.bind(map)
	match_root.add_child(chart)


func _on_center_capital() -> void:
	if map == null or state == null:
		return
	map.frame_wide(_capital_pos())


func _goal_text() -> String:
	if state == null or state.match_over or int(state.turn) > 1:
		return ""
	if int(state.active_player) != 0:
		return ""
	var city_name := "your city"
	for city in state.cities_of(0):
		if bool(city.is_capital):
			city_name = str(city.name)
			break
	var unit_name := "levy"
	for unit in state.units_of(0):
		if int(unit.hp) > 0:
			unit_name = _Unit.display_name(str(unit.type_id)).to_lower()
			break
	return "Move the %s, set %s's order, pick a study, then end the turn." % [unit_name, city_name]


func _apply_goal() -> void:
	if goal_label == null or top_bar == null:
		return
	var text := _goal_text()
	goal_label.text = text
	goal_label.visible = text != ""
	top_bar.offset_bottom = 118.0 if text != "" else 92.0


func _sync_map_chrome() -> void:
	var city_open: bool = city_panel != null and city_panel.visible
	var coach_on: bool = coach != null and coach.visible
	if map != null:
		map.set_suppress_tips(city_open or coach_on)
	if info_card == null:
		return
	if city_open and (dimmer == null or not dimmer.visible):
		info_card.visible = false


func _on_show_hold(pos: Vector2i) -> void:
	_sync_dimmer()
	if map == null:
		return
	map.frame_on(pos, 1.15, 24.0)


func _build_hint() -> void:
	hint_banner = PanelContainer.new()
	hint_banner.anchor_left = 0.5
	hint_banner.anchor_right = 0.5
	hint_banner.anchor_top = 0.0
	hint_banner.anchor_bottom = 0.0
	hint_banner.offset_left = -290
	hint_banner.offset_right = 290
	hint_banner.offset_top = 126
	hint_banner.offset_bottom = 168
	hint_banner.visible = false
	hint_banner.z_index = 11
	hint_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := _flat(Color(0.08, 0.07, 0.04, 0.94), 8)
	box.border_color = Color(0.93, 0.72, 0.28)
	box.border_width_left = 4
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	hint_banner.add_theme_stylebox_override("panel", box)
	match_root.add_child(hint_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	hint_banner.add_child(row)
	hint_label = Label.new()
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	row.add_child(hint_label)
	var dismiss := Button.new()
	dismiss.text = "×"
	dismiss.custom_minimum_size = Vector2(32, 32)
	dismiss.add_theme_font_size_override("font_size", 18)
	dismiss.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	dismiss.add_theme_stylebox_override("normal", _flat(Color(0.22, 0.16, 0.08), 6))
	dismiss.add_theme_stylebox_override("hover", _flat(Color(0.34, 0.24, 0.10), 6))
	dismiss.pressed.connect(_dismiss_hint)
	row.add_child(dismiss)


func _build_attack_card() -> void:
	attack_card = PanelContainer.new()
	attack_card.visible = false
	attack_card.z_index = 16
	attack_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	attack_card.custom_minimum_size = Vector2(248, 0)
	var box := _flat(Color(0.10, 0.05, 0.05, 0.96), 8)
	box.border_color = Color(0.95, 0.42, 0.28)
	box.set_border_width_all(1)
	box.border_width_left = 4
	attack_card.add_theme_stylebox_override("panel", box)
	match_root.add_child(attack_card)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	attack_card.add_child(col)
	attack_title = _attack_line(16, Color(0.98, 0.94, 0.90))
	attack_vs = _attack_line(14, Color(0.98, 0.86, 0.62))
	attack_mods = _attack_line(13, Color(0.86, 0.88, 0.84))
	attack_dealt = _attack_line(14, Color(0.98, 0.62, 0.48))
	attack_taken = _attack_line(14, Color(0.98, 0.78, 0.55))
	attack_prompt = _attack_line(14, Color(1.0, 0.82, 0.38))
	col.add_child(attack_title)
	col.add_child(attack_vs)
	col.add_child(attack_mods)
	col.add_child(attack_dealt)
	col.add_child(attack_taken)
	col.add_child(attack_prompt)


func _attack_line(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(232, 0)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_confirm() -> void:
	confirm_root = Control.new()
	confirm_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_root.visible = false
	confirm_root.z_index = 26
	confirm_root.mouse_filter = Control.MOUSE_FILTER_STOP
	match_root.add_child(confirm_root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.03, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_root.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := _flat(Color(0.08, 0.07, 0.05, 0.98), 12)
	box.border_color = Color(0.93, 0.72, 0.28)
	box.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", box)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	var title := Label.new()
	title.text = "End turn anyway?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86))
	col.add_child(title)
	confirm_body = Label.new()
	confirm_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm_body.add_theme_font_size_override("font_size", 16)
	confirm_body.add_theme_color_override("font_color", Color(0.90, 0.88, 0.80))
	col.add_child(confirm_body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	var review := Button.new()
	review.text = "Review"
	review.custom_minimum_size = Vector2(150, 44)
	review.add_theme_font_size_override("font_size", 16)
	review.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	review.add_theme_stylebox_override("normal", _flat(Color(0.20, 0.22, 0.26), 8))
	review.add_theme_stylebox_override("hover", _flat(Color(0.28, 0.30, 0.34), 8))
	review.pressed.connect(_on_end_review)
	buttons.add_child(review)
	var go := Button.new()
	go.text = "End turn"
	go.custom_minimum_size = Vector2(150, 44)
	go.add_theme_font_size_override("font_size", 16)
	go.add_theme_color_override("font_color", Color(0.14, 0.08, 0.03))
	go.add_theme_stylebox_override("normal", _flat(Color(0.86, 0.62, 0.18), 8))
	go.add_theme_stylebox_override("hover", _flat(Color(0.94, 0.72, 0.28), 8))
	go.pressed.connect(_on_end_anyway)
	buttons.add_child(go)


func _shot_directory() -> String:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg).strip_edges()
		if text.begins_with("--shot="):
			return text.substr(7).strip_edges()
	return ""


func _run_shots(dir_path: String) -> void:
	_shot_mode = true
	_defer_recap = true
	_apply_shot_viewport()
	DirAccess.make_dir_recursive_absolute(dir_path)
	var habit := "user://hw_shot_habits.json"
	var habit_abs := ProjectSettings.globalize_path(habit)
	if FileAccess.file_exists(habit_abs):
		DirAccess.remove_absolute(habit_abs)
	state = _State.new()
	state.auto_style = "trade"
	state.start_match(1001, habit)
	_seed_value = 1001
	_clear_selection()
	_toasts.clear()
	_feed_cursor = 0
	_reach_cost = {}
	_reach_parent = {}
	_attack_units = []
	_attack_cities = []
	title_root.visible = false
	match_root.visible = true
	city_panel.hide_panel()
	tech_panel.visible = false
	rivals_panel.visible = false
	recap_panel.hide_panel()
	help_panel.visible = false
	combat_popup.visible = false
	if hint_banner != null:
		hint_banner.visible = false
	map.bind_state(state)
	map.set_active(true)
	await get_tree().process_frame
	_close_shot_panels()
	_clear_selection()
	map.frame_wide(_capital_pos())
	_refresh_hud()
	_coach_step = 0
	_sync_coach()
	await _capture(dir_path, "08_tutorial.png")
	_coach_step = -1
	if coach != null:
		coach.visible = false
	_clear_selection()
	map.frame_wide(_capital_pos())
	_refresh_hud()
	map.preview_hover(Vector2i.ZERO, false)
	_log_shot_state("open")
	await _capture(dir_path, "01_map.png")
	var enemy_at := _plant_rival_beside()
	_arm_shot_unit()
	map.frame_territory(_capital_pos(), 200.0)
	_refresh_hud()
	_preview_shot_path()
	await _capture(dir_path, "02_selected.png")
	if enemy_at != Vector2i(999999, 999999):
		map.preview_hover(enemy_at, true)
	_sync_attack_card()
	await _capture(dir_path, "03_attack_preview.png")
	map.preview_hover(Vector2i.ZERO, false)
	if attack_card != null:
		attack_card.visible = false
	_unplant_rival()
	_clear_selection()
	var city = _shot_city()
	if city != null:
		city.order = "grow"
		city_panel.show_city(state, city)
		_inspect = city
		_inspect_kind = "city"
		_selected = null
	map.frame_territory(_capital_pos(), 120.0)
	_refresh_hud()
	await _capture(dir_path, "04_city.png")
	_close_shot_panels()
	if hint_banner != null:
		hint_banner.visible = false
	var guard := 0
	while not state.match_over and state.turn <= 18 and guard < 400:
		guard += 1
		state.run_ai_turn(state.active_player)
	_feed_cursor = maxi(0, state.event_feed.size() - 6)
	_clear_selection()
	_close_shot_panels()
	# Art-style test: a zoomed-out map so land, shallows and ocean can be judged together.
	map.frame_on(_capital_pos(), 0.72, 20.0)
	_refresh_hud()
	await _capture(dir_path, "09_wide.png")
	map.frame_territory(_capital_pos(), 100.0)
	tech_panel.visible = true
	tech_panel.bind(state)
	_sync_dimmer()
	_refresh_hud()
	await _capture(dir_path, "05_tech.png")
	tech_panel.visible = false
	rivals_panel.visible = true
	rivals_panel.bind(state)
	_sync_dimmer()
	_refresh_hud()
	await _capture(dir_path, "06_rivals.png")
	rivals_panel.visible = false
	tech_panel.visible = false
	_sync_dimmer()
	guard = 0
	while not state.match_over and guard < 500:
		guard += 1
		state.run_ai_turn(state.active_player)
	if not state.match_over:
		state.force_finish()
	_defer_recap = false
	_clear_selection()
	_feed_cursor = state.event_feed.size()
	_log_shot_state("end")
	_refresh_hud()
	await _capture(dir_path, "07_recap.png")
	print("SHOT OK")
	get_tree().quit(0)


func _apply_shot_viewport() -> void:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg).strip_edges()
		if not text.begins_with("--viewport="):
			continue
		var bits := text.substr(11).split("x")
		if bits.size() != 2 or not bits[0].is_valid_int() or not bits[1].is_valid_int():
			continue
		var root := get_tree().root
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(int(bits[0]), int(bits[1]))
		return


func _close_shot_panels() -> void:
	city_panel.hide_panel()
	tech_panel.visible = false
	rivals_panel.visible = false
	help_panel.visible = false
	if recap_panel != null:
		recap_panel.hide_panel()
	combat_popup.visible = false
	_sync_dimmer()


func _show_shot_idle_hint() -> void:
	if hint_banner == null or hint_label == null or state == null:
		return
	var names := _idle_names()
	if names.is_empty():
		hint_banner.visible = false
		return
	hint_label.text = "%s has no order. Pick one." % names[0]
	hint_banner.visible = true


## Drops a rival levy on a free hex beside the player's mover so the attack card can show.
func _plant_rival_beside() -> Vector2i:
	var none := Vector2i(999999, 999999)
	var mine = null
	for unit in state.units_of(0):
		if int(unit.hp) > 0 and int(unit.moves_left) > 0:
			mine = unit
			break
	if mine == null:
		return none
	var foe = null
	for unit in state.units:
		if int(unit.owner) != 0 and int(unit.hp) > 0:
			foe = unit
			break
	if foe == null:
		return none
	var spot := Vector2i.ZERO
	var found := false
	var prefer := ["land", "ridge", "ruins", "shallows", "ocean"]
	for terrain in prefer:
		for n in _Hex.neighbors(mine.pos):
			if state.unit_at(n) != null or state.city_at(n) != null:
				continue
			if not state.map.tiles.has(n):
				continue
			if str(state.map.terrain_at(n)) != terrain:
				continue
			spot = n
			found = true
			break
		if found:
			break
	if not found:
		return none
	_planted_unit = foe
	_planted_home = foe.pos
	foe.pos = spot
	state.refresh_vision()
	return spot


func _unplant_rival() -> void:
	if _planted_unit == null:
		return
	if state.unit_at(_planted_home) == null:
		_planted_unit.pos = _planted_home
	_planted_unit = null
	state.refresh_vision()


func _prepare_shot_view() -> void:
	_close_shot_panels()
	_arm_shot_unit()
	for city in state.cities_of(0):
		if not city.is_capital:
			city.order = "grow"
	map.frame_territory(_capital_pos(), 200.0)
	_refresh_hud()
	_preview_shot_path()


func _shot_focus() -> Vector2i:
	var owned: Array = state.cities_of(0)
	if not owned.is_empty():
		var sum := Vector2.ZERO
		for city in owned:
			sum += _Hex.axial_to_pixel(city.pos, 1.0)
		var avg := sum / float(owned.size())
		var best: Vector2i = owned[0].pos
		var best_d := 999999.0
		for city in owned:
			var d := _Hex.axial_to_pixel(city.pos, 1.0).distance_to(avg)
			if d < best_d:
				best_d = d
				best = city.pos
		return best
	for unit in state.units_of(0):
		return unit.pos
	return _capital_pos()


func _shot_city():
	for city in state.cities_of(0):
		if city.is_capital:
			return city
	var owned: Array = state.cities_of(0)
	if owned.is_empty():
		return null
	return owned[0]


func _log_shot_state(tag: String) -> void:
	var counts: Array[int] = []
	for pid in 3:
		counts.append(state.cities_of(pid).size())
	var mem1: Array = []
	var mem2: Array = []
	if state.diplomacy != null:
		mem1 = state.diplomacy.memory_of(1)
		mem2 = state.diplomacy.memory_of(2)
	print("SHOT %s turn=%d over=%s cities=%s units=%d explored=%d mem=%d/%d" % [
		tag,
		state.turn,
		str(state.match_over),
		str(counts),
		state.units_of(0).size(),
		state.map.explored[0].size(),
		mem1.size(),
		mem2.size(),
	])
	if state.match_over:
		print("SHOT result %s" % str(state.result.get("victory", "")))


func _capture(dir_path: String, file_name: String) -> void:
	for _frame in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path := dir_path.path_join(file_name)
	var err := image.save_png(path)
	print("SHOT saved %s err=%d %dx%d" % [path, err, image.get_width(), image.get_height()])


func _arm_shot_unit() -> void:
	_inspect = null
	_inspect_kind = ""
	_selected = null
	for unit in state.units_of(0):
		if int(unit.hp) > 0 and int(unit.moves_left) > 0:
			_selected = unit
			_inspect = unit
			_inspect_kind = "unit"
			return
	for unit in state.units_of(0):
		if int(unit.hp) > 0:
			_selected = unit
			_inspect = unit
			_inspect_kind = "unit"
			return


func _preview_shot_path() -> void:
	if map == null or _selected == null:
		return
	var best: Vector2i = _selected.pos
	var best_cost := -1
	var any := false
	var full: Vector2i = _selected.pos
	var full_ok := false
	for key in _reach_cost.keys():
		var coord := key as Vector2i
		if coord == _selected.pos:
			continue
		var cost := int(_reach_cost[key])
		if not any or cost > best_cost:
			any = true
			best = coord
			best_cost = cost
		if cost >= int(_selected.moves_left):
			full = coord
			full_ok = true
	# A reachable hex near the middle of the view, so the Move label is not under the bars.
	var vp := get_viewport().get_visible_rect().size
	var ideal := Vector2(vp.x * 0.48, vp.y * 0.40)
	var shown: Vector2i = best
	var shown_d := 1.0e9
	var found_mid := false
	for key in _reach_cost.keys():
		var coord := key as Vector2i
		if coord == _selected.pos:
			continue
		var screen: Vector2 = map.hex_to_screen(coord)
		if screen.y < 150.0 or screen.y > vp.y - 230.0:
			continue
		if screen.x < 360.0 or screen.x > vp.x - 40.0:
			continue
		var dist := screen.distance_to(ideal)
		if not found_mid or dist < shown_d:
			found_mid = true
			shown = coord
			shown_d = dist
	if found_mid:
		map.preview_hover(shown, true)
	elif full_ok:
		map.preview_hover(full, true)
	elif any:
		map.preview_hover(best, true)


func _build_info_card() -> void:
	info_card = PanelContainer.new()
	info_card.name = "SelectionCard"
	info_card.anchor_left = 0.27
	info_card.anchor_right = 0.64
	info_card.anchor_top = 1.0
	info_card.anchor_bottom = 1.0
	info_card.offset_top = -78.0
	info_card.offset_bottom = -12.0
	info_card.mouse_filter = Control.MOUSE_FILTER_STOP
	info_card.clip_contents = true
	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = Color(0.045, 0.06, 0.09, 1.0)
	_card_style.border_color = Color(0.48, 0.60, 0.68)
	_card_style.border_width_left = 4
	_card_style.border_width_top = 1
	_card_style.border_width_right = 1
	_card_style.border_width_bottom = 1
	_card_style.corner_radius_top_left = 12
	_card_style.corner_radius_top_right = 12
	_card_style.corner_radius_bottom_right = 12
	_card_style.corner_radius_bottom_left = 12
	_card_style.content_margin_left = 10
	_card_style.content_margin_right = 12
	_card_style.content_margin_top = 8
	_card_style.content_margin_bottom = 8
	info_card.add_theme_stylebox_override("panel", _card_style)
	match_root.add_child(info_card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_card.add_child(row)

	_card_frame = PanelContainer.new()
	_card_frame.custom_minimum_size = Vector2(78, 78)
	_card_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_frame.visible = false
	row.add_child(_card_frame)

	_card_portrait = TextureRect.new()
	_card_portrait.custom_minimum_size = Vector2(72, 72)
	_card_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_frame.add_child(_card_portrait)

	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 2)
	row.add_child(stack)

	_card_hint = _card_label(16, INK)
	_card_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_hint.text = "Click a unit or a city. Right-click or Esc clears it."
	stack.add_child(_card_hint)

	_card_detail = VBoxContainer.new()
	_card_detail.visible = false
	_card_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_detail.add_theme_constant_override("separation", 1)
	stack.add_child(_card_detail)

	_card_name = _card_label(20, Color(0.96, 0.97, 0.95))
	_card_owner = _card_label(14, Color(0.74, 0.80, 0.78))
	_card_detail.add_child(_card_name)
	_card_detail.add_child(_card_owner)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	_card_detail.add_child(hp_row)
	_card_hp_bar = ProgressBar.new()
	_card_hp_bar.min_value = 0.0
	_card_hp_bar.max_value = 1.0
	_card_hp_bar.value = 1.0
	_card_hp_bar.show_percentage = false
	_card_hp_bar.custom_minimum_size = Vector2(148, 12)
	_card_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.08, 0.09, 0.11)
	track.corner_radius_top_left = 3
	track.corner_radius_top_right = 3
	track.corner_radius_bottom_right = 3
	track.corner_radius_bottom_left = 3
	_card_hp_bar.add_theme_stylebox_override("background", track)
	hp_row.add_child(_card_hp_bar)
	_card_hp = _card_label(14, INK)
	_card_hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_row.add_child(_card_hp)

	_card_stats = _card_label(14, Color(0.88, 0.91, 0.88))
	_card_can = _card_label(13, Color(0.90, 0.80, 0.52))
	_card_actions = _card_label(15, INK)
	_card_actions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_detail.add_child(_card_stats)
	_card_detail.add_child(_card_can)
	_card_detail.add_child(_card_actions)


func _card_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


var _portrait_cache := {}


func _portrait(kind: String, pid: int = 0) -> Texture2D:
	var key := str(kind)
	if pid == 1 or pid == 2:
		var tagged := "%s_%d" % [kind, pid]
		if not _portrait_cache.has(tagged):
			_portrait_cache[tagged] = _quiet_tex("res://assets/portraits/%s.png" % tagged)
		if _portrait_cache[tagged] != null:
			return _portrait_cache[tagged]
	if _portrait_cache.has(key):
		return _portrait_cache[key]
	var tex := _quiet_tex("res://assets/portraits/%s.png" % key)
	_portrait_cache[key] = tex
	return tex


func _quiet_tex(path: String) -> Texture2D:
	var ctex := _ctex_path(path)
	if ctex != "" and FileAccess.file_exists(ctex):
		var res = load(path)
		if res is Texture2D:
			return res
	var abs := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs):
		return null
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(abs)) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _ctex_path(path: String) -> String:
	var sidecar := path + ".import"
	if not FileAccess.file_exists(sidecar):
		return ""
	var text := FileAccess.get_file_as_string(sidecar)
	var marker := "path=\""
	var at := text.find(marker)
	if at < 0:
		return ""
	var rest := text.substr(at + marker.length())
	var end := rest.find("\"")
	if end < 0:
		return ""
	return rest.substr(0, end)


func _flat(bg: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box
