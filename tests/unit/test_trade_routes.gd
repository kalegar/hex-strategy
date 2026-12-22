extends GutTest
## Trade routes and the Trade Caravan (issue #76).

const SAVE_PATH: String = "user://test_trade_routes.json"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _home: City
## B's city, 6 hexes east of A's.
var _target: City
var _map_view: MapView
var _view: MapView3D
var _controller: SelectionController


func before_each() -> void:
	_rules = TestRules.load()
	_rules.units["trade_caravan"] = _caravan_type()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain", "W": "water"}, "features": {},
		"rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = CityRules.found(_state, _rules, _a, _at(2, 4))
	_target = CityRules.found(_state, _rules, _b, _at(8, 4))
	_state.diplomacy.meet(_a, _b)
	_explore(_a)
	_explore(_b)


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)


# The unit


func test_the_games_data_has_the_caravan() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	var caravan: UnitType = rules.units["trade_caravan"]
	assert_eq(caravan.unit_class, UnitType.UnitClass.TRADE)
	assert_eq(caravan.movement, 2)
	assert_eq(caravan.cost, 20)
	assert_eq(caravan.requires_technology, "roads")
	assert_false(caravan.can_embark)
	assert_eq(rules.trade.route_turns, 10)
	assert_eq(rules.trade.route_base_gold, 1)
	assert_eq(rules.trade.route_yield_percent, 5)


func test_a_city_builds_a_caravan_even_where_other_units_stand() -> void:
	_add("warrior", _a, _home.position)
	_add("worker", _a, _home.position)
	_home.queue.append("trade_caravan")
	_home.production_stored = 19
	_start()
	_turn()
	var built: Array = _state.units_at(_home.position).filter(
		func(unit: Unit) -> bool: return unit.type_id == "trade_caravan"
	)
	assert_eq(built.size(), 1)


func test_caravans_cost_no_upkeep() -> void:
	_rules.economy.free_military_units = 0
	_add("trade_caravan", _a, _home.position)
	assert_eq(Economy.upkeep(_state, _rules, _a), 0)


func test_a_caravan_cannot_be_ordered_to_move() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	assert_eq(Movement.search(_state, _rules, caravan).destinations, [] as Array[Vector2i])
	assert_null(Movement.route(_state, _rules, caravan, _at(4, 4)))
	assert_ne(_submit(MoveUnitCommand.create(_a, caravan.id, _at(3, 4))), "")
	assert_ne(_submit(QueueMoveCommand.create(_a, caravan.id, _at(6, 4))), "")


# Sharing tiles


func test_a_trade_unit_shares_a_tile_with_any_unit() -> void:
	var caravan: UnitType = _rules.units["trade_caravan"]
	for id: String in ["warrior", "worker", "trade_caravan"]:
		assert_false(Embarking.crowds(_state, _rules, caravan, _rules.units[id], _at(4, 4)), id)


func test_units_move_onto_and_stop_on_a_foreign_caravan_at_peace() -> void:
	_add("trade_caravan", _b, _at(4, 2))
	_add("trade_caravan", _b, _at(4, 2))
	var warrior: Unit = _add("warrior", _a, _at(3, 2))
	_start()
	assert_eq(_submit(MoveUnitCommand.create(_a, warrior.id, _at(4, 2))), "")
	assert_eq(warrior.position, _at(4, 2))
	assert_eq(_state.units_at(_at(4, 2)).size(), 3)


# Assigning a route


func test_cities_of_players_at_peace_are_offered_within_range() -> void:
	var at_limit: City = CityRules.found(_state, _rules, _b, _at(12, 4))
	CityRules.found(_state, _rules, _b, _at(13, 8))
	CityRules.found(_state, _rules, _a, _at(2, 8))
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	var offered: Array = TradeRoutes.targets(_state, _rules, caravan).map(
		func(city: City) -> int: return city.id
	)
	assert_eq(offered, [_target.id, at_limit.id], "ten hexes at most, and not the owner's own")


