extends Node2D

## Pointy-top map. Terrain, cities, holds, and units use generated textures.
## Camera pan: drag, WASD, arrows. Zoom: mouse wheel.

const _Hex = preload("res://scripts/core/hex.gd")

const HEX_SIZE := 34.0
const PAN_SPEED := 480.0

const UNEXPLORED := Color(0.018, 0.022, 0.032)
const YOU := Color(0.22, 0.50, 0.98)
const WARLORD := Color(0.86, 0.12, 0.16)
const BUILDER := Color(0.96, 0.62, 0.10)
const HOLD := Color(0.95, 0.78, 0.28)
const SEA := Color(0.035, 0.10, 0.16)

const TERRAIN := {
	"ocean": Color(0.04, 0.15, 0.40),
	"shallows": Color(0.12, 0.50, 0.54),
	"land": Color(0.30, 0.54, 0.28),
	"ridge": Color(0.46, 0.38, 0.32),
	"ruins": Color(0.42, 0.36, 0.50),
}

const _SPRITE_KEYS := [
	"city_village",
	"city_town",
	"city_walled",
	"city_capital",
	"city_capital_walled",
	"hold",
	"skiff",
	"levy",
	"marine",
]

signal hex_clicked(coord: Vector2i)
signal deselect_requested

## Bright cobalt, never the teal of shallows. Attack is a solid red, not the hill showing through.
const REACH_FILL := Color(0.14, 0.34, 0.98, 0.86)
const REACH_EDGE := Color(0.62, 0.84, 1.0, 1.0)
const ATTACK_FILL := Color(0.90, 0.06, 0.08, 0.90)
const ATTACK_EDGE := Color(1.0, 0.32, 0.26, 1.0)

const KIND_NAME := {
	"skiff": "Skiff",
	"levy": "Levy",
	"marine": "Marine",
}
const TERRAIN_NAME := {
	"ocean": "Ocean",
	"shallows": "Shallows",
	"land": "Land",
	"ridge": "Ridge",
	"ruins": "Ruins",
}

var state
var _cam: Camera2D
var _corner_off := PackedVector2Array()
var _reach := {}
var _attack := {}
var _parents := {}
var _move_budget := 0
var _selected := Vector2i.ZERO
var _has_sel := false
var _hover := Vector2i.ZERO
var _has_hover := false
var _hover_lock := false
var _armed := Vector2i.ZERO
var _has_armed := false
var _floats: Array = []
var _dragging := false
var _drag_px := 0.0
var _font: Font
var _terrain := {}
var _sprites := {}
var _banners := {}
var _wave: Texture2D
var _city_hexes := {}
var _shadow: Texture2D
var _swords: Texture2D
var _shimmer := 0.0
var _suppress_tips := false
var _taken: Array[Rect2] = []


func _ready() -> void:
	_corner_off = PackedVector2Array()
	for i in 6:
		var ang := deg_to_rad(60.0 * float(i) - 30.0)
		_corner_off.append(Vector2(cos(ang), sin(ang)) * HEX_SIZE)
	_cam = Camera2D.new()
	_cam.enabled = true
	_cam.position_smoothing_enabled = false
	add_child(_cam)
	_cam.make_current()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_load_art()
	set_process(false)
	set_process_unhandled_input(false)
	visible = false


func bind_state(next) -> void:
	state = next
	queue_redraw()


func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	set_process_unhandled_input(on)
	if on and _cam != null:
		_cam.make_current()
		queue_redraw()
	if not on:
		_dragging = false


func reset_view(coord: Vector2i) -> void:
	frame_start(coord)
	_dragging = false


func set_suppress_tips(on: bool) -> void:
	if _suppress_tips == on:
		return
	_suppress_tips = on
	queue_redraw()


## World rect the camera is showing, used by the map key.
func camera_world_rect() -> Rect2:
	if _cam == null:
		return Rect2()
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 32.0 or vp.y < 32.0:
		vp = Vector2(1280, 720)
	var zoom := maxf(_cam.zoom.x, 0.05)
	var world := Vector2(vp.x / zoom, vp.y / zoom)
	return Rect2(_cam.position - world * 0.5, world)


func center_on(coord: Vector2i) -> void:
	if _cam == null:
		return
	var zoom := maxf(_cam.zoom.x, 0.05)
	_cam.position = _Hex.axial_to_pixel(coord, HEX_SIZE) + Vector2(0, -_view_bias(zoom))


## zoom 1 keeps the capital clear of the top bar. screen_drop pushes the subject down, in pixels.
func frame_on(coord: Vector2i, zoom: float, screen_drop: float = -1.0) -> void:
	if _cam == null:
		return
	var z := clampf(zoom, 0.4, 3.3)
	_cam.zoom = Vector2(z, z)
	var drop := 72.0 if screen_drop < 0.0 else screen_drop
	_cam.position = _Hex.axial_to_pixel(coord, HEX_SIZE) + Vector2(0, -drop / z)
	queue_redraw()


