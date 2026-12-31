extends GutTest
## Military units swapping places (issue #58).

const SETTINGS_PATH: String = "user://test_swap.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(("W " if row >= 6 else "G ").repeat(16).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	var other: PlayerState = _state.add_player("Bo")
	other.ai = true
	_b = other.id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_units_in_reach_swap_and_each_pays_its_own_way() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(3, 2))
	second.moves_left = 0.5
	assert_eq(_move(first, _at(3, 2)), "")
	assert_eq([first.position, first.moves_left], [_at(3, 2), 1.0])
	assert_eq([second.position, second.moves_left], [_at(2, 2), 0.0])


func test_any_distance_both_can_cover() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(4, 2))
	assert_eq(_move(first, _at(4, 2)), "")
	assert_eq([first.position, second.position], [_at(4, 2), _at(2, 2)])


func test_a_swap_ends_the_others_order_and_queue() -> void:
	for order: Unit.Order in [Unit.Order.FORTIFY, Unit.Order.ALERT, Unit.Order.SKIP]:
		before_each()
		var first: Unit = _add("warrior", _at(2, 2))
		var second: Unit = _add("warrior", _at(3, 2))
		second.order = order
		second.fortified = order == Unit.Order.FORTIFY
		second.goal = _at(12, 2)
		assert_eq(_move(first, _at(3, 2)), "")
		assert_eq(
			[second.position, second.order, second.fortified, second.goal],
			[_at(2, 2), Unit.Order.NONE, false, null]
		)


func test_without_the_movement_to_swap_the_unit_stops_short() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(4, 2))
	second.moves_left = 1
	second.order = Unit.Order.FORTIFY
	assert_eq(_move(first, _at(4, 2)), "")
	assert_eq([first.position, second.position], [_at(3, 2), _at(4, 2)])
	assert_eq([second.moves_left, second.order], [1.0, Unit.Order.FORTIFY], "left alone")


func test_nowhere_short_of_a_neighbour_is_refused() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(3, 2))
	second.moves_left = 0
	assert_ne(_move(first, _at(3, 2)), "")
	assert_eq([first.position, first.moves_left], [_at(2, 2), 2.0])


func test_a_ship_and_a_soldier_in_port_do_not_swap() -> void:
	CityRules.found(_state, _rules, _a, _at(3, 5))
	var ship_type: UnitType = _rules.units["warrior"].duplicate(true)
	ship_type.id = "boat"
	ship_type.naval = true
	_rules.units["boat"] = ship_type
	var soldier: Unit = _add("warrior", _at(2, 5))
	var ship: Unit = _add("boat", _at(3, 5))
	assert_ne(_move(soldier, _at(3, 5)), "")
	assert_eq(ship.position, _at(3, 5))


func test_civilians_share_instead() -> void:
	var first: Unit = _add("worker", _at(2, 2))
	var second: Unit = _add("worker", _at(3, 2))
	assert_eq(_move(first, _at(3, 2)), "")
	assert_eq([first.position, second.position], [_at(3, 2), _at(3, 2)])


func test_a_queued_move_that_finds_the_tile_taken_is_cancelled() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(8, 2))
	assert_eq(_simulation.submit(QueueMoveCommand.create(_a, first.id, _at(8, 2))).error, "")
	var events: Array[GameEvent] = []
	for turn: int in 5:
		first.moves_left = 2
		second.moves_left = 2
		events.append_array(QueuedMoves.run(_state, _rules, _a))
	assert_eq([first.position, second.position, first.goal], [_at(7, 2), _at(8, 2), null])
	assert_true(events.any(func(e: GameEvent) -> bool: return e.type == "queue_blocked"))


func test_units_queued_onto_each_other_swap() -> void:
	var first: Unit = _add("warrior", _at(2, 2))
	var second: Unit = _add("warrior", _at(4, 2))
	first.goal = _at(4, 2)
	second.goal = _at(2, 2)
	var events: Array[GameEvent] = QueuedMoves.run(_state, _rules, _a)
	assert_eq([first.position, second.position], [_at(4, 2), _at(2, 2)])
	assert_eq([first.goal, second.goal], [null, null])
	assert_false(events.any(func(e: GameEvent) -> bool: return e.type == "queue_blocked"))


func test_the_map_shows_and_orders_a_swap_in_both_views() -> void:
	for solid: bool in [false, true]:
		before_each()
		var first: Unit = _add("warrior", _at(2, 2))
		var second: Unit = _add("warrior", _at(4, 2))
		Visibility.reveal(_state, _rules, _a)
		var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
		main.set("settings_path", SETTINGS_PATH)
		add_child_autofree(main)
		main.set("_rules", _rules)
		var settings: UserSettings = main.get("_settings")
		settings.set_on(UserSettings.VIEW_3D, solid)
		main.call("_begin", LocalSession.new(_simulation, GameTypes.entities()))
		var map_view: MapView = main.get_node("MapView")
		var selection: SelectionController = main.get("_selection")
		selection.select_entity(first.id)
		assert_eq(map_view.swap_hexes(), [_at(4, 2)] as Array[Vector2i])
		map_view.hovered = _at(4, 2)
		map_view.press_order(Vector2.ZERO)
		var forecast: Label = main.get_node("Hud/Forecast")
		assert_string_contains(forecast.text, "swap places")
		assert_eq(map_view.path_shown().back(), _at(4, 2))
		map_view.release_order(Vector2.ZERO, _at(4, 2))
		assert_eq(_state.get_entity(first.id).get("position"), _at(4, 2), "3D" if solid else "2D")
		assert_eq(_state.get_entity(second.id).get("position"), _at(2, 2))


# Helpers


func _move(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(MoveUnitCommand.create(_a, unit.id, hex)).error


func _add(type_id: String, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], _a, hex)) as Unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
