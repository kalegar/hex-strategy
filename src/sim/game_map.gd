class_name GameMap
extends RefCounted
## A rectangular hex map. Tiles are keyed by axial hex; the rectangle is laid out
## in offset columns and rows (see Hex.from_offset).

const MAX_SIDE: int = 256
## A wrapping map must be wide enough that no part of it shows twice on screen.
const MIN_WRAP_WIDTH: int = 60

var width: int = 0
var height: int = 0
## Whether the east edge joins the west edge.
var wraps: bool = false
var tiles: Dictionary[Vector2i, Tile] = {}
## Set on the map of a game being played, where nothing changes the terrain or
## features, so that what can be seen from a hex is traced only once.
var keeps_sights: bool = false
## What has been traced, by hex and range.
var sights: Dictionary[Vector3i, Dictionary] = {}
## One starting hex per player the map supports, in player order.
var starts: Array[Vector2i] = []


## The hex on the map that a position on the endless grid stands for. It can still
## be off the north or south edge.
func wrapped(hex: Vector2i) -> Vector2i:
	return Hex.wrapped(hex, _wrap_width())


func neighbors(hex: Vector2i) -> Array[Vector2i]:
	return _wrap_all(Hex.neighbors(hex))


## Steps between two hexes, the shorter way round.
func distance(a: Vector2i, b: Vector2i) -> int:
	return Hex.distance(a, Hex.nearest(a, b, _wrap_width()))


func hexes_in_range(center: Vector2i, radius: int) -> Array[Vector2i]:
	return _wrap_all(Hex.hexes_in_range(center, radius))


## The hexes on the straight line from `a` to `b`, the shorter way round.
func line(a: Vector2i, b: Vector2i, side: float = 1.0) -> Array[Vector2i]:
	return _wrap_all(Hex.line(a, Hex.nearest(a, b, _wrap_width()), side))


func _wrap_width() -> int:
	return width if wraps else 0


func _wrap_all(hexes: Array[Vector2i]) -> Array[Vector2i]:
	for i: int in hexes.size():
		hexes[i] = wrapped(hexes[i])
	return hexes


## A walk as hexes on the endless grid, each beside the one before.
func unrolled(hexes: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex: Vector2i in hexes:
		if not result.is_empty():
			hex = Hex.nearest(result.back(), hex, _wrap_width())
		result.append(hex)
	return result


## The tile at a hex, or null if the hex is off the map.
func get_tile(hex: Vector2i) -> Tile:
	return tiles.get(hex)


## Why the map's contents are not valid, or an empty string if they are.
func validate(catalog: TerrainCatalog) -> String:
	for hex: Vector2i in tiles:
		var error: String = catalog.check_tile(tiles[hex])
		if not error.is_empty():
			return "%s at column/row %s" % [error, Hex.to_offset(hex)]
	if wraps and width < MIN_WRAP_WIDTH:
		return "A map that wraps needs at least %d columns" % MIN_WRAP_WIDTH
	var seen: Dictionary[Vector2i, bool] = {}
	for start: Vector2i in starts:
		if not tiles.has(start):
			return "Start position is off the map"
		if not catalog.is_passable(tiles[start]):
			return "Start position is impassable"
		if seen.has(start):
			return "Two players share a start position"
		seen[start] = true
	return ""


func to_dict() -> Dictionary:
	var tile_list: Array[Array] = []
	for row: int in height:
		for column: int in width:
			var tile: Tile = tiles[Hex.from_offset(Vector2i(column, row))]
			tile_list.append(tile.to_data())
	var start_list: Array[Array] = []
	for start: Vector2i in starts:
		start_list.append(PlainData.hex_to_data(start))
	return {
		"width": width, "height": height, "wraps": wraps,
		"tiles": tile_list, "starts": start_list,
	}


## The decoded map, or null if the input is malformed. Does not check the IDs;
## use validate for that. `alike_as_one` gives tiles with the same data one object
## between them, which is much quicker, but only for a map nothing will change.
static func from_dict(input: Variant, alike_as_one: bool = false) -> GameMap:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var map_width: Variant = PlainData.read_int(dictionary, "width")
	var map_height: Variant = PlainData.read_int(dictionary, "height")
	var tile_list: Variant = PlainData.read_array(dictionary, "tiles")
	var start_list: Variant = PlainData.read_array(dictionary, "starts")
	if map_width == null or map_height == null or tile_list == null or start_list == null:
		return null

	var map: GameMap = GameMap.new()
	map.width = map_width
	map.height = map_height
	# Maps saved before this setting do not wrap.
	var wrapping: Variant = dictionary.get("wraps", false)
	if typeof(wrapping) != TYPE_BOOL:
		return null
	map.wraps = wrapping
	var tile_inputs: Array = tile_list
	if map.width < 0 or map.width > MAX_SIDE or map.height < 0 or map.height > MAX_SIDE \
			or tile_inputs.size() != map.width * map.height:
		return null
	# The tiles made so far, by their data.
	var made: Dictionary[Array, Tile] = {}
	for i: int in tile_inputs.size():
		var data: Variant = tile_inputs[i]
		var tile: Tile = null
		if alike_as_one and typeof(data) == TYPE_ARRAY:
			tile = made.get(data)
		if tile == null:
			tile = Tile.from_data(data)
			if tile == null:
				return null
			if alike_as_one:
				made[data] = tile
		@warning_ignore("integer_division")
		var offset: Vector2i = Vector2i(i % map.width, i / map.width)
		map.tiles[Hex.from_offset(offset)] = tile
	var start_inputs: Array = start_list
	for start_input: Variant in start_inputs:
		var start: Variant = PlainData.read_hex({"hex": start_input}, "hex")
		if start == null:
			return null
		var start_hex: Vector2i = start
		map.starts.append(start_hex)
	return map
