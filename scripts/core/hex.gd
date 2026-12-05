class_name Hex
extends RefCounted

## Pointy-top axial hex helpers. Coords are Vector2i(q, r). Cube s = -q - r.

const NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, -1),
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
]

static func neighbors(coord: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for offset in NEIGHBORS:
		out.append(coord + offset)
	return out


static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq := a.x - b.x
	var dr := a.y - b.y
	var ds := (-a.x - a.y) - (-b.x - b.y)
	return int((absi(dq) + absi(dr) + absi(ds)) / 2)


static func less(a: Vector2i, b: Vector2i) -> bool:
	if a.y == b.y:
		return a.x < b.x
	return a.y < b.y


static func sort_coords(coords: Array) -> void:
	coords.sort_custom(func(a, b):
		return less(a, b)
	)


static func disk(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius < 0:
		return out
	for q in range(-radius, radius + 1):
		var r1: int = maxi(-radius, -q - radius)
		var r2: int = mini(radius, -q + radius)
		for r in range(r1, r2 + 1):
			out.append(center + Vector2i(q, r))
	return out


static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius < 0:
		return out
	if radius == 0:
		out.append(center)
		return out
	var coord := center + NEIGHBORS[4] * radius
	for side in 6:
		for _step in radius:
			out.append(coord)
			coord += NEIGHBORS[side]
	return out


static func axial_to_pixel(coord: Vector2i, size: float) -> Vector2:
	var q := float(coord.x)
	var r := float(coord.y)
	var x := size * (sqrt(3.0) * q + sqrt(3.0) / 2.0 * r)
	var y := size * (1.5 * r)
	return Vector2(x, y)


static func pixel_to_axial(pixel: Vector2, size: float) -> Vector2i:
	var q := (sqrt(3.0) / 3.0 * pixel.x - 1.0 / 3.0 * pixel.y) / size
	var r := (2.0 / 3.0 * pixel.y) / size
	return _cube_round(q, r)


static func _cube_round(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rq := roundi(q)
	var rr := roundi(r)
	var rs := roundi(s)
	var dq := absf(float(rq) - q)
	var dr := absf(float(rr) - r)
	var ds := absf(float(rs) - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(rq, rr)
