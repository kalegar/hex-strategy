extends GutTest
## A Palace moves its owner's capital (#183).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
## A's original capital, and a second and third city.
var _first: City
var _second: City
var _third: City


func before_each() -> void:
	_rules = TestRules.load()
	var palace: BuildingType = BuildingType.new()
	palace.id = "palace"
	palace.name = "Palace"
	palace.cost = 80
	palace.set("moves_capital", true)
	palace.set("cannot_be_bought", true)
	_rules.buildings["palace"] = palace
	var rows: Array[String] = []
	for row: int in 13:
		rows.append("G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_first = _found(_a, 2, 2)
	_second = _found(_a, 8, 2)
	_third = _found(_a, 13, 2)
	_found(_b, 8, 10)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_the_games_palace() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_has(rules.buildings, "palace")
	if not rules.buildings.has("palace"):
		return
	var palace: BuildingType = rules.buildings["palace"]
	assert_eq(
		[palace.cost, palace.requires_technology, palace.moves_capital, palace.cannot_be_bought],
		[80, "masonry", true, true]
	)


func test_the_first_city_is_the_capital() -> void:
	assert_eq(_capitals(_a), [_first])
	assert_eq(_capitals(_b).size(), 1)


func test_it_cannot_be_built_in_the_capital() -> void:
	assert_eq(_queue_error(_first), "%s is the capital already" % _first.name)
	assert_eq(_queue_error(_second), "")


func test_it_cannot_be_bought() -> void:
	_state.players[_a].gold = 10000
	assert_eq(
		BuyBuildingCommand.create(_a, _second.id, "palace").validate(_state, _rules),
		"A Palace cannot be bought"
	)


func test_finishing_it_moves_the_capital() -> void:
	_build_palace(_second)
	assert_eq(_capitals(_a), [_second])
	assert_eq(_first.capital_of, _a, "still the original one")


func test_what_is_queued_behind_it_stays_and_the_excess_carries_over() -> void:
	_second.queue.assign(["palace", "monument"])
	_second.production_stored = _rules.item_cost("palace")
	CityRules.process_turn(_state, _rules, _second)
	assert_eq(_second.queue, ["monument"] as Array[String])
	assert_eq(_second.production_stored, 3)
	assert_eq(_second.overflow, 0)


func test_the_old_palace_goes_when_the_capital_moves_on() -> void:
	_build_palace(_second)
	_build_palace(_third)
	assert_eq(_capitals(_a), [_third])
	assert_does_not_have(_second.buildings, "palace")


func test_losing_it_returns_the_capital_to_the_original() -> void:
	_third.population = 9
	_build_palace(_second)
	_capture(_second, _b)
	assert_eq(_capitals(_a), [_first])
	assert_does_not_have(_second.buildings, "palace")
	assert_false(_second.capital)
	assert_eq(_capitals(_b).size(), 1, "the captor keeps its own")


func test_without_the_original_it_goes_to_the_largest_city() -> void:
	_third.population = 4
	_second.queue.assign(["palace"])
	_third.queue.assign(["palace", "monument"])
	_capture(_first, _b)
	assert_eq(_capitals(_a), [_third])
	assert_eq(_third.queue, ["monument"] as Array[String], "it needs no Palace now")
	assert_eq(_second.queue, ["palace"] as Array[String])


func test_trading_it_away_moves_it_and_loses_the_palace() -> void:
	_build_palace(_second)
	var item: CityItem = CityItem.new()
	item.city_id = _second.id
	item.apply(_state, _rules, _a, _b)
	assert_eq(_capitals(_a), [_first])
	assert_eq(_capitals(_b).size(), 1)
	assert_does_not_have(_second.buildings, "palace")


func test_domination_still_counts_the_original_capitals() -> void:
	_build_palace(_second)
	assert_eq(_second.capital_of, 0)
	assert_eq(_first.capital_of, _a)


func test_others_see_which_city_is_a_capital() -> void:
	assert_true(_first.public_copy().capital)
	assert_false(_second.public_copy().capital)


func test_it_is_saved() -> void:
	_build_palace(_second)
	var loaded: GameState = _save_and_load()
	assert_true((loaded.get_entity(_second.id) as City).capital)
	assert_false((loaded.get_entity(_first.id) as City).capital)


func test_a_save_from_before_gets_its_capitals() -> void:
	var data: Dictionary = {}
	_first.write_data(data)
	data.erase("capital")
	var old: City = City.new()
	old.owner_id = _a
	assert_true(old.read_data(data))
	assert_true(old.capital, "an original capital its founder holds")
	# A player who had lost theirs still gets one.
	_third.population = 5
	for city: City in [_first, _second, _third]:
		city.capital = false
	_first.capital_of = _b
	assert_true((_save_and_load().get_entity(_third.id) as City).capital)


func test_it_is_marked_on_the_city_screen_and_the_map() -> void:
	_build_palace(_second)
	assert_eq(CityLayer.marks(_first), ["original"] as Array[String])
	assert_eq(CityLayer.marks(_second), ["capital"] as Array[String])
	assert_eq(CityLayer.marks(_third), [] as Array[String])
	var screen: CityScreen = CityScreen.new()
	add_child_autofree(screen)
	screen.show_city(_state, _second, _rules)
	var texts: Array = screen.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)
	assert_has(texts, "Capital")


