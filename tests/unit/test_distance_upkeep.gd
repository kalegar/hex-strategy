extends GutTest
## Cities cost gold by their distance from the capital (issue #241).

var _rules: Ruleset
var _state: GameState
var _a: int
var _capital: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.economy.set("capital_free_distance", 6)
	_rules.economy.set("distance_per_gold", 4)
	_new_map()
	_capital = _found(2, 4)


func test_the_games_numbers() -> void:
	var economy: EconomySettings = Ruleset.load_from("res://data/").economy
	assert_eq([economy.get("capital_free_distance"), economy.get("distance_per_gold")], [6, 4])


func test_the_capital_and_cities_near_it_cost_nothing() -> void:
	assert_eq(_upkeep(), 0)
	var near: City = _found(8, 4)
	assert_eq(_state.map.distance(_capital.position, near.position), 6)
	assert_eq(_upkeep(), 0)


func test_a_city_further_off_costs_a_gold_for_each_step_of_distance() -> void:
	var city: City = _found(9, 4)
	for case: Array in [[9, 1], [12, 1], [13, 2], [16, 2], [17, 3]]:
		city.position = _at(case[0], 4)
		assert_eq(_upkeep(), case[1], "%d tiles off" % (case[0] - 2))


func test_each_city_adds_its_own() -> void:
	_found(9, 4)
	_found(13, 4)
	assert_eq(_upkeep(), 3)


func test_the_numbers_are_data() -> void:
	_found(13, 4)
	_rules.economy.set("capital_free_distance", 1)
	_rules.economy.set("distance_per_gold", 2)
	assert_eq(_upkeep(), 5)
	_rules.economy.set("distance_per_gold", 0)
	assert_eq(_upkeep(), 0, "no rate, no cost")


func test_it_goes_the_shorter_way_round_a_wrapping_map() -> void:
	var city: City = _found(28, 4)
	assert_eq(_upkeep(), 5)
	_state.map.wraps = true
	assert_eq(_state.map.distance(_capital.position, city.position), 6)
	assert_eq(_upkeep(), 0)


func test_it_is_paid_with_the_rest_and_counts_when_it_cannot_be() -> void:
	_found(13, 4)
	_state.players[_a].gold = 5
	Economy.pay_upkeep(_state, _rules, _a)
	assert_eq(_state.players[_a].gold, 3)
	_state.players[_a].gold = 1
	Economy.pay_upkeep(_state, _rules, _a)
	assert_eq([_state.players[_a].gold, _state.players[_a].unpaid_turns], [0, 1])


func test_moving_the_capital_changes_what_each_city_costs() -> void:
	var far: City = _found(13, 4)
	_found(17, 4)
	assert_eq(_upkeep(), 5)
	Capitals.move_to(_state, _rules, far)
	assert_eq(_upkeep(), 2, "only the old capital is beyond the free distance now")


func test_the_turn_bar_counts_it_in_the_upkeep() -> void:
	_state.players[_a].gold = 5
	assert_does_not_have_text(TurnBar.describe_gold(_state, _rules, _a), "distance")
	_found(13, 4)
	var text: String = TurnBar.describe_gold(_state, _rules, _a)
	assert_string_contains(text, "upkeep 2 (2 for distance from the capital)")


func test_the_city_screen_shows_each_citys_share() -> void:
	var near: City = _found(6, 4)
	var far: City = _found(13, 4)
	assert_string_contains(
		CityScreen.describe_stats(_state, far, _rules), "Distance from the capital: -2 gold"
	)
	for city: City in [_capital, near]:
		assert_does_not_have_text(CityScreen.describe_stats(_state, city, _rules), "Distance from")


func test_an_ai_counts_it_before_paying_for_another_soldier() -> void:
	_rules.economy.free_military_units = 0
	_found(13, 4)
	_rules.economy.set("distance_per_gold", 0)
	_rules.city.center_gold = 1
	assert_true(AiCities._can_pay_another(_state, _rules, _a, 0))
	_rules.economy.set("distance_per_gold", 1)
	assert_false(AiCities._can_pay_another(_state, _rules, _a, 0))


func test_an_ai_founds_no_city_it_cannot_pay_for() -> void:
	_rules.city.center_gold = 0
	var settler: Unit = _settler(14, 4)
	_see_all()
	for command: Command in AiUnits.commands(_state, _rules, _a, settler):
		assert_false(command is FoundCityCommand, "12 tiles off, with nothing to pay with")
	_rules.city.center_gold = 10
	assert_true(AiUnits.commands(_state, _rules, _a, settler)[0] is FoundCityCommand)


func test_an_ai_pays_nothing_to_found_near_its_capital() -> void:
	_rules.city.center_gold = 0
	_rules.economy.free_military_units = 0
	_add("warrior", 3, 4)
	var settler: Unit = _settler(7, 4)
	_see_all()
	# Losing gold already, but a city this near adds nothing to that.
	assert_true(AiUnits.commands(_state, _rules, _a, settler)[0] is FoundCityCommand)


func test_an_ai_has_no_room_for_a_settler_where_it_cannot_pay() -> void:
	# Nothing is both far enough from the capital to settle and free.
	_rules.economy.set("capital_free_distance", 3)
	_rules.city.center_gold = 0
	var near: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		if _state.map.distance(_capital.position, hex) <= 8:
			near[hex] = true
	_state.explored[_a] = near
	assert_false(AiUnits.has_room(_state, _rules, _a, "settler", _capital))
	_rules.city.center_gold = 10
	assert_true(AiUnits.has_room(_state, _rules, _a, "settler", _capital))


## Money is no reason to research a way over water.
func test_an_ai_short_of_gold_does_not_think_itself_boxed_in() -> void:
	_rules.economy.set("capital_free_distance", 3)
	_rules.city.center_gold = 0
	_see_all()
	assert_false(AiCities._is_boxed_in(_state, _rules, _a))


# Helpers


func assert_does_not_have_text(text: String, part: String) -> void:
	assert_false(text.contains(part), "'%s' in '%s'" % [part, text])


func _new_map() -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(32).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id


func _upkeep() -> int:
	return Economy.upkeep(_state, _rules, _a)


func _found(column: int, row: int) -> City:
	return CityRules.found(_state, _rules, _a, _at(column, row))


func _settler(column: int, row: int) -> Unit:
	return _add("settler", column, row)


func _add(type_id: String, column: int, row: int) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], _a, _at(column, row))) as Unit


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored[_a] = all
	_state.memory_of(_a).record(_state, all)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