## Fit the camera on the capital's home waters so the island fills the view.
## bottom_reserve keeps the subject above the bottom card, in screen pixels.
func frame_territory(coord: Vector2i, bottom_reserve: float = 110.0) -> void:
	if _cam == null:
		return
	var tiles := _home_tiles(coord)
	var min_p := Vector2(1.0e9, 1.0e9)
	var max_p := Vector2(-1.0e9, -1.0e9)
	for tile in tiles:
		var pixel := _Hex.axial_to_pixel(tile, HEX_SIZE)
		min_p.x = minf(min_p.x, pixel.x)
		min_p.y = minf(min_p.y, pixel.y)
		max_p.x = maxf(max_p.x, pixel.x)
		max_p.y = maxf(max_p.y, pixel.y)
	var pad := HEX_SIZE * 0.92
	min_p -= Vector2(pad, pad)
	max_p += Vector2(pad, pad)
	var bounds := max_p - min_p
	bounds.x = maxf(bounds.x, HEX_SIZE * 3.0)
	bounds.y = maxf(bounds.y, HEX_SIZE * 3.0)
	var vp := get_viewport().get_visible_rect().size
	if vp.x < 32.0 or vp.y < 32.0:
		vp = Vector2(1280, 720)
	var top_bar := 124.0
	var bottom := clampf(bottom_reserve, 72.0, vp.y * 0.42)
	var usable := Vector2(maxf(64.0, vp.x - 24.0), maxf(64.0, vp.y - top_bar - bottom))
	var contain := minf(usable.x / bounds.x, usable.y / bounds.y)
	var cover := maxf(usable.x / bounds.x, usable.y / bounds.y)
	# Cover the viewport, but don't crop more than about a third of the island.
	var zoom := minf(cover, maxf(contain * 1.72, contain))
	zoom = clampf(zoom, 1.25, 3.2)
	_cam.zoom = Vector2(zoom, zoom)
	var mid := (min_p + max_p) * 0.5
	var capital_px := _Hex.axial_to_pixel(coord, HEX_SIZE)
	# Stay on the capital, and slide toward the island's middle if one side is empty water.
	var center := capital_px.lerp(mid, 0.35)
	var screen_mid_y := vp.y * 0.5
	var desired_y := top_bar + usable.y * 0.5
	center.y -= (desired_y - screen_mid_y) / zoom
	_cam.position = center
	_dragging = false
	queue_redraw()


## Opening frame and "Center on capital": the start island, not the fog sea.
func frame_wide(coord: Vector2i) -> void:
	frame_start(coord)


## Saltmere, the starting levy, and the land around them fill the view.
func frame_start(coord: Vector2i) -> void:
	frame_territory(coord, 148.0)


func _home_tiles(focus: Vector2i) -> Array[Vector2i]:
	var seen := {}
	if state != null and state.map != null:
		var explored: Dictionary = state.map.explored[0]
		for component in state.map.solid_components():
			if not component.has(focus):
				continue
			for spot in component:
				var coord := spot as Vector2i
				seen[coord] = true
				for n in _Hex.neighbors(coord):
					if explored.has(n):
						seen[n] = true
			break
		for key in explored.keys():
			var coord := key as Vector2i
			if _Hex.distance(coord, focus) <= 2:
				seen[coord] = true
		for city in state.cities_of(0):
			if _Hex.distance(city.pos, focus) <= 3:
				seen[city.pos] = true
	if seen.is_empty():
		return _Hex.disk(focus, 2)
	var out: Array[Vector2i] = []
	for key in seen.keys():
		out.append(key as Vector2i)
	return out


func hover_locked() -> bool:
	return _hover_lock


func _view_bias(zoom: float) -> float:
	# World-space shift so the subject sits below the 64px top bar.
	return 72.0 / maxf(zoom, 0.05)


## reach_cost maps a hex to the move cost to stand there. parents rebuilds the path.
## move_budget is the selected unit's remaining moves. A path that spends all of them is marked "Ends turn".
func set_marks(reach_cost: Dictionary, attack: Array, selected: Vector2i, has_sel: bool, parents: Dictionary, move_budget: int) -> void:
	_reach = reach_cost.duplicate()
	_attack = {}
	for coord in attack:
		_attack[coord] = true
	_parents = parents.duplicate()
	_selected = selected
	_has_sel = has_sel
	_move_budget = move_budget
	_hover_lock = false
	queue_redraw()


## Armed attack target. The hex flashes red until the strike is confirmed or cancelled.
func set_armed(coord: Vector2i, on: bool) -> void:
	if _has_armed == on and (not on or _armed == coord):
		return
	_has_armed = on
	_armed = coord
	queue_redraw()


func hovering() -> bool:
	return _has_hover and not _dragging


func hover_hex() -> Vector2i:
	return _hover


func hex_to_screen(coord: Vector2i) -> Vector2:
	var world := _Hex.axial_to_pixel(coord, HEX_SIZE)
	return get_viewport().get_canvas_transform() * world


func add_float(coord: Vector2i, text: String, tint: Color) -> void:
	var stack := 0
	for item in _floats:
		if item["pos"] == coord:
			stack += 1
	_floats.append({"pos": coord, "text": text, "age": 0.0, "stack": stack, "tint": tint})
	queue_redraw()


func clear_floats() -> void:
	_floats.clear()
	queue_redraw()


## Shot mode pins a hover so the path preview is in the frame. Pass on=false to hide it.
## The lock stays until the next set_marks, so a later process frame cannot replace it.
func preview_hover(coord: Vector2i, on: bool) -> void:
	_hover_lock = true
	_has_hover = on
	_hover = coord
	queue_redraw()


func _process(delta: float) -> void:
	if _cam == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		var zoom := maxf(_cam.zoom.x, 0.05)
		_cam.position += dir.normalized() * (PAN_SPEED * delta / zoom)
	_shimmer += delta
	_tick_floats(delta)
	_update_hover()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _cam == null:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_zoom_by(1.12)
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_zoom_by(1.0 / 1.12)
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			deselect_requested.emit()
			get_viewport().set_input_as_handled()
			return
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			_dragging = true
			_drag_px = 0.0
			get_viewport().set_input_as_handled()
			return
		var dropped := _dragging
		var moved := _drag_px
		_dragging = false
		get_viewport().set_input_as_handled()
		if dropped and moved < 8.0:
			var coord := _Hex.pixel_to_axial(get_global_mouse_position(), HEX_SIZE)
			hex_clicked.emit(coord)
		return
	if event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		_drag_px += motion.relative.length()
		_cam.position -= motion.relative / _cam.zoom
		get_viewport().set_input_as_handled()


