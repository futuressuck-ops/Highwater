extends Control

## First-turn guide. A callout and an arrow. Clicks pass through except on the card.

signal skipped

var _title: Label
var _body: Label
var _card: PanelContainer
var _target := Vector2.ZERO
var _has_target := false
var _pulse := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 22
	visible = false

	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.position = Vector2(360, 86)
	_card.custom_minimum_size = Vector2(320, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.12, 0.96)
	box.border_color = Color(1.0, 0.78, 0.28)
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	_card.add_theme_stylebox_override("panel", box)
	add_child(_card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_card.add_child(col)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	col.add_child(_title)

	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(296, 0)
	_body.add_theme_font_size_override("font_size", 18)
	_body.add_theme_color_override("font_color", Color(0.96, 0.97, 0.95))
	col.add_child(_body)

	var skip := Button.new()
	skip.text = "Skip"
	skip.custom_minimum_size = Vector2(0, 32)
	skip.add_theme_font_size_override("font_size", 14)
	skip.add_theme_color_override("font_color", Color(0.90, 0.93, 0.94))
	var face := StyleBoxFlat.new()
	face.bg_color = Color(0.16, 0.20, 0.26)
	face.set_corner_radius_all(6)
	skip.add_theme_stylebox_override("normal", face)
	var hover := face.duplicate()
	hover.bg_color = Color(0.24, 0.30, 0.36)
	skip.add_theme_stylebox_override("hover", hover)
	skip.pressed.connect(_on_skip)
	col.add_child(skip)
	set_process(true)


func _on_skip() -> void:
	skipped.emit()


func show_step(index: int, text: String) -> void:
	_title.text = "Step %d of 5" % [index + 1]
	_body.text = text
	visible = true


func aim(at: Vector2) -> void:
	_target = at
	_has_target = true
	_place_card()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse += delta
	queue_redraw()


func _place_card() -> void:
	if _card == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var size := _card.size
	if size.y < 8.0:
		size = Vector2(320, 130)
	# Sit on the right, under the bar, so the castle name stays visible.
	var pos := Vector2(vp.x - size.x - 16.0, 128.0)
	if _target.x > vp.x * 0.58:
		pos.x = 16.0
	var rect := Rect2(pos, size)
	var near_name := absf(_target.x - rect.get_center().x) < 200.0 and _target.y < pos.y + size.y + 70.0 and _target.y > pos.y - 36.0
	if rect.grow(36.0).has_point(_target) or near_name:
		pos.y = clampf(_target.y + 72.0, 128.0, maxf(128.0, vp.y - size.y - 170.0))
		if absf(_target.x - (pos.x + size.x * 0.5)) < 160.0:
			pos.x = 16.0 if _target.x > vp.x * 0.5 else vp.x - size.x - 16.0
	_card.position = pos


func _draw() -> void:
	if not _has_target or _card == null:
		return
	var rect := _card.get_rect()
	var from := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5)
	var to := _target
	var dir := to - from
	if dir.length() < 8.0:
		return
	dir = dir.normalized()
	var start := from + dir * (minf(rect.size.x, rect.size.y) * 0.45)
	var tip := to - dir * 18.0
	var pulse := 0.5 + 0.5 * sin(_pulse * 5.0)
	draw_line(start, tip, Color(0.05, 0.03, 0.02, 0.9), 7.0)
	draw_line(start, tip, Color(1.0, 0.84, 0.32, 0.95), 3.0)
	var side := Vector2(-dir.y, dir.x)
	var head := PackedVector2Array([
		to,
		to - dir * 16.0 + side * 7.0,
		to - dir * 16.0 - side * 7.0,
	])
	draw_colored_polygon(head, Color(1.0, 0.84, 0.32, 0.95))
	draw_arc(to, 18.0 + 5.0 * pulse, 0.0, TAU, 28, Color(1.0, 0.86, 0.38, 0.55 + 0.4 * pulse), 3.0, true)
