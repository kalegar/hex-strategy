extends GutTest
## Borders are closed to players at peace without open borders (issue #75).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _home: City


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = CityRules.found(_state, _rules, _b, _at(8, 4))
	_state.diplomacy.meet(_a, _b)


func test_a_unit_cannot_enter_closed_territory() -> void:
	var unit: Unit = _add(_a, _at(5, 4))
	_start()
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_false(search.remaining.has(_at(7, 4)))
	assert_null(Movement.route(_state, _rules, unit, _at(7, 4)))
	assert_ne(_simulation.submit(MoveUnitCommand.create(_a, unit.id, _at(7, 4))).error, "")
	var route: Movement.Route = Movement.route(_state, _rules, unit, _at(12, 4))
	assert_not_null(route)
	assert_true(route.path.all(func(hex: Vector2i) -> bool:
		return _state.owner_of(hex) == 0 or not _state.explored[_a].has(hex)
	), "it keeps out of the borders it has seen")


func test_open_borders_and_war_let_a_unit_in() -> void:
	var unit: Unit = _add(_a, _at(5, 4))
	_start()
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _a, _b, 0, 30))
	assert_false(Movement.search(_state, _rules, unit).remaining.has(_at(7, 4)), "one-sided")
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _b, _a, 0, 30))
	assert_true(Movement.search(_state, _rules, unit).remaining.has(_at(7, 4)))
	_state.diplomacy.declare_war(_a, _b)
	assert_true(Movement.search(_state, _rules, unit).remaining.has(_at(7, 4)))


func test_borders_not_yet_seen_do_not_show_in_the_search() -> void:
	var unit: Unit = _add(_a, _at(2, 4))
	_start()
	assert_false(_state.explored[_a].has(_at(7, 4)))
	assert_not_null(Movement.route(_state, _rules, unit, _at(7, 4)))


func test_a_queued_move_stops_at_a_border_found_on_the_way() -> void:
	var unit: Unit = _add(_a, _at(2, 4))
	_start()
	assert_eq(_simulation.submit(QueueMoveCommand.create(_a, unit.id, _at(7, 4))).error, "")
	for turn: int in 4:
		unit.order = Unit.Order.SKIP if unit.goal == null else unit.order
		TestTurns.end(_simulation, _a)
		TestTurns.end(_simulation, _b)
	assert_eq(_state.owner_of(unit.position), 0)
	assert_null(unit.goal)


func test_a_queued_move_goes_around_a_border_found_on_the_way() -> void:
	_rules.units["warrior"].sight = 1
	var unit: Unit = _add(_a, _at(2, 4))
	_start()
	# Seen while nobody owned it, and claimed out of sight since.
	var claimed: Vector2i = _at(4, 4)
	_state.explored[_a][claimed] = true
	_state.memory_of(_a).record(_state, {claimed: true} as Dictionary[Vector2i, bool])
	_state.claim(claimed, _b, _home.id)

	var result: CommandResult = _simulation.submit(
		QueueMoveCommand.create(_a, unit.id, _at(5, 4))
	)

	assert_eq(result.error, "")
	assert_false(result.events.any(
		func(event: GameEvent) -> bool: return event.type == "queue_blocked"
	))
	assert_eq(unit.goal, _at(5, 4), "still on its way, by another path")

func test_a_unit_caught_inside_is_moved_to_the_nearest_free_tile() -> void:
	var unit: Unit = _add(_a, _at(7, 4))
	_state.diplomacy.declare_war(_a, _b)
	_start()
	_state.diplomacy.make_peace(_a, _b)

	assert_eq(TestTurns.end(_simulation, _a).error, "")

	assert_eq(_state.owner_of(unit.position), 0)
	assert_eq(_state.map.distance(unit.position, _at(7, 4)), 1)


func test_borders_growing_over_a_unit_move_it_out() -> void:
	var unit: Unit = _add(_a, _at(10, 4))
	_start()
	_state.claim(unit.position, _b, _home.id)
	TestTurns.end(_simulation, _a)
	assert_eq(_state.owner_of(unit.position), 0)


func test_a_new_unit_does_not_appear_in_closed_territory() -> void:
	var mine: City = CityRules.found(_state, _rules, _a, _at(3, 4))
	var scout: Unit = _add(_b, mine.position)
	scout.owner_id = _a
	for next: Vector2i in _state.map.neighbors(mine.position):
		_state.claim(next, _b, _home.id)
	assert_null(Placement.free_hex(
		_state, _rules, _rules.units["warrior"], _a, mine.position
	))


func test_a_civilian_cannot_be_seized_inside_a_third_players_borders() -> void:
	var c: int = _state.add_player("Cy").id
	var soldier: Unit = _add(c, _at(6, 4))
	var settler: Unit = Unit.create(_rules.units["settler"], _a, _at(7, 4))
	_state.add_entity(settler)
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _b, _a, 0, 30))
	_state.diplomacy.declare_war(_a, c)
	_start()
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, c)
	assert_ne(Combat.check(_state, _rules, soldier, settler.position, visible), "")

func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func _add(owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units["warrior"], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
