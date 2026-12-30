extends GutTest
## Happiness is one number for each player, and speeds or slows their cities
## (#103).

const MODS: String = "user://test_happiness_mods"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	for entry: Array in [["alehouse", 2], ["theatre", 3]]:
		var building: BuildingType = BuildingType.new()
		building.id = entry[0]
		building.name = str(entry[0]).capitalize()
		building.cost = 20
		building.set("happiness", entry[1])
		_rules.buildings[building.id] = building
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(MODS + "/fun/buildings/circus.json")
	DirAccess.remove_absolute(MODS + "/fun/buildings")
	DirAccess.remove_absolute(MODS + "/fun")
	DirAccess.remove_absolute(MODS)


func test_the_games_data() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	var city: CitySettings = rules.city
	assert_eq([
		city.happiness_base, city.happiness_per_luxury, city.happiness_per_citizen,
		city.happiness_per_city, city.happiness_unpaid, city.very_happy, city.very_unhappy,
		city.happy_growth_percent, city.unhappy_growth_percent, city.happy_culture,
		city.very_unhappy_production_penalty,
	], [5, 3, 1, 2, 3, 5, -5, 80, 200, 1, 25])
	for entry: Array in [["alehouse", 20, "", 2], ["theatre", 40, "calendar", 3]]:
		assert_has(rules.buildings, entry[0])
		if not rules.buildings.has(entry[0]):
			continue
		var building: BuildingType = rules.buildings[entry[0]]
		assert_eq(
			[building.cost, building.requires_technology, building.happiness], entry.slice(1)
		)


func test_citizens_and_further_cities_lower_it() -> void:
	assert_eq(_happiness(), 4)
	_city.population = 3
	assert_eq(_happiness(), 2)
	_second_city(3)
	assert_eq(_happiness(), -3)
	assert_eq(Happiness.of(_state, _rules, _b), 5, "no cities")


func test_each_different_luxury_counts_once() -> void:
	_connect("wine", 0)
	_connect("wine", 1)
	assert_eq(_happiness(), 7)
	_connect("silk", 2)
	assert_eq(_happiness(), 10)


func test_a_traded_luxury_moves_with_the_deal() -> void:
	_connect("wine", 0)
	LuxuryItem.new("wine").apply(_state, _rules, _a, _b)
	assert_eq([_happiness(), Happiness.of(_state, _rules, _b)], [4, 8])


func test_buildings_add_to_it() -> void:
	_city.buildings.append("alehouse")
	_city.buildings.append("theatre")
	assert_eq(_happiness(), 9)


func test_a_mods_building_can_give_it() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "/fun/buildings")
	var file: FileAccess = FileAccess.open(MODS + "/fun/buildings/circus.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "circus", "name": "Circus", "cost": 30, "happiness": 4}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	_city.buildings.append("circus")
	assert_eq(Happiness.of(_state, rules, _a), 8)


func test_unpaid_upkeep_lowers_it() -> void:
	_state.players[_a].unpaid_turns = 1
	assert_eq(_happiness(), 1)


func test_how_much_food_growth_takes() -> void:
	var usual: int = CityRules.growth_cost(_rules, 1)
	assert_eq(CityRules.growth_needed(_state, _rules, _city), usual, "content")
	_city.buildings.append("alehouse")
	assert_eq(CityRules.growth_needed(_state, _rules, _city), usual * 80 / 100, "very happy")
	_city.buildings.clear()
	_city.population = 6
	assert_eq(
		CityRules.growth_needed(_state, _rules, _city), CityRules.growth_cost(_rules, 6) * 2,
		"unhappy"
	)


func test_a_very_unhappy_city_does_not_grow() -> void:
	_city.population = 10
	_city.food_stored = 1000
	CityRules.process_turn(_state, _rules, _city)
	assert_lt(_city.population, 11)


func test_a_very_happy_city_makes_more_culture() -> void:
	_city.buildings.append("alehouse")
	CityRules.process_turn(_state, _rules, _city)
	assert_eq([_state.players[_a].culture, _city.border_progress], [3, 3])
	assert_eq(CityRules.culture_income(_state, _rules, _a), 2 + _city.population - 1 + 1)


func test_a_very_unhappy_player_produces_less() -> void:
	var usual: int = CityRules.yields(_state, _rules, _city).production
	_city.population = 10
	assert_eq(
		CityRules.yields(_state, _rules, _city, _city.worked).production,
		roundi(usual * 0.75)
	)


func test_the_city_screen_shows_it() -> void:
	_city.population = 6
	var text: String = CityScreen.describe_stats(_state, _city, _rules)
	assert_string_contains(text, "Happiness -1 (unhappy)")
	assert_eq(CityScreen.describe_effects(_rules.buildings["alehouse"]), "+2 Happiness")


func test_the_turn_bar_shows_it_and_where_it_comes_from() -> void:
	_connect("wine", 0)
	_city.population = 3
	_city.buildings.append("alehouse")
	var bar: TurnBar = TurnBar.new()
	add_child_autofree(bar)
	bar.show_state(_state, _rules, _a)
	var shown: Array = bar.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.visible and label.text.begins_with("Happiness")
	)
	assert_eq(shown.size(), 1)
	if shown.size() != 1:
		return
	var label: Label = shown[0]
	assert_eq(label.text, "Happiness +7 (very happy)")
	for line: String in ["Base +5", "Luxuries +3", "Buildings +2", "Citizens -3"]:
		assert_string_contains(label.tooltip_text, line)


func test_an_unhappy_ai_builds_what_helps_first() -> void:
	_calm_ai()
	_city.population = 6
	assert_eq(_first_choice(), "alehouse")
	_city.population = 1
	assert_ne(_first_choice(), "alehouse")


func test_the_ai_makes_no_settler_it_could_not_bear() -> void:
	_calm_ai()
	_rules.ai.min_cities = 5
	_rules.ai.max_cities = 5
	_city.population = 4
	assert_has(_choices(), "settler", "another city would leave it at -1")
	_city.population = 8
	assert_does_not_have(_choices(), "settler", "another city would leave it at -5")


func _calm_ai() -> void:
	_rules.ai.build_order.assign(["monument", "alehouse"])
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0
	_state.add_entity(Unit.create(_rules.units["warrior"], _a, _city.position))


func _choices() -> Array:
	return AiCities.production(_state, _rules, _a, _city).map(
		func(command: SetProductionCommand) -> String: return command.queue[0]
	)


func _first_choice() -> String:
	return _choices()[0]


func _happiness() -> int:
	return Happiness.of(_state, _rules, _a)


func _second_city(population: int) -> City:
	var other: City = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 4)))
	other.population = population
	return other


## Puts the luxury, improved, on one of the city's tiles.
func _connect(id: String, index: int) -> void:
	_state.players[_a].researched.assign(_rules.technologies.keys())
	var hex: Vector2i = _state.map.neighbors(_city.position)[index]
	var tile: Tile = _state.map.get_tile(hex)
	tile.resource_id = id
	tile.improvement_id = _rules.terrain.resources[id].improvement
