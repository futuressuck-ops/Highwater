extends Control

## Bottom-left chart of explored hexes and city dots.

const _Hex = preload("res://scripts/core/hex.gd")

var map_view

const _TERRAIN := {
	"ocean": Color(0.10, 0.28, 0.48),
	"shallows": Color(0.16, 0.52, 0.54),
	"land": Color(0.32, 0.58, 0.30),
	"ridge": Color(0.50, 0.40, 0.32),
	"ruins": Color(0.46, 0.38, 0.56),
}


func bind(view) -> void:
	map_view = view


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, Color(0.035, 0.05, 0.08, 1.0), true)
	draw_rect(box, Color(0.45, 0.58, 0.66, 0.85), false, 1.5)
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(8, 15), "Map", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.90, 0.94, 0.92))
	var state = _state()
	if state == null or state.map == null:
		_draw_key(font, 22.0)
		return
	var explored: Dictionary = state.map.explored[0]
	var shown := {}
	for key in explored.keys():
		shown[key] = true
		for n in _Hex.neighbors(key as Vector2i):
			if state.map.tiles.has(n):
				shown[n] = true
	if shown.is_empty():
		_draw_key(font, 22.0)
		return
	var min_p := Vector2(1.0e9, 1.0e9)
	var max_p := Vector2(-1.0e9, -1.0e9)
	for key in shown.keys():
		var pixel := _Hex.axial_to_pixel(key as Vector2i, 1.0)
		min_p.x = minf(min_p.x, pixel.x)
		min_p.y = minf(min_p.y, pixel.y)
		max_p.x = maxf(max_p.x, pixel.x)
		max_p.y = maxf(max_p.y, pixel.y)
	var cam := Rect2()
	var has_cam := false
	if map_view != null and map_view.has_method("camera_world_rect"):
		cam = map_view.camera_world_rect()
		has_cam = cam.size.x > 1.0 and cam.size.y > 1.0
	var span := max_p - min_p
	span.x = maxf(span.x, 0.01)
	span.y = maxf(span.y, 0.01)
	var key_h := 50.0
	var plot := Rect2(8, 20, maxf(8.0, size.x - 16.0), maxf(8.0, size.y - 24.0 - key_h))
	var scale := minf(plot.size.x / span.x, plot.size.y / span.y) * 0.92
	var used := span * scale
	var origin := plot.position + (plot.size - used) * 0.5
	var dot := clampf(scale * 0.55, 1.6, 3.8)
	for key in shown.keys():
		var coord := key as Vector2i
		var at: Vector2 = origin + (_Hex.axial_to_pixel(coord, 1.0) - min_p) * scale
		if not explored.has(coord):
			draw_circle(at, dot, Color(0.07, 0.08, 0.11))
			continue
		var terrain := str(state.map.terrain_at(coord))
		var col: Color = _TERRAIN.get(terrain, Color(0.2, 0.24, 0.28))
		if not state.map.visible[0].has(coord):
			col = col.darkened(0.45)
		draw_circle(at, dot, col)
	for city in state.cities:
		if not explored.has(city.pos):
			continue
		var at: Vector2 = origin + (_Hex.axial_to_pixel(city.pos, 1.0) - min_p) * scale
		var col := _owner(int(city.owner))
		var radius := 3.2
		if bool(city.is_capital):
			radius = 4.6
		elif bool(city.is_hold) and int(city.owner) < 0:
			radius = 3.6
		draw_circle(at, radius + 1.3, Color(0.02, 0.03, 0.04, 0.9))
		draw_circle(at, radius, col)
	if has_cam:
		var a := origin + (cam.position / 34.0 - min_p) * scale
		var b := origin + ((cam.position + cam.size) / 34.0 - min_p) * scale
		var view := Rect2(a, b - a).intersection(plot.grow(-1.0))
		if view.size.x > 3.0 and view.size.y > 3.0:
			draw_rect(view, Color(0.85, 0.92, 1.0, 0.95), false, 1.25)
	_draw_key(font, size.y - key_h + 2.0)


func _draw_key(font: Font, top: float) -> void:
	if font == null:
		return
	var rows := [
		[Vector2(8, top + 8), Color(0.22, 0.50, 0.98), "You"],
		[Vector2(72, top + 8), Color(0.86, 0.12, 0.16), "Kask"],
		[Vector2(8, top + 22), Color(0.96, 0.62, 0.10), "Marrow"],
		[Vector2(72, top + 22), Color(0.95, 0.78, 0.28), "Hold"],
	]
	for row in rows:
		var at: Vector2 = row[0]
		var col: Color = row[1]
		draw_circle(at, 3.2, col)
		draw_string(font, at + Vector2(6, 4), str(row[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.90, 0.88))
	var fog_at := Vector2(8, top + 36)
	draw_circle(fog_at, 4.0, Color(0.62, 0.66, 0.72))
	draw_circle(fog_at, 2.4, Color(0.07, 0.08, 0.11))
	draw_string(font, fog_at + Vector2(6, 4), "Fog", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.90, 0.88))
	var cam_at := Vector2(72, top + 36)
	draw_rect(Rect2(cam_at.x - 4.0, cam_at.y - 3.0, 8.0, 6.0), Color(0.85, 0.92, 1.0), false, 1.0)
	draw_string(font, cam_at + Vector2(6, 4), "Camera", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.90, 0.88))


func _state():
	if map_view == null:
		return null
	return map_view.state


func _owner(pid: int) -> Color:
	if pid == 0:
		return Color(0.72, 0.86, 1.0)
	if pid == 1:
		return Color(0.86, 0.28, 0.30)
	if pid == 2:
		return Color(0.95, 0.70, 0.24)
	return Color(0.95, 0.82, 0.32)
