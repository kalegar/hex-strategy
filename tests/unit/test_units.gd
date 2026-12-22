extends GutTest

var _rules: Ruleset
var _state: GameState
var _first: int
var _second: int


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	# A 7x7 field of grassland with two players and no units.
	var rows: Array[String] = []
	for row: int in 7:
		rows.append("G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_first = _state.add_player("First").id
	_second = _state.add_player("Second").id


func test_definitions() -> void:
	assert_eq(_rules.units.size(), 5)
	assert_eq(_rules.units["settler"].unit_class, UnitType.UnitClass.CIVILIAN)
	assert_eq(_rules.units["warrior"].unit_class, UnitType.UnitClass.MILITARY)
	assert_gt(_rules.units["archer"].attack_range, 1)


func test_reach_on_open_ground() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.destinations.size(), 18, "two rings around the unit")
	assert_does_not_have(search.destinations, unit.position)


func test_rough_ground_uses_the_rest_of_the_movement() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var forest: Vector2i = Hex.neighbor(unit.position, 0)
	_state.map.get_tile(forest).features = ["forest"]
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_eq(search.remaining[forest], 0.0)
	assert_does_not_have(search.destinations, Hex.neighbor(forest, 0))


func test_a_unit_can_always_take_one_step() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	unit.moves_left = 1
	var forest: Vector2i = Hex.neighbor(unit.position, 0)
	_state.map.get_tile(forest).features = ["forest"]
	assert_has(Movement.search(_state, _rules, unit).destinations, forest)


func test_path_goes_around_water() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var water: Vector2i = Hex.neighbor(unit.position, 0)
	_state.map.get_tile(water).terrain_id = "water"
	var search: Movement.Search = Movement.search(_state, _rules, unit)
	assert_does_not_have(search.destinations, water)
	assert_does_not_have(search.destinations, Hex.neighbor(water, 0), "three steps the long way")
	var target: Vector2i = Hex.neighbor(water, 1)
	var path: Array[Vector2i] = search.path_to(target)
	assert_eq(path.size(), 2)
	assert_does_not_have(path, water)
	assert_eq(path[-1], target)


func test_stacking_and_passing_through_own_units() -> void:
	var warrior: Unit = _add("warrior", _first, _at(3, 3))
	var next: Vector2i = Hex.neighbor(warrior.position, 0)
	_add("archer", _first, next)
	var search: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_does_not_have(search.destinations, next, "one military unit per hex")
	assert_has(search.destinations, Hex.neighbor(next, 0), "may pass through")

	var settler: Unit = _add("settler", _first, Hex.neighbor(warrior.position, 3))
	assert_has(Movement.search(_state, _rules, settler).destinations, next, "civilian may join")


func test_enemy_units_block() -> void:
	var warrior: Unit = _add("warrior", _first, _at(0, 0))
	var east: Vector2i = Hex.neighbor(warrior.position, 0)
	_add("settler", _second, east)
	_state.diplomacy.declare_war(_first, _second)
	var search: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_false(search.remaining.has(east), "no sharing or passing through")


func test_move_command() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var target: Vector2i = unit.position + Vector2i(2, 0)
	var result: CommandResult = _simulation().submit(
		MoveUnitCommand.create(_first, unit.id, target)
	)
	assert_eq(result.error, "")
	assert_eq(unit.position, target)
	assert_eq(unit.moves_left, 0.0)
	assert_eq(result.events[0].type, "unit_moved")
	assert_eq(result.events[0].data["path"].size(), 2)


func test_illegal_moves_are_rejected() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var near: Vector2i = Hex.neighbor(unit.position, 0)
	var simulation: Simulation = _simulation()
	var attempts: Array[MoveUnitCommand] = [
		MoveUnitCommand.create(_second, unit.id, near),
		MoveUnitCommand.create(_first, 999, near),
		MoveUnitCommand.create(_first, unit.id, unit.position),
		MoveUnitCommand.create(_first, unit.id, unit.position + Vector2i(3, 0)),
		MoveUnitCommand.create(_first, unit.id, Vector2i(100, 100)),
	]
	for attempt: MoveUnitCommand in attempts:
		assert_ne(simulation.submit(attempt).error, "")
	unit.moves_left = 0
	assert_ne(simulation.submit(MoveUnitCommand.create(_first, unit.id, near)).error, "")
	assert_eq(unit.position, _at(3, 3))


func test_units_and_moves_survive_plain_data() -> void:
	var unit: Unit = _add("warrior", _first, _at(3, 3))
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())
	var command: MoveUnitCommand = MoveUnitCommand.create(_first, unit.id, _at(4, 3))
	var decoded: Command = Command.from_dict(
		JSON.parse_string(JSON.stringify(command.to_dict())), GameTypes.commands()
	)
	assert_eq(decoded.to_dict(), command.to_dict())


func test_new_game_gives_each_player_their_units() -> void:
	var names: Array[String] = ["A", "B"]
	var game: GameSetup.Result = GameSetup.new_local_game(
		"res://maps/twin_shores.json", names, 1, _rules
	)
	for player_id: int in game.session.local_player_ids():
		var view: GameState = game.session.get_view(player_id)
		var types: Array[String] = []
		for unit: Unit in view.entities.values():
			if unit.owner_id == player_id:
				types.append(unit.type_id)
		assert_eq(types, _rules.setup.starting_units)


func test_controller_selects_cycles_and_moves() -> void:
	var warrior: Unit = _add("warrior", _first, _at(3, 3))
	var settler: Unit = _add("settler", _first, _at(3, 3))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation(), GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_first), _first)

	controller.click(warrior.position)
	assert_eq(controller.selected_id, warrior.id, "military first")
	controller.click(warrior.position)
	assert_eq(controller.selected_id, settler.id)
	controller.click(warrior.position)
	assert_eq(controller.selected_id, warrior.id)

	var target: Vector2i = Hex.neighbor(warrior.position, 0)
	controller.order(target)
	controller.show_state(session.get_view(_first), _first)
	assert_eq(warrior.position, target)
	assert_eq(controller.selected_id, warrior.id, "stays selected")
	assert_eq(map_view.selected, target)

	controller.click(null)
	assert_eq(controller.selected_id, 0)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _simulation() -> Simulation:
	return Simulation.new(_state, GameTypes.commands(), _rules)