func test_the_city_screen_offers_no_buying_of_it() -> void:
	var screen: CityScreen = CityScreen.new()
	add_child_autofree(screen)
	screen.show_city(_state, _second, _rules)
	for row: Node in screen.find_children("*", "HBoxContainer", true, false):
		var texts: Array = row.find_children("*", "Button", true, false).map(
			func(button: Button) -> String: return button.text
		)
		if texts.any(func(text: String) -> bool: return text.begins_with("Palace")):
			assert_eq(texts.size(), 1, str(texts))


func test_an_ai_builds_no_palace() -> void:
	_rules.ai.explorers = 0
	_rules.ai.defenders_per_city = 0
	_rules.ai.min_cities = 1
	_rules.ai.workers_per_city = 0
	_rules.ai.spare_military = 0
	var offered: Array = AiCities.production(_state, _rules, _a, _second).map(
		func(command: SetProductionCommand) -> String: return command.queue[0]
	)
	assert_has(offered, "monument")
	assert_does_not_have(offered, "palace")


func _found(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, Hex.from_offset(Vector2i(column, row)))


func _capitals(owner: int) -> Array:
	return _state.cities().filter(
		func(city: City) -> bool: return city.owner_id == owner and city.capital
	)


func _queue_error(city: City) -> String:
	return SetProductionCommand.create(_a, city.id, ["palace"] as Array[String]).validate(
		_state, _rules
	)


func _build_palace(city: City) -> void:
	city.queue.assign(["palace"])
	city.production_stored = _rules.item_cost("palace")
	CityRules.process_turn(_state, _rules, city)
	assert_has(city.buildings, "palace")


func _capture(city: City, captor: int) -> void:
	city.health = 1
	_state.diplomacy.meet(city.owner_id, captor)
	_state.diplomacy.declare_war(city.owner_id, captor)
	var hex: Vector2i = _state.map.neighbors(city.position)[0]
	var warrior: Unit = Unit.create(_rules.units["warrior"], captor, hex)
	_state.add_entity(warrior)
	Visibility.reveal(_state, _rules, captor)
	while not _state.turns.can_act(captor):
		assert_eq(TestTurns.end(_simulation, city.owner_id).error, "")
	assert_eq(_simulation.submit(AttackCommand.create(captor, warrior.id, city.position)).error, "")
	assert_eq(city.owner_id, captor)


func _save_and_load() -> GameState:
	var path: String = SaveGame.path_for("user://test_palace_saves/", "one")
	assert_eq(SaveGame.write(path, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())
	DirAccess.remove_absolute(path)
	assert_not_null(loaded.state, loaded.error)
	return loaded.state