func _zoom_by(factor: float) -> void:
	var z := clampf(_cam.zoom.x * factor, 0.4, 3.3)
	_cam.zoom = Vector2(z, z)


func _draw() -> void:
	if state == null or state.map == null:
		return
	_taken = _content_rects()
	draw_rect(Rect2(-4200, -4200, 8400, 8400), SEA, true)
	var font := _ui_font()
	var explored: Dictionary = state.map.explored[0]
	var live: Dictionary = state.map.visible[0]
	for key in state.map.tiles.keys():
		var coord := key as Vector2i
		_draw_tile(coord, explored.has(coord), live.has(coord))
	if _has_sel:
		_draw_selection_glow()
	for city in state.cities:
		if explored.has(city.pos):
			_draw_city(city, font, live.has(city.pos))
	for unit in state.units:
		if unit.hp <= 0:
			continue
		if unit.owner != 0 and not live.has(unit.pos):
			continue
		_draw_unit(unit, font)
	_draw_reach_edges()
	_draw_attack_marks()
	_draw_armed()
	if _has_sel:
		_draw_selection_ring()
	if _has_hover and not _dragging:
		_draw_hover()
		_draw_path_preview(font)
		_draw_action_word(font)
		if not _suppress_tips:
			_draw_tooltip(font)
	_draw_floats(font)


func _draw_tile(coord: Vector2i, seen: bool, live: bool) -> void:
	var center := _Hex.axial_to_pixel(coord, HEX_SIZE)
	var pts := _points(center)
	if not seen:
		draw_colored_polygon(pts, UNEXPLORED)
		draw_polyline(_loop(pts), Color(0.12, 0.14, 0.18, 0.85), 1.15, true)
		return
	var terrain := str(state.map.terrain_at(coord))
	var tex := _terrain_tex(terrain, coord)
	if tex != null:
		draw_texture_rect(tex, _hex_rect(center), false)
	else:
		draw_colored_polygon(pts, _terrain_color(terrain))
	# Art-style test: painted water already has waves, so skip the overlay.
	var edge := Color(0.04, 0.06, 0.08, 0.45)
	if not live:
		draw_colored_polygon(pts, Color(0.015, 0.02, 0.032, 0.70))
		edge = Color(0.05, 0.06, 0.08, 0.8)
	var own_hex := _has_sel and coord == _selected
	if _reach.has(coord) and not own_hex:
		draw_colored_polygon(pts, REACH_FILL)
		edge = REACH_EDGE
	if _attack.has(coord):
		draw_colored_polygon(pts, ATTACK_FILL)
		edge = ATTACK_EDGE
	draw_polyline(_loop(pts), edge, 1.25, true)


func _draw_city(city, font: Font, live: bool) -> void:
	var center := _Hex.axial_to_pixel(city.pos, HEX_SIZE)
	var alpha := 1.0 if live else 0.55
	var key := _city_key(city)
	var hold := key == "hold"
	var spr: Texture2D = _sprites.get(key)
	var size := _city_size(key)
	var painted := _city_hexes.get(key) != null
	if painted:
		# The settlement is already on the terrain hex. Keep labels, star, pennant and idle mark.
		spr = null
		size = Vector2(58, 66) if key.begins_with("city_capital") else _city_size(key)
	if not painted:
		_draw_shadow(center + Vector2(0.0, 8.0), size.x * 0.62, alpha)
	if spr != null:
		var rect := Rect2(center.x - size.x * 0.5, center.y - size.y + 18.0, size.x, size.y)
		draw_texture_rect(spr, rect, false, Color(1, 1, 1, alpha))
		var banner: Texture2D = _banners.get(key)
		if banner != null:
			var tint := HOLD if hold else _owner_color(int(city.owner))
			tint.a = alpha
			draw_texture_rect(banner, rect, false, tint)
	elif not painted:
		var col := HOLD if hold else _owner_color(int(city.owner))
		col.a = alpha
		if hold:
			draw_colored_polygon(_diamond(center, 13.0), col)
		else:
			draw_circle(center, 13.0, col)
	if painted and int(city.owner) >= 0:
		_draw_pennant(center + Vector2(-22.0, -28.0), _owner_color(int(city.owner)), alpha)
	if city.is_capital and not hold:
		_draw_star(center + Vector2(-size.x * 0.38, -size.y + 26.0), Color(0.98, 0.92, 0.55, alpha))
	if font == null:
		return
	var name_col := Color(0.98, 0.92, 0.72, alpha) if hold else Color(0.96, 0.96, 0.94, alpha)
	var name_sz := font.get_string_size(str(city.name), HORIZONTAL_ALIGNMENT_LEFT, -1, _label_size(16))
	var name_at := _pick_baseline(Vector2(center.x, center.y - size.y + 2.0), name_sz, _name_shifts())
	_draw_tag(font, name_at, str(city.name), _label_size(16), name_col, true)
	var pop_at := Vector2(center.x, center.y + 24.0)
	if state.unit_at(city.pos) != null:
		pop_at = center + Vector2(-22.0, 10.0)
	if not hold:
		_draw_tag(font, pop_at, str(int(city.pop)), _label_size(13), Color(0.9, 0.92, 0.88, alpha))
	if int(city.owner) == 0 and _city_needs_order(city):
		_draw_idle_mark(center + Vector2(size.x * 0.36, -size.y + 30.0))