func test_the_range_follows_the_turns_and_the_movement() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_rules.trade.route_turns = 4
	_start()
	assert_eq(TradeRoutes.targets(_state, _rules, caravan), [] as Array[City])
	_rules.units["trade_caravan"].movement = 3
	assert_eq(TradeRoutes.targets(_state, _rules, caravan).size(), 1)


func test_distance_is_along_the_path() -> void:
	# A wall of mountains between them, open at the top.
	for row: int in range(1, 9):
		_state.map.get_tile(_at(5, row)).terrain_id = "mountain"
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	# Six hexes apart as the crow flies, ten by the way round.
	_rules.trade.route_turns = 9
	assert_eq(TradeRoutes.targets(_state, _rules, caravan).size(), 0, "too far round")
	_rules.trade.route_turns = 30
	assert_eq(TradeRoutes.targets(_state, _rules, caravan).size(), 1)


func test_a_target_needs_an_explored_way_there() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	for row: int in 9:
		_state.explored[_a].erase(_at(5, row))
	assert_eq(TradeRoutes.targets(_state, _rules, caravan), [] as Array[City])


func test_the_simulation_rejects_a_target_that_is_not_allowed() -> void:
	var own: City = CityRules.found(_state, _rules, _a, _at(2, 8))
	var far: City = CityRules.found(_state, _rules, _b, _at(15, 4))
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	var warrior: Unit = _add("warrior", _a, _home.position)
	_start()
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, own.id)), "")
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, far.id)), "")
	assert_ne(_submit(AssignRouteCommand.create(_a, warrior.id, _target.id)), "")
	assert_ne(_submit(AssignRouteCommand.create(_b, caravan.id, _target.id)), "")
	_state.diplomacy.declare_war(_a, _b)
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "")
	_state.diplomacy.make_peace(_a, _b)
	assert_eq(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "")
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "", "already on one")


func test_a_caravan_outside_its_own_city_cannot_be_given_a_route() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _at(4, 4))
	_start()
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "")


func test_one_route_per_player_for_each_pair_of_cities() -> void:
	var first: Unit = _add("trade_caravan", _a, _home.position)
	var second: Unit = _add("trade_caravan", _a, _home.position)
	var theirs: Unit = _add("trade_caravan", _b, _target.position)
	_start()
	assert_eq(_assign(first), "")
	assert_eq(TradeRoutes.targets(_state, _rules, second), [] as Array[City])
	assert_ne(_assign(second), "")
	assert_eq(_submit(AssignRouteCommand.create(_b, theirs.id, _home.id)), "", "the other way")


# Moving a caravan to another city


func test_a_caravan_moves_to_another_city_at_once_and_waits_a_turn() -> void:
	var other: City = CityRules.found(_state, _rules, _a, _at(2, 8))
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	assert_ne(_submit(RelocateTradeUnitCommand.create(_a, caravan.id, _target.id)), "")
	assert_ne(_submit(RelocateTradeUnitCommand.create(_a, caravan.id, _home.id)), "")
	assert_eq(_submit(RelocateTradeUnitCommand.create(_a, caravan.id, other.id)), "")
	assert_eq(caravan.position, other.position)
	assert_eq(caravan.moves_left, 0.0)
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "")
	_turn()
	assert_eq(_submit(AssignRouteCommand.create(_a, caravan.id, _target.id)), "")


# Travel


func test_the_caravan_goes_back_and_forth_and_is_home_after_ten_turns() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	assert_eq(caravan.position, _home.position, "it sets off when the turn ends")
	var seen: Array[Vector2i] = []
	for turn: int in 9:
		_turn()
		seen.append(caravan.position)
	assert_eq(seen, [
		_at(4, 4), _at(6, 4), _at(8, 4), _at(6, 4), _at(4, 4), _at(2, 4),
		_at(4, 4), _at(6, 4), _at(8, 4),
	] as Array[Vector2i])
	_turn()
	assert_eq(caravan.position, _home.position, "home at once")
	assert_null(caravan.route)
	assert_gt(caravan.moves_left, 0.0)
	assert_eq(Orders.waiting_unit(_state, _a), caravan)
	assert_eq(_assign(caravan), "")


