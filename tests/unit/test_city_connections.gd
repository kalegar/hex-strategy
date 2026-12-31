extends GutTest
## City connections and the Lighthouse (issue #221).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _capital: City
var _town: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.city.connection_gold_per_citizen = 1.1
	_rules.city.connection_gold_per_capital_citizen = 0.15
	_rules.city.connection_gold_base = -1.0
	var lighthouse: BuildingType = load("res://data/buildings/lighthouse.tres").duplicate()
	lighthouse.requires_technology = ""
	_rules.buildings[lighthouse.id] = lighthouse
	var rows: Array[String] = []
	for row: int in 9:
		# A sea along the bottom.
		rows.append(("W " if row >= 6 else "G ").repeat(20).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_capital = CityRules.found(_state, _rules, _a, _at(3, 5))
	_town = CityRules.found(_state, _rules, _a, _at(10, 5))
	_state.diplomacy.meet(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_see_all()


func test_the_shipped_numbers_and_lighthouse() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq([
		rules.city.connection_gold_per_citizen, rules.city.connection_gold_per_capital_citizen,
		rules.city.connection_gold_base,
	], [1.1, 0.15, -1.0])
	var lighthouse: BuildingType = rules.buildings["lighthouse"]
	assert_eq([lighthouse.requires_technology, lighthouse.sea_link], ["navigation", true])
	assert_has(rules.ai.build_order, "lighthouse")


func test_a_city_joined_by_road_earns_by_the_formula_in_hundredths() -> void:
	assert_eq(Connections.gold(_state, _rules, _town), 0, "no road")
	_pave(4, 9)
	_town.population = 4
	_capital.population = 6
	assert_eq(Connections.gold(_state, _rules, _town), 430)
	assert_eq(Connections.gold(_state, _rules, _capital), 0, "the capital earns none")
	_town.population = 1
	_capital.population = 1
	assert_eq(Connections.gold(_state, _rules, _town), 25)
	_rules.city.connection_gold_base = -5.0
	assert_eq(Connections.gold(_state, _rules, _town), 0, "never less than nothing")


func test_the_fractions_are_paid() -> void:
	_pave(4, 9)
	_town.population = 4
	_capital.population = 6
	var before: int = _state.players[_a].gold
	for turn: int in 10:
		Economy.pay_connections(_state, _rules, _a)
	assert_eq(_state.players[_a].gold - before, 43)


func test_ending_the_turn_pays_it() -> void:
	_pave(4, 9)
	_town.population = 4
	_capital.population = 6
	var twin: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	_rules.city.connection_gold_per_citizen = 0.0
	var without: int = _gold_after_a_turn(twin)
	_rules.city.connection_gold_per_citizen = 1.1
	var paid: int = _gold_after_a_turn(_state) - without
	# Cities may grow or starve before they are paid. The fraction is kept back.
	var earned: int = Connections.gold(_state, _rules, _town)
	assert_gt(earned, 100)
	@warning_ignore("integer_division")
	assert_eq(paid, earned / 100)


func test_only_war_cuts_a_road_connection() -> void:
	_pave(4, 9)
	_state.claim(_at(7, 5), _b, 999)
	assert_true(_connected(), "a player at peace")
	_state.diplomacy.declare_war(_a, _b)
	assert_false(_connected(), "enemy land")


func test_an_enemy_unit_does_not_cut_it() -> void:
	_pave(4, 9)
	_state.diplomacy.declare_war(_a, _b)
	_state.add_entity(Unit.create(_rules.units["warrior"], _b, _at(7, 5)))
	assert_true(_connected())


func test_lighthouses_connect_by_sea() -> void:
	_town.buildings.append("lighthouse")
	assert_true(_connected(), "straight to a coastal capital, which needs none")
	_town.buildings.clear()
	assert_false(_connected())


func test_both_ends_need_the_same_water() -> void:
	_town.buildings.append("lighthouse")
	for row: int in range(6, 9):
		_state.map.get_tile(_at(7, row)).terrain_id = "grassland"
	assert_false(_connected())


func test_water_not_explored_does_not_count() -> void:
	_town.buildings.append("lighthouse")
	for row: int in range(6, 9):
		_state.explored[_a].erase(_at(7, row))
	assert_false(_connected())


func test_road_and_sea_links_chain() -> void:
	# An inland capital, joined by road to a coastal city.
	_capital = CityRules.found(_state, _rules, _a, _at(3, 1))
	Capitals.move_to(_state, _rules, _capital)
	var port: City = _state.city_at(_at(3, 5))
	for row: int in range(2, 5):
		_state.map.get_tile(_at(3, row)).road_id = "road"
	_see_all()
	_town.buildings.append("lighthouse")
	assert_false(_connected(), "the port has no lighthouse yet")
	port.buildings.append("lighthouse")
	assert_true(_connected())
	# And on overland from there.
	var inland: City = CityRules.found(_state, _rules, _a, _at(10, 2))
	for row: int in range(3, 5):
		_state.map.get_tile(_at(10, row)).road_id = "road"
	assert_true(Connections.connected(_state, _rules, _a).has(inland.id))


func test_newly_explored_water_is_counted() -> void:
	_town.buildings.append("lighthouse")
	var gap: Array[Vector2i] = []
	for row: int in range(6, 9):
		gap.append(_at(7, row))
		_state.explored[_a].erase(gap[-1])
	assert_false(_connected())
	for hex: Vector2i in gap:
		_state.explored[_a][hex] = true
	assert_true(_connected())


func test_ports_on_two_seas_connect() -> void:
	# A second sea along the top, with its own pair of ports.
	for column: int in 20:
		_state.map.get_tile(_at(column, 0)).terrain_id = "water"
	var north: City = CityRules.found(_state, _rules, _a, _at(3, 1))
	var far: City = CityRules.found(_state, _rules, _a, _at(12, 1))
	for row: int in range(2, 5):
		_state.map.get_tile(_at(3, row)).road_id = "road"
	_see_all()
	for city: City in [north, far, _town, _state.city_at(_at(3, 5))]:
		city.buildings.append("lighthouse")
	var linked: Dictionary[int, bool] = Connections.connected(_state, _rules, _a)
	assert_eq([linked.has(_town.id), linked.has(north.id), linked.has(far.id)], [true, true, true])


func test_a_lighthouse_needs_the_coast() -> void:
	var inland: City = CityRules.found(_state, _rules, _a, _at(10, 1))
	assert_ne(
		_simulation.submit(SetProductionCommand.create(_a, inland.id, ["lighthouse"])).error, ""
	)
	_state.players[_a].gold = 1000
	assert_ne(_simulation.submit(BuyBuildingCommand.create(_a, inland.id, "lighthouse")).error, "")
	assert_eq(
		_simulation.submit(SetProductionCommand.create(_a, _town.id, ["lighthouse"])).error, ""
	)


func test_it_raises_the_worth_of_international_routes() -> void:
	var theirs: City = CityRules.found(_state, _rules, _b, _at(16, 2))
	_see_all()
	_town.population = 4
	_capital.population = 6
	var before: int = TradeRoutes.rate(_state, _rules, _town, theirs)
	_pave(4, 9)
	var gained: int = _rules.trade.route_yield_percent * 430 / 100
	assert_eq(TradeRoutes.rate(_state, _rules, _town, theirs), before + gained)
	# And as the other side sees it.
	var view: GameState = LocalSession.new(_simulation, GameTypes.entities()).get_view(_b)
	var known: City = view.get_entity(_town.id) as City
	assert_eq(TradeRoutes.rate(view, _rules, view.get_entity(theirs.id) as City, known), before + gained)


func test_income_and_the_city_screen_show_it_rounded() -> void:
	var before: int = Economy.income(_state, _rules, _a)
	_town.population = 4
	_capital.population = 6
	var screen: CityScreen = _screen()
	assert_string_contains(_text(screen, _town), "Not connected to the capital")
	_pave(4, 9)
	assert_eq(Economy.income(_state, _rules, _a), before + 4)
	var gold: int = CityRules.yields(_state, _rules, _town).gold + 4
	var text: String = _text(screen, _town)
	assert_string_contains(text, "Connected to the capital: +4 gold")
	assert_string_contains(text, "Gold %d a turn" % gold)
	assert_false(_text(screen, _capital).contains("to the capital"))


func test_an_ai_wants_a_lighthouse_only_where_it_would_connect() -> void:
	assert_true(Connections.would_link(_state, _rules, _town))
	_pave(4, 9)
	assert_false(Connections.would_link(_state, _rules, _town), "already joined")


func test_an_ai_lays_a_road_that_will_pay_for_itself() -> void:
	_rules.terrain.improvements["road"].upkeep = 1
	_rules.terrain.improvements["road"].requires_technology = ""
	# With nothing to spare for a road that does not pay.
	_rules.city.center_gold = 0
	_town.population = 10
	_capital.population = 10
	assert_true(_road_jobs() > 0, "11.5 gold for six tiles")
	_town.population = 1
	_capital.population = 1
	assert_eq(_road_jobs(), 0, "0.25 gold for six tiles")


func test_an_ai_keeps_a_half_built_road_that_will_pay() -> void:
	_rules.terrain.improvements["road"].upkeep = 1
	_town.population = 10
	_capital.population = 10
	_pave(4, 6)
	for job: AiWorkers.Job in AiWorkers.jobs(_state, _rules, _a):
		assert_ne(job.improvement, AiWorkers.REMOVE_ROAD)


# Helpers


func _pave(from: int, to: int) -> void:
	for column: int in range(from, to + 1):
		_state.map.get_tile(_at(column, 5)).road_id = "road"
	_see_all()


func _connected() -> bool:
	return Connections.connected(_state, _rules, _a).has(_town.id)


func _gold_after_a_turn(state: GameState) -> int:
	var simulation: Simulation = Simulation.new(state, GameTypes.commands(), _rules)
	for city: City in state.cities():
		city.queue.assign(["monument"])
	for player: int in [_a, _b]:
		assert_eq(TestTurns.end(simulation, player).error, "")
	return state.players[_a].gold


func _road_jobs() -> int:
	return AiWorkers.jobs(_state, _rules, _a).filter(
		func(job: AiWorkers.Job) -> bool: return job.improvement == "road"
	).size()


func _screen() -> CityScreen:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	var screen: CityScreen = main.get_node("Hud/CityScreen")
	screen.get_parent().remove_child(screen)
	main.free()
	add_child_autofree(screen)
	return screen


func _text(screen: CityScreen, city: City) -> String:
	screen.show_city(_state, city, _rules)
	var words: PackedStringArray = []
	for label: Node in screen.find_children("*", "Label", true, false):
		if not label.is_queued_for_deletion():
			words.append((label as Label).text)
	return "\n".join(words)


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	for player: int in [_a, _b]:
		_state.explored.get_or_add(player, {}).merge(all)
		_state.memory_of(player).record(_state, all)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
