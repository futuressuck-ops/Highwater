extends PanelContainer

## Rival cards, their memory, and the Harbor Holds.
## Actions call the player_* API and keep the spoken reply on the card.

signal changed
signal closed
signal show_on_map(pos: Vector2i)

var _state
var _body: VBoxContainer
var _holds: VBoxContainer
var _scroll: ScrollContainer
var _reply := {1: "", 2: ""}
var _hold_note := ""


func _ready() -> void:
	var shell := _shell(Color(0.10, 0.07, 0.08, 0.98))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	shell.add_child(head)
	var title := _label("Rivals", 26, Color(0.97, 0.93, 0.90))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	var close := _close_button()
	close.custom_minimum_size = Vector2(108, 36)
	head.add_child(close)
	var blurb := _label("They keep the tally. Trust thins. A broken oath does not.", 14, Color(0.78, 0.70, 0.68))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(blurb)
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = Color(0.74, 0.28, 0.26)
	shell.add_child(rule)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.custom_minimum_size = Vector2(0, 80)
	_style_scroll(_scroll)
	shell.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)

	_holds = VBoxContainer.new()
	_holds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_holds.add_theme_constant_override("separation", 4)
	visible = false


func bind(next_state) -> void:
	if next_state != _state:
		_reply = {1: "", 2: ""}
		_hold_note = ""
	_state = next_state
	refresh()


func refresh() -> void:
	if _body == null:
		return
	if _holds.get_parent() == _body:
		_body.remove_child(_holds)
	_clear(_body)
	_clear(_holds)
	if _state == null:
		_body.add_child(_label("No match.", 16, Color(0.90, 0.86, 0.84)))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(row)
	row.add_child(_rival_card(1))
	row.add_child(_rival_card(2))
	_body.add_child(_holds)
	_fill_holds()


func _rival_card(rid: int) -> Control:
	var meta := _meta(rid)
	var view: Dictionary = _state.diplomacy_view(rid)
	var accent: Color = meta["accent"]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(Color(0.14, 0.10, 0.11), accent, 5, 8))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	head.add_child(_badge(str(meta["mark"]), accent))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	var leader := _label(_state.player_name(rid), 18, Color(0.98, 0.95, 0.93))
	leader.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(leader)
	var sub := _label("%s   ·   %s" % [str(meta["faction"]), str(meta["personality"])], 13, accent.lightened(0.25))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(sub)
	var state_name := str(view.get("state", "peace"))
	if _state.is_eliminated(rid):
		state_name = "gone"
	head.add_child(_state_chip(state_name))

	var trust := float(view.get("trust", 0.0))
	var grudge := float(view.get("grudge", 0.0))
	col.add_child(_meter("Trust", trust, Color(0.38, 0.76, 0.68)))
	col.add_child(_meter("Grudge", grudge, Color(0.84, 0.30, 0.26)))
	if grudge > 60.0 and not _state.is_eliminated(rid):
		col.add_child(_label("Grudge is high. Deals will be refused.", 13, Color(0.95, 0.62, 0.52)))

	var answer := str(_reply.get(rid, ""))
	var latest := str(view.get("last_dialogue", ""))
	var spoken := answer if answer != "" else latest
	var caption := "Their answer" if answer != "" else "Latest word"
	col.add_child(_quote(caption, spoken, answer != ""))

	col.add_child(_label("Remembers", 12, Color(0.70, 0.64, 0.62)))
	var memory: Array = view.get("memory", [])
	if memory.is_empty():
		col.add_child(_wrap_label("No mark against you yet.", 13, Color(0.78, 0.74, 0.72)))
	else:
		var start := maxi(0, memory.size() - 2)
		for i in range(start, memory.size()):
			col.add_child(_wrap_label(str(memory[i]), 12, Color(0.88, 0.84, 0.80)))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	col.add_child(grid)
	var locked := _actions_locked(rid)
	grid.add_child(_action("Propose pact", rid, "pact", Color(0.14, 0.32, 0.34), locked))
	grid.add_child(_action("Gift 20 trade", rid, "gift", Color(0.36, 0.26, 0.12), locked))
	grid.add_child(_action("Trade deal", rid, "trade", Color(0.18, 0.24, 0.34), locked))
	grid.add_child(_action("Declare war", rid, "war", Color(0.46, 0.14, 0.16), locked))
	return card


