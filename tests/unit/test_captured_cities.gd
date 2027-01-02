extends GutTest
## A city taken by force lowers its captor's Happiness until it has a Courthouse
## (#103).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	var courthouse: BuildingType = BuildingType.new()
	courthouse.id = "courthouse"
	courthouse.name = "Courthouse"
	courthouse.cost = 30
	courthouse.set("ends_occupation", true)
	_rules.buildings["courthouse"] = courthouse
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	# Founded first, so the capital: taking the other city wins nothing, and leaves
	# neither side without one.
	CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 2)))
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))
	CityRules.found(_state, _rules, _b, Hex.from_offset(Vector2i(9, 7)))
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_the_games_data() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.city.happiness_per_captured, 4)
	assert_has(rules.buildings, "courthouse")
	if not rules.buildings.has("courthouse"):
		return
	var courthouse: BuildingType = rules.buildings["courthouse"]
	assert_eq(
		[courthouse.cost, courthouse.requires_technology, courthouse.ends_occupation],
		[30, "code_of_laws", true]
	)


func test_resistance_lasts_a_turn_and_one_more_for_every_five_citizens() -> void:
	assert_eq([_rules.city.resistance_citizens_per_turn, _rules.city.resistance_base_turns], [5, 1])
	# The population given is what is left once the fighting has taken one.
	for entry: Array in [[1, 1], [4, 1], [5, 2], [9, 2], [10, 3], [15, 4]]:
		assert_eq(CityRules.resistance_turns(_rules, entry[0]), entry[1], "population %d" % entry[0])


func test_a_captured_city_resists() -> void:
	_city.population = 11
	_capture(_b)
	assert_eq(_city.resistance, 3)


func test_nothing_is_built_during_resistance() -> void:
	_city.population = 11
	_capture(_b)
	assert_eq(_simulation.submit(
		SetProductionCommand.create(_b, _city.id, ["monument"] as Array[String])
	).error, "", "it can be told what to build next")
	for left: int in [2, 1, 0]:
		CityRules.process_turn(_state, _rules, _city)
		assert_eq([_city.resistance, _city.production_stored], [left, 0])
	CityRules.process_turn(_state, _rules, _city)
	assert_gt(_city.production_stored, 0)


func test_nothing_can_be_bought_during_resistance() -> void:
	_capture(_b)
	_state.players[_b].gold = 1000
	var command: BuyBuildingCommand = BuyBuildingCommand.create(_b, _city.id, "courthouse")
	assert_eq(command.validate(_state, _rules), "The city is in resistance")
	_city.resistance = 0
	assert_eq(command.validate(_state, _rules), "")


func test_the_time_to_finish_counts_the_resistance() -> void:
	_city.queue.assign(["monument"])
	var usual: int = CityRules.turns_to_finish(_state, _rules, _city)
	_city.resistance = 3
	assert_eq(CityRules.turns_to_finish(_state, _rules, _city), usual + 3)


func test_its_founder_taking_it_back_meets_no_resistance() -> void:
	_capture(_b)
	_capture(_a)
	assert_eq(_city.resistance, 0)


func test_a_deal_brings_no_resistance() -> void:
	_city.resistance = 2
	var item: CityItem = CityItem.new()
	item.city_id = _city.id
	item.apply(_state, _rules, _a, _b)
	assert_eq(_city.resistance, 0)


func test_resistance_is_saved_and_older_saves_have_none() -> void:
	_city.resistance = 2
	var data: Dictionary = _data()
	assert_eq(_reloaded(data).resistance, 2)
	data.erase("resistance")
	assert_eq(_reloaded(data).resistance, 0)


func test_the_city_screen_says_it_is_resisting() -> void:
	_city.resistance = 2
	assert_string_contains(
		CityScreen.describe_stats(_state, _city, _rules),
		"In resistance for 2 turns: nothing can be built"
	)


func test_taking_a_city_by_force_lowers_happiness() -> void:
	var before: int = Happiness.of(_state, _rules, _b)
	_capture(_b)
	# One more city, its citizen, and the unrest.
	assert_eq(Happiness.of(_state, _rules, _b), before - 2 - _city.population - 4)
	assert_eq(Happiness.sources(_state, _rules, _b)["Captured cities"], -4)


func test_a_courthouse_ends_it() -> void:
	_capture(_b)
	_city.buildings.append("courthouse")
	assert_eq(Happiness.sources(_state, _rules, _b)["Captured cities"], 0)


func test_capture_destroys_the_courthouse_and_nothing_else() -> void:
	_city.buildings.assign(["monument", "courthouse"])
	_capture(_b)
	assert_eq(_city.buildings, ["monument"] as Array[String])