func test_a_short_route_turns_around_within_a_turn() -> void:
	var near: City = CityRules.found(_state, _rules, _b, _at(2, 7))
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	assert_eq(_submit(AssignRouteCommand.create(_a, caravan.id, near.id)), "")
	var path: Array[Vector2i] = caravan.route.path.duplicate()
	assert_eq(path.size(), 4)
	_turn()
	assert_eq(caravan.position, path[2])
	_turn()
	assert_eq(caravan.position, path[2], "to the end and one back")


func test_a_caravan_on_a_route_does_not_hold_up_the_turn() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	assert_eq(Orders.waiting_unit(_state, _a), caravan)
	_assign(caravan)
	assert_null(Orders.waiting_unit(_state, _a))
	_turn()
	assert_null(Orders.waiting_unit(_state, _a))
	assert_ne(_submit(SetOrderCommand.create(_a, caravan.id, Unit.Order.SLEEP)), "")


func test_it_lays_roads_even_in_others_territory() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	for turn: int in 3:
		_turn()
	for column: int in range(2, 9):
		assert_eq(_state.map.get_tile(_at(column, 4)).road_id, "road", str(column))
	assert_eq(_state.map.get_tile(_at(4, 3)).road_id, "")


func test_nothing_blocks_a_caravan_on_a_route() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	var third: int = _state.add_player("Cy").id
	CityRules.found(_state, _rules, third, _at(5, 3))
	_add("warrior", third, _at(4, 4))
	_add("warrior", _b, _at(4, 5))
	_start()
	_assign(caravan)
	# At war, and its units' zone of control lies over the way.
	_state.diplomacy.declare_war(_a, _b)
	_turn()
	assert_eq(caravan.position, _at(4, 4))
	_turn()
	assert_eq(caravan.position, _at(6, 4))
	assert_not_null(caravan.route, "war does not cancel it")


# Income


func test_the_rate_is_the_base_plus_a_share_of_both_cities_gold() -> void:
	assert_eq(TradeRoutes.rate(_state, _rules, _home, _target), 110, "hundredths: 1 + 5% of 2")
	_rules.buildings["market"].gold = 3
	_target.buildings.append("market")
	assert_eq(TradeRoutes.rate(_state, _rules, _home, _target), 125)


func test_the_owner_earns_each_turn_and_fractions_add_up() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	assert_eq(TradeRoutes.income(_state, _a), 110)
	assert_eq(TradeRoutes.income(_state, _b), 0)
	var mine: int = _state.players[_a].gold
	var theirs: int = _state.players[_b].gold
	for turn: int in 10:
		_turn()
	assert_eq(_state.players[_a].gold - mine, 10 + 11, "city gold, and ten payments of 1.1")
	assert_eq(_state.players[_b].gold - theirs, 10, "only their own city's")
	assert_eq(TradeRoutes.income(_state, _a), 0)


func test_the_rate_is_fixed_when_assigned() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	_target.buildings.append("market")
	_turn()
	assert_eq(caravan.route.rate, 110)


func test_the_gold_line_includes_routes() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	var text: String = TurnBar.describe_gold(_state, _rules, _a)
	assert_string_contains(text, "+2.1 a turn")
	assert_string_contains(text, "routes +1.1")


# Plunder


func test_a_military_unit_at_war_plunders_the_caravan_it_moves_onto() -> void:
	var caravan: Unit = _on_the_road()
	var warrior: Unit = _add("warrior", _b, _at(5, 4))
	_state.diplomacy.declare_war(_a, _b)
	var gold: int = _state.players[_b].gold
	var result: CommandResult = _simulation.submit(
		MoveUnitCommand.create(_b, warrior.id, caravan.position)
	)
	assert_eq(result.error, "")
	assert_null(_state.get_entity(caravan.id))
	assert_eq(_state.players[_b].gold - gold, 11, "the whole of the route")
	var told: Array = result.events.filter(
		func(event: GameEvent) -> bool: return event.type == "route_plundered"
	).map(func(event: GameEvent) -> int: return event.audience)
	told.sort()
	assert_eq(told, [_a, _b])


