extends GutTest
## Trade Ships and sea trade routes (issue #96).

## Rows 0 to 4 are land and the rest water.
const COAST_ROW: int = 4

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
## A's coastal city, and B's 6 hexes east of it.
var _home: City
var _target: City
var _map_view: MapView
var _view: MapView3D
var _controller: SelectionController


func before_each() -> void:
	_rules = TestRules.load()
	_rules.embark.enabled = true
	_rules.trade.base_route_limit = 5
	_add_type("trade_caravan", UnitType.UnitClass.TRADE, false, 2)
	_add_type("trade_ship", UnitType.UnitClass.TRADE, true, 4)
	_add_type("galley", UnitType.UnitClass.MILITARY, true, 4, 10, 16, 2)
	_add_type("trireme", UnitType.UnitClass.MILITARY, true, 4, 20)
	var rows: Array[String] = []
	for row: int in 9:
		var letter: String = "G " if row <= COAST_ROW else "W "
		rows.append(letter.repeat(24).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain", "W": "water"}, "features": {},
		"rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = _city(_a, 2, COAST_ROW)
	_target = _city(_b, 8, COAST_ROW)
	_state.diplomacy.meet(_a, _b)
	_explore(_a)
	_explore(_b)


# The unit


func test_the_games_data_has_the_trade_ship() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_true(rules.units.has("trade_ship"))
	if not rules.units.has("trade_ship"):
		return
	var ship: UnitType = rules.units["trade_ship"]
	assert_eq(ship.unit_class, UnitType.UnitClass.TRADE)
	assert_true(ship.naval)
	assert_eq(ship.movement, 4)
	assert_eq(ship.cost, 30)
	assert_eq(ship.requires_technology, "navigation")
	assert_eq(rules.trade.sea_route_percent, 200)


func test_only_a_coastal_city_builds_a_trade_ship() -> void:
	var inland: City = _city(_a, 2, 0)
	assert_eq(CityRules.coast_problem(_state, _rules, _home, "trade_ship"), "")
	assert_ne(CityRules.coast_problem(_state, _rules, inland, "trade_ship"), "")


func test_the_trade_ship_has_a_model() -> void:
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var model: Node3D = autofree(meshes.create("unit/trade_ship"))
	assert_false(ViewMeshes.is_placeholder(model))


# Routes


func test_a_ship_is_offered_coastal_cities_it_can_sail_to() -> void:
	var inland: City = _city(_b, 8, 0)
	_explore(_a)
	var ship: Unit = _ship(_home)
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_offered(ship), [_target.id])
	assert_eq(_offered(caravan), [_target.id, inland.id], "a caravan is as before")


func test_a_ship_reaches_twenty_hexes() -> void:
	var near: City = _city(_b, 20, COAST_ROW)
	var far: City = _city(_b, 23, COAST_ROW)
	_explore(_a)
	var ship: Unit = _ship(_home)
	_start()
	assert_eq(TradeRoutes.reach(_rules, ship), 20)
	assert_has(_offered(ship), near.id)
	assert_does_not_have(_offered(ship), far.id)


func test_a_sea_route_may_pass_through_a_city() -> void:
	# A strip of land down the sea, cut only by a third player's city.
	for row: int in range(COAST_ROW + 2, 9):
		_state.map.get_tile(_at(5, row)).terrain_id = "mountain"
	var third: int = _state.add_player("Cy").id
	_state.map.get_tile(_at(5, COAST_ROW + 1)).terrain_id = "grassland"
	var between: City = _city(third, 5, COAST_ROW + 1)
	_explore(_a)
	var ship: Unit = _ship(_home)
	_start()
	assert_eq(_assign(ship), "")
	if ship.route != null:
		assert_has(ship.route.path, between.position)


func test_a_sea_route_earns_double_by_the_data() -> void:
	var by_land: int = TradeRoutes.rate(_state, _rules, _home, _target)
	var ship: Unit = _ship(_home)
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(ship), "")
	assert_eq(ship.route.rate, by_land * 2)
	_rules.trade.sea_route_percent = 300
	_state.remove_entity(ship.id)
	assert_eq(_assign(caravan), "")
	assert_eq(caravan.route.rate, by_land, "a land route is not multiplied")
	_state.remove_entity(caravan.id)
	var other: Unit = _ship(_home)
	assert_eq(_assign(other), "")
	assert_eq(other.route.rate, by_land * 3)


