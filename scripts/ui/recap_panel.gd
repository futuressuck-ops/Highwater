extends PanelContainer

## End of match. Result, a stats table, and what the rivals learned.

signal play_again
signal back_to_title

var _body: VBoxContainer
var _stamp := ""


func _ready() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.07, 0.10, 0.98)
	box.border_color = Color(0.55, 0.44, 0.18)
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 14
	box.corner_radius_top_right = 14
	box.corner_radius_bottom_right = 14
	box.corner_radius_bottom_left = 14
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 16
	box.content_margin_bottom = 16
	add_theme_stylebox_override("panel", box)
	clip_contents = true

	var shell := VBoxContainer.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_theme_constant_override("separation", 8)
	add_child(shell)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)

	var again := Button.new()
	again.text = "Play Again"
	again.custom_minimum_size = Vector2(0, 52)
	again.add_theme_font_size_override("font_size", 22)
	var ink := Color(0.10, 0.08, 0.04)
	again.add_theme_color_override("font_color", ink)
	again.add_theme_color_override("font_hover_color", ink)
	again.add_theme_stylebox_override("normal", _button_face(Color(0.93, 0.78, 0.36)))
	again.add_theme_stylebox_override("hover", _button_face(Color(0.98, 0.86, 0.48)))
	again.add_theme_stylebox_override("pressed", _button_face(Color(0.72, 0.56, 0.18)))
	again.pressed.connect(func() -> void: play_again.emit())
	shell.add_child(again)

	var back := Button.new()
	back.text = "Return to title"
	back.custom_minimum_size = Vector2(0, 40)
	back.add_theme_font_size_override("font_size", 16)
	back.add_theme_color_override("font_color", Color(0.90, 0.92, 0.90))
	back.add_theme_color_override("font_hover_color", Color(0.96, 0.96, 0.94))
	back.add_theme_stylebox_override("normal", _button_face(Color(0.16, 0.20, 0.26)))
	back.add_theme_stylebox_override("hover", _button_face(Color(0.24, 0.28, 0.34)))
	back.add_theme_stylebox_override("pressed", _button_face(Color(0.10, 0.12, 0.16)))
	back.pressed.connect(func() -> void: back_to_title.emit())
	shell.add_child(back)
	visible = false


func show_result(next_state) -> void:
	visible = true
	if next_state == null:
		return
	var result: Dictionary = next_state.result
	var stamp := "%s:%s:%s" % [
		str(result.get("seed", "")),
		str(result.get("victory", "")),
		str(result.get("turns", "")),
	]
	if stamp == _stamp:
		return
	_stamp = stamp
	_fill(next_state)


func hide_panel() -> void:
	visible = false
	_stamp = ""


func _fill(state) -> void:
	_clear(_body)
	var result: Dictionary = state.result
	var kind := str(result.get("victory", "score"))
	var winner := str(result.get("winner_name", "Someone"))
	var turns := int(result.get("turns", state.turn))
	var you := winner == "You" and kind != "defeat"
	var banner := "Victory" if you else "Defeat"
	var type_name := "Score"
	var line := ""
	match kind:
		"conquest":
			type_name = "Conquest"
			line = "You hold every capital." if you else "%s holds every capital." % winner
		"trade":
			type_name = "Trade"
			line = "You reach the trade mark." if you else "%s reaches the trade mark." % winner
		"defeat":
			type_name = "Last city lost"
			line = "Your last city is gone. %s remains." % winner
		_:
			type_name = "Score"
			line = "The eightieth turn falls. You lead the score." if you else "The eightieth turn falls. %s leads the score." % winner
	var banner_color := Color(0.95, 0.84, 0.42) if you else Color(0.92, 0.42, 0.38)
	var heading := _label(banner, 40, banner_color)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(heading)
	var type_label := _label("%s    ·    Turn %d" % [type_name, turns], 26, Color(0.94, 0.95, 0.93))
	type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(type_label)
	var detail := _label(line, 18, Color(0.82, 0.86, 0.84))
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(detail)

	_body.add_child(_table(result, winner))
	_body.add_child(_learned(result))


func _table(result: Dictionary, winner: String) -> Control:
	var grid := GridContainer.new()
	grid.columns = 8
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	var headers := ["Player", "Cities", "Techs", "Trade", "Kills", "Losses", "Holds", "Score"]
	for i in headers.size():
		var header := _cell(headers[i], 14, Color(0.86, 0.74, 0.40), i == 0)
		grid.add_child(header)
	var roster: Array = result.get("players", [])
	var scores: Array = result.get("scores", [])
	for row in roster:
		var pid := int(row.get("id", -1))
		var name := str(row.get("name", "Someone"))
		var cities := int(row.get("cities", 0))
		var techs: Array = row.get("techs", [])
		var trade := int(row.get("trade_score", 0))
		var kills := int(row.get("kills", 0))
		var losses := int(row.get("losses", 0))
		var holds := int(row.get("befriended_holds", 0))
		var score := 0
		if pid >= 0 and pid < scores.size():
			score = int(scores[pid])
		var ink := Color(0.90, 0.92, 0.90)
		if name == winner:
			ink = Color(0.98, 0.88, 0.48)
		elif cities <= 0:
			ink = Color(0.62, 0.64, 0.62)
		var values: Array[String] = [
			name,
			str(cities),
			str(techs.size()),
			str(trade),
			str(kills),
			str(losses),
			str(holds),
			str(score),
		]
		for i in values.size():
			grid.add_child(_cell(values[i], 15, ink, i == 0))
	return grid


func _learned(result: Dictionary) -> Control:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.16, 0.12, 0.06)
	box.border_color = Color(0.93, 0.78, 0.36)
	box.border_width_left = 6
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 8
	box.corner_radius_top_right = 8
	box.corner_radius_bottom_right = 8
	box.corner_radius_bottom_left = 8
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	var header := _label("WHAT THEY LEARNED", 26, Color(0.96, 0.84, 0.40))
	col.add_child(header)
	var lines: Array = result.get("learned_lines", [])
	if lines.is_empty():
		lines = result.get("learned", [])
	if lines.is_empty():
		col.add_child(_wrap("The rivals are still learning the shape of your wars.", 18, Color(0.94, 0.92, 0.86)))
	else:
		for entry in lines:
			col.add_child(_wrap("·  %s" % str(entry), 18, Color(0.96, 0.94, 0.88)))
	var next := _wrap("Play again and the next match opens on this.", 15, Color(0.78, 0.72, 0.58))
	col.add_child(next)
	return card


func _cell(text: String, size: int, color: Color, name_col: bool) -> Label:
	var label := _label(text, size, color)
	if name_col:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.custom_minimum_size = Vector2(168, 0)
	else:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button_face(bg: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.corner_radius_top_left = 8
	box.corner_radius_top_right = 8
	box.corner_radius_bottom_right = 8
	box.corner_radius_bottom_left = 8
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _wrap(text: String, size: int, color: Color) -> Label:
	var label := _label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _clear(node: Node) -> void:
	for kid in node.get_children():
		node.remove_child(kid)
		kid.free()
