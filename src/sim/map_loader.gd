class_name MapLoader
## Reads hand-made map files (JSON). See maps/README.md for the format.


class Result:
	## Null if loading failed.
	var map: GameMap
	var error: String


static func load_file(path: String, catalog: TerrainCatalog) -> Result:
	if not FileAccess.file_exists(path):
		return _failure("No such file: " + path)
	return parse(FileAccess.get_file_as_string(path), catalog)


static func parse(text: String, catalog: TerrainCatalog) -> Result:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failure("Invalid JSON on line %d" % json.get_error_line())
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failure("A map must be a JSON object")
	var data: Dictionary = json.data
	var terrain_legend: Variant = PlainData.read_dictionary(data, "terrain")
	var feature_legend: Variant = PlainData.read_dictionary(data, "features")
	var rows: Variant = PlainData.read_array(data, "rows")
	var starts: Variant = PlainData.read_array(data, "starts")
	if terrain_legend == null or feature_legend == null or rows == null or starts == null:
		return _failure("A map needs 'terrain', 'features', 'rows' and 'starts'")
	var terrain_codes: Dictionary = terrain_legend
	var feature_codes: Dictionary = feature_legend
	var row_list: Array = rows

	var map: GameMap = GameMap.new()
	map.height = row_list.size()
	if map.height < 1 or map.height > GameMap.MAX_SIDE:
		return _failure("A map needs 1 to %d rows" % GameMap.MAX_SIDE)
	for row: int in map.height:
		if typeof(row_list[row]) != TYPE_STRING:
			return _failure("Row %d is not text" % row)
		var row_text: String = row_list[row]
		var cells: PackedStringArray = row_text.split(" ", false)
		if row == 0:
			map.width = cells.size()
		if cells.size() != map.width or map.width < 1 or map.width > GameMap.MAX_SIDE:
			return _failure("Row %d has the wrong number of tiles" % row)
		for column: int in map.width:
			# One terrain character, then a character for each feature.
			var cell: String = cells[column]
			var terrain: Variant = terrain_codes.get(cell.substr(0, 1))
			var features: Array = []
			for i: int in range(1, cell.length()):
				features.append(feature_codes.get(cell[i]))
			if typeof(terrain) != TYPE_STRING \
					or features.any(func(id: Variant) -> bool: return typeof(id) != TYPE_STRING):
				return _failure("Unknown tile '%s' in row %d" % [cell, row])
			var terrain_id: String = terrain
			map.tiles[Hex.from_offset(Vector2i(column, row))] = Tile.new(terrain_id, "+".join(features))

	var wraps: Variant = data.get("wraps", false)
	if typeof(wraps) != TYPE_BOOL:
		return _failure("'wraps' must be true or false")
	map.wraps = wraps

	var start_list: Array = starts
	for start_input: Variant in start_list:
		var offset: Variant = PlainData.read_hex({"offset": start_input}, "offset")
		if offset == null:
			return _failure("Each start must be [column, row]")
		var offset_position: Vector2i = offset
		map.starts.append(Hex.from_offset(offset_position))

	var misplaced: String = _place_resources(map, data.get("resources", []))
	if not misplaced.is_empty():
		return _failure(misplaced)

	var error: String = map.validate(catalog)
	if not error.is_empty():
		return _failure(error)
	var result: Result = Result.new()
	result.map = map
	return result


## Puts the listed resources on their tiles. Why one cannot be, or an empty string.
static func _place_resources(map: GameMap, input: Variant) -> String:
	if typeof(input) != TYPE_ARRAY:
		return "'resources' must be a list"
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_DICTIONARY:
			return "Each resource needs 'at' and 'id'"
		var entry: Dictionary = entry_input
		var offset: Variant = PlainData.read_hex(entry, "at")
		var id: Variant = PlainData.read_string(entry, "id")
		var amount: Variant = PlainData.to_int_or_null(entry.get("amount", 0))
		if offset == null or id == null or amount == null:
			return "Each resource needs 'at' as [column, row] and 'id'"
		var at: Vector2i = offset
		var tile: Tile = map.get_tile(Hex.from_offset(at))
		if tile == null:
			return "A resource is off the map, at %s" % at
		if not tile.resource_id.is_empty():
			return "Two resources share the tile at %s" % at
		tile.resource_id = id
		tile.amount = amount
	return ""


static func _failure(error: String) -> Result:
	var result: Result = Result.new()
	result.error = error
	return result