func _draw_unit(unit, font: Font) -> void:
	var center := _Hex.axial_to_pixel(unit.pos, HEX_SIZE)
	var key := str(unit.type_id)
	var spr: Texture2D = _unit_tex(key, int(unit.owner))
	# Beside a city the sprite shifts right so the building stays readable.
	# On an open hex it sits just above the center.
	var sharing := state.city_at(unit.pos) != null
	var lifted := _unit_lift(center, sharing)
	var wh := _unit_wh(key, sharing)
	var w := wh.x
	var h := wh.y
	var body := _owner_color(int(unit.owner))
	_draw_shadow(lifted + Vector2(0.0, h * 0.32), w * 0.62, 1.0)
	# Small team-color pad at the feet so the side still reads on the painted token.
	draw_circle(lifted + Vector2(0.0, h * 0.42), w * 0.18, Color(body.r, body.g, body.b, 0.88))
	draw_arc(lifted + Vector2(0.0, h * 0.42), w * 0.18, 0.0, TAU, 20, Color(0.04, 0.04, 0.05, 0.85), 1.3, true)
	if int(unit.owner) == 0 and int(unit.moves_left) > 0:
		var pulse := 0.5 + 0.5 * sin(_shimmer * 4.2)
		draw_arc(lifted, w * 0.62 + 3.0 * pulse, 0.0, TAU, 28, Color(0.45, 0.78, 1.0, 0.35 + 0.55 * pulse), 2.6, true)
	if spr == null:
		draw_circle(lifted, 11.5, body)
		_draw_hp(center + Vector2(0.0, 16.0), int(unit.hp), int(unit.max_hp))
		_draw_owner_name(font, _owner_anchor(unit, Rect2(lifted.x - 16.0, lifted.y - 18.0, 32.0, 36.0)), int(unit.owner))
		if int(unit.owner) == 0:
			_draw_status_mark(lifted + Vector2(0.0, -16.0), int(unit.moves_left) > 0)
		return
	var rect := Rect2(lifted.x - w * 0.5, lifted.y - h * 0.58, w, h)
	draw_texture_rect(spr, rect, false)
	_draw_hp(Vector2(rect.position.x + rect.size.x * 0.5, rect.end.y + 3.0), int(unit.hp), int(unit.max_hp))
	_draw_owner_name(font, _owner_anchor(unit, rect), int(unit.owner))
	if int(unit.owner) == 0:
		_draw_status_mark(Vector2(rect.position.x + 2.0, rect.position.y + 10.0), int(unit.moves_left) > 0)


func _draw_hp(center: Vector2, hp: int, max_hp: int) -> void:
	var width := 22.0
	var origin := Vector2(center.x - width * 0.5, center.y)
	draw_rect(Rect2(origin, Vector2(width, 4.0)), Color(0.04, 0.04, 0.05, 0.92))
	var ratio := 0.0
	if max_hp > 0:
		ratio = clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var fill := Color(0.32, 0.76, 0.38)
	if ratio < 0.35:
		fill = Color(0.82, 0.24, 0.2)
	elif ratio < 0.65:
		fill = Color(0.88, 0.64, 0.22)
	draw_rect(Rect2(origin, Vector2(width * ratio, 4.0)), fill)


func _draw_shadow(at: Vector2, width: float, alpha: float) -> void:
	if _shadow == null or width <= 1.0:
		return
	var h := width * 0.36
	draw_texture_rect(
		_shadow,
		Rect2(at.x - width * 0.5, at.y - h * 0.45, width, h),
		false,
		Color(1, 1, 1, 0.55 * alpha)
	)


func _draw_star(center: Vector2, color: Color) -> void:
	var outer := PackedVector2Array()
	for i in 5:
		var ang := deg_to_rad(-90.0 + float(i) * 72.0)
		outer.append(center + Vector2(cos(ang), sin(ang)) * 6.5)
	var stroke := PackedVector2Array()
	for i in 5:
		stroke.append(outer[i])
		stroke.append(outer[(i + 2) % 5])
	stroke.append(outer[0])
	draw_polyline(stroke, color, 1.7, true)


func _draw_tag(font: Font, baseline_center: Vector2, text: String, size: int, color: Color, pinned: bool = false) -> void:
	if text == "":
		return
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var baseline := Vector2(baseline_center.x - sz.x * 0.5, baseline_center.y)
	if not pinned:
		baseline = _fit_baseline(baseline_center, sz)
	var plate := Rect2(baseline.x - 2.0, baseline.y - sz.y + 1.0, sz.x + 4.0, sz.y + 2.0)
	_taken.append(plate)
	draw_rect(plate, Color(0.0, 0.0, 0.0, 0.55))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_selection_glow() -> void:
	var center := _Hex.axial_to_pixel(_selected, HEX_SIZE)
	var pulse := 0.5 + 0.5 * sin(_shimmer * 3.6)
	draw_circle(center, 32.0 + 5.0 * pulse, Color(0.62, 0.84, 1.0, 0.08 + 0.10 * pulse))
	draw_circle(center, 18.0, Color(0.86, 0.94, 1.0, 0.05 + 0.07 * pulse))


func _draw_selection_ring() -> void:
	var center := _Hex.axial_to_pixel(_selected, HEX_SIZE)
	var pulse := 0.5 + 0.5 * sin(_shimmer * 3.6)
	draw_arc(center, 27.0, 0.0, TAU, 42, Color(0.97, 0.99, 1.0, 0.70 + 0.30 * pulse), 3.1, true)
	draw_arc(center, 32.5, 0.0, TAU, 42, Color(0.68, 0.86, 1.0, 0.22 + 0.34 * pulse), 1.6, true)


