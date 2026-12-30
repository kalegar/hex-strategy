extends GutTest
## Domestic trade routes, between a player's own cities (issue #98).

const SAVE_PATH: String = "user://test_domestic_routes.json"
const MODS: String = "user://test_domestic_mods/"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
## A's established city, with a Granary and a Forge, and a new one 6 hexes east.
var _home: City
var _new: City
var _map_view: MapView
var _view: MapView3D
var _controller: SelectionController


func before_each() -> void:
	_rules = TestRules.load()
	_rules.trade.base_route_limit = 5
	_add_type("trade_caravan", UnitType.UnitClass.TRADE, false, 2)
	_add_type("trade_ship", UnitType.UnitClass.TRADE, true, 4)
	_add_building("granary", "food", 8, 0)
	_add_building("forge", "production", 0, 7)
	var rows: Array[String] = []
	for row: int in 9:
		var letter: String = "G " if row <= 4 else "W "
		rows.append(letter.repeat(40).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain", "W": "water"}, "features": {},
		"rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = _city(_a, 2, 4)
	_home.buildings.assign(["granary", "forge"])
	_new = _city(_a, 8, 4)
	_state.diplomacy.meet(_a, _b)
	_explore(_a)
	_explore(_b)


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	DirAccess.remove_absolute(MODS + "odd/buildings/shrine.json")
	DirAccess.remove_absolute(MODS + "odd/buildings")
	DirAccess.remove_absolute(MODS + "odd")
	DirAccess.remove_absolute(MODS)


# Data


func test_the_games_data_sets_what_is_supplied() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.buildings["granary"].supplies, "food")
	assert_eq(rules.buildings["forge"].supplies, "production")
	assert_eq(rules.trade.domestic_percent, 25)
	assert_eq(rules.trade.domestic_plunder_gold, 10)
	assert_eq(rules.ai.supply_size_gap, 3)


func test_a_mod_cannot_supply_something_else() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "odd/buildings")
	var file: FileAccess = FileAccess.open(MODS + "odd/buildings/shrine.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(
		{"id": "shrine", "name": "Shrine", "cost": 25, "supplies": "gold"}
	))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems.size(), 1)


# Assigning


func test_only_a_city_that_supplies_offers_its_owners_cities() -> void:
	var caravan: Unit = _caravan(_home)
	var other: Unit = _caravan(_new)
	_start()
	assert_eq(_offered(caravan), [_new.id])
	assert_eq(_offered(other), [], "no Granary or Forge there")
	assert_ne(_submit(AssignRouteCommand.create(_a, other.id, _home.id)), "")


func test_each_building_sends_its_own_cargo() -> void:
	var own: Yields = _own(_home)
	_home.buildings.assign(["granary"])
	var sent: Yields = TradeRoutes.supply(_state, _rules, _home)
	assert_eq([sent.food, sent.production, sent.gold], [_quarter(_own(_home).food), 0, 0])
	_home.buildings.assign(["forge"])
	sent = TradeRoutes.supply(_state, _rules, _home)
	assert_eq([sent.food, sent.production], [0, _quarter(_own(_home).production)])
	_home.buildings.assign(["granary", "forge"])
	sent = TradeRoutes.supply(_state, _rules, _home)
	assert_eq([sent.food, sent.production], [_quarter(own.food), _quarter(own.production)])


func test_the_share_comes_from_the_data_and_is_at_least_one() -> void:
	_rules.trade.domestic_percent = 100
	var sent: Yields = TradeRoutes.supply(_state, _rules, _home)
	assert_eq([sent.food, sent.production], [_own(_home).food, _own(_home).production])
	_rules.trade.domestic_percent = 1
	sent = TradeRoutes.supply(_state, _rules, _home)
	assert_eq([sent.food, sent.production], [1, 1])


func test_a_domestic_route_earns_no_gold_and_the_home_loses_nothing() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	var before: Yields = _yields(_home)
	assert_eq(_assign(caravan), "")
	assert_eq(TradeRoutes.income(_state, _a), 0)
	assert_eq([_yields(_home).food, _yields(_home).production], [before.food, before.production])


