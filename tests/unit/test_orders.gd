extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(5)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_a_turn_needs_orders_for_every_unit() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	assert_eq(_end(_a), "A unit is waiting for orders")
	assert_eq(_order(unit, Unit.Order.SKIP), "")
	assert_eq(_end(_a), "")


func test_a_turn_needs_every_city_to_build_something() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(3, 4))
	assert_eq(_end(_a), city.name + " has nothing to build")
	city.queue.append("warrior")
	assert_eq(_end(_a), "")


func test_a_unit_out_of_movement_needs_no_order() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	unit.moves_left = 0
	assert_eq(_end(_a), "")


func test_a_skip_lasts_one_turn_and_moving_cancels_it() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	_order(unit, Unit.Order.SKIP)
	_simulation.submit(MoveUnitCommand.create(_a, unit.id, _at(4, 4)))
	assert_eq(unit.order, Unit.Order.NONE)
	assert_eq(_end(_a), "A unit is waiting for orders")
	_order(unit, Unit.Order.SKIP)
	_end(_a)
	_end(_b)
	assert_eq(unit.order, Unit.Order.NONE)


func test_sleep_and_fortify_last() -> void:
	var warrior: Unit = _add("warrior", _a, _at(3, 4))
	var settler: Unit = _add("settler", _a, _at(3, 4))
	assert_ne(_order(warrior, Unit.Order.SLEEP), "")
	assert_ne(_order(settler, Unit.Order.FORTIFY), "")
	_order(warrior, Unit.Order.FORTIFY)
	_order(settler, Unit.Order.SLEEP)
	for turn: int in 2:
		assert_eq(_end(_a), "")
		assert_eq(_end(_b), "")
	assert_eq([warrior.order, settler.order], [Unit.Order.FORTIFY, Unit.Order.SLEEP])


func test_fortifying_improves_defence_until_the_unit_moves() -> void:
	var attacker: Unit = _add("warrior", _b, _at(5, 4))
	var defender: Unit = _add("warrior", _a, _at(4, 4))
	var open: int = Combat.forecast(_state, _rules, attacker, defender.position).dealt_max
	_order(defender, Unit.Order.FORTIFY)
	assert_lt(Combat.forecast(_state, _rules, attacker, defender.position).dealt_max, open)
	_order(defender, Unit.Order.NONE)
	assert_true(defender.fortified, "waking alone keeps the defences")
	_simulation.submit(MoveUnitCommand.create(_a, defender.id, _at(3, 4)))
	assert_false(defender.fortified)


func test_alert_wakes_for_an_enemy_coming_into_sight() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var guard: Unit = _add("warrior", _a, _at(3, 4))
	var enemy: Unit = _add("warrior", _b, _at(7, 4))
	_order(guard, Unit.Order.ALERT)
	assert_true(guard.fortified)
	_end(_a)
	var events: Array[GameEvent] = _simulation.submit(
		MoveUnitCommand.create(_b, enemy.id, _at(5, 4))
	).events
	assert_eq(guard.order, Unit.Order.NONE)
	assert_true(guard.fortified)
	var woken: Array = events.filter(
		func(event: GameEvent) -> bool: return event.type == "unit_woken"
	)
	assert_eq(woken[0].audience, _a)


func test_alert_ignores_what_it_already_saw_and_players_at_peace() -> void:
	var guard: Unit = _add("warrior", _a, _at(3, 4))
	var neighbour: Unit = _add("warrior", _b, _at(7, 4))
	_order(guard, Unit.Order.ALERT)
	_end(_a)
	_simulation.submit(MoveUnitCommand.create(_b, neighbour.id, _at(5, 4)))
	assert_eq(guard.order, Unit.Order.ALERT, "at peace")

	_state.diplomacy.declare_war(_a, _b)
	_order_directly(guard)
	_simulation.submit(MoveUnitCommand.create(_b, neighbour.id, _at(5, 3)))
	assert_eq(guard.order, Unit.Order.ALERT, "already in sight")


func test_alert_wakes_for_an_enemy_passing_by() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var guard: Unit = _add("warrior", _a, _at(5, 4))
	var scout: Unit = _add("scout", _b, _at(5, 7))
	_order(guard, Unit.Order.ALERT)
	_end(_a)
	var sight: Dictionary[Vector2i, bool] = Visibility.unit_sight(_state, _rules, guard)
	var path: Array[Vector2i] = [_at(5, 6), _at(5, 7)]
	assert_true(sight.has(path[0]))
	assert_false(sight.has(path[1]))
	var events: Array[GameEvent] = Orders.wake_passed(_state, _rules, scout, path)
	assert_eq(events.size(), 1)


func test_others_see_defences_but_not_orders() -> void:
	var mine: Unit = _add("warrior", _a, _at(3, 4))
	_add("warrior", _b, _at(4, 4))
	_order(mine, Unit.Order.ALERT)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var seen: Unit = session.get_view(_b).get_entity(mine.id) as Unit
	assert_eq(seen.order, Unit.Order.NONE)
	assert_true(seen.fortified)
	assert_eq((session.get_view(_a).get_entity(mine.id) as Unit).order, Unit.Order.ALERT)


func test_orders_survive_plain_data() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	_add("warrior", _b, _at(4, 4))
	_order(unit, Unit.Order.ALERT)
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())


func test_the_main_screen_leads_to_waiting_units_and_wakes_on_a_click() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	var view: MapView = main.get_node("MapView")
	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var panel: UnitPanel = main.get_node("Hud/UnitPanel")
	var selection: SelectionController = main.get("_selection")
	var state: GameState = main.get("_session").get("_simulation").state
	var viewer: int = main.get("_viewer_id")

	# Skips each unit the button leads to, then the turn passes.
	while Orders.waiting_unit(state, viewer) != null:
		var next: Unit = Orders.waiting_unit(state, viewer)
		bar.end_turn_pressed.emit()
		assert_eq(selection.selected_id, next.id)
		panel.order_pressed.emit(Unit.Order.SKIP)
	bar.end_turn_pressed.emit()
	assert_ne(main.get("_viewer_id"), viewer)

	var other: int = main.get("_viewer_id")
	var warrior: Unit = Orders.waiting_unit(state, other)
	selection.select_entity(warrior.id)
	var order: Unit.Order = Unit.Order.ALERT
	panel.order_pressed.emit(order)
	assert_eq(warrior.order, order)
	view.hex_clicked.emit(null)
	view.hex_clicked.emit(warrior.position)
	while selection.selected_id != warrior.id:
		view.hex_clicked.emit(warrior.position)
	assert_eq(warrior.order, Unit.Order.NONE)


func test_the_end_turn_button_says_what_is_waiting() -> void:
	var bar: TurnBar = add_child_autofree(TurnBar.new())
	var button: Button = bar.get_child(bar.get_child_count() - 1)
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	var city: City = CityRules.found(_state, _rules, _a, _at(8, 4))
	bar.show_waiting(city, unit)
	assert_eq(button.text, "Choose production (Enter)")
	bar.show_waiting(null, unit)
	assert_eq(button.text, "Next unit (Enter)")
	bar.show_waiting(null, null)
	assert_eq(button.text, "End turn (Enter)")


## Puts a unit on alert again from where things stand.
func _order_directly(unit: Unit) -> void:
	unit.watched = Orders.enemies_in_sight(_state, _rules, unit)


func _order(unit: Unit, order: Unit.Order) -> String:
	return _simulation.submit(SetOrderCommand.create(unit.owner_id, unit.id, order)).error


func _end(player: int) -> String:
	return _simulation.submit(EndTurnCommand.create(player)).error


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