func _draw_reach_edges() -> void:
	for key in _reach.keys():
		var coord := key as Vector2i
		if _has_sel and coord == _selected:
			continue
		if _attack.has(coord):
			continue
		var pts := _points(_Hex.axial_to_pixel(coord, HEX_SIZE))
		draw_polyline(_loop(pts), REACH_EDGE, 2.4, true)


func _draw_armed() -> void:
	if not _has_armed:
		return
	var center := _Hex.axial_to_pixel(_armed, HEX_SIZE)
	var pulse := 0.5 + 0.5 * sin(_shimmer * 7.2)
	draw_colored_polygon(_points(center), Color(0.95, 0.10, 0.08, 0.22 + 0.38 * pulse))
	draw_polyline(_loop(_points(center)), Color(1.0, 0.28, 0.18, 0.72 + 0.28 * pulse), 3.6, true)


func _tick_floats(delta: float) -> void:
	if _floats.is_empty():
		return
	var keep: Array = []
	for item in _floats:
		item["age"] = float(item["age"]) + delta
		if float(item["age"]) < 1.75:
			keep.append(item)
	_floats = keep


func _draw_floats(font: Font) -> void:
	if font == null:
		return
	var size := _label_size(16)
	for item in _floats:
		var age := float(item["age"])
		var t := clampf(age / 1.75, 0.0, 1.0)
		var center := _Hex.axial_to_pixel(item["pos"], HEX_SIZE)
		var lift := 34.0 + float(item["stack"]) * 20.0 + t * 28.0
		var at := center + Vector2(0.0, -lift)
		var tint: Color = item["tint"]
		tint.a = 1.0 - t
		var text := str(item["text"])
		var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var baseline := Vector2(at.x - sz.x * 0.5, at.y)
		var ink := Color(0.05, 0.02, 0.02, tint.a * 0.88)
		draw_rect(Rect2(baseline.x - 5.0, baseline.y - sz.y - 2.0, sz.x + 10.0, sz.y + 6.0), ink)
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)


func _draw_attack_marks() -> void:
	for key in _attack.keys():
		var center := _Hex.axial_to_pixel(key as Vector2i, HEX_SIZE)
		draw_polyline(_loop(_points(center)), ATTACK_EDGE, 3.0, true)


func _draw_owner_name(font: Font, baseline_center: Vector2, pid: int) -> void:
	if font == null:
		return
	var text := _short_owner(pid)
	var col := _owner_color(pid).lightened(0.35)
	if pid == 0:
		col = Color(0.82, 0.92, 1.0)
	_draw_tag(font, baseline_center, text, _label_size(12), col)


func _short_owner(pid: int) -> String:
	if pid == 0:
		return "You"
	if pid == 1:
		return "Kask"
	if pid == 2:
		return "Marrow"
	return "Neutral"


func _on_screen(world: Vector2) -> bool:
	var screen: Vector2 = get_viewport().get_canvas_transform() * world
	var vp := get_viewport().get_visible_rect().size
	return screen.x > 24.0 and screen.x < vp.x - 24.0 and screen.y > 130.0 and screen.y < vp.y - 36.0


func _draw_action_word(font: Font) -> void:
	if font == null:
		return
	var word := ""
	var col := Color(0.92, 0.96, 1.0)
	if _attack.has(_hover):
		word = "Attack"
		col = Color(1.0, 0.92, 0.90)
	elif _reach.has(_hover) and not (_has_sel and _hover == _selected):
		word = "Move"
	if word == "":
		return
	var center := _Hex.axial_to_pixel(_hover, HEX_SIZE)
	# Beside the hex, so "Move" and "Attack" stay off the sprite.
	var at := center + Vector2(HEX_SIZE * 1.05, -4.0)
	_draw_tag(font, at, word, _label_size(16), col)


func _draw_hover() -> void:
	var center := _Hex.axial_to_pixel(_hover, HEX_SIZE)
	draw_polyline(_loop(_points(center)), Color(1.0, 1.0, 1.0, 0.92), 2.2, true)


func _draw_path_preview(font: Font) -> void:
	if font == null or not _has_sel or not _reach.has(_hover) or _hover == _selected:
		return
	var chain := _path_coords(_hover)
	if chain.size() < 2:
		return
	var pts := PackedVector2Array()
	for coord in chain:
		pts.append(_Hex.axial_to_pixel(coord, HEX_SIZE))
	var ink := Color(0.96, 0.98, 1.0, 0.98)
	_draw_dashed(pts, Color(0.02, 0.04, 0.07, 0.92), 5.2)
	_draw_dashed(pts, ink, 2.6)
	for i in range(1, pts.size() - 1):
		draw_circle(pts[i], 4.4, Color(0.02, 0.04, 0.07, 0.9))
		draw_circle(pts[i], 2.6, ink)
	_draw_arrow(pts[pts.size() - 2], pts[pts.size() - 1], ink)
	var dest := _Hex.axial_to_pixel(_hover, HEX_SIZE)
	var size := _label_size(15)
	var at := dest + Vector2(HEX_SIZE * 1.05, -6.0)
	_draw_tag(font, at, str(int(_reach[_hover])), size, Color(0.90, 0.96, 1.0))
	# Spending the last move ends the turn on this hex. Reach never stores a cost above the budget.
	if _move_budget > 0 and int(_reach[_hover]) >= _move_budget:
		_draw_tag(font, at + Vector2(0.0, float(size) * 1.45), "Ends turn here", size, Color(1.0, 0.86, 0.42))


