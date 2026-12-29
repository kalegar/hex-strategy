extends GutTest
## How an AI builds caravans, runs and moves them, and plunders them (#115).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _home: City
var _partner: City


func before_each() -> void:
	_rules = TestRules.load()
	var caravan: UnitType = _rules.units["warrior"].duplicate(true)
	caravan.id = "trade_caravan"
	caravan.name = "Trade Caravan"
	caravan.unit_class = UnitType.UnitClass.TRADE
	caravan.movement = 2
	caravan.strength = 0
	caravan.cost = 20
	_rules.units["trade_caravan"] = caravan
	_rules.trade.base_route_limit = 1
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_home = _city(2, 3, 4)
	_partner = _city(1, 9, 4)
	_explore()
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


func test_the_games_data_steers_trade() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(ai.plunder_danger, 2)
	assert_eq(ai.research_order.find("roads"), 4)


# Routes


func test_an_idle_caravan_is_given_a_route() -> void:
	var caravan: Unit = _caravan(_home)
	_assert_runs(["route %d %d" % [caravan.id, _partner.id]])


func test_it_takes_the_route_that_earns_most() -> void:
	_rules.buildings["market"] = _rules.buildings["market"].duplicate()
	_rules.buildings["market"].gold = 100
	var rich: City = _city(1, 3, 0)
	rich.buildings.append("market")
	_explore()
	var caravan: Unit = _caravan(_home)
	_assert_runs(["route %d %d" % [caravan.id, rich.id]])


func test_no_route_goes_past_an_enemy_in_sight() -> void:
	_enemy_by(6, 4)
	_caravan(_home)
	_assert_runs([])


func test_it_takes_another_route_to_stay_clear_of_an_enemy() -> void:
	var clear: City = _city(1, 3, 0)
	_explore()
	_enemy_by(8, 7)
	var caravan: Unit = _caravan(_home)
	_assert_runs(["route %d %d" % [caravan.id, clear.id]])


func test_a_caravan_with_nowhere_to_go_moves_to_a_city_that_has() -> void:
	var far: City = _city(2, 21, 4)
	_explore()
	var caravan: Unit = _caravan(far)
	_assert_runs(["move %d %d" % [caravan.id, _home.id]])


func test_a_caravan_with_nowhere_to_go_at_all_waits() -> void:
	_state.explored[2].clear()
	_state.memory.erase(2)
	_caravan(_home)
	_assert_runs([])


func test_a_route_earns_it_gold_in_play() -> void:
	var caravan: Unit = _caravan(_home)
	for i: int in 3:
		_play()
	assert_not_null(caravan.route)
	assert_gt(_state.players[2].gold, 0)
	assert_push_warning_count(0)


# Building


func test_it_builds_a_caravan_after_settlers_and_before_buildings() -> void:
	var wanted: Array = _wanted()
	var caravan: int = wanted.find("trade_caravan")
	assert_gt(caravan, wanted.find("settler"))
	assert_lt(caravan, wanted.find("monument"))


func test_it_builds_no_more_caravans_than_it_has_routes_for() -> void:
	_caravan(_home)
	assert_does_not_have(_wanted(), "trade_caravan")


func test_a_caravan_being_built_counts() -> void:
	var other: City = _city(2, 3, 0)
	other.queue.append("trade_caravan")
	assert_does_not_have(_wanted(), "trade_caravan")


func test_it_builds_no_caravan_with_no_route_allowed() -> void:
	_rules.trade.base_route_limit = 0
	assert_does_not_have(_wanted(), "trade_caravan")


func test_it_builds_no_caravan_with_nobody_to_trade_with() -> void:
	_state.diplomacy.declare_war(1, 2)
	assert_does_not_have(_wanted(), "trade_caravan")


# Plunder


func test_it_plunders_a_caravan_in_reach() -> void:
	_unit(2, "warrior", 5, 6)
	var target: Unit = _enemy_caravan(6, 6)
	_play()
	assert_null(_state.get_entity(target.id))
	assert_gt(_state.players[2].gold, 0)