func _fill_holds() -> void:
	var stock := int(_state.players[0]["trade_stock"])
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	_holds.add_child(head)
	head.add_child(_label("Harbor Holds", 18, Color(0.96, 0.86, 0.48)))
	var hint := "A gift spends %d from the trade stockpile (you have %d)." % [
		int(_state.GIFT_COST), stock,
	]
	var hint_label := _label(hint, 13, Color(0.80, 0.76, 0.66))
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(hint_label)
	if _hold_note != "":
		_holds.add_child(_wrap_label(_hold_note, 14, Color(0.98, 0.90, 0.62)))
	var holds := _hold_rows()
	if holds.is_empty():
		_holds.add_child(_wrap_label("No Harbor Hold stands.", 14, Color(0.86, 0.82, 0.74)))
		return
	for hold in holds:
		_holds.add_child(_hold_row(hold))


func _hold_row(hold) -> Control:
	var gold := Color(0.93, 0.76, 0.28)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(Color(0.16, 0.13, 0.08), gold, 4, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var name := _label(str(hold.name), 16, Color(0.98, 0.92, 0.72))
	name.custom_minimum_size = Vector2(150, 0)
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name)
	var live := bool(hold.is_hold) and int(hold.owner) < 0
	if not live:
		var owner := "a rival"
		if int(hold.owner) >= 0:
			owner = _state.player_name(int(hold.owner))
		var held := _label("Held by %s" % owner, 14, Color(0.86, 0.80, 0.70))
		held.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		held.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(held)
		return card
	var you: int = _state.influence_of(0, hold.id)
	var kask: int = _state.influence_of(1, hold.id)
	var marrow: int = _state.influence_of(2, hold.id)
	var progress := "%d/100 to befriend" % you
	if kask > 0 or marrow > 0:
		progress += "    Kask %d    Marrow %d" % [kask, marrow]
	if you >= 100:
		progress = "Befriended"
	elif _state.was_hold_struck(0, hold.id):
		progress += "    Struck"
	var nums := _label(progress, 14, Color(0.90, 0.86, 0.74))
	nums.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nums.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(nums)
	var gift := Button.new()
	gift.text = "Gift %d" % int(_state.GIFT_COST)
	gift.custom_minimum_size = Vector2(96, 32)
	gift.add_theme_font_size_override("font_size", 15)
	var ink := Color(0.16, 0.10, 0.04)
	gift.add_theme_color_override("font_color", ink)
	gift.add_theme_color_override("font_hover_color", ink)
	gift.add_theme_color_override("font_disabled_color", Color(0.55, 0.48, 0.36))
	gift.add_theme_stylebox_override("normal", _flat(gold, Color(0.62, 0.46, 0.12)))
	gift.add_theme_stylebox_override("hover", _flat(gold.lightened(0.1), Color(0.72, 0.54, 0.16)))
	gift.add_theme_stylebox_override("pressed", _flat(gold.darkened(0.12), Color(0.48, 0.34, 0.08)))
	gift.add_theme_stylebox_override("disabled", _flat(Color(0.28, 0.24, 0.16), Color(0.36, 0.30, 0.18)))
	gift.disabled = you >= 100 or bool(_state.match_over) or int(_state.active_player) != 0
	gift.pressed.connect(_on_hold_gift.bind(hold.id, str(hold.name)))
	row.add_child(gift)
	var show := Button.new()
	show.text = "Show on map"
	show.custom_minimum_size = Vector2(118, 32)
	show.add_theme_font_size_override("font_size", 14)
	show.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	show.add_theme_color_override("font_hover_color", Color(0.98, 0.98, 0.96))
	show.add_theme_stylebox_override("normal", _flat(Color(0.22, 0.20, 0.16), Color(0.46, 0.38, 0.18)))
	show.add_theme_stylebox_override("hover", _flat(Color(0.30, 0.26, 0.18), Color(0.56, 0.46, 0.20)))
	show.add_theme_stylebox_override("pressed", _flat(Color(0.16, 0.14, 0.10), Color(0.36, 0.28, 0.12)))
	show.pressed.connect(_on_show_hold.bind(hold.pos))
	row.add_child(show)
	return card


func _on_show_hold(pos: Vector2i) -> void:
	visible = false
	show_on_map.emit(pos)
	closed.emit()