func test_a_ship_sails_its_route_and_lays_no_road() -> void:
	var ship: Unit = _ship(_home)
	_start()
	assert_eq(_assign(ship), "")
	_turn()
	assert_eq(ship.position, _at(5, 5))
	_turn()
	assert_eq(ship.position, _at(7, 5), "to the end and one back")
	for hex: Vector2i in _state.map.tiles:
		if _rules.terrain.is_water(_state.map.get_tile(hex)):
			assert_eq(_state.map.get_tile(hex).road_id, "")


func test_ships_and_caravans_share_one_route_for_each_pair_of_cities() -> void:
	var ship: Unit = _ship(_home)
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	assert_ne(_assign(ship), "")


func test_ships_and_caravans_share_the_limit() -> void:
	_rules.trade.base_route_limit = 1
	var other: City = _city(_b, 14, COAST_ROW)
	_explore(_a)
	var ship: Unit = _ship(_home)
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(ship), "")
	assert_ne(_submit(AssignRouteCommand.create(_a, caravan.id, other.id)), "")


func test_a_ship_moves_only_to_another_coastal_city() -> void:
	var inland: City = _city(_a, 2, 0)
	var coastal: City = _city(_a, 14, COAST_ROW)
	_explore(_a)
	var ship: Unit = _ship(_home)
	_start()
	assert_ne(_submit(RelocateTradeUnitCommand.create(_a, ship.id, inland.id)), "")
	assert_eq(_submit(RelocateTradeUnitCommand.create(_a, ship.id, coastal.id)), "")
	assert_eq(ship.position, coastal.position)


# Plunder