func test_the_target_receives_the_cargo_in_its_yields() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	var before: Yields = _yields(_new)
	var sent: Yields = TradeRoutes.supply(_state, _rules, _home)
	assert_eq(_assign(caravan), "")
	assert_eq(_yields(_new).food, before.food + sent.food)
	assert_eq(_yields(_new).production, before.production + sent.production)
	assert_eq(_yields(_new).gold, before.gold)


func test_a_sea_route_delivers_double() -> void:
	var land: Yields = TradeRoutes.supply(_state, _rules, _home)
	var sea: Yields = TradeRoutes.supply(_state, _rules, _home, true)
	var own: Yields = _own(_home)
	assert_eq(sea.food, own.food * 50 / 100)
	assert_eq(sea.production, own.production * 50 / 100)
	assert_gt(sea.food, land.food)
	var ship: Unit = _add("trade_ship", _a, _home.position)
	_start()
	var before: Yields = _yields(_new)
	assert_eq(_assign(ship), "")
	assert_eq(_yields(_new).food, before.food + sea.food)


func test_deliveries_from_several_cities_add_up() -> void:
	var third: City = _city(_a, 14, 4)
	third.buildings.assign(["granary"])
	_explore(_a)
	var first: Unit = _caravan(_home)
	var second: Unit = _caravan(third)
	_start()
	var before: int = _yields(_new).food
	var sent: int = TradeRoutes.supply(_state, _rules, _home).food \
			+ TradeRoutes.supply(_state, _rules, third).food
	assert_eq(_assign(first), "")
	assert_eq(_assign(second), "")
	assert_eq(_yields(_new).food, before + sent)


func test_what_a_city_receives_is_not_sent_on() -> void:
	_new.buildings.assign(["granary"])
	var third: City = _city(_a, 14, 4)
	_explore(_a)
	var first: Unit = _caravan(_home)
	_start()
	var unaided: int = TradeRoutes.supply(_state, _rules, _new).food
	_rules.trade.domestic_percent = 100
	assert_eq(_assign(first), "")
	assert_eq(TradeRoutes.supply(_state, _rules, _new).food, _own(_new).food)
	assert_lt(_own(_new).food, _yields(_new).food)
	assert_gt(unaided, 0)
	assert_not_null(third)


func test_there_and_back_are_two_routes() -> void:
	_new.buildings.assign(["granary"])
	var first: Unit = _caravan(_home)
	var second: Unit = _caravan(_new)
	var third: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(first), "")
	assert_eq(_submit(AssignRouteCommand.create(_a, second.id, _home.id)), "")
	assert_ne(_assign(third), "", "one from A to B")


func test_domestic_routes_count_toward_the_limit() -> void:
	_rules.trade.base_route_limit = 1
	var abroad: City = _city(_b, 2, 0)
	_explore(_a)
	var first: Unit = _caravan(_home)
	var second: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(first), "")
	assert_ne(_submit(AssignRouteCommand.create(_a, second.id, abroad.id)), "")


# Running


func test_a_route_delivers_on_each_of_its_ten_turns() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	_new.queue.assign(["monument"])
	_rules.buildings["monument"].cost = 10000
	var delivered: int = 0
	for turn: int in 12:
		var expected: int = _yields(_new).production
		if expected > _own(_new).production:
			delivered += 1
		var stored: int = _new.production_stored
		_turn()
		assert_eq(_new.production_stored - stored, expected, "turn %d" % turn)
	assert_eq(delivered, 10)
	assert_null(caravan.route)


func test_it_keeps_delivering_if_the_home_loses_the_building() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	var with: int = _yields(_new).food
	_home.buildings.clear()
	assert_eq(_yields(_new).food, with)


func test_a_caravan_lays_a_road_to_the_new_city() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	for turn: int in 3:
		_turn()
	for column: int in range(2, 9):
		assert_eq(_state.map.get_tile(_at(column, 4)).road_id, "road", str(column))