func _on_hold_gift(hold_id: int, hold_name: String) -> void:
	if _state == null or _state.match_over or int(_state.active_player) != 0:
		return
	var ok: bool = _state.gift_hold(0, hold_id)
	if ok:
		var now: int = _state.influence_of(0, hold_id)
		if now >= 100:
			_hold_note = "%s welcomes you." % hold_name
		else:
			_hold_note = "%s takes the gift. Influence %d." % [hold_name, now]
	elif int(_state.players[0]["trade_stock"]) < int(_state.GIFT_COST):
		_hold_note = "Not enough trade for %s." % hold_name
	else:
		_hold_note = "%s does not take the gift." % hold_name
	call_deferred("_finish_action")


func _on_action(rid: int, kind: String) -> void:
	if _state == null or _actions_locked(rid):
		return
	var res: Dictionary = {}
	match kind:
		"pact":
			res = _state.player_propose_pact(rid)
		"gift":
			res = _state.player_gift(rid, 20)
		"trade":
			res = _state.player_trade_deal(rid)
		"war":
			res = _state.player_declare_war(rid)
	_reply[rid] = _reply_text(res)
	call_deferred("_finish_action")


func _reply_text(res: Dictionary) -> String:
	var line := str(res.get("line", ""))
	if line != "":
		return line
	var reason := str(res.get("reason", ""))
	if reason == "funds":
		return "You do not have 20 trade to send."
	if reason == "once":
		return "That offer was already made this match."
	if reason == "invalid":
		return "There is no one left to answer."
	if bool(res.get("already", false)) and str(res.get("state", "")) == "war":
		return "You are already at war."
	if str(res.get("state", "")) == "pact" and not bool(res.get("accepted", false)):
		return "A pact already holds."
	if str(res.get("state", "")) == "war" and not bool(res.get("ok", false)):
		return "They will not deal while you are at war."
	if bool(res.get("accepted", false)) or bool(res.get("ok", false)):
		return "They accept."
	return "They give no answer."


func _actions_locked(rid: int) -> bool:
	if _state == null or bool(_state.match_over) or int(_state.active_player) != 0:
		return true
	if _state.is_eliminated(rid) or _state.is_eliminated(0):
		return true
	return false


func _hold_rows() -> Array:
	var rows: Array = []
	var seen := {}
	for hold in _state.hold_cities():
		seen[hold.id] = true
		rows.append(hold)
	for city in _state.cities:
		if seen.has(city.id):
			continue
		if not _state.HOLD_NAMES.has(str(city.name)):
			continue
		rows.append(city)
	return rows


func _meta(rid: int) -> Dictionary:
	if rid == 1:
		return {
			"faction": "Highwatch",
			"personality": "Honorable Warlord",
			"mark": "K",
			"accent": Color(0.82, 0.24, 0.28),
		}
	return {
		"faction": "Cairn Reach",
		"personality": "Paranoid Builder",
		"mark": "M",
		"accent": Color(0.93, 0.66, 0.22),
	}


func _badge(mark: String, accent: Color) -> Control:
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(40, 40)
	var box := StyleBoxFlat.new()
	box.bg_color = accent
	box.corner_radius_top_left = 20
	box.corner_radius_top_right = 20
	box.corner_radius_bottom_right = 20
	box.corner_radius_bottom_left = 20
	badge.add_theme_stylebox_override("panel", box)
	var letter := _label(mark, 18, Color(0.12, 0.05, 0.05))
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	letter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	badge.add_child(letter)
	return badge


