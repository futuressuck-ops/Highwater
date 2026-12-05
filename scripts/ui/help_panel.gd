extends Control

## How to play. Open with H or the ? button.

const LINES: Array[String] = [
	"Each turn, set a city order, move units, then press End Turn.",
	"Select a unit. Click a blue hex to move. Click a red hex to arm an attack, then click again to strike. Esc cancels.",
	"Food grows the city. Production finishes the order. Coasts earn trade.",
	"Open Tech and pick one study. Points come from trade and population.",
	"Open Rivals to propose a pact, gift 20 trade, offer a deal, or declare war.",
	"Gift a Harbor Hold, or stand beside it, until its influence is full.",
	"Win by taking every capital, or by reaching the trade score, before turn 80.",
	"The recap lists what the rivals learned. The next match uses it.",
]

signal closed
signal guide_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40
	visible = false
	gui_input.connect(_on_backdrop)

	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.03, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.13, 0.98)
	box.border_color = Color(0.55, 0.68, 0.74)
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.corner_radius_top_left = 12
	box.corner_radius_top_right = 12
	box.corner_radius_bottom_right = 12
	box.corner_radius_bottom_left = 12
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 18
	box.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", box)
	center.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	var title := Label.new()
	title.text = "How to play"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.90, 0.94, 0.96))
	col.add_child(title)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = Color(0.55, 0.72, 0.78)
	col.add_child(rule)

	for i in LINES.size():
		var line := Label.new()
		line.text = "%d.  %s" % [i + 1, LINES[i]]
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_theme_font_size_override("font_size", 16)
		line.add_theme_color_override("font_color", Color(0.90, 0.92, 0.90))
		col.add_child(line)

	var foot := Label.new()
	foot.text = "H or ? closes this."
	foot.add_theme_font_size_override("font_size", 13)
	foot.add_theme_color_override("font_color", Color(0.62, 0.70, 0.72))
	col.add_child(foot)

	var guide := Button.new()
	guide.text = "First-turn guide"
	guide.custom_minimum_size = Vector2(0, 40)
	guide.add_theme_font_size_override("font_size", 16)
	guide.add_theme_color_override("font_color", Color(0.16, 0.10, 0.04))
	var guide_face := StyleBoxFlat.new()
	guide_face.bg_color = Color(0.93, 0.74, 0.28)
	guide_face.corner_radius_top_left = 8
	guide_face.corner_radius_top_right = 8
	guide_face.corner_radius_bottom_right = 8
	guide_face.corner_radius_bottom_left = 8
	guide.add_theme_stylebox_override("normal", guide_face)
	var guide_hover := guide_face.duplicate() as StyleBoxFlat
	guide_hover.bg_color = Color(1.0, 0.84, 0.42)
	guide.add_theme_stylebox_override("hover", guide_hover)
	guide.pressed.connect(_on_guide)
	col.add_child(guide)

	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 46)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_color_override("font_color", Color(0.08, 0.12, 0.16))
	close.add_theme_color_override("font_hover_color", Color(0.08, 0.12, 0.16))
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0.78, 0.88, 0.92)
	face.corner_radius_top_left = 8
	face.corner_radius_top_right = 8
	face.corner_radius_bottom_right = 8
	face.corner_radius_bottom_left = 8
	close.add_theme_stylebox_override("normal", face)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.88, 0.94, 0.97)
	hover.corner_radius_top_left = 8
	hover.corner_radius_top_right = 8
	hover.corner_radius_bottom_right = 8
	hover.corner_radius_bottom_left = 8
	close.add_theme_stylebox_override("hover", hover)
	close.pressed.connect(_on_close)
	col.add_child(close)


func _on_close() -> void:
	visible = false
	closed.emit()


func _on_guide() -> void:
	visible = false
	closed.emit()
	guide_requested.emit()


func _on_backdrop(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_close()