func _draw_tooltip(font: Font) -> void:
	if font == null or state == null:
		return
	# Move and attack hexes carry their own word. The terrain tip stays off them, and off the buttons.
	if _attack.has(_hover):
		return
	if _reach.has(_hover) and not (_has_sel and _hover == _selected):
		return
	var lines := _tooltip_lines(_hover)
	if lines.is_empty():
		return
	var size := _label_size(14)
	var pad := 6.0 / _screen_scale()
	var gap := 3.0 / _screen_scale()
	var max_w := 0.0
	var heights: Array[float] = []
	for line in lines:
		var sz := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		max_w = maxf(max_w, sz.x)
		heights.append(sz.y)
	var total_h := pad * 2.0
	for h in heights:
		total_h += h + gap
	total_h -= gap
	var origin := _nudge_tip(
		_Hex.axial_to_pixel(_hover, HEX_SIZE) + Vector2(HEX_SIZE * 0.78, -total_h * 0.15),
		max_w + pad * 2.0,
		total_h
	)
	var box := Rect2(origin, Vector2(max_w + pad * 2.0, total_h))
	draw_rect(box, Color(0.04, 0.06, 0.09, 0.92), true)
	draw_rect(box, Color(0.62, 0.78, 0.88, 0.85), false, maxf(1.0, 1.15 / _screen_scale()))
	var y := origin.y + pad
	for i in lines.size():
		y += heights[i]
		var col := Color(0.96, 0.97, 0.95) if i == 0 else Color(0.82, 0.88, 0.86)
		draw_string(font, Vector2(origin.x + pad, y), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		y += gap


func _tooltip_lines(coord: Vector2i) -> Array[String]:
	var lines: Array[String] = []
	if state.map == null or not state.map.tiles.has(coord):
		return lines
	if not state.map.explored[0].has(coord):
		lines.append("Unexplored")
		return lines
	var terrain := str(state.map.terrain_at(coord))
	lines.append(str(TERRAIN_NAME.get(terrain, terrain.capitalize())))
	var any := false
	var city = state.city_at(coord)
	if city != null:
		any = true
		lines.append("%s · %s" % [str(city.name), _who(int(city.owner))])
	var unit = state.unit_at(coord)
	if unit != null and int(unit.hp) > 0 and (int(unit.owner) == 0 or state.map.visible[0].has(coord)):
		any = true
		var kind := str(KIND_NAME.get(str(unit.type_id), str(unit.type_id)))
		lines.append("%s · %s" % [kind, _who(int(unit.owner))])
	if not any:
		lines.append("Empty")
	return lines


func _nudge_tip(origin: Vector2, width: float, height: float) -> Vector2:
	var center := _Hex.axial_to_pixel(_hover, HEX_SIZE)
	var candidates: Array[Vector2] = [
		center + Vector2(HEX_SIZE * 0.95, -height * 0.15),
		center + Vector2(-width - HEX_SIZE * 0.45, -height * 0.15),
		center + Vector2(-width * 0.5, -height - HEX_SIZE * 0.9),
		center + Vector2(-width * 0.5, HEX_SIZE * 0.85),
		origin,
	]
	var best := origin
	var best_score := 1.0e12
	var vp := get_viewport().get_visible_rect().size
	var scale := _screen_scale()
	var hex_box := Rect2(center.x - HEX_SIZE * 0.7, center.y - HEX_SIZE * 0.85, HEX_SIZE * 1.4, HEX_SIZE * 1.7)
	for cand in candidates:
		var box := Rect2(cand, Vector2(width, height))
		var screen: Vector2 = get_viewport().get_canvas_transform() * cand
		var score := _overlap_score(box)
		if box.intersects(hex_box):
			score += 90.0
		if screen.x < 8.0 or screen.y < 128.0:
			score += 600.0
		if screen.x + width * scale > vp.x - 8.0 or screen.y + height * scale > vp.y - 100.0:
			score += 600.0
		if score < best_score:
			best_score = score
			best = cand
	return best


func _who(pid: int) -> String:
	if pid < 0 or state == null:
		return "Neutral"
	return str(state.player_name(pid))


func _path_coords(dest: Vector2i) -> Array[Vector2i]:
	var rev: Array[Vector2i] = []
	var cursor := dest
	var guard := 0
	while cursor != _selected and guard < 64:
		rev.append(cursor)
		guard += 1
		if not _parents.has(cursor):
			var broken: Array[Vector2i] = []
			return broken
		cursor = _parents[cursor]
	rev.append(_selected)
	rev.reverse()
	return rev


func _draw_dashed(pts: PackedVector2Array, color: Color, width: float) -> void:
	var dash := 8.0
	var gap := 5.0
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var span := b - a
		var length := span.length()
		if length < 1.0:
			continue
		var dir := span / length
		var t := 0.0
		var drawing := true
		var guard := 0
		while t < length and guard < 80:
			guard += 1
			var step := dash if drawing else gap
			var t2 := minf(t + step, length)
			if drawing:
				draw_line(a + dir * t, a + dir * t2, color, width, true)
			t = t2
			drawing = not drawing


func _draw_arrow(frm: Vector2, to: Vector2, color: Color) -> void:
	var dir := to - frm
	if dir.length() < 1.0:
		return
	dir = dir.normalized()
	var tip := to
	var back := -dir * 13.0
	var side := Vector2(-dir.y, dir.x) * 6.5
	draw_colored_polygon(PackedVector2Array([tip, tip + back + side, tip + back - side]), color)


func _draw_badge(font: Font, right_center: Vector2, text: String, size: int, color: Color) -> void:
	if text == "":
		return
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var baseline := Vector2(right_center.x - sz.x, right_center.y)
	draw_rect(
		Rect2(baseline.x - 4.0, baseline.y - sz.y - 1.0, sz.x + 8.0, sz.y + 5.0),
		Color(0.02, 0.03, 0.05, 0.88)
	)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_status_mark(at: Vector2, ready: bool) -> void:
	if ready:
		var col := Color(0.28, 0.90, 0.40, 1.0)
		var pts := PackedVector2Array([
			at + Vector2(0.0, -7.0),
			at + Vector2(6.0, 3.0),
			at + Vector2(-6.0, 3.0),
		])
		draw_colored_polygon(pts, Color(0.02, 0.05, 0.03, 0.85))
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(0.0, -5.4),
			at + Vector2(4.4, 2.2),
			at + Vector2(-4.4, 2.2),
		]), col)
		draw_circle(at + Vector2(0.0, -9.2), 2.1, col)
		return
	draw_circle(at, 3.4, Color(0.16, 0.18, 0.16, 0.72))
	draw_circle(at, 2.2, Color(0.42, 0.46, 0.42, 0.55))