func test_moving_through_plunders_every_caravan_on_the_way() -> void:
	var caravan: Unit = _on_the_road()
	var other: Unit = _add("trade_caravan", _a, caravan.position)
	other.route = caravan.route.copy()
	var warrior: Unit = _add("warrior", _b, _at(5, 4))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_submit(MoveUnitCommand.create(_b, warrior.id, _at(3, 4))), "")
	assert_null(_state.get_entity(caravan.id))
	assert_null(_state.get_entity(other.id))


func test_no_plunder_at_peace_or_by_civilians() -> void:
	var caravan: Unit = _on_the_road()
	var warrior: Unit = _add("warrior", _b, _at(5, 4))
	_submit(MoveUnitCommand.create(_b, warrior.id, caravan.position))
	assert_not_null(_state.get_entity(caravan.id))
	_state.remove_entity(warrior.id)
	var worker: Unit = _add("worker", _b, _at(5, 4))
	_state.diplomacy.declare_war(_a, _b)
	_submit(MoveUnitCommand.create(_b, worker.id, _at(3, 4)))
	assert_not_null(_state.get_entity(caravan.id))


func test_a_parked_unit_ambushes_and_wakes_still_dug_in() -> void:
	for order: Unit.Order in [Unit.Order.FORTIFY, Unit.Order.ALERT]:
		before_each()
		var caravan: Unit = _add("trade_caravan", _a, _home.position)
		# Passed through on the way, not stopped on.
		var warrior: Unit = _add("warrior", _b, _at(5, 4))
		warrior.order = order
		warrior.fortified = true
		_start()
		_assign(caravan)
		_state.diplomacy.declare_war(_a, _b)
		warrior.watched = Orders.enemies_in_sight(_state, _rules, warrior)
		var gold: int = _state.players[_b].gold
		_turn()
		assert_not_null(_state.get_entity(caravan.id))
		_turn()
		assert_null(_state.get_entity(caravan.id))
		assert_eq(warrior.order, Unit.Order.NONE)
		assert_true(warrior.fortified)
		assert_eq(_state.players[_b].gold - gold, 2 + 11)


func test_declaring_war_on_a_shared_tile_plunders_at_once() -> void:
	var caravan: Unit = _on_the_road()
	_add("warrior", _b, caravan.position)
	assert_eq(_submit(DeclareWarCommand.create(_a, _b)), "")
	assert_null(_state.get_entity(caravan.id))


func test_a_friendly_military_unit_protects_until_it_is_defeated() -> void:
	var caravan: Unit = _on_the_road()
	var guard: Unit = _add("warrior", _a, caravan.position)
	guard.health = 1
	var warrior: Unit = _add("warrior", _b, _at(5, 4))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(Combat.target_at(_state, _rules, caravan.position), guard)
	assert_not_null(_state.get_entity(caravan.id))
	var gold: int = _state.players[_b].gold
	assert_eq(_submit(AttackCommand.create(_b, warrior.id, caravan.position)), "")
	assert_eq(warrior.position, guard.position)
	assert_null(_state.get_entity(caravan.id))
	assert_eq(_state.players[_b].gold - gold, 11)


func test_a_caravan_alone_cannot_be_attacked() -> void:
	var caravan: Unit = _on_the_road()
	_state.diplomacy.declare_war(_a, _b)
	assert_null(Combat.target_at(_state, _rules, caravan.position))


func test_a_city_protects_a_caravan() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	_state.diplomacy.declare_war(_a, _b)
	for turn: int in 3:
		_turn()
	assert_eq(caravan.position, _target.position)
	assert_not_null(_state.get_entity(caravan.id))


func test_capturing_a_city_plunders_its_routes() -> void:
	var third: int = _state.add_player("Cy").id
	_state.diplomacy.meet(_a, third)
	CityRules.found(_state, _rules, _b, _at(16, 4))
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	var warrior: Unit = _add("warrior", third, _at(9, 4))
	_target.health = 1
	_state.diplomacy.declare_war(third, _b)
	_start()
	_assign(caravan)
	var gold: int = _state.players[third].gold
	assert_eq(_submit(AttackCommand.create(third, warrior.id, _target.position)), "")
	assert_eq(_target.owner_id, third)
	assert_null(_state.get_entity(caravan.id))
	assert_eq(_state.players[third].gold - gold, 11)


