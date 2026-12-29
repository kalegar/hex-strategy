extends GutTest
## Moves queued over several turns (issue #53).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const DIR: String = "user://test_queue_saves"
const SETTINGS_PATH: String = "user://test_queue_settings.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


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
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


func test_queuing_takes_this_turns_movement_at_once() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	var result: CommandResult = _simulation.submit(
		QueueMoveCommand.create(_a, unit.id, _at(8, 1))
	)
	assert_eq(result.error, "")
	assert_eq([unit.position, unit.moves_left, unit.goal], [_at(4, 1), 0.0, _at(8, 1)])
	assert_eq(_events(result, "unit_moved"), [unit.id])
	assert_null(Orders.waiting_unit(_state, _a))


func test_changing_the_destination_moves_the_unit_at_once() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	unit.goal = _at(8, 1)
	_queue(unit, _at(2, 7))
	assert_ne(unit.position, _at(2, 1))
	assert_eq([unit.moves_left, unit.goal], [0.0, _at(2, 7)])
	assert_eq(Hex.distance(unit.position, _at(2, 1)), 2)


func test_a_first_move_that_is_blocked_leaves_the_unit_active() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_add("warrior", _b, _at(4, 1))
	var result: CommandResult = _simulation.submit(
		QueueMoveCommand.create(_a, unit.id, _at(8, 1))
	)
	assert_eq([unit.position, unit.goal, unit.moves_left], [_at(3, 1), null, 1.0])
	assert_eq(_events(result, "queue_blocked"), [unit.id])
	assert_eq(Orders.waiting_unit(_state, _a), unit)


func test_a_first_move_waits_for_a_queued_unit_ahead() -> void:
	var front: Unit = _add("warrior", _a, _at(4, 1))
	front.goal = _at(10, 1)
	var rear: Unit = _add("warrior", _a, _at(2, 1))
	_queue(rear, _at(9, 1))
	assert_eq([rear.position, rear.goal], [_at(2, 1), _at(9, 1)], "not reported blocked")
	_end(_a)
	assert_eq([rear.position, front.position], [_at(4, 1), _at(6, 1)])


func test_a_unit_without_movement_can_queue() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	unit.moves_left = 0
	assert_eq(_queue(unit, _at(8, 1)), "")
	assert_eq(_end(_a), "")
	assert_eq(unit.position, _at(2, 1))
	assert_true(_state.turns.has_finished(_a))


func test_turn_counts() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	for case: Array in [[4, 1], [5, 2], [6, 2], [8, 3]]:
		assert_eq(Movement.turns_to(_state, _rules, unit, _at(case[0], 1)), case[1], str(case))
	unit.moves_left = 0
	assert_eq(Movement.turns_to(_state, _rules, unit, _at(4, 1)), 2)
	assert_eq(Movement.turns_to(_state, _rules, unit, _at(8, 1)), 4)


func test_there_is_no_turn_count_without_a_path() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_set_terrain(_at(4, 1), "water")
	assert_eq(Movement.turns_to(_state, _rules, unit, _at(4, 1)), 0)
	assert_ne(_queue(unit, _at(4, 1)), "")


func test_unexplored_tiles_are_assumed_clear() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_set_terrain(_at(10, 1), "water")
	assert_eq(_queue(unit, _at(10, 1)), "")


func test_end_turn_carries_the_unit_there_over_several_turns() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_queue(unit, _at(8, 1))
	for stop: int in [4, 6]:
		assert_eq(_end(_a), "")
		assert_eq([unit.position, unit.goal], [_at(stop, 1), _at(8, 1)])
		assert_true(_state.turns.has_finished(_a), "the turn ended")
		_end(_b)
	_end(_a)
	assert_eq([unit.position, unit.goal], [_at(8, 1), null])
	assert_true(_state.turns.has_finished(_a), "no movement left, so nothing to decide")


func test_arriving_with_movement_left_holds_the_turn() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_queue(unit, _at(5, 1))
	_end(_a)
	_end(_b)
	var result: CommandResult = _simulation.submit(EndTurnCommand.create(_a))
	assert_eq([unit.position, unit.goal, unit.moves_left], [_at(5, 1), null, 1.0])
	assert_false(_state.turns.has_finished(_a))
	assert_eq(_events(result, "turn_held"), [unit.id])


func test_a_blocked_unit_becomes_active_and_holds_the_turn() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_queued_earlier(unit, _at(8, 1))
	_add("warrior", _b, _at(4, 1))
	var result: CommandResult = _simulation.submit(EndTurnCommand.create(_a))
	assert_eq([unit.position, unit.goal, unit.moves_left], [_at(3, 1), null, 1.0])
	assert_eq(Orders.waiting_unit(_state, _a), unit)
	assert_false(_state.turns.has_finished(_a))
	assert_eq(_events(result, "queue_blocked"), [unit.id])
	assert_eq(_events(result, "turn_held"), [unit.id])
	assert_eq(_end(_a), "A unit is waiting for orders")