func test_it_does_not_plunder_under_an_enemys_nose() -> void:
	# Far enough to see the enemy beyond the caravan.
	_rules.units["warrior"].sight = 4
	_unit(2, "warrior", 5, 6)
	_enemy_caravan(6, 6)
	_unit(1, "warrior", 8, 6)
	assert_eq(_raids().size(), 0)


func test_it_leaves_a_guarded_caravan_to_the_fighting() -> void:
	_unit(2, "warrior", 5, 6)
	_enemy_caravan(6, 6)
	_unit(1, "warrior", 6, 6)
	assert_eq(_raids().size(), 0)


func test_a_city_guard_plunders_only_near_home() -> void:
	# The first explores and the second guards.
	_unit(2, "warrior", 20, 0)
	var guard: Unit = _unit(2, "warrior", 3, 4)
	_rules.ai.threat_radius = 1
	_rules.units["warrior"].sight = 4
	_enemy_caravan(5, 4)
	assert_eq(_raids().size(), 0)
	_rules.ai.threat_radius = 2
	var raids: Array[Command] = _raids()
	assert_eq(raids.size(), 1)
	if raids.size() == 1:
		assert_eq((raids[0] as MoveUnitCommand).unit_id, guard.id)


func test_it_does_not_plunder_on_a_turn_it_offers_peace() -> void:
	_unit(2, "warrior", 5, 6)
	_enemy_caravan(6, 6)
	# Many of the human's soldiers remembered, far off.
	for i: int in 6:
		var seen: Sighting = Sighting.new(100 + i, 1, "warrior", 100, _at(23, i), _state.turn)
		seen.in_sight = false
		_state.sightings_of(2)[100 + i] = seen
	_state.turn = 5
	assert_eq(_raids().size(), 0)


# Helpers


## The routes and moves the AI would have its caravans make, as words.
func _assert_runs(expected: Array) -> void:
	var told: Array = AiTrade.runs(_view(), _rules, 2).map(func(command: Command) -> String:
		if command is AssignRouteCommand:
			var assign: AssignRouteCommand = command
			return "route %d %d" % [assign.unit_id, assign.city_id]
		var move: RelocateTradeUnitCommand = command
		return "move %d %d" % [move.unit_id, move.city_id]
	)
	assert_eq(told, expected)


func _raids() -> Array[Command]:
	return AiTrade.raids(_view(), _rules, 2)


## What the AI would build in its first city, in order.
func _wanted() -> Array:
	var view: GameState = _view()
	return AiCities.production(view, _rules, 2, view.get_entity(_home.id) as City).map(
		func(command: Command) -> String: return (command as SetProductionCommand).queue[0]
	)


## Ends the human's turn, and lets the AI take its own.
func _play() -> void:
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	var turn: int = _state.turn
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()
	assert_eq(_state.turn, turn + 1)


func _view() -> GameState:
	Visibility.reveal(_state, _rules, 2)
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


## Has the AI explore the whole map, and remember what is on it now.
func _explore() -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {}).merge(seen)


## A third player's warrior, at war with the AI, which has a unit watching it.
func _enemy_by(column: int, row: int) -> void:
	_state.add_player("Other")
	_state.diplomacy.declare_war(2, 3)
	_unit(3, "warrior", column, row)
	_unit(2, "scout", column, row + 1 if row < 8 else row - 1)


## A caravan of the human's out on a route, moved to this hex, and war.
func _enemy_caravan(column: int, row: int) -> Unit:
	var caravan: Unit = _unit(1, "trade_caravan", 9, 4)
	_state.explored.get_or_add(1, {}).merge(_state.explored[2])
	_state.memory_of(1).record(_state, _state.explored[1])
	TradeRoutes.assign(_state, _rules, caravan, _home)
	caravan.position = _at(column, row)
	_state.diplomacy.declare_war(1, 2)
	return caravan


func _caravan(city: City) -> Unit:
	var caravan: Unit = Unit.create(_rules.units["trade_caravan"], 2, city.position)
	_state.add_entity(caravan)
	return caravan


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