func test_an_idle_caravan_flees_a_captured_city() -> void:
	var safe: City = CityRules.found(_state, _rules, _b, _at(16, 4))
	var idle: Unit = _add("trade_caravan", _b, _target.position)
	var warrior: Unit = _add("warrior", _a, _at(7, 4))
	_target.health = 1
	_state.diplomacy.declare_war(_a, _b)
	_start()
	assert_eq(_submit(AttackCommand.create(_a, warrior.id, _target.position)), "")
	assert_eq(idle.owner_id, _b)
	assert_eq(idle.position, safe.position)


func test_a_city_traded_ends_its_routes_without_gold() -> void:
	var safe: City = CityRules.found(_state, _rules, _b, _at(16, 4))
	var caravan: Unit = _on_the_road()
	var idle: Unit = _add("trade_caravan", _b, _target.position)
	var gold: Array[int] = [_state.players[_a].gold, _state.players[_b].gold]
	CityItem.new(_target.id).apply(_state, _rules, _b, _a)
	assert_null(caravan.route)
	assert_eq(caravan.position, _home.position)
	assert_eq(idle.position, safe.position)
	assert_eq([_state.players[_a].gold, _state.players[_b].gold], gold)


# Saving and views


func test_routes_and_fractions_are_saved() -> void:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	_turn()
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	var again: Unit = loaded.state.get_entity(caravan.id) as Unit
	assert_eq(again.route.rate, 110)
	assert_eq(again.route.turns_left, 9)
	assert_eq(loaded.state.players[_a].trade_fraction, 10)


func test_a_view_hides_others_routes_and_shows_the_offered_income() -> void:
	_rules.buildings["market"].gold = 3
	_target.buildings.append("market")
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	var watcher: Unit = _add("worker", _b, _at(4, 2))
	_start()
	var view: GameState = _view_of(_a)
	var shown: Unit = view.get_entity(caravan.id) as Unit
	var offered: Array[City] = TradeRoutes.targets(view, _rules, shown)
	assert_eq(offered.size(), 1)
	assert_eq(TradeRoutes.rate(view, _rules, view.city_at(_home.position), offered[0]), 125)
	assert_eq((view.get_entity(_target.id) as City).buildings, [] as Array[String])
	_assign(caravan)
	_turn()
	assert_not_null(watcher)
	var other: GameState = _view_of(_b)
	var seen: Unit = other.get_entity(caravan.id) as Unit
	assert_not_null(seen)
	assert_null(seen.route)
	assert_eq(TradeRoutes.income(other, _a), 0)
	assert_eq(other.players[_a].trade_fraction, 0)


# On screen


func test_every_unit_on_a_shared_tile_is_drawn_apart_and_can_be_selected() -> void:
	var units: Array[Unit] = [_add("warrior", _a, _at(4, 2)), _add("worker", _a, _at(4, 2))]
	for i: int in 4:
		units.append(_add("trade_caravan", _a, _at(4, 2)))
	_open()
	var flat: Dictionary[Vector2, bool] = {}
	var solid: Dictionary[Vector3, bool] = {}
	var picked: Dictionary[int, bool] = {}
	for unit: Unit in units:
		var game: GameState = _map_view.units.state
		flat[UnitLayer.place(game, _rules, game.get_entity(unit.id) as Unit)] = true
		solid[_view.unit_node(unit.id).position] = true
		_controller.click(_at(4, 2))
		picked[_controller.selected_id] = true
	assert_eq(flat.size(), 6, "2D")
	assert_eq(solid.size(), 6, "3D")
	assert_eq(picked.size(), 6)
	# Lets what the views have dropped be freed.
	await wait_process_frames(2)


