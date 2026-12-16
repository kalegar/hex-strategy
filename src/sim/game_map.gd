class_name GameMap
extends RefCounted
## A rectangular hex map. Tiles are keyed by axial hex; the rectangle is laid out
## in offset columns and rows (see Hex.from_offset).

const MAX_SIDE: int = 256

var width: int = 0
var height: int = 0
var tiles: Dictionary[Vector2i, Tile] = {}
## One starting hex per player the map supports, in player order.
var starts: Array[Vector2i] = []


## The tile at a hex, or null if the hex is off the map.
func get_tile(hex: Vector2i) -> Tile:
	return tiles.get(hex)


## Why the map's contents are not valid, or an empty string if they are.
func validate(catalog: TerrainCatalog) -> String:
	for hex: Vector2i in tiles:
		var error: String = catalog.check_tile(tiles[hex])
		if not error.is_empty():
			return "%s at column/row %s" % [error, Hex.to_offset(hex)]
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
			tile_list.append([tile.terrain_id, tile.feature_id])
	var start_list: Array[Array] = []
	for start: Vector2i in starts:
		start_list.append(PlainData.hex_to_data(start))
	return {"width": width, "height": height, "tiles": tile_list, "starts": start_list}


## The decoded map, or null if the input is malformed. Does not check the IDs;
## use validate for that.
static func from_dict(input: Variant) -> GameMap:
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
	var tile_inputs: Array = tile_list
	if map.width < 0 or map.width > MAX_SIDE or map.height < 0 or map.height > MAX_SIDE \
			or tile_inputs.size() != map.width * map.height:
		return null
	for i: int in tile_inputs.size():
		if typeof(tile_inputs[i]) != TYPE_ARRAY:
			return null
		var pair: Array = tile_inputs[i]
		if pair.size() != 2 or typeof(pair[0]) != TYPE_STRING or typeof(pair[1]) != TYPE_STRING:
			return null
		var terrain: String = pair[0]
		var feature: String = pair[1]
		@warning_ignore("integer_division")
		var offset: Vector2i = Vector2i(i % map.width, i / map.width)
		map.tiles[Hex.from_offset(offset)] = Tile.new(terrain, feature)
	var start_inputs: Array = start_list
	for start_input: Variant in start_inputs:
		var start: Variant = PlainData.read_hex({"hex": start_input}, "hex")
		if start == null:
			return null
		var start_hex: Vector2i = start
		map.starts.append(start_hex)
	return map