func test_plunder_pays_a_fixed_sum() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	_turn()
	var warrior: Unit = _add("warrior", _b, _at(5, 4))
	_state.diplomacy.declare_war(_a, _b)
	var gold: int = _state.players[_b].gold
	assert_eq(_submit(MoveUnitCommand.create(_b, warrior.id, caravan.position)), "")
	assert_null(_state.get_entity(caravan.id))
	assert_eq(_state.players[_b].gold - gold, 10)


func test_capturing_the_target_plunders_the_route() -> void:
	var caravan: Unit = _caravan(_home)
	var warrior: Unit = _add("warrior", _b, _at(9, 4))
	_new.health = 1
	_state.diplomacy.declare_war(_a, _b)
	_start()
	assert_eq(_assign(caravan), "")
	var gold: int = _state.players[_b].gold
	assert_eq(_submit(AttackCommand.create(_b, warrior.id, _new.position)), "")
	assert_null(_state.get_entity(caravan.id))
	assert_eq(_state.players[_b].gold - gold, 10)


func test_trading_the_target_away_ends_the_route() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	CityItem.new(_new.id).apply(_state, _rules, _a, _b)
	assert_null(caravan.route)
	assert_eq(caravan.position, _home.position)


func test_cargo_is_saved_and_older_saves_still_load() -> void:
	var caravan: Unit = _caravan(_home)
	_start()
	assert_eq(_assign(caravan), "")
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	var again: Unit = loaded.state.get_entity(caravan.id) as Unit
	assert_eq(
		[again.route.food, again.route.production], [caravan.route.food, caravan.route.production]
	)
	var old: Dictionary = caravan.route.to_dict()
	old.erase("food")
	old.erase("production")
	var route: TradeRoute = TradeRoute.from_dict(old)
	assert_not_null(route)
	if route != null:
		assert_eq([route.food, route.production], [0, 0])


# On screen


func test_the_cargo_is_shown_before_and_during_a_route() -> void:
	var caravan: Unit = _caravan(_home)
	_open()
	_controller.click(_home.position)
	var sent: Yields = TradeRoutes.supply(_state, _rules, _home)
	var cargo: String = "+%d food, +%d production a turn" % [sent.food, sent.production]
	assert_eq(
		_controller.trade_choices()["routes"], [[_new.id, "%s: %s" % [_new.name, cargo]]]
	)
	_controller.assign_route(_new.id)
	_view.refresh()
	var status: String = _controller.trade_choices()["status"]
	assert_string_contains(status, "Supplying %s: %s" % [_new.name, cargo])
	assert_eq(_map_view.queued_path.back(), _new.position, "its route is drawn")
	assert_gt(_view.highlight_count("queued"), 0, "in 3D too")
	var city: City = _state.get_entity(_new.id) as City
	assert_string_contains(
		CityScreen.describe_stats(_state, city, _rules),
		"From trade routes: +%d food, +%d production" % [sent.food, sent.production]
	)
	assert_false(CityScreen.describe_stats(_state, _home, _rules).contains("From trade routes"))
	assert_not_null(caravan)
	await wait_process_frames(2)


# The AI, which is player B here


func test_the_ai_supplies_a_much_smaller_city_before_trading() -> void:
	var cities: Array[City] = _ai_cities()
	var abroad: City = _city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[0].position)
	assert_not_null(abroad)
	assert_eq(_runs(), ["route %d %d" % [caravan.id, cities[1].id]])


func test_the_ai_trades_abroad_when_the_city_is_not_much_smaller() -> void:
	var cities: Array[City] = _ai_cities()
	cities[1].population = cities[0].population - 2
	_join(cities[0], cities[1])
	var abroad: City = _city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[0].position)
	assert_eq(_runs(), ["route %d %d" % [caravan.id, abroad.id]])


func test_the_ai_builds_a_missing_road_before_trading() -> void:
	var cities: Array[City] = _ai_cities()
	cities[1].population = cities[0].population
	_city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[0].position)
	assert_eq(_runs(), ["route %d %d" % [caravan.id, cities[1].id]])


func test_the_ai_does_not_lay_a_road_it_cannot_keep() -> void:
	_rules.terrain.improvements["road"].upkeep = 100
	var cities: Array[City] = _ai_cities()
	cities[1].population = cities[0].population
	var abroad: City = _city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[0].position)
	assert_eq(_runs(), ["route %d %d" % [caravan.id, abroad.id]])


