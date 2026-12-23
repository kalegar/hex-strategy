extends GutTest
## How an AI settles, builds, researches and explores.

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _human: int
var _ai: int


func before_each() -> void:
	_rules = TestRules.load()


## A game between a human with nothing and an AI, on a map drawn with G for
## grassland, D for desert, M for mountain and W for water.
func _new_game(rows: Array[String]) -> void:
	var map_text: String = JSON.stringify({
		"terrain": {
			"G": "grassland", "D": "desert", "M": "mountain", "W": "water",
		},
		"features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(5)
	var parsed: MapLoader.Result = MapLoader.parse(map_text, _rules.terrain)
	assert_not_null(parsed.map, parsed.error)
	_state.map = parsed.map
	_human = _state.add_player("Human").id
	var computer: PlayerState = _state.add_player("Computer")
	computer.ai = true
	_ai = computer.id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


## Rows of one terrain.
func _plain(width: int, height: int, letter: String = "G") -> Array[String]:
	var cells: PackedStringArray = []
	for column: int in width:
		cells.append(letter)
	var rows: Array[String] = []
	for row: int in height:
		rows.append(" ".join(cells))
	return rows


func test_the_first_city_is_founded_early() -> void:
	_new_game(_plain(16, 10))
	_unit("settler", _ai, Vector2i(7, 5))
	_play(3)
	assert_eq(_cities().size(), 1)


func test_a_city_is_founded_on_good_land_nearby() -> void:
	var rows: Array[String] = _plain(16, 10, "D")
	for row: int in [3, 4, 5, 6, 7]:
		rows[row] = "D D D D D D D D G G G G D D D D"
	_new_game(rows)
	_unit("settler", _ai, Vector2i(6, 5))
	_play(6)
	assert_eq(_cities().size(), 1)
	if _cities().is_empty():
		return
	var column: int = Hex.to_offset(_cities()[0].position).x
	assert_between(column, 8, 11, "in the grassland")


func test_settlers_are_built_and_found_more_cities_up_to_the_target() -> void:
	_rules.ai.min_cities = 3
	_rules.ai.max_cities = 3
	_new_game(_plain(24, 16))
	_unit("settler", _ai, Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(6, 5))
	_play(120)
	var cities: Array[City] = _cities()
	assert_eq(cities.size(), 3)
	for i: int in cities.size():
		for j: int in i:
			assert_gte(_state.map.distance(cities[i].position, cities[j].position), 4)
	assert_eq(_units("settler").size(), 0, "no settlers beyond the target")


func test_the_city_target_grows_with_the_map() -> void:
	_new_game(_plain(10, 8))
	assert_eq(AiCities.target(_state, _rules), 2)
	_new_game(_plain(20, 10))
	assert_eq(AiCities.target(_state, _rules), 5)
	_new_game(_plain(40, 30))
	assert_eq(AiCities.target(_state, _rules), 6)


func test_an_undefended_city_builds_a_defender_first() -> void:
	_rules.ai.explorers = 0
	_new_game(_plain(16, 10))
	var city: City = _city(Vector2i(5, 5))
	_play(1)
	assert_eq(city.queue, ["warrior"] as Array[String])


func test_a_defended_city_builds_a_settler_then_buildings_then_spare_units() -> void:
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 2
	_rules.ai.max_cities = 2
	_new_game(_plain(10, 8))
	var city: City = _city(Vector2i(2, 3))
	_unit("warrior", _ai, Vector2i(2, 3))
	_play(1)
	assert_eq(city.queue, ["settler"] as Array[String])

	city.queue.clear()
	var second: City = _city(Vector2i(8, 3))
	second.queue.append("granary")
	_unit("warrior", _ai, Vector2i(8, 3))
	_play(1)
	assert_eq(city.queue, ["monument"] as Array[String])

	city.queue.clear()
	city.buildings.assign(["monument", "granary", "workshop", "market", "walls", "castle"])
	_play(1)
	assert_eq(city.queue, ["warrior"] as Array[String])


func test_an_army_it_cannot_pay_for_is_not_built() -> void:
	_rules.economy.free_military_units = 1
	_rules.economy.military_upkeep = 20
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_new_game(_plain(16, 10))
	_city(Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(80)
	assert_eq(_units("warrior").size(), 1)
	assert_eq(_state.players[_ai].unpaid_turns, 0)


func test_gold_buildings_come_first_while_losing_money() -> void:
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 10
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_new_game(_plain(16, 10))
	var city: City = _city(Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(1)
	assert_eq(city.queue, ["market"] as Array[String])


func test_research_follows_the_order_in_the_data_then_the_cheapest() -> void:
	_add_technology("cheap", 10)
	_add_technology("dear", 40)
	_add_technology("basics", 20)
	_rules.technologies["dear"].requires.assign(["basics"])
	_rules.ai.research_order.assign(["no_such_technology", "dear"])
	_new_game(_plain(16, 10))
	_city(Vector2i(5, 5))
	_play(1)
	assert_eq(_state.players[_ai].research_queue, ["basics", "dear"] as Array[String])

	_state.players[_ai].research_queue.clear()
	_state.players[_ai].researched.assign(["basics", "dear"])
	_play(1)
	assert_eq(_state.players[_ai].research_queue, ["cheap"] as Array[String])


func test_it_explores_until_it_finds_the_other_player() -> void:
	_new_game(_plain(30, 14))
	var city: City = CityRules.found(_state, _rules, _human, Hex.from_offset(Vector2i(26, 10)))
	city.queue.append("warrior")
	_unit("warrior", _ai, Vector2i(3, 3))
	var before: int = _state.explored.get(_ai, {}).size()
	_play(1)
	for i: int in 60:
		if _state.diplomacy.has_met(_ai, _human):
			break
		city.queue.assign(["granary"])
		_play(1)
	assert_gt(_state.explored[_ai].size(), before)
	assert_true(_state.diplomacy.has_met(_ai, _human))


func test_a_unit_not_needed_to_explore_guards_a_city() -> void:
	_rules.ai.explorers = 0
	_new_game(_plain(16, 10))
	var city: City = _city(Vector2i(8, 5))
	var warrior: Unit = _unit("warrior", _ai, Vector2i(5, 5))
	_play(5)
	assert_eq(warrior.position, city.position)
	assert_true(warrior.fortified)


func test_what_it_has_not_seen_makes_no_difference() -> void:
	var near_only: Array = _first_turns(_plain(30, 10))
	var rows: Array[String] = _plain(30, 10)
	for row: int in rows.size():
		rows[row] = rows[row].substr(0, 40) + " M W D M W D M W D M"
	assert_eq(_first_turns(rows), near_only)


func test_every_technology_and_building_the_data_names_exists() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_false(rules.ai.research_order.is_empty())
	for id: String in rules.ai.research_order:
		assert_has(rules.technologies, id)
	for id: String in rules.ai.build_order:
		assert_has(rules.buildings, id)


func test_numbers_that_make_no_sense_are_reported() -> void:
	_rules.ai.hexes_per_city = 0
	_rules.ai.min_cities = 5
	_rules.ai.max_cities = 2
	_rules.ai.explorers = -1
	var problems: String = "\n".join(_rules.check())
	assert_string_contains(problems, "hexes_per_city")
	assert_string_contains(problems, "max_cities")
	assert_string_contains(problems, "explorers")


## What the AI does in its first turns on this map.
func _first_turns(rows: Array[String]) -> Array:
	_new_game(rows)
	_unit("settler", _ai, Vector2i(4, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(3)
	return _simulation.command_log.duplicate(true)


## Ends the human's turn this many times, each followed by the AI's.
func _play(turns: int) -> void:
	for i: int in turns:
		var city: City = Orders.waiting_city(_state, _human)
		assert_null(city, "the human's cities need something queued")
		_session.submit(EndTurnCommand.create(_human))


func _unit(type_id: String, owner: int, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit


func _city(offset: Vector2i) -> City:
	return CityRules.found(_state, _rules, _ai, Hex.from_offset(offset))


func _cities() -> Array[City]:
	return _state.cities().filter(func(city: City) -> bool: return city.owner_id == _ai)


func _units(type_id: String) -> Array:
	return _state.entities.values().filter(
		func(entity: SimEntity) -> bool:
			return entity is Unit and entity.owner_id == _ai and entity.type_id == type_id
	)


func _add_technology(id: String, cost: int) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = cost
	_rules.technologies[id] = technology


func test_it_builds_nothing_it_cannot_use() -> void:
	var caravan: UnitType = _rules.units["warrior"].duplicate(true)
	caravan.id = "caravan"
	caravan.unit_class = UnitType.UnitClass.TRADE
	caravan.cost = 1
	_rules.units["caravan"] = caravan
	_new_game(_plain(16, 10))
	_city(Vector2i(5, 5))
	_play(60)
	assert_eq(_units("caravan").size(), 0)


func test_it_stops_building_once_it_has_what_it_needs() -> void:
	_rules.ai.min_cities = 2
	_rules.ai.max_cities = 2
	_new_game(_plain(16, 10))
	_unit("settler", _ai, Vector2i(4, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(150)
	assert_eq(_cities().size(), 2)
	# A guard each, one explorer and one spare.
	assert_eq(_units("warrior").size(), 4)
	assert_eq(_units("worker").size(), 0)
	for city: City in _cities():
		assert_eq(city.queue, [] as Array[String], city.name)
	assert_eq(_state.turn, 151)
	assert_push_warning_count(0)


func test_an_idle_city_does_not_hold_up_the_others() -> void:
	_rules.ai.explorers = 0
	_rules.ai.spare_military = 0
	_rules.ai.min_cities = 2
	_rules.ai.max_cities = 2
	_new_game(_plain(16, 10))
	var finished: City = _city(Vector2i(3, 5))
	finished.buildings.assign(_rules.buildings.keys())
	var other: City = _city(Vector2i(11, 5))
	_unit("warrior", _ai, Vector2i(3, 5))
	_unit("warrior", _ai, Vector2i(11, 5))
	_play(1)
	assert_eq(finished.queue, [] as Array[String])
	assert_eq(other.queue, ["monument"] as Array[String])


func test_only_an_ai_may_end_a_turn_with_an_idle_city() -> void:
	_new_game(_plain(16, 10))
	CityRules.found(_state, _rules, _human, Hex.from_offset(Vector2i(3, 5)))
	assert_string_contains(
		_simulation.submit(EndTurnCommand.create(_human)).error, "nothing to build"
	)
