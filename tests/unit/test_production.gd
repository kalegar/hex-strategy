extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_all() -> void:
	_rules = Ruleset.load_default()
	# Ending a turn without orders for everything; test_orders covers the check.
	_rules.require_orders = false


func before_each() -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(4, 4)))
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_everything_can_be_built() -> void:
	assert_eq(_rules.buildings.size(), 4)
	for item: String in _rules.units.keys() + _rules.buildings.keys():
		assert_gt(_rules.item_cost(item), 0, item)


func test_a_unit_is_built_and_the_excess_carries_over() -> void:
	assert_eq(_set_queue(["scout", "warrior"]), "")
	# The city makes 3 production a turn and a scout costs 12.
	for i: int in 3:
		_next_turn()
	assert_eq(_units("scout").size(), 0)
	_city.production_stored = 11
	var events: Array[GameEvent] = _next_turn()
	assert_eq(_units("scout").size(), 1)
	assert_eq(_units("scout")[0].position, _city.position)
	assert_eq(_city.queue, ["warrior"] as Array[String])
	assert_eq(_city.production_stored, 2)
	var finished: Array = events.filter(
		func(e: GameEvent) -> bool: return e.type == "production_finished"
	)
	assert_eq(finished[0].audience, _a)


func test_nothing_is_saved_while_the_queue_is_empty() -> void:
	_next_turn()
	assert_eq(_city.production_stored, 0)


func test_a_new_unit_goes_next_to_an_occupied_city() -> void:
	_add("warrior", _a, _city.position)
	_finish("warrior")
	var built: Unit = _units("warrior")[1]
	assert_eq(Hex.distance(built.position, _city.position), 1)


func test_a_unit_with_no_room_waits() -> void:
	_add("warrior", _a, _city.position)
	for hex: Vector2i in Hex.neighbors(_city.position):
		_add("archer", _a, hex)
	_finish("warrior")
	assert_eq(_units("warrior").size(), 1)
	assert_eq(_city.queue, ["warrior"] as Array[String])
	assert_eq(_city.production_stored, _rules.item_cost("warrior"), "paid for, and no more")

	_state.remove_entity(_state.units_at(_city.position)[0].id)
	_next_turn()
	assert_eq(_units("warrior")[0].position, _city.position)


func test_buildings_take_effect() -> void:
	var before: Yields = CityRules.yields(_state, _rules, _city)
	var borders: int = CityRules.border_rate(_rules, _city)
	for item: String in ["granary", "workshop", "market", "monument"]:
		_finish(item)
	# The city may have grown meanwhile, so compare with its workers removed.
	_city.population = 1
	CityRules.assign_workers(_state, _rules, _city)
	var after: Yields = CityRules.yields(_state, _rules, _city)
	assert_eq(after.food - before.food, 2)
	assert_eq(after.production - before.production, 2)
	assert_eq(after.gold - before.gold, 3)
	assert_eq(CityRules.border_rate(_rules, _city) - borders, 2)


func test_gold_is_shared_by_a_players_cities() -> void:
	CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 4)))
	_next_turn()
	assert_eq(_state.players[_a].gold, 2)
	assert_eq(_state.players[_b].gold, 0)


func test_bad_queues_are_rejected() -> void:
	assert_ne(_set_queue(["dragon"]), "")
	assert_ne(_set_queue(["granary", "granary"]), "")
	var too_long: Array[String] = []
	too_long.resize(CityRules.MAX_QUEUE + 1)
	too_long.fill("warrior")
	assert_eq(_set_queue(too_long), "The queue is full")
	_city.buildings.append("market")
	assert_ne(_set_queue(["market"]), "")
	assert_eq(
		_simulation.submit(SetProductionCommand.create(_b, _city.id, [])).error, "No such city"
	)
	assert_eq(_city.queue.size(), 0)


