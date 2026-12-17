extends GutTest
## Height levels for line of sight, and tiles with several features (issue #25).

var _rules: Ruleset
var _state: GameState
var _a: int
var _viewer: Unit


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 7:
		rows.append("P P P P P P P P P P P P")
	_state = GameState.new(3)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"P": "plains"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_viewer = Unit.create(_rules.units["warrior"], _a, _at(2, 3))
	_state.add_entity(_viewer)


# The viewer looks east along a row, past the tile next to it.

func test_from_flat_ground_forest_and_hills_hide_what_is_behind() -> void:
	for cover: String in ["forest", "hills", "forest+hills"]:
		assert_false(_sees_past("", cover), cover)
	assert_true(_sees_past("", ""))


func test_from_a_hill_a_unit_sees_over_forest() -> void:
	assert_true(_sees_past("hills", "forest"))
	assert_true(_sees_past("forest+hills", "forest"))


func test_from_a_hill_hills_and_mountains_still_block() -> void:
	assert_false(_sees_past("hills", "hills"))
	assert_false(_sees_past("hills", "forest+hills"))
	_state.map.tiles[_at(3, 3)] = Tile.new("mountain")
	_state.map.tiles[_viewer.position] = Tile.new("plains", "hills")
	assert_does_not_have(Visibility.unit_sight(_state, _rules, _viewer), _at(4, 3))


func test_standing_in_forest_is_not_high_ground() -> void:
	assert_false(_sees_past("forest", "forest"))


func test_the_players_view_sees_the_same_tiles_from_a_hill() -> void:
	_state.map.tiles[_viewer.position] = Tile.new("plains", "hills")
	for hex: Vector2i in Hex.neighbors(_viewer.position):
		_state.map.tiles[hex] = Tile.new("plains", "forest")
	Visibility.reveal(_state, _rules, _a)
	var view: GameState = GameState.from_dict(
		Visibility.view_data(_state, _rules, _a), GameTypes.entities()
	)
	var real: Dictionary = Visibility.visible_hexes(_state, _rules, _a)
	assert_has(real, _at(4, 3))
	assert_eq_deep(Visibility.visible_hexes(view, _rules, _a), real)


func test_a_tile_can_hold_forest_and_hills() -> void:
	var tile: Tile = Tile.new("plains", "hills+forest")
	assert_eq(tile.features, ["forest", "hills"] as Array[String])
	assert_eq(_rules.terrain.check_tile(tile), "")
	assert_eq(Tile.from_data(tile.to_data()).features, tile.features)
	assert_eq(tile.copy().features, tile.features)
	assert_ne(_rules.terrain.check_tile(Tile.new("desert", "forest+hills")), "")
	assert_ne(_rules.terrain.check_tile(Tile.new("plains", "hills+hills")), "")


func test_the_features_numbers_add_up() -> void:
	var plain: Tile = Tile.new("plains")
	var both: Tile = Tile.new("plains", "forest+hills")
	var catalog: TerrainCatalog = _rules.terrain
	var food: int = catalog.features["forest"].food + catalog.features["hills"].food
	assert_eq(catalog.yields(both).food, maxi(0, catalog.yields(plain).food + food))
	assert_eq(catalog.movement_cost(both), catalog.movement_cost(plain) + 2)
	assert_eq(catalog.defence(both), catalog.defence(plain) + 50)


func test_maps_can_give_a_tile_several_features() -> void:
	var result: MapLoader.Result = MapLoader.parse(JSON.stringify({
		"terrain": {"P": "plains"}, "features": {"f": "forest", "h": "hills"},
		"rows": ["Phf P"], "starts": [],
	}), _rules.terrain)
	assert_eq(result.error, "")
	assert_eq(result.map.tiles[_at(0, 0)].features, ["forest", "hills"] as Array[String])


func test_a_mine_can_go_on_a_forested_hill_but_a_farm_cannot() -> void:
	var tile: Tile = Tile.new("plains", "forest+hills")
	assert_true(BuildCommand._suits(_rules.terrain.improvements["mine"], tile))
	assert_false(BuildCommand._suits(_rules.terrain.improvements["farm"], tile))


func test_the_tile_panel_names_every_feature() -> void:
	var text: String = TilePanel.describe(Tile.new("plains", "forest+hills"), _rules.terrain)
	assert_string_contains(text, "Forest")
	assert_string_contains(text, "Hills")


## Whether the viewer, on the first cover, sees beyond the second next to it.
func _sees_past(under: String, cover: String) -> bool:
	_state.map.tiles[_viewer.position] = Tile.new("plains", under)
	_state.map.tiles[_at(3, 3)] = Tile.new("plains", cover)
	return Visibility.unit_sight(_state, _rules, _viewer).has(_at(4, 3))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