func test_the_others_still_move_when_one_is_blocked() -> void:
	var blocked: Unit = _add("warrior", _a, _at(2, 1))
	var free: Unit = _add("warrior", _a, _at(2, 5))
	_queue(blocked, _at(8, 1))
	_queue(free, _at(8, 5))
	_add("warrior", _b, _at(4, 1))
	_end(_a)
	assert_eq([free.position, free.goal], [_at(4, 5), _at(8, 5)])


func test_a_unit_waits_for_the_one_ahead_to_move() -> void:
	var rear: Unit = _add("warrior", _a, _at(2, 1))
	var front: Unit = _add("warrior", _a, _at(4, 1))
	_queued_earlier(rear, _at(9, 1))
	_queued_earlier(front, _at(10, 1))
	assert_eq(_end(_a), "")
	assert_eq([rear.position, front.position], [_at(4, 1), _at(6, 1)])
	assert_eq([rear.goal, front.goal], [_at(9, 1), _at(10, 1)])
	assert_true(_state.turns.has_finished(_a))


func test_terrain_found_on_the_way_is_walked_around() -> void:
	_shorten_sight()
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_queue(unit, _at(8, 1))
	_set_terrain(_at(4, 1), "mountain")
	_end(_a)
	assert_eq(unit.goal, _at(8, 1), "still on the way")
	assert_eq(unit.moves_left, 0.0, "it used the rest of its movement")
	assert_ne(unit.position, _at(3, 1))


func test_a_destination_found_to_be_unreachable_is_given_up() -> void:
	_shorten_sight()
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_queue(unit, _at(4, 1))
	unit.moves_left = 2
	_set_terrain(_at(4, 1), "water")
	_end(_a)
	assert_null(unit.goal)
	assert_false(_state.turns.has_finished(_a))


func test_seeing_an_enemy_does_not_stop_the_queue() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_add("warrior", _b, _at(5, 3))
	_queue(unit, _at(8, 1))
	_end(_a)
	assert_eq([unit.position, unit.goal], [_at(4, 1), _at(8, 1)])


func test_doing_something_else_clears_the_queued_earlier() -> void:
	var actions: Array[Callable] = [
		func(unit: Unit) -> Command:
			return MoveUnitCommand.create(_a, unit.id, _at(3, 1)),
		func(unit: Unit) -> Command:
			return SetOrderCommand.create(_a, unit.id, Unit.Order.SKIP),
		func(unit: Unit) -> Command:
			return SetOrderCommand.create(_a, unit.id, Unit.Order.FORTIFY),
		func(unit: Unit) -> Command:
			return SetOrderCommand.create(_a, unit.id, Unit.Order.ALERT),
	]
	for i: int in actions.size():
		var unit: Unit = _add("warrior", _a, _at(2, 1))
		_queued_earlier(unit, _at(8, 1))
		var command: Command = actions[i].call(unit)
		assert_eq(_simulation.submit(command).error, "", str(i))
		assert_null(unit.goal, str(i))
		_state.remove_entity(unit.id)


func test_sleeping_founding_and_attacking_clear_the_queue() -> void:
	var settler: Unit = _add("settler", _a, _at(2, 5))
	_queued_earlier(settler, _at(12, 5))
	_simulation.submit(SetOrderCommand.create(_a, settler.id, Unit.Order.SLEEP))
	assert_null(settler.goal)
	_queue(settler, _at(12, 5))
	assert_eq(settler.order, Unit.Order.NONE, "queuing wakes it")
	# The next turn, with its movement back.
	settler.moves_left = 2
	_simulation.submit(FoundCityCommand.create(_a, settler.id))
	assert_null(_state.get_entity(settler.id))

	_state.diplomacy.declare_war(_a, _b)
	var warrior: Unit = _add("warrior", _a, _at(9, 1))
	_add("warrior", _b, _at(10, 1))
	_queued_earlier(warrior, _at(2, 1))
	_simulation.submit(AttackCommand.create(_a, warrior.id, _at(10, 1)))
	assert_null(warrior.goal)


func test_cancelling_only_clears_the_queued_earlier() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	var spent: Unit = _add("warrior", _a, _at(2, 5))
	spent.moves_left = 0
	for each: Unit in [unit, spent]:
		_queued_earlier(each, _at(8, 4))
		var moves: float = each.moves_left
		assert_eq(_simulation.submit(CancelMoveCommand.create(_a, each.id)).error, "")
		assert_eq([each.goal, each.moves_left, each.order], [null, moves, Unit.Order.NONE])
	assert_eq(Orders.waiting_unit(_state, _a), unit, "the spent one is still inactive")


func test_only_your_own_queued_move_can_be_cancelled() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	assert_ne(_simulation.submit(CancelMoveCommand.create(_a, unit.id)).error, "")
	_queue(unit, _at(8, 1))
	assert_eq(_simulation.submit(CancelMoveCommand.create(_b, unit.id)).error, "No such unit")


