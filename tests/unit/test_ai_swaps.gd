extends GutTest
## The AI swapping its military units (issue #229).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		# A corridor along row 4, between mountains.
		rows.append(("G " if row == 4 else "M ").repeat(16).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_it_swaps_past_a_resting_unit_that_blocks_the_way() -> void:
	for order: Unit.Order in [Unit.Order.FORTIFY, Unit.Order.SLEEP, Unit.Order.ALERT]:
		before_each()
		var unit: Unit = _mover(_at(2, 4))
		var blocker: Unit = _resting(_at(3, 4), order)
		var commands: Array[Command] = _go(unit, _at(8, 4))
		assert_eq(commands.size(), 1, str(order))
		if commands.size() == 1:
			assert_eq(_simulation.submit(commands[0]).error, "")
			assert_eq([unit.position, blocker.position], [_at(3, 4), _at(2, 4)])


func test_it_does_not_swap_a_unit_that_may_be_going_somewhere() -> void:
	var unit: Unit = _mover(_at(2, 4))
	_resting(_at(3, 4), Unit.Order.NONE)
	assert_eq(_go(unit, _at(8, 4)).size(), 0)


func test_it_does_not_swap_backwards() -> void:
	var unit: Unit = _mover(_at(3, 4))
	_resting(_at(2, 4), Unit.Order.FORTIFY)
	var commands: Array[Command] = _go(unit, _at(8, 4))
	assert_eq(commands.size(), 1)
	if commands.size() == 1:
		assert_eq((commands[0] as MoveUnitCommand).destination, _at(4, 4))


func test_it_walks_past_when_it_has_the_movement() -> void:
	var unit: Unit = _mover(_at(2, 4))
	unit.moves_left = 2
	var blocker: Unit = _resting(_at(3, 4), Unit.Order.FORTIFY)
	var commands: Array[Command] = _go(unit, _at(8, 4))
	assert_eq(_simulation.submit(commands[0]).error, "")
	assert_eq([unit.position, blocker.position], [_at(4, 4), _at(3, 4)])


func test_it_leaves_a_unit_holding_a_city_or_a_fort() -> void:
	var unit: Unit = _mover(_at(2, 4))
	_resting(_at(3, 4), Unit.Order.FORTIFY)
	_state.map.get_tile(_at(3, 4)).improvement_id = "fort"
	assert_eq(_go(unit, _at(8, 4)).size(), 0, "fort")
	_state.map.get_tile(_at(3, 4)).improvement_id = ""
	CityRules.found(_state, _rules, _a, _at(3, 4))
	assert_eq(_go(unit, _at(8, 4)).size(), 0, "city")


func test_it_does_not_swap_back_and_forth() -> void:
	var unit: Unit = _mover(_at(2, 4))
	var blocker: Unit = _resting(_at(3, 4), Unit.Order.FORTIFY)
	assert_eq(_simulation.submit(_go(unit, _at(8, 4))[0]).error, "")
	# The one moved aside does not swap straight back to where it was.
	blocker.moves_left = 1
	unit.moves_left = 1
	assert_eq(_go(blocker, _at(8, 4)).size(), 0)


# Helpers


## A soldier with one step left.
func _mover(hex: Vector2i) -> Unit:
	var unit: Unit = _state.add_entity(Unit.create(_rules.units["warrior"], _a, hex)) as Unit
	unit.moves_left = 1
	return unit


func _resting(hex: Vector2i, order: Unit.Order) -> Unit:
	var unit: Unit = _state.add_entity(Unit.create(_rules.units["warrior"], _a, hex)) as Unit
	unit.order = order
	return unit


func _go(unit: Unit, goal: Vector2i) -> Array[Command]:
	Visibility.reveal(_state, _rules, _a)
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored.get_or_add(_a, {}).merge(all)
	return AiUnits.go(_state, _rules, _a, unit, func(hex: Vector2i) -> bool: return hex == goal)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
