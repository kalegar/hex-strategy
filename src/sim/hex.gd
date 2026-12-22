class_name Hex
## Hex grid math for pointy-top hexes in axial coordinates.
##
## A hex is a Vector2i holding (q, r): q increases to the east, r to the south-east.
## The third cube coordinate is implied: s = -q - r.
##
## All neighbour and distance logic belongs here. Do not do hex arithmetic
## elsewhere. These functions work on an endless grid; a map that wraps east to
## west passes its width to `wrapped` and `nearest`, so ask the GameMap for
## neighbours, distances, ranges and lines of hexes on a map.

## Offsets to the six neighbours, counter-clockwise on screen starting from east.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0),  # east
	Vector2i(1, -1),  # north-east
	Vector2i(0, -1),  # north-west
	Vector2i(-1, 0),  # west
	Vector2i(-1, 1),  # south-west
	Vector2i(0, 1),  # south-east
]

## Pushes line samples off hex edges, so ties always break the same way.
const _NUDGE_Q: float = 1e-6
const _NUDGE_R: float = 2e-6


## The adjacent hex in DIRECTIONS[direction].
static func neighbor(hex: Vector2i, direction: int) -> Vector2i:
	return hex + DIRECTIONS[direction]


static func neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for offset: Vector2i in DIRECTIONS:
		result.append(hex + offset)
	return result


## Number of steps between two hexes, ignoring terrain.
@warning_ignore("integer_division")  # The sum is always even.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d: Vector2i = a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


## Hexes exactly `radius` steps from `center`. Empty if the radius is negative.
static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if radius < 0:
		return result
	if radius == 0:
		result.append(center)
		return result
	var hex: Vector2i = center + DIRECTIONS[4] * radius
	for direction: int in DIRECTIONS.size():
		for step: int in radius:
			result.append(hex)
			hex = neighbor(hex, direction)
	return result


## Hexes within `radius` steps of `center`, including the center.
static func hexes_in_range(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for q: int in range(-radius, radius + 1):
		for r: int in range(maxi(-radius, -q - radius), mini(radius, -q + radius) + 1):
			result.append(center + Vector2i(q, r))
	return result


## Hexes on the straight line from `a` to `b`, including both ends. Where the line
## runs along the edge between two hexes, `side` (1 or -1) picks one of them.
static func line(a: Vector2i, b: Vector2i, side: float = 1.0) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var steps: int = distance(a, b)
	for i: int in steps + 1:
		var t: float = 0.0 if steps == 0 else float(i) / steps
		result.append(from_fractional(
			lerpf(a.x, b.x, t) + _NUDGE_Q * side,
			lerpf(a.y, b.y, t) + _NUDGE_R * side
		))
	return result


## The same hex within columns 0 to width - 1 of a map that wraps. A width of 0
## means that it does not.
static func wrapped(hex: Vector2i, width: int) -> Vector2i:
	if width <= 0:
		return hex
	var offset: Vector2i = to_offset(hex)
	return from_offset(Vector2i(posmod(offset.x, width), offset.y))


## Of the copies of `to`, one every `width` columns, the one closest to `from`. It
## may be off the map.
static func nearest(from: Vector2i, to: Vector2i, width: int) -> Vector2i:
	if width <= 0:
		return to
	var turns: int = roundi(float(to_offset(from).x - to_offset(to).x) / width)
	var best: Vector2i = to + Vector2i(turns * width, 0)
	# Rows are staggered, so the columns alone can be one turn out.
	for shift: int in [-width, width]:
		var other: Vector2i = to + Vector2i(turns * width + shift, 0)
		if distance(from, other) < distance(from, best):
			best = other
	return best


## The hex containing the fractional axial position (q, r).
static func from_fractional(q: float, r: float) -> Vector2i:
	var s: float = -q - r
	var rounded_q: float = roundf(q)
	var rounded_r: float = roundf(r)
	var rounded_s: float = roundf(s)
	var error_q: float = absf(rounded_q - q)
	var error_r: float = absf(rounded_r - r)
	var error_s: float = absf(rounded_s - s)
	# Rounding each axis alone can break q + r + s = 0; recompute the worst one.
	if error_q > error_r and error_q > error_s:
		rounded_q = -rounded_r - rounded_s
	elif error_r > error_s:
		rounded_r = -rounded_q - rounded_s
	return Vector2i(int(rounded_q), int(rounded_r))


## Axial hex for a (column, row) position in a rectangular map, where odd rows are
## shifted half a hex to the east.
@warning_ignore("integer_division")  # The dividend is always even.
static func from_offset(offset: Vector2i) -> Vector2i:
	return Vector2i(offset.x - (offset.y - (offset.y & 1)) / 2, offset.y)


## The (column, row) position of an axial hex. The reverse of from_offset.
@warning_ignore("integer_division")  # The dividend is always even.
static func to_offset(hex: Vector2i) -> Vector2i:
	return Vector2i(hex.x + (hex.y - (hex.y & 1)) / 2, hex.y)