func test_queues_are_saved_and_private() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	_add("warrior", _b, _at(3, 3))
	_queue(unit, _at(8, 1))
	var path: String = SaveGame.path_for(DIR, "one")
	assert_eq(SaveGame.write(path, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq((loaded.state.get_entity(unit.id) as Unit).goal, _at(8, 1))

	var seen: Unit = _view(_b).get_entity(unit.id) as Unit
	assert_not_null(seen)
	assert_null(seen.goal)
	assert_eq((_view(_a).get_entity(unit.id) as Unit).goal, _at(8, 1))


func test_right_click_hover_and_cancel_on_the_map() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	session.events_received.connect(
		func(player: int, _events_seen: Array[GameEvent]) -> void:
			if player == _a:
				controller.show_state(session.get_view(_a), _a)
	)
	controller.show_state(session.get_view(_a), _a)
	controller.click(unit.position)

	# A move is only previewed while the button is held.
	map_view.press_order(Vector2.ZERO)
	_hover(map_view, _at(4, 1))
	assert_eq(map_view.turns_shown, 0, "within reach")
	_hover(map_view, _at(8, 1))
	assert_eq(map_view.turns_shown, 3)

	controller.order(_at(8, 1))
	assert_eq([unit.position, unit.goal], [_at(4, 1), _at(8, 1)], "sets off at once")
	assert_eq(map_view.queued_path.back(), _at(8, 1))
	assert_eq(map_view.queued_path.front(), unit.position)

	controller.cancel_move()
	assert_null(unit.goal)
	assert_eq(map_view.queued_path.size(), 0)

	# The next turn, with its movement back.
	unit.moves_left = 2
	controller.show_state(session.get_view(_a), _a)
	controller.order(_at(3, 1))
	assert_eq(unit.position, _at(3, 1), "within reach moves at once")


func test_the_panel_offers_to_cancel() -> void:
	var panel: UnitPanel = add_child_autofree(UnitPanel.new())
	var unit: Unit = _add("warrior", _a, _at(2, 1))
	panel.show_unit(unit, _rules, null)
	assert_false(panel.can_cancel_move())
	_queue(unit, _at(8, 1))
	panel.show_unit(unit, _rules, null)
	assert_true(panel.can_cancel_move())


func test_a_held_turn_focuses_the_unit_even_without_auto_focus() -> void:
	UserSettings.new(SETTINGS_PATH).set_on(UserSettings.AUTO_FOCUS, false)
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	main.set("settings_path", SETTINGS_PATH)
	add_child_autofree(main)
	main.start_game()
	var simulation: Simulation = main.get("_session").get("_simulation")
	var state: GameState = simulation.state
	var viewer: int = main.get("_viewer_id")
	var selection: SelectionController = main.get("_selection")
	var mine: Array[Unit] = []
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == viewer:
			mine.append(unit)
	# One unit arrives this turn with movement to spare; the rest sit it out.
	var traveller: Unit = mine[0]
	for unit: Unit in mine.slice(1):
		unit.order = Unit.Order.SKIP
	var next: Vector2i = Movement.search(state, _rules, traveller).destinations[0]
	traveller.goal = next
	traveller.moves_left = 2
	selection.select_entity(0)

	(main.get_node("Hud/TurnBar") as TurnBar).end_turn_pressed.emit()

	assert_eq(main.get("_viewer_id"), viewer, "the turn has not passed on")
	assert_eq(selection.selected_id, traveller.id)


func _hover(map_view: MapView, hex: Vector2i) -> void:
	map_view.hovered = hex
	map_view.hover_changed.emit(hex)


func _shorten_sight() -> void:
	var short_sighted: UnitType = _rules.units["warrior"].duplicate()
	short_sighted.sight = 1
	_rules.units["warrior"] = short_sighted


func _queue(unit: Unit, to: Vector2i) -> String:
	return _simulation.submit(QueueMoveCommand.create(unit.owner_id, unit.id, to)).error


## A unit whose move was queued on an earlier turn, and has yet to walk on.
func _queued_earlier(unit: Unit, to: Vector2i) -> void:
	unit.goal = to


func _end(player: int) -> String:
	return _simulation.submit(EndTurnCommand.create(player)).error


## The units named by the events of one type.
func _events(result: CommandResult, type: String) -> Array:
	return result.events.filter(
		func(event: GameEvent) -> bool: return event.type == type
	).map(func(event: GameEvent) -> int: return event.data["unit_id"])


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	for player: int in _state.players:
		Visibility.reveal(_state, _rules, player)
	return unit


func _set_terrain(hex: Vector2i, terrain: String) -> void:
	_state.map.tiles[hex] = Tile.new(terrain)


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation, GameTypes.entities()).get_view(player_id)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
