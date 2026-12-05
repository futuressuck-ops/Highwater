extends PanelContainer

## Seven studies. Click an open card to set the current research.

const _Tech = preload("res://scripts/core/tech.gd")

const EFFECTS := {
	"surveying": "+1 vision for cities and units.",
	"farming": "+1 food in every city.",
	"hulls": "Unlocks the Skiff. Embarking costs less.",
	"mustering": "Levies cost less and fight at +1.",
	"masonry": "A city can raise a wall.",
	"smithing": "Unlocks the Marine.",
	"markets": "+25% trade income.",
}

signal changed
signal closed

var _state
var _points: Label
var _cards := {}


func _ready() -> void:
	var shell := _shell(Color(0.06, 0.09, 0.13, 0.98))
	var title := _label("Studies", 26, Color(0.94, 0.95, 0.93))
	shell.add_child(title)
	var blurb := _label("One study at a time. Banked points carry over if you switch.", 14, Color(0.72, 0.78, 0.76))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(blurb)
	_points = _label("No match.", 15, Color(0.93, 0.86, 0.55))
	_points.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(_points)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	for tech_id in _Tech.IDS:
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_on_pick.bind(tech_id))
		_cards[tech_id] = button
		list.add_child(button)
		_paint(button, "available")

	shell.add_child(_close_button())
	visible = false
	refresh()


func bind(next_state) -> void:
	_state = next_state
	refresh()


func guide_target() -> Control:
	for tech_id in _Tech.IDS:
		var button: Button = _cards.get(tech_id)
		if button != null and not button.disabled:
			return button
	return self


func refresh() -> void:
	if _points == null:
		return
	if _state == null:
		_points.text = "No match."
		return
	var known: Array = _state.players[0]["techs"]
	var pool := int(_state.players[0]["research"])
	var next_cost := _Tech.cost_for_known(known.size())
	var current := str(_state.players[0]["researching"])
	if known.size() >= _Tech.IDS.size():
		_points.text = "Every study is finished. Banked points %d." % pool
	elif current == "" or not _Tech.is_tech(current):
		_points.text = "Banked %d    Next cost %d    Now: choose one" % [pool, next_cost]
	else:
		_points.text = "Banked %d    Next cost %d    Now: %s" % [pool, next_cost, _Tech.display_name(current)]
	var locked := bool(_state.match_over) or int(_state.active_player) != 0
	for tech_id in _Tech.IDS:
		var button: Button = _cards[tech_id]
		var status := _status(tech_id)
		var effect := str(EFFECTS.get(tech_id, ""))
		var footer := _footer(tech_id, status, pool)
		button.text = "%s — %s\n%s" % [_Tech.display_name(tech_id), effect, footer]
		button.disabled = locked or status == "done"
		_paint(button, status)


func _status(tech_id: String) -> String:
	if _state.knows(0, tech_id):
		return "done"
	if str(_state.players[0]["researching"]) == tech_id:
		return "researching"
	return "available"


func _footer(tech_id: String, status: String, pool: int) -> String:
	var known: Array = _state.players[0]["techs"]
	var at := known.find(tech_id)
	if at < 0:
		at = known.size()
	var cost := _Tech.cost_for_known(at)
	if status == "done":
		return "Done  ·  cost %d" % cost
	if status == "researching":
		return "Researching  ·  %d/%d" % [pool, cost]
	return "Available  ·  cost %d" % cost


func _on_pick(tech_id: String) -> void:
	if _state == null or _state.match_over or int(_state.active_player) != 0:
		return
	if _state.knows(0, tech_id):
		return
	_state.players[0]["researching"] = tech_id
	changed.emit()
	refresh()


func _paint(button: Button, status: String) -> void:
	var bg := Color(0.16, 0.20, 0.26)
	var edge := Color(0.28, 0.36, 0.44)
	var ink := Color(0.94, 0.95, 0.93)
	if status == "done":
		bg = Color(0.12, 0.22, 0.16)
		edge = Color(0.42, 0.70, 0.48)
		ink = Color(0.78, 0.90, 0.80)
	elif status == "researching":
		bg = Color(0.28, 0.22, 0.10)
		edge = Color(0.93, 0.78, 0.32)
		ink = Color(0.98, 0.92, 0.72)
	var normal := _card(bg, edge)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _card(bg.lightened(0.08), edge))
	button.add_theme_stylebox_override("pressed", _card(bg.darkened(0.08), edge))
	button.add_theme_stylebox_override("disabled", _card(bg.darkened(0.12), edge.darkened(0.15)))
	button.add_theme_stylebox_override("focus", _card(bg, edge))
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", ink)
	button.add_theme_color_override("font_disabled_color", ink.darkened(0.18))


func _close_button() -> Button:
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 46)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	close.add_theme_color_override("font_hover_color", Color(0.94, 0.95, 0.93))
	close.add_theme_stylebox_override("normal", _card(Color(0.18, 0.22, 0.28), Color(0.28, 0.34, 0.40)))
	close.add_theme_stylebox_override("hover", _card(Color(0.26, 0.30, 0.36), Color(0.40, 0.48, 0.54)))
	close.add_theme_stylebox_override("pressed", _card(Color(0.12, 0.14, 0.18), Color(0.22, 0.26, 0.30)))
	close.pressed.connect(_on_close)
	return close


func _on_close() -> void:
	visible = false
	closed.emit()


func _shell(bg: Color) -> VBoxContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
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


func _card(bg: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.border_width_left = 6
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 8
	box.corner_radius_top_right = 8
	box.corner_radius_bottom_right = 8
	box.corner_radius_bottom_left = 8
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
