extends GutTest
## Entering a tile next to an enemy military unit ends a unit's movement (issue #31).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _start: Vector2i


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(3)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_state.diplomacy.declare_war(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_start = Hex.from_offset(Vector2i(5, 4))


func test_a_tile_next_to_a_seen_enemy_ends_the_movement() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	var zone: Vector2i = _start + Vector2i(1, 0)
	assert_has(search.destinations, zone)
	assert_eq(search.remaining[zone], 0.0, "next to the enemy")
	assert_eq(search.remaining[_start + Vector2i(-1, 0)], 1.0, "away from it")


func test_the_search_does_not_go_on_through_the_zone() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	var beyond: Vector2i = _start + Vector2i(2, 0)
	assert_has(Movement.search(_state, _rules, unit).destinations, beyond)
	assert_eq(Movement.turns_to(_state, _rules, unit, beyond), 1)
	_add("warrior", _b, _start + Vector2i(1, 1))
	assert_does_not_have(Movement.search(_state, _rules, unit).destinations, beyond)
	assert_eq(Movement.turns_to(_state, _rules, unit, beyond), 2)


func test_the_path_preview_stops_at_the_zone() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	var zone: Vector2i = _start + Vector2i(1, 0)
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.path_to(zone), [zone] as Array[Vector2i])
	var route: Movement.Route = Movement.route(_state, _rules, unit, _start + Vector2i(2, 0))
	assert_eq(route.turn_of.back(), 2)


func test_a_move_into_the_zone_uses_up_the_movement() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	var zone: Vector2i = _start + Vector2i(1, 0)
	var result: CommandResult = _simulation.submit(MoveUnitCommand.create(_a, unit.id, zone))
	assert_eq(result.error, "")
	assert_eq(unit.position, zone)
	assert_eq(unit.moves_left, 0.0)


func test_it_only_applies_to_players_at_war() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	_state.diplomacy.make_peace(_a, _b)
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.remaining[_start + Vector2i(1, 0)], 1.0)


func test_only_military_units_exert_control() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("worker", _b, _start + Vector2i(1, 1))
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.remaining[_start + Vector2i(1, 0)], 1.0)


func test_civilians_are_stopped_too() -> void:
	var worker: Unit = _add("worker", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	assert_eq(Movement.search(_state, _rules, worker).remaining[_start + Vector2i(1, 0)], 0.0)


func test_a_unit_that_starts_in_the_zone_can_leave_it() -> void:
	var unit: Unit = _add("warrior", _a, _start + Vector2i(1, 0))
	_add("warrior", _b, _start + Vector2i(1, 1))
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.remaining[_start + Vector2i(0, 0)], 1.0)


func test_an_unseen_enemy_is_not_revealed_by_the_preview() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	unit.moves_left = 3
	var enemy: Unit = _add("warrior", _b, _start + Vector2i(1, 2))
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(enemy.position))
	var zone: Vector2i = _start + Vector2i(1, 1)
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.remaining[zone], 1.0, "looks like open ground")
	assert_eq(Movement.turns_to(_state, _rules, unit, zone), 1)


func test_an_unseen_enemy_stops_the_unit_when_it_gets_there() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	unit.moves_left = 3
	_add("warrior", _b, _start + Vector2i(1, 2))
	var zone: Vector2i = _start + Vector2i(1, 1)
	var result: CommandResult = _simulation.submit(MoveUnitCommand.create(_a, unit.id, zone))
	assert_eq(result.error, "")
	assert_eq(unit.position, zone)
	assert_eq(unit.moves_left, 0.0, "stopped by an enemy it could not see")


func test_an_unseen_enemy_cuts_a_longer_move_short() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	unit.moves_left = 3
	_add("warrior", _b, _start + Vector2i(1, 2))
	# The straight way passes next to the enemy at (1, 1), on the second step.
	var destination: Vector2i = _start + Vector2i(1, 2) + Vector2i(1, -1)
	var result: CommandResult = _simulation.submit(
		MoveUnitCommand.create(_a, unit.id, destination)
	)
	assert_eq(result.error, "")
	assert_eq(unit.moves_left, 0.0)
	assert_ne(unit.position, _start)


func test_a_queued_move_carries_on_past_the_zone_on_later_turns() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	_add("warrior", _b, _start + Vector2i(1, 1))
	var far: Vector2i = _start + Vector2i(4, 0)
	assert_eq(_simulation.submit(QueueMoveCommand.create(_a, unit.id, far)).error, "")
	for turn: int in 5:
		if unit.position == far:
			break
		_next_turn()
	assert_eq(unit.position, far)


func test_a_city_alone_exerts_no_control_but_its_garrison_does() -> void:
	var unit: Unit = _add("warrior", _a, _start)
	var city_hex: Vector2i = _start + Vector2i(1, 1)
	CityRules.found(_state, _rules, _b, city_hex)
	var zone: Vector2i = _start + Vector2i(1, 0)
	assert_eq(Movement.search(_state, _rules, unit).remaining[zone], 1.0)
	_add("warrior", _b, city_hex)
	assert_eq(Movement.search(_state, _rules, unit).remaining[zone], 0.0)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			TestTurns.end(_simulation, player_id)
