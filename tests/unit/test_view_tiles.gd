extends GutTest
## A view makes one tile object for all the tiles that are alike, as making one
## for every hex was most of the cost of building it (issue #166).

var _rules: Ruleset
var _state: GameState
var _session: LocalSession
var _human: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 10:
		rows.append(" ".join(Array(range(30)).map(func(_i: int) -> String: return "G")))
	_state = GameState.new(5)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_human = _state.add_player("Human").id
	_state.add_entity(Unit.create(_rules.units["warrior"], _human, _at(5, 5)))
	_session = LocalSession.new(
		Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities()
	)


func test_tiles_alike_in_a_view_are_one_object() -> void:
	var view: GameState = _session.get_view(_human)
	assert_same(view.map.get_tile(_at(5, 5)), view.map.get_tile(_at(6, 5)), "in sight")
	assert_same(view.map.get_tile(_at(20, 5)), view.map.get_tile(_at(25, 5)), "never seen")
	assert_not_same(view.map.get_tile(_at(5, 5)), view.map.get_tile(_at(20, 5)))


func test_tiles_that_differ_in_anything_are_not() -> void:
	_state.map.get_tile(_at(6, 5)).road_id = "road"
	_state.map.get_tile(_at(4, 5)).work["farm"] = 1
	_state.map.get_tile(_at(5, 4)).work["farm"] = 2
	var view: GameState = _session.get_view(_human)
	assert_eq(view.map.get_tile(_at(6, 5)).road_id, "road")
	assert_eq(view.map.get_tile(_at(5, 5)).road_id, "")
	assert_eq(view.map.get_tile(_at(4, 5)).work.get("farm", 0), 1)
	assert_eq(view.map.get_tile(_at(5, 4)).work.get("farm", 0), 2)
	assert_eq(view.map.get_tile(_at(5, 5)).work.size(), 0)


func test_a_view_shares_no_tile_with_the_game_or_an_earlier_view() -> void:
	var first: GameState = _session.get_view(_human)
	var second: GameState = _session.get_view(_human)
	for hex: Vector2i in _state.map.tiles:
		assert_false(is_same(first.map.get_tile(hex), _state.map.get_tile(hex)))
		assert_false(is_same(first.map.get_tile(hex), second.map.get_tile(hex)))


func test_a_view_holds_what_its_plain_data_does() -> void:
	_state.map.get_tile(_at(6, 5)).road_id = "road"
	var data: Dictionary = Visibility.view_data(_state, _rules, _human)
	assert_eq(
		_session.get_view(_human).map.to_dict(), data["map"] as Dictionary
	)


func test_a_loaded_game_has_a_tile_for_every_hex() -> void:
	# Commands change tiles, so there they must not be shared.
	var loaded: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_not_same(loaded.map.get_tile(_at(1, 1)), loaded.map.get_tile(_at(2, 1)))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