func test_a_warship_plunders_the_ship_it_moves_onto() -> void:
	var ship: Unit = _at_sea()
	var galley: Unit = _add("galley", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	var gold: int = _state.players[_b].gold
	var value: int = ship.route.rate * ship.route.turns / 100
	assert_eq(_submit(MoveUnitCommand.create(_b, galley.id, ship.position)), "")
	assert_null(_state.get_entity(ship.id))
	assert_eq(_state.players[_b].gold - gold, value)


func test_an_embarked_unit_does_not_plunder_a_ship() -> void:
	var ship: Unit = _at_sea()
	var warrior: Unit = _add("warrior", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_submit(MoveUnitCommand.create(_b, warrior.id, ship.position)), "")
	assert_eq(warrior.position, ship.position)
	assert_not_null(_state.get_entity(ship.id))


func test_a_ship_is_ambushed_by_a_warship_it_sails_onto() -> void:
	var ship: Unit = _ship(_home)
	var galley: Unit = _add("galley", _b, _at(4, 5))
	galley.order = Unit.Order.ALERT
	_start()
	assert_eq(_assign(ship), "")
	_state.diplomacy.declare_war(_a, _b)
	galley.watched = Orders.enemies_in_sight(_state, _rules, galley)
	_turn()
	assert_null(_state.get_entity(ship.id))


func test_an_embarked_unit_does_not_protect_a_ship() -> void:
	var ship: Unit = _at_sea()
	_add("warrior", _a, ship.position)
	_add("galley", _b, ship.position)
	assert_eq(_submit(DeclareWarCommand.create(_a, _b)), "")
	assert_null(_state.get_entity(ship.id))


func test_a_warship_protects_a_ship_until_it_is_defeated() -> void:
	var ship: Unit = _at_sea()
	var guard: Unit = _add("galley", _a, ship.position)
	guard.health = 1
	var raider: Unit = _add("trireme", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	assert_not_null(_state.get_entity(ship.id))
	assert_eq(_submit(AttackCommand.create(_b, raider.id, ship.position)), "")
	assert_eq(raider.position, guard.position)
	assert_null(_state.get_entity(ship.id))


func test_a_city_protects_a_ship() -> void:
	var ship: Unit = _ship(_home)
	_start()
	assert_eq(_assign(ship), "")
	_state.diplomacy.declare_war(_a, _b)
	_turn()
	_turn()
	_turn()
	assert_not_null(_state.get_entity(ship.id))


# Cities changing hands


func test_an_idle_ship_flees_to_the_nearest_coastal_city() -> void:
	_city(_b, 8, 0)
	var coastal: City = _city(_b, 18, COAST_ROW)
	var ship: Unit = _add("trade_ship", _b, _target.position)
	var warrior: Unit = _add("warrior", _a, _at(7, COAST_ROW))
	_target.health = 1
	_state.diplomacy.declare_war(_a, _b)
	_start()
	assert_eq(_submit(AttackCommand.create(_a, warrior.id, _target.position)), "")
	assert_eq(ship.position, coastal.position)


func test_an_idle_ship_with_no_coast_to_flee_to_is_lost() -> void:
	_city(_b, 8, 0)
	var ship: Unit = _add("trade_ship", _b, _target.position)
	_start()
	CityItem.new(_target.id).apply(_state, _rules, _b, _a)
	assert_null(_state.get_entity(ship.id))


# On screen


func test_the_panel_offers_a_ship_coastal_cities_and_both_views_draw_its_route() -> void:
	_city(_a, 2, 0)
	var coastal: City = _city(_a, 14, COAST_ROW)
	_explore(_a)
	var ship: Unit = _ship(_home)
	_open()
	_controller.click(_home.position)
	var choices: Dictionary = _controller.trade_choices()
	assert_eq(choices["moves"], [[coastal.id, coastal.name]])
	var by_sea: int = TradeRoutes.rate(_state, _rules, _home, _target) * 2
	assert_eq(choices["routes"], [[
		_target.id, "%s: +%s gold a turn" % [_target.name, TradeRoutes.amount_text(by_sea)],
	]])
	_controller.assign_route(_target.id)
	_view.refresh()
	assert_not_null((_state.get_entity(ship.id) as Unit).route)
	assert_has(_map_view.queued_path, _at(5, 5))
	assert_gt(_view.highlight_count("queued"), 0, "in 3D too")
	await wait_process_frames(2)


# The AI, which is player B here


func test_the_ai_would_rather_build_a_ship_than_a_caravan() -> void:
	_rules.trade.base_route_limit = 1
	var wanted: Array = _wanted(_target)
	assert_has(wanted, "trade_ship")
	assert_has(wanted, "trade_caravan")
	assert_lt(wanted.find("trade_ship"), wanted.find("trade_caravan"))


func test_the_ai_builds_no_ship_inland() -> void:
	_rules.trade.base_route_limit = 1
	var inland: City = _city(_b, 8, 0)
	_explore(_b)
	assert_does_not_have(_wanted(inland), "trade_ship")


func test_the_ai_builds_a_caravan_with_no_way_by_water() -> void:
	_rules.trade.base_route_limit = 1
	# Land between the two cities' waters, mountains and all.
	for row: int in range(COAST_ROW + 1, 9):
		_state.map.get_tile(_at(5, row)).terrain_id = "mountain"
	_explore(_b)
	var wanted: Array = _wanted(_target)
	assert_does_not_have(wanted, "trade_ship")
	assert_has(wanted, "trade_caravan")


func test_the_ai_gives_an_idle_ship_a_route() -> void:
	var ship: Unit = _add("trade_ship", _b, _target.position)
	var runs: Array[Command] = AiTrade.runs(_view_of(_b), _rules, _b)
	assert_eq(runs.size(), 1)
	if runs.size() == 1:
		assert_eq((runs[0] as AssignRouteCommand).unit_id, ship.id)


func test_the_ais_ship_keeps_clear_of_warships_and_not_of_soldiers() -> void:
	_add("trade_ship", _b, _target.position)
	var third: int = _at_war_with_the_ai()
	_add("scout", _b, _at(4, 4))
	var soldier: Unit = _add("warrior", third, _at(5, 4))
	assert_eq(AiTrade.runs(_view_of(_b), _rules, _b).size(), 1, "a soldier is no threat")
	_state.remove_entity(soldier.id)
	_add("galley", third, _at(5, 6))
	assert_eq(AiTrade.runs(_view_of(_b), _rules, _b).size(), 0)


func test_the_ais_caravan_does_not_fear_warships() -> void:
	_add("trade_caravan", _b, _target.position)
	var third: int = _at_war_with_the_ai()
	_add("scout", _b, _at(5, 4))
	_add("galley", third, _at(5, 5))
	assert_eq(AiTrade.runs(_view_of(_b), _rules, _b).size(), 1)


func test_the_ais_warship_plunders_a_ship_in_reach() -> void:
	var ship: Unit = _at_sea()
	var galley: Unit = _add("galley", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	var raids: Array[Command] = AiTrade.raids(_view_of(_b), _rules, _b)
	assert_eq(raids.size(), 1)
	if raids.size() == 1:
		var raid: MoveUnitCommand = raids[0]
		assert_eq(raid.unit_id, galley.id)
		assert_eq(raid.destination, ship.position)


func test_the_ais_embarked_soldier_does_not_go_for_a_ship() -> void:
	_at_sea()
	_add("warrior", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(AiTrade.raids(_view_of(_b), _rules, _b).size(), 0)


func test_the_ais_escort_stays_with_the_unit_it_covers() -> void:
	_at_sea()
	_add("galley", _b, _at(5, 6))
	_add("warrior", _b, _at(5, 6))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(AiTrade.raids(_view_of(_b), _rules, _b).size(), 0)


# Helpers


## A ship of A's one turn along its route, at (5, 5).
func _at_sea() -> Unit:
	var ship: Unit = _ship(_home)
	_start()
	assert_eq(_assign(ship), "")
	_turn()
	return ship


## A third player, met and at war with B.
func _at_war_with_the_ai() -> int:
	var third: int = _state.add_player("Cy").id
	_state.diplomacy.meet(_b, third)
	_state.diplomacy.declare_war(_b, third)
	return third


## What the AI would build in the city, in order.
func _wanted(city: City) -> Array:
	var view: GameState = _view_of(_b)
	return AiCities.production(view, _rules, _b, view.get_entity(city.id) as City).map(
		func(command: Command) -> String: return (command as SetProductionCommand).queue[0]
	)


func _view_of(player: int) -> GameState:
	Visibility.reveal(_state, _rules, player)
	var data: Dictionary = Visibility.view_data(_state, _rules, player)
	return GameState.from_dict(data, GameTypes.entities())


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


func _add_type(
	id: String, unit_class: UnitType.UnitClass, naval: bool, movement: int,
	strength: int = 0, ranged: int = 0, attack_range: int = 0
) -> void:
	var type: UnitType = UnitType.new()
	type.id = id
	type.name = id.capitalize()
	type.symbol = id.left(1)
	type.unit_class = unit_class
	type.naval = naval
	type.movement = movement
	type.strength = strength
	type.ranged_strength = ranged
	type.attack_range = attack_range
	type.cost = 20
	type.can_embark = unit_class != UnitType.UnitClass.TRADE
	_rules.units[id] = type


func _offered(unit: Unit) -> Array:
	return TradeRoutes.targets(_state, _rules, unit).map(
		func(city: City) -> int: return city.id
	)


func _ship(city: City) -> Unit:
	return _add("trade_ship", _a, city.position)


func _caravan(city: City) -> Unit:
	return _add("trade_caravan", _a, city.position)


func _assign(unit: Unit) -> String:
	return _submit(AssignRouteCommand.create(_a, unit.id, _target.id))


func _submit(command: Command) -> String:
	return _simulation.submit(command).error


func _turn() -> void:
	for player: int in _state.living_player_ids():
		TestTurns.end(_simulation, player)


func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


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


func test_every_ai_that_researches_sailing_goes_on_to_navigation() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var orders: Dictionary[String, Array] = {"standard": rules.ai.research_order}
	for file: String in DirAccess.get_files_at("res://data/personalities"):
		if file.ends_with(".tres"):
			var data: Resource = load("res://data/personalities/" + file)
			var order: Variant = data.get("overrides").get("research_order")
			if order != null:
				orders[file] = order
	assert_gt(orders.size(), 1)
	for name: String in orders:
		var sailing: int = orders[name].find("sailing")
		assert_eq(orders[name].find("navigation"), sailing + 1, name)