func _draw_idle_mark(at: Vector2) -> void:
	var pulse := 0.4 + 0.6 * sin(_shimmer * 5.0)
	draw_circle(at, 11.0, Color(0.12, 0.08, 0.03, 0.62 + 0.28 * pulse))
	draw_circle(at, 8.4, Color(0.98, 0.76, 0.16, 0.62 + 0.38 * pulse))
	var font := _ui_font()
	if font == null:
		return
	var size := 18
	var text := "!"
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(font, Vector2(at.x - sz.x * 0.5, at.y + sz.y * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.18, 0.09, 0.02))


func _city_needs_order(city) -> bool:
	return str(city.order) == ""


func _update_hover() -> void:
	if _hover_lock:
		return
	var next := false
	var coord := Vector2i.ZERO
	if state != null and state.map != null and _cam != null and not _dragging:
		var under := get_viewport().gui_get_hovered_control()
		if under == null:
			coord = _Hex.pixel_to_axial(get_global_mouse_position(), HEX_SIZE)
			if state.map.tiles.has(coord):
				next = true
	if next == _has_hover and (not next or coord == _hover):
		return
	_has_hover = next
	_hover = coord
	queue_redraw()


func _owner_anchor(unit, body: Rect2) -> Vector2:
	var font := _ui_font()
	var text := _short_owner(int(unit.owner))
	var size := _label_size(12)
	var sz := Vector2(36, 14)
	if font != null:
		sz = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var center := body.get_center()
	# Below the figure first, then the sides, so the tag never sits on the sprite or a neighbor.
	var spots: Array[Vector2] = [
		Vector2(center.x, body.end.y + 16.0),
		Vector2(body.end.x + sz.x * 0.5 + 10.0, body.end.y + 4.0),
		Vector2(body.position.x - sz.x * 0.5 - 10.0, body.end.y + 4.0),
		Vector2(body.end.x + sz.x * 0.5 + 12.0, center.y + 4.0),
		Vector2(body.position.x - sz.x * 0.5 - 12.0, center.y + 4.0),
		Vector2(center.x, body.position.y - 6.0),
	]
	return _pick_baseline(spots[0], sz, spots)


func _content_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if state == null or state.map == null:
		return rects
	var explored: Dictionary = state.map.explored[0]
	var live: Dictionary = state.map.visible[0]
	for city in state.cities:
		if explored.has(city.pos):
			rects.append(_city_body_rect(city))
	for unit in state.units:
		if int(unit.hp) <= 0:
			continue
		if int(unit.owner) != 0 and not live.has(unit.pos):
			continue
		rects.append(_unit_body_rect(unit))
	return rects


func _city_body_rect(city) -> Rect2:
	var center := _Hex.axial_to_pixel(city.pos, HEX_SIZE)
	var size := _city_size(_city_key(city))
	return Rect2(center.x - size.x * 0.5, center.y - size.y + 18.0, size.x, size.y)


func _unit_body_rect(unit) -> Rect2:
	var center := _Hex.axial_to_pixel(unit.pos, HEX_SIZE)
	var key := str(unit.type_id)
	var sharing := state.city_at(unit.pos) != null
	var lifted := _unit_lift(center, sharing)
	var wh := _unit_wh(key, sharing)
	var w := wh.x
	var h := wh.y
	return Rect2(lifted.x - w * 0.55, lifted.y - h * 0.65, w * 1.1, h * 1.2)


func _name_shifts() -> Array[Vector2]:
	return [
		Vector2.ZERO,
		Vector2(-36, 0), Vector2(36, 0), Vector2(-64, 0), Vector2(64, 0),
		Vector2(0, -14), Vector2(-36, -14), Vector2(36, -14),
		Vector2(0, 12),
	]


func _pick_baseline(prefer: Vector2, sz: Vector2, spots: Array[Vector2]) -> Vector2:
	var best := prefer
	var best_score := 1.0e12
	for spot in spots:
		var origin := Vector2(spot.x - sz.x * 0.5, spot.y)
		var rect := Rect2(origin.x - 2.0, origin.y - sz.y, sz.x + 4.0, sz.y + 3.0)
		var score := _overlap_score(rect) + spot.distance_to(prefer) * 0.08
		if score < best_score:
			best_score = score
			best = spot
			if score <= 0.5:
				break
	return best


func _fit_baseline(baseline_center: Vector2, sz: Vector2) -> Vector2:
	var steps: Array[Vector2] = [Vector2.ZERO]
	steps.append_array(_name_shifts())
	steps.append(Vector2(0, 22))
	steps.append(Vector2(0, -22))
	steps.append(Vector2(48, 14))
	steps.append(Vector2(-48, 14))
	return _pick_baseline(baseline_center, sz, steps) - Vector2(sz.x * 0.5, 0.0)