func _state_chip(state_name: String) -> Control:
	var chip := PanelContainer.new()
	var bg := Color(0.16, 0.36, 0.34)
	var ink := Color(0.78, 0.94, 0.88)
	var text := "Peace"
	if state_name == "war":
		bg = Color(0.48, 0.12, 0.14)
		ink = Color(1.0, 0.86, 0.82)
		text = "War"
	elif state_name == "pact":
		bg = Color(0.16, 0.26, 0.46)
		ink = Color(0.82, 0.88, 1.0)
		text = "Pact"
	elif state_name == "gone":
		bg = Color(0.22, 0.20, 0.20)
		ink = Color(0.75, 0.72, 0.70)
		text = "Gone"
	chip.add_theme_stylebox_override("panel", _flat(bg, bg.lightened(0.1)))
	var label := _label(text, 13, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(label)
	return chip


func _meter(caption: String, value: float, fill: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name := _label(caption, 13, Color(0.78, 0.74, 0.72))
	name.custom_minimum_size = Vector2(62, 0)
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(value, 0.0, 100.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(80, 16)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.08, 0.07, 0.08)
	back.corner_radius_top_left = 4
	back.corner_radius_top_right = 4
	back.corner_radius_bottom_right = 4
	back.corner_radius_bottom_left = 4
	var front := StyleBoxFlat.new()
	front.bg_color = fill
	front.corner_radius_top_left = 4
	front.corner_radius_top_right = 4
	front.corner_radius_bottom_right = 4
	front.corner_radius_bottom_left = 4
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", front)
	row.add_child(bar)
	var num := _label(str(int(round(value))), 13, fill.lightened(0.15))
	num.custom_minimum_size = Vector2(32, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(num)
	return row


func _quote(caption: String, line: String, fresh: bool) -> Control:
	var box := PanelContainer.new()
	var edge := Color(0.93, 0.78, 0.38) if fresh else Color(0.42, 0.32, 0.30)
	var bg := Color(0.20, 0.14, 0.10) if fresh else Color(0.08, 0.07, 0.08)
	var quote_box := _box(bg, edge, 3, 6)
	quote_box.content_margin_top = 4
	quote_box.content_margin_bottom = 4
	box.add_theme_stylebox_override("panel", quote_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	box.add_child(col)
	col.add_child(_label(caption, 12, Color(0.72, 0.66, 0.58)))
	var shown := line if line != "" else "Nothing said yet."
	var ink := Color(0.98, 0.92, 0.78) if fresh else Color(0.90, 0.86, 0.80)
	col.add_child(_wrap_label(shown, 15, ink))
	return box


func _action(text: String, rid: int, kind: String, bg: Color, locked: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 32)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	var ink := Color(0.96, 0.94, 0.92)
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", ink)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.50, 0.48))
	button.add_theme_stylebox_override("normal", _flat(bg, bg.lightened(0.12)))
	button.add_theme_stylebox_override("hover", _flat(bg.lightened(0.08), bg.lightened(0.2)))
	button.add_theme_stylebox_override("pressed", _flat(bg.darkened(0.1), bg))
	button.add_theme_stylebox_override("disabled", _flat(bg.darkened(0.28), bg.darkened(0.2)))
	button.add_theme_stylebox_override("focus", _flat(bg, bg.lightened(0.2)))
	button.disabled = locked
	button.pressed.connect(_on_action.bind(rid, kind))
	return button


func _style_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(12, 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.08, 0.06, 0.07, 0.9)
	track.set_corner_radius_all(4)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.78, 0.58, 0.54)
	grab.set_corner_radius_all(4)
	grab.content_margin_left = 2
	grab.content_margin_right = 2
	var hi := grab.duplicate()
	hi.bg_color = Color(0.92, 0.74, 0.68)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", hi)
	bar.add_theme_stylebox_override("grabber_pressed", hi)


func _close_button() -> Button:
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 46)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_color_override("font_color", Color(0.96, 0.93, 0.92))
	close.add_theme_color_override("font_hover_color", Color(0.96, 0.93, 0.92))
	close.add_theme_stylebox_override("normal", _flat(Color(0.32, 0.16, 0.16), Color(0.48, 0.24, 0.22)))
	close.add_theme_stylebox_override("hover", _flat(Color(0.42, 0.22, 0.20), Color(0.58, 0.30, 0.26)))
	close.add_theme_stylebox_override("pressed", _flat(Color(0.22, 0.10, 0.10), Color(0.32, 0.16, 0.14)))
	close.pressed.connect(_on_close)
	return close


func _finish_action() -> void:
	changed.emit()


func _on_close() -> void:
	visible = false
	closed.emit()


func _shell(bg: Color) -> VBoxContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color(0.42, 0.22, 0.22)
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 12
	box.corner_radius_top_right = 12
	box.corner_radius_bottom_right = 12
	box.corner_radius_bottom_left = 12
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 14
	box.content_margin_bottom = 14
	add_theme_stylebox_override("panel", box)
	clip_contents = true
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)
	return vbox


func _box(bg: Color, edge: Color, border: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.border_width_left = border
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _flat(bg: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 6
	box.corner_radius_top_right = 6
	box.corner_radius_bottom_right = 6
	box.corner_radius_bottom_left = 6
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _wrap_label(text: String, size: int, color: Color) -> Label:
	var label := _label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _clear(node: Node) -> void:
	for kid in node.get_children():
		node.remove_child(kid)
		kid.free()
