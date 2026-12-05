extends PanelContainer

## Own-city orders. Tech-gated orders stay visible and say why they are locked.

const _Cities = preload("res://scripts/core/cities.gd")

const ORDERS: Array = [
	["grow", "Grow"],
	["fair", "Trade Fair"],
	["levy", "Train Levy"],
	["skiff", "Train Skiff"],
	["marine", "Train Marine"],
	["wall", "Build Wall"],
	["found", "Found Settlement"],
]

signal changed

var _state
var _city
var _name: Label
var _pop: Label
var _yields: Label
var _order: Label
var _buttons := {}


func _ready() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.13, 1.0)
	box.corner_radius_top_left = 10
	box.corner_radius_top_right = 10
	box.corner_radius_bottom_right = 10
	box.corner_radius_bottom_left = 10
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	add_theme_stylebox_override("panel", box)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	add_child(column)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(vbox)

	_name = _make_label(20)
	_pop = _make_label(15)
	_yields = _make_label(15)
	_order = _make_label(15)
	_order.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_name)
	vbox.add_child(_pop)
	vbox.add_child(_yields)
	vbox.add_child(_order)

	for row in ORDERS:
		var id := str(row[0])
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 28)
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(_on_order.bind(id))
		_buttons[id] = button
		vbox.add_child(button)

	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 40)
	close.size_flags_vertical = Control.SIZE_SHRINK_END
	close.add_theme_font_size_override("font_size", 15)
	close.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	var face := _face(Color(0.18, 0.22, 0.28))
	close.add_theme_stylebox_override("normal", face)
	close.add_theme_stylebox_override("hover", _face(Color(0.26, 0.30, 0.36)))
	close.add_theme_stylebox_override("pressed", _face(Color(0.12, 0.14, 0.18)))
	close.pressed.connect(hide_panel)
	column.add_child(close)
	visible = false


func show_city(next_state, city) -> void:
	_state = next_state
	_city = city
	visible = true
	sync()


func hide_panel() -> void:
	visible = false
	_city = null


func showing_capital() -> bool:
	return visible and _city != null and bool(_city.is_capital)


func guide_target() -> Control:
	if _buttons.has("fair"):
		var fair: Button = _buttons["fair"]
		if not fair.disabled:
			return fair
	for row in ORDERS:
		var button: Button = _buttons[str(row[0])]
		if not button.disabled:
			return button
	return self


func sync() -> void:
	if not visible:
		return
	if _state == null or _city == null or int(_city.owner) != 0:
		visible = false
		_city = null
		return
	var title := str(_city.name)
	if _city.is_capital:
		title += "  ·  Capital"
	_name.text = title
	var wall := "  ·  Walled" if _city.wall else ""
	var cap := _Cities.growth_threshold(int(_city.pop))
	_pop.text = "Population %d    HP %d/%d%s\nFood stored %d/%d" % [
		int(_city.pop), int(_city.hp), int(_city.max_hp), wall, int(_city.food_store), cap,
	]
	var got: Dictionary = _Cities.collect(_city, _state.map, _state.knows(0, "farming"))
	_yields.text = "Food %d    Prod %d    Trade %d" % [int(got["food"]), int(got["prod"]), int(got["trade"])]
	_order.text = _order_line()
	var locked := bool(_state.match_over) or int(_state.active_player) != 0
	for row in ORDERS:
		var id := str(row[0])
		var button: Button = _buttons[id]
		var reason := _block_reason(id)
		if reason != "":
			button.text = "%s — %s" % [str(row[1]), reason]
		else:
			button.text = str(row[1])
		button.disabled = reason != "" or locked
		var tint := Color(0.93, 0.94, 0.92)
		var current := str(_city.order)
		if current == "":
			current = "grow"
		if reason == "" and current == id:
			tint = Color(0.97, 0.86, 0.38)
		button.add_theme_color_override("font_color", tint)
		button.add_theme_color_override("font_disabled_color", Color(0.66, 0.63, 0.58))


func _order_line() -> String:
	var order := str(_city.order)
	var cap := _Cities.growth_threshold(int(_city.pop))
	var food := "Food %d/%d, then population rises. Production is added to food." % [int(_city.food_store), cap]
	if order == "":
		return "No order. Pick one below. " + food
	if order == "grow":
		return "Order: Grow. " + food
	if order == "fair":
		return "Order: Trade Fair. Production is added to trade. A small city adds half."
	if not _Cities.is_project(order):
		return "Current order: %s" % order
	var cost := _Cities.order_cost(order, _state.knows(0, "mustering"))
	return "Current order: %s — %d/%d" % [_order_name(order), int(_city.prod_store), cost]


func _order_name(order: String) -> String:
	for row in ORDERS:
		if str(row[0]) == order:
			return str(row[1])
	return order


func _block_reason(order: String) -> String:
	if order == "skiff" and not _state.knows(0, "hulls"):
		return "Needs Hulls"
	if order == "marine" and not _state.knows(0, "smithing"):
		return "Needs Smithing"
	if order == "wall":
		if _city.wall:
			return "Already walled"
		if not _state.knows(0, "masonry"):
			return "Needs Masonry"
	if order == "found":
		if int(_city.pop) < 2:
			return "Needs pop 2"
		if not _state.has_founding_site(_city):
			return "No site in range"
	return ""


func _on_order(order_id: String) -> void:
	if _state == null or _city == null:
		return
	if _state.match_over or int(_state.active_player) != 0:
		return
	if _block_reason(order_id) != "":
		return
	var current := str(_city.order)
	if current == "":
		current = "grow"
	if current == order_id:
		_city.order = "grow"
	else:
		_city.order = order_id
	changed.emit()


func _face(bg: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.corner_radius_top_left = 6
	box.corner_radius_top_right = 6
	box.corner_radius_bottom_right = 6
	box.corner_radius_bottom_left = 6
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


func _make_label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.93))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