func _overlap_score(rect: Rect2) -> float:
	var score := 0.0
	for other in _taken:
		var block: Rect2 = other
		if rect.intersects(block):
			score += rect.intersection(block).get_area() + 36.0
	var xf := get_viewport().get_canvas_transform()
	var a: Vector2 = xf * rect.position
	var b: Vector2 = xf * rect.end
	var vp := get_viewport().get_visible_rect().size
	if a.x < 12.0 or b.x > vp.x - 12.0:
		score += 900.0
	if a.y < 124.0:
		score += 900.0
	if b.y > vp.y - 86.0:
		score += 500.0
	return score


func _screen_scale() -> float:
	if _cam == null:
		return 1.0
	return maxf(_cam.zoom.x, 0.05)


func _label_size(screen_px: int) -> int:
	return maxi(11, int(round(float(screen_px) / _screen_scale())))


func _points(center: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for off in _corner_off:
		pts.append(center + off)
	return pts


func _loop(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	if out.size() > 0:
		out.append(out[0])
	return out


func _hex_rect(center: Vector2) -> Rect2:
	var w := HEX_SIZE * sqrt(3.0) * 1.035
	var h := HEX_SIZE * 2.0 * 1.035
	return Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h)


func _diamond(center: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])


func _city_key(city) -> String:
	if bool(city.is_hold) and int(city.owner) < 0:
		return "hold"
	if bool(city.is_capital) and bool(city.wall):
		return "city_capital_walled"
	if bool(city.is_capital):
		return "city_capital"
	if bool(city.wall):
		return "city_walled"
	if int(city.pop) >= 3:
		return "city_town"
	return "city_village"


func _city_size(key: String) -> Vector2:
	match key:
		"city_village":
			return Vector2(46, 46)
		"city_town":
			return Vector2(52, 52)
		"city_walled":
			return Vector2(54, 54)
		"city_capital":
			return Vector2(54, 60)
		"city_capital_walled":
			return Vector2(56, 60)
		"hold":
			return Vector2(52, 48)
		_:
			return Vector2(48, 48)


func _unit_tex(key: String, pid: int) -> Texture2D:
	if pid == 1 and _sprites.get(key + "_1") != null:
		return _sprites[key + "_1"]
	if pid == 2 and _sprites.get(key + "_2") != null:
		return _sprites[key + "_2"]
	return _sprites.get(key)


func _unit_lift(center: Vector2, sharing: bool) -> Vector2:
	# Further right on a city hex so the keep or cottages stay visible.
	if sharing:
		return center + Vector2(26.0, 2.0)
	return center + Vector2(0.0, -8.0)


func _unit_wh(key: String, sharing: bool) -> Vector2:
	var w := 48.0 if key == "skiff" else 38.0
	var h := 34.0 if key == "skiff" else 44.0
	if sharing:
		w *= 0.78
		h *= 0.78
	return Vector2(w, h)


func _draw_pennant(at: Vector2, color: Color, alpha: float) -> void:
	var pole := Color(0.18, 0.14, 0.10, alpha)
	draw_line(at + Vector2(0.0, -1.0), at + Vector2(0.0, 13.0), pole, 1.6, true)
	var flag := PackedVector2Array([
		at + Vector2(0.6, 0.0),
		at + Vector2(11.0, 3.6),
		at + Vector2(0.6, 7.2),
	])
	var fill := Color(color.r, color.g, color.b, alpha)
	draw_colored_polygon(flag, fill)
	draw_polyline(flag + PackedVector2Array([flag[0]]), Color(0.06, 0.05, 0.04, alpha), 0.8, true)


func _terrain_tex(terrain: String, coord: Vector2i) -> Texture2D:
	if state != null:
		var city = state.city_at(coord)
		if city != null:
			var key := _city_key(city)
			if _city_hexes.get(key) != null:
				return _city_hexes[key]
	if not _terrain.has(terrain):
		return null
	var frames: Array = _terrain[terrain]
	if frames.is_empty():
		return null
	var n := absi(coord.x * 13 + coord.y * 29) + absi(coord.x * coord.y)
	return frames[n % frames.size()]


func _terrain_color(terrain: String) -> Color:
	if TERRAIN.has(terrain):
		return TERRAIN[terrain]
	return UNEXPLORED


func _owner_color(pid: int) -> Color:
	if pid == 0:
		return YOU
	if pid == 1:
		return WARLORD
	if pid == 2:
		return BUILDER
	return Color(0.55, 0.55, 0.58)


func _ui_font() -> Font:
	if _font == null:
		_font = ThemeDB.fallback_font
	return _font


func _load_art() -> void:
	for kind in ["ocean", "shallows", "land", "ridge", "ruins"]:
		var frames: Array[Texture2D] = []
		for i in 3:
			var tex := _tex("res://assets/terrain/%s_%d.png" % [kind, i])
			if tex != null:
				frames.append(tex)
		_terrain[kind] = frames
	_wave = _tex("res://assets/terrain/wave.png")
	for key in ["city_village", "city_town", "city_walled", "city_capital", "city_capital_walled", "hold"]:
		_city_hexes[key] = _tex("res://assets/terrain/%s.png" % key)
	_shadow = _tex("res://assets/shadow.png")
	_swords = _tex("res://assets/icons/swords.png")
	for key in _SPRITE_KEYS:
		_sprites[key] = _tex("res://assets/sprites/%s.png" % key)
		_banners[key] = _tex("res://assets/sprites/banners/%s.png" % key)
		if key in ["levy", "marine", "skiff"]:
			_sprites[key + "_1"] = _tex("res://assets/sprites/%s_1.png" % key)
			_sprites[key + "_2"] = _tex("res://assets/sprites/%s_2.png" % key)


## Prefer the imported texture. A fresh `rm -rf .godot` has no cache yet, so fall back to the source PNG and stay quiet.
func _tex(path: String) -> Texture2D:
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
