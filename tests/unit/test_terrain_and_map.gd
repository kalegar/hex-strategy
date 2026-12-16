extends GutTest

const TEST_MAP: String = "res://maps/twin_shores.json"

var _catalog: TerrainCatalog


func before_all() -> void:
	_catalog = TerrainCatalog.load_default()


func test_catalog_loads_every_definition() -> void:
	assert_eq(_catalog.terrains.size(), 5)
	assert_eq(_catalog.features.size(), 2)
	for feature: FeatureType in _catalog.features.values():
		for terrain_id: String in feature.allowed_terrain:
			assert_has(_catalog.terrains, terrain_id)


func test_feature_modifies_its_terrain() -> void:
	var tile: Tile = Tile.new("grassland", "forest")
	var yields: Yields = _catalog.yields(tile)
	assert_eq([yields.food, yields.production, yields.gold], [1, 1, 0])
	assert_eq(_catalog.movement_cost(tile), 2)
	assert_eq(_catalog.defence(tile), 25)


func test_yields_are_never_negative() -> void:
	assert_eq(_catalog.yields(Tile.new("desert", "hills")).food, 0)


func test_passability() -> void:
	assert_true(_catalog.is_passable(Tile.new("plains")))
	assert_false(_catalog.is_passable(Tile.new("water")))
	assert_false(_catalog.is_passable(Tile.new("mountain")))


func test_offset_conversion_round_trips() -> void:
	for row: int in range(-3, 4):
		for column: int in range(-3, 4):
			var offset: Vector2i = Vector2i(column, row)
			assert_eq(Hex.to_offset(Hex.from_offset(offset)), offset)
	# Odd rows are shifted east: below (0, 0) is its south-east neighbour.
	assert_eq(Hex.from_offset(Vector2i(0, 1)), Hex.neighbor(Vector2i.ZERO, 5))


func test_test_map_loads() -> void:
	var map: GameMap = _load_test_map()
	assert_eq(Vector2i(map.width, map.height), Vector2i(20, 12))
	assert_eq(map.tiles.size(), 240)
	assert_eq(map.starts.size(), 2)


func test_test_map_is_the_same_for_both_players() -> void:
	var map: GameMap = _load_test_map()
	var last: Vector2i = Vector2i(map.width - 1, map.height - 1)
	for hex: Vector2i in map.tiles:
		var opposite: Vector2i = Hex.from_offset(last - Hex.to_offset(hex))
		assert_eq(map.tiles[opposite].terrain_id, map.tiles[hex].terrain_id)
		assert_eq(map.tiles[opposite].feature_id, map.tiles[hex].feature_id)
	assert_eq(Hex.from_offset(last - Hex.to_offset(map.starts[0])), map.starts[1])


func test_test_map_starts_are_connected_by_land() -> void:
	var map: GameMap = _load_test_map()
	var reached: Dictionary[Vector2i, bool] = {map.starts[0]: true}
	var frontier: Array[Vector2i] = [map.starts[0]]
	while not frontier.is_empty():
		for next: Vector2i in Hex.neighbors(frontier.pop_back()):
			var tile: Tile = map.get_tile(next)
			if tile != null and _catalog.is_passable(tile) and not reached.has(next):
				reached[next] = true
				frontier.append(next)
	assert_has(reached, map.starts[1])


func test_map_survives_saving_with_the_state() -> void:
	var state: GameState = GameState.new(1)
	state.map = _load_test_map()
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(state.to_dict())), TypeRegistry.new()
	)
	assert_eq(restored.map.to_dict(), state.map.to_dict())
	assert_eq(restored.map.validate(_catalog), "")


func test_bad_map_files_are_rejected() -> void:
	var good: Dictionary = {
		"terrain": {"G": "grassland", "W": "water", "X": "lava"},
		"features": {"f": "forest"},
		"rows": ["G G", "G W"],
		"starts": [[0, 0]],
	}
	assert_eq(MapLoader.parse(JSON.stringify(good), _catalog).error, "")
	var changes: Array[Dictionary] = [
		{"rows": []},
		{"rows": ["G G", "G"]},
		{"rows": ["G ?"]},
		{"rows": ["G X"]},
		{"rows": ["G Wf"]},
		{"rows": ["G Gz"]},
		{"starts": [[5, 5]]},
		{"starts": [[1, 1]]},
		{"starts": [[0, 0], [0, 0]]},
		{"starts": [[0]]},
	]
	for change: Dictionary in changes:
		var result: MapLoader.Result = MapLoader.parse(
			JSON.stringify(good.merged(change, true)), _catalog
		)
		assert_null(result.map, str(change))
		assert_ne(result.error, "", str(change))
	assert_null(MapLoader.parse("not json", _catalog).map)
	assert_null(MapLoader.load_file("res://maps/missing.json", _catalog).map)


func _load_test_map() -> GameMap:
	var result: MapLoader.Result = MapLoader.load_file(TEST_MAP, _catalog)
	assert_eq(result.error, "")
	return result.map