func test_every_captor_has_to_build_their_own() -> void:
	_capture(_b)
	_city.buildings.append("courthouse")
	_capture(_a)
	assert_does_not_have(_city.buildings, "courthouse")


func test_a_deal_leaves_the_courthouse_standing() -> void:
	_city.buildings.append("courthouse")
	var item: CityItem = CityItem.new()
	item.city_id = _city.id
	item.apply(_state, _rules, _a, _b)
	assert_has(_city.buildings, "courthouse")


func test_its_founder_taking_it_back_is_no_capture() -> void:
	_capture(_b)
	_capture(_a)
	assert_eq(Happiness.sources(_state, _rules, _a)["Captured cities"], 0)


func test_a_city_received_in_a_deal_is_not_captured() -> void:
	var item: CityItem = CityItem.new()
	item.city_id = _city.id
	item.apply(_state, _rules, _a, _b)
	assert_eq(Happiness.sources(_state, _rules, _b)["Captured cities"], 0)


func test_it_is_saved() -> void:
	_capture(_b)
	var loaded: City = _reloaded(_data())
	assert_eq([loaded.founder, loaded.occupied], [_a, true])


func test_a_save_from_before_loads_with_no_city_captured() -> void:
	var data: Dictionary = _data()
	data.erase("founder")
	data.erase("occupied")
	var loaded: City = _reloaded(data)
	assert_not_null(loaded)
	if loaded != null:
		assert_eq([loaded.founder, loaded.occupied], [_a, false])


func test_the_city_screen_says_so() -> void:
	_capture(_b)
	assert_string_contains(
		CityScreen.describe_stats(_state, _city, _rules),
		"Captured: -4 Happiness until it has a Courthouse"
	)
	_city.buildings.append("courthouse")
	assert_does_not_have(CityScreen.describe_stats(_state, _city, _rules).split("\n"), "Captured")
	assert_false(CityScreen.describe_stats(_state, _city, _rules).contains("Captured:"))


func test_the_ai_builds_a_courthouse_first_in_a_captured_city() -> void:
	_calm_ai()
	_capture(_b)
	assert_eq(_choices(_b)[0], "courthouse")


func test_the_ai_builds_none_elsewhere() -> void:
	_calm_ai()
	assert_does_not_have(_choices(_a), "courthouse")


func test_the_ai_buys_one_only_for_a_captured_city() -> void:
	_rules.ai.build_order.assign([])
	_state.players[_a].gold = 1000
	_state.players[_b].gold = 1000
	assert_false(_bought(_a).has("courthouse"))
	_capture(_b)
	_city.resistance = 0
	assert_eq(_bought(_b), ["courthouse"])


func _capture(captor: int) -> void:
	var loser: int = _city.owner_id
	_city.health = 1
	_state.diplomacy.meet(loser, captor)
	_state.diplomacy.declare_war(loser, captor)
	for unit: Unit in _state.units_at(_city.position):
		_state.remove_entity(unit.id)
	var hex: Vector2i = _state.map.neighbors(_city.position)[0]
	for unit: Unit in _state.units_at(hex):
		_state.remove_entity(unit.id)
	var warrior: Unit = Unit.create(_rules.units["warrior"], captor, hex)
	_state.add_entity(warrior)
	Visibility.reveal(_state, _rules, captor)
	while not _state.turns.can_act(captor):
		assert_eq(TestTurns.end(_simulation, loser).error, "")
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(captor, warrior.id, _city.position)
	)
	assert_eq(result.error, "")
	assert_eq(_city.owner_id, captor)
	_state.remove_entity(warrior.id)


func _data() -> Dictionary:
	var data: Dictionary = {}
	_city.write_data(data)
	return data


func _reloaded(data: Dictionary) -> City:
	var city: City = City.new()
	city.owner_id = _city.owner_id
	return city if city.read_data(data) else null


func _calm_ai() -> void:
	_rules.ai.build_order.assign(["monument"])
	_rules.ai.explorers = 0
	_rules.ai.defenders_per_city = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0


func _choices(player_id: int) -> Array:
	return AiCities.production(_state, _rules, player_id, _city).map(
		func(command: SetProductionCommand) -> String: return command.queue[0]
	)


func _bought(player_id: int) -> Array:
	# Everything else already built.
	for city: City in _state.cities():
		city.buildings.assign(_rules.buildings.keys().filter(
			func(id: String) -> bool: return id != "courthouse"
		))
	return AiCities.purchase(_state, _rules, player_id).map(
		func(command: BuyBuildingCommand) -> String: return command.building_id
	)