func test_the_unit_panel_offers_routes_with_their_income_and_other_cities() -> void:
	var other: City = CityRules.found(_state, _rules, _a, _at(2, 8))
	_explore(_a)
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_open()
	_controller.click(_home.position)
	var panel: UnitPanel = add_child_autofree(UnitPanel.new())
	panel.show_unit(_controller.selected_unit(), _rules, null)
	panel.show_trade(_controller.trade_choices())
	var routes: PopupMenu = panel.route_menu.get_popup()
	assert_true(panel.route_menu.visible)
	assert_eq(routes.item_count, 1)
	assert_eq(routes.get_item_text(0), "%s: +1.1 gold a turn" % _target.name)
	var moves: PopupMenu = panel.move_menu.get_popup()
	assert_eq(moves.item_count, 1)
	assert_eq(moves.get_item_text(0), other.name)

	_controller.assign_route(_target.id)
	_view.refresh()
	assert_not_null((_state.get_entity(caravan.id) as Unit).route)
	panel.show_unit(_controller.selected_unit(), _rules, null)
	panel.show_trade(_controller.trade_choices())
	assert_false(panel.route_menu.visible)
	assert_false(panel.move_menu.visible)
	assert_eq(_map_view.queued_path.back(), _target.position, "its route is drawn")
	assert_gt(_view.highlight_count("queued"), 0, "in 3D too")
	await wait_process_frames(2)


func test_the_tile_panel_counts_identical_units_together() -> void:
	for i: int in 3:
		_add("trade_caravan", _a, _at(4, 2))
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("settings_path", "user://test_trade_routes.cfg")
	add_child_autofree(main)
	var panel: TilePanel = main.get_node("Hud/TilePanel")
	panel.show_hex(_state, _at(4, 2), _rules)
	var text: String = (panel.get_node("Margin/Label") as Label).text
	assert_eq(text.count("Trade Caravan"), 1)
	assert_string_contains(text, "x3")


func test_the_caravan_has_a_model() -> void:
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var model: Node3D = autofree(meshes.create("unit/trade_caravan"))
	assert_false(ViewMeshes.is_placeholder(model))


func _open() -> void:
	_start()
	_map_view = add_child_autofree(MapView.new())
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	_controller = SelectionController.new(session, _rules, _map_view)
	var game: GameState = session.get_view(_a)
	_map_view.show_map(game.map)
	_controller.show_state(game, _a)
	session.events_received.connect(
		func(player: int, _events: Array[GameEvent]) -> void:
			if player == _a:
				_controller.show_state(session.get_view(_a), _a)
	)
	camera.position = _map_view.layout.hex_to_pixel(_at(4, 4))
	_view = add_child_autofree(MapView3D.new())
	_view.follow(_map_view, camera)
	_view.set_active(true)
	_view.refresh()


## The caravan as the game has it, but needing no research.
func _caravan_type() -> UnitType:
	var type: UnitType = UnitType.new()
	type.id = "trade_caravan"
	type.name = "Trade Caravan"
	type.symbol = "C"
	type.unit_class = UnitType.UnitClass.TRADE
	type.movement = 2
	type.health = 100
	type.cost = 20
	type.can_embark = false
	return type


func _view_of(player: int) -> GameState:
	var data: Dictionary = Visibility.view_data(_state, _rules, player)
	return GameState.from_dict(data, GameTypes.entities())


## A caravan of A's one turn along its route, at (4, 4).
func _on_the_road() -> Unit:
	var caravan: Unit = _add("trade_caravan", _a, _home.position)
	_start()
	_assign(caravan)
	_turn()
	return caravan


func _assign(caravan: Unit) -> String:
	return _submit(AssignRouteCommand.create(_a, caravan.id, _target.id))


func _submit(command: Command) -> String:
	return _simulation.submit(command).error


func _turn() -> void:
	for player: int in _state.living_player_ids():
		TestTurns.end(_simulation, player)


func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


## The player has seen the whole map, and the cities on it.
func _explore(player: int) -> void:
	if not _state.explored.has(player):
		var empty: Dictionary[Vector2i, bool] = {}
		_state.explored[player] = empty
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored[player].merge(all)
	_state.memory_of(player).record(_state, all)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