func test_the_ais_ship_has_no_road_to_build() -> void:
	var cities: Array[City] = _ai_cities()
	cities[1].population = cities[0].population
	var abroad: City = _city(_a, 24, 4)
	_explore(_b)
	var ship: Unit = _add("trade_ship", _b, cities[0].position)
	assert_eq(_runs(), ["route %d %d" % [ship.id, abroad.id]])


func test_the_ai_trades_for_gold_first_while_losing_it() -> void:
	var cities: Array[City] = _ai_cities()
	var abroad: City = _city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[0].position)
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 100
	_add("warrior", _b, _at(20, 0))
	assert_eq(_runs(), ["route %d %d" % [caravan.id, abroad.id]])


func test_the_ai_moves_an_idle_caravan_to_a_supplying_city() -> void:
	var cities: Array[City] = _ai_cities()
	_city(_a, 30, 0)
	_explore(_b)
	var caravan: Unit = _add("trade_caravan", _b, cities[1].position)
	assert_eq(_runs(), ["move %d %d" % [caravan.id, cities[0].id]])


func test_the_ai_builds_a_caravan_with_only_its_own_cities_to_supply() -> void:
	_rules.trade.base_route_limit = 1
	var cities: Array[City] = _ai_cities()
	var view: GameState = _view_of(_b)
	var wanted: Array = AiCities.production(
		view, _rules, _b, view.get_entity(cities[0].id) as City
	).map(func(command: Command) -> String: return (command as SetProductionCommand).queue[0])
	assert_has(wanted, "trade_caravan")


# Helpers


## B's established city, of 5, and a new one, of 1, out of reach of A's first two.
## Both seen.
func _ai_cities() -> Array[City]:
	var home: City = _city(_b, 30, 4)
	home.buildings.assign(["granary"])
	home.population = 5
	var small: City = _city(_b, 36, 4)
	_explore(_b)
	return [home, small]


func _join(from: City, to: City) -> void:
	for hex: Vector2i in TradeRoutes.path(
		_state, _rules, Unit.create(_rules.units["trade_caravan"], from.owner_id, from.position), to
	):
		_state.map.get_tile(hex).road_id = "road"
	_explore(_b)


## The routes and moves the AI would have its trade units make, as words.
func _runs() -> Array:
	return AiTrade.runs(_view_of(_b), _rules, _b).map(func(command: Command) -> String:
		if command is AssignRouteCommand:
			var assign: AssignRouteCommand = command
			return "route %d %d" % [assign.unit_id, assign.city_id]
		var move: RelocateTradeUnitCommand = command
		return "move %d %d" % [move.unit_id, move.city_id]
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


func _add_type(id: String, unit_class: UnitType.UnitClass, naval: bool, movement: int) -> void:
	var type: UnitType = UnitType.new()
	type.id = id
	type.name = id.capitalize()
	type.symbol = id.left(1)
	type.unit_class = unit_class
	type.naval = naval
	type.movement = movement
	type.cost = 20
	type.can_embark = false
	_rules.units[id] = type


func _add_building(id: String, supplies: String, food: int, production: int) -> void:
	var building: BuildingType = BuildingType.new()
	building.id = id
	building.name = id.capitalize()
	building.cost = 30
	building.food = food
	building.production = production
	building.set("supplies", supplies)
	_rules.buildings[id] = building


func _quarter(amount: int) -> int:
	@warning_ignore("integer_division")
	return maxi(1, amount * 25 / 100)


func _yields(city: City) -> Yields:
	return CityRules.yields(_state, _rules, city)


## What the city makes by itself.
func _own(city: City) -> Yields:
	return CityRules.yields(_state, _rules, city, null, false)


func _offered(unit: Unit) -> Array:
	return TradeRoutes.targets(_state, _rules, unit).map(
		func(city: City) -> int: return city.id
	)


func _caravan(city: City) -> Unit:
	return _add("trade_caravan", _a, city.position)


func _assign(unit: Unit) -> String:
	return _submit(AssignRouteCommand.create(_a, unit.id, _new.id))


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
