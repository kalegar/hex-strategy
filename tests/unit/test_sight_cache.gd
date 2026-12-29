extends GutTest
## In a game being played, what can be seen from a hex is traced once, as nothing
## changes the ground (issue #93).

var _rules: Ruleset
var _state: GameState
var _player: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 12:
		var cells: Array[String] = []
		for column: int in 20:
			# Some cover and some high ground, so that where one stands matters.
			cells.append("Gh" if column % 7 == 3 else ("Gf" if (column + row) % 5 == 0 else "G"))
		rows.append(" ".join(cells))
	_state = GameState.new(3)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"},
		"features": {"f": "forest", "h": "hills"}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_player = _state.add_player("A").id
	LocalSession.new(Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities())


func test_units_that_have_not_moved_are_not_traced_again() -> void:
	_add("warrior", 4, 4)
	_add("warrior", 12, 6)
	Visibility.visible_hexes(_state, _rules, _player)
	var before: int = Visibility.sights_traced
	Visibility.visible_hexes(_state, _rules, _player)
	assert_eq(Visibility.sights_traced - before, 0)


func test_only_a_unit_that_has_moved_is_traced() -> void:
	var mover: Unit = _add("warrior", 4, 4)
	_add("warrior", 12, 6)
	Visibility.visible_hexes(_state, _rules, _player)
	mover.position = _at(5, 4)
	var before: int = Visibility.sights_traced
	Visibility.visible_hexes(_state, _rules, _player)
	assert_eq(Visibility.sights_traced - before, 1)


func test_units_that_see_alike_from_one_hex_are_traced_once() -> void:
	_add("warrior", 4, 4)
	_add("warrior", 4, 4)
	var before: int = Visibility.sights_traced
	Visibility.visible_hexes(_state, _rules, _player)
	assert_eq(Visibility.sights_traced - before, 1)


func test_units_that_see_farther_see_more_from_the_same_hex() -> void:
	_rules.units["scout"] = _rules.units["scout"].duplicate()
	_rules.units["scout"].sight = 4
	var near: Unit = _add("warrior", 8, 5)
	var far: Unit = _add("scout", 8, 5)
	var from_near: Dictionary = Visibility.unit_sight(_state, _rules, near)
	var from_far: Dictionary = Visibility.unit_sight(_state, _rules, far)
	assert_gt(from_far.size(), from_near.size())


func test_what_is_seen_is_the_same_as_without_having_looked_before() -> void:
	var mover: Unit = _add("warrior", 2, 2)
	_add("scout", 14, 8)
	for column: int in range(2, 14):
		mover.position = _at(column, 2 + column % 3)
		var fresh: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
		assert_eq(
			Visibility.visible_hexes(_state, _rules, _player),
			Visibility.visible_hexes(fresh, _rules, _player), "at column %d" % column
		)


func test_what_is_kept_cannot_be_changed() -> void:
	var unit: Unit = _add("warrior", 4, 4)
	assert_true(Visibility.unit_sight(_state, _rules, unit).is_read_only())


func test_the_ground_of_a_game_not_being_played_can_still_change() -> void:
	var other: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	var unit: Unit = _add("warrior", 8, 5)
	other.add_entity(Unit.create(_rules.units["warrior"], _player, unit.position))
	var before: int = Visibility.visible_hexes(other, _rules, _player).size()
	for hex: Vector2i in Hex.ring(unit.position, 1):
		other.map.tiles[hex] = Tile.new("mountain")
	assert_lt(Visibility.visible_hexes(other, _rules, _player).size(), before)


func _add(type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], _player, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