func test_other_players_do_not_see_production_or_gold() -> void:
	_set_queue(["warrior"])
	_city.buildings.append("market")
	_state.players[_a].gold = 40
	_add("warrior", _b, _city.position + Vector2i(2, 0))
	var view: GameState = _view(_b)
	var seen: City = view.get_entity(_city.id) as City
	assert_eq([seen.queue.size(), seen.buildings.size()], [0, 0])
	assert_eq(view.players[_a].gold, 0)
	assert_eq(_view(_a).players[_a].gold, 40)


func test_production_survives_plain_data() -> void:
	_set_queue(["warrior", "granary"])
	_city.buildings.append("market")
	_city.production_stored = 5
	_state.players[_a].gold = 9
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())


func test_city_screen_adds_reorders_and_removes() -> void:
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	watch_signals(screen)
	_city.queue.assign(["warrior", "scout"])
	screen.show_city(_state, _city, _rules)
	assert_true(screen.visible)

	await _press(screen, "Down")
	assert_eq(get_signal_parameters(screen, "queue_changed")[1], ["scout", "warrior"])
	await _press(screen, "Remove")
	assert_eq(get_signal_parameters(screen, "queue_changed")[1], ["scout"])
	await _press(screen, "Granary")
	assert_eq(get_signal_parameters(screen, "queue_changed")[1], ["warrior", "scout", "granary"])
	await _press(screen, "Close")
	assert_signal_emitted(screen, "closed")

	screen.show_city(_state, null, _rules)
	assert_false(screen.visible)


func test_city_screen_text() -> void:
	var stats: String = CityScreen.describe_stats(_state, _city, _rules)
	assert_string_contains(stats, "Food 0/10 (+2 a turn)")
	assert_string_contains(stats, "Grows in 5 turns")
	assert_string_contains(stats, "Production 3 a turn")
	assert_eq(CityScreen.describe_effects(_rules.buildings["market"]), "+3 gold")


func test_a_city_opens_from_its_name_and_closes_on_the_main_screen() -> void:
	var main: Node = add_child_autofree(MAIN_SCENE.instantiate())
	main.start_game()
	var view: MapView = main.get_node("MapView")
	var screen: CityScreen = main.get_node("Hud/CityScreen")
	var panel: UnitPanel = main.get_node("Hud/UnitPanel")
	var start: Vector2i = Hex.from_offset(Vector2i(3, 3))
	# The warrior first, then the settler.
	view.hex_clicked.emit(start)
	view.hex_clicked.emit(start)
	panel.found_city_pressed.emit()
	view.hex_clicked.emit(null)
	assert_false(screen.visible)

	var name_at: Vector2 = view.layout.hex_to_pixel(start) + Vector2(0.0, -40.0)
	assert_true(view.click_city_label(view.to_global(name_at)))
	assert_true(screen.visible)
	assert_false(view.click_city_label(view.to_global(view.layout.hex_to_pixel(start))))

	screen.closed.emit()
	assert_false(screen.visible)


## Presses the first button whose text starts this way and is enabled.
func _press(screen: CityScreen, text: String) -> void:
	# Lets buttons replaced by an earlier refresh leave the tree.
	await wait_process_frames(1)
	for button: Button in screen.find_children("*", "Button", true, false):
		if button.text.begins_with(text) and not button.disabled:
			button.pressed.emit()
			return
	fail_test("No button: " + text)


func _set_queue(items: Array) -> String:
	var queue: Array[String] = []
	queue.assign(items)
	return _simulation.submit(SetProductionCommand.create(_a, _city.id, queue)).error


## Queues one item with its production already paid, and ends the turn.
func _finish(item: String) -> void:
	_set_queue([item])
	_city.production_stored = _rules.item_cost(item)
	_next_turn()


func _next_turn() -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in [_a, _b]:
		var result: CommandResult = _simulation.submit(EndTurnCommand.create(player_id))
		assert_eq(result.error, "")
		events.append_array(result.events)
	return events


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _units(type_id: String) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in _state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.type_id == type_id:
			result.append(unit)
	return result


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation, GameTypes.entities()).get_view(player_id)
