extends GutTest
## When an AI buys a building with its gold (#118).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.combat.city_range = 0
	# Desert, so that a city makes little and buys nothing with what it just earned.
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("D D D D D D D D D D D D D D D D D D D D")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"D": "desert"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_unit(1, "settler", Vector2i(19, 8))
	_city = _found(Vector2i(4, 4))


func test_the_games_data_steers_buying() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq([ai.buy_gold_reserve, ai.buy_reserve_turns, ai.buy_skip_turns], [50, 10, 3])


func test_it_buys_the_first_building_of_its_order_and_keeps_a_reserve() -> void:
	_gold(_price("monument") + 50)
	_play()
	assert_eq(_city.buildings, ["monument"] as Array[String])


func test_it_does_not_dip_into_the_reserve() -> void:
	_gold(_price("monument") + 49)
	_play()
	assert_eq(_city.buildings, [] as Array[String])


func test_it_saves_for_what_comes_first_rather_than_buy_something_else() -> void:
	_rules.ai.build_order.assign(["walls", "monument"])
	_gold(_price("walls") + 49)
	_play()
	assert_eq(_city.buildings, [] as Array[String])


func test_a_threatened_city_buys_its_defences_first() -> void:
	_state.diplomacy.declare_war(1, 2)
	_unit(1, "warrior", Vector2i(6, 4))
	_gold(_price("walls") + 50)
	_play()
	assert_eq(_city.buildings, ["walls"] as Array[String])


func test_losing_gold_it_buys_what_earns_it_and_holds_more_back() -> void:
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 10
	_unit(2, "warrior", Vector2i(4, 4))
	# 9 a turn short, for ten turns, on top of the reserve.
	_gold(_price("market") + 140)
	_play()
	assert_eq(_city.buildings, ["market"] as Array[String])


func test_losing_gold_it_does_not_buy_without_the_larger_reserve() -> void:
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 10
	_unit(2, "warrior", Vector2i(4, 4))
	_gold(_price("market") + 139)
	_play()
	assert_eq(_city.buildings, [] as Array[String])


func test_it_does_not_buy_what_it_will_soon_have_built() -> void:
	_city.queue.assign(["monument"])
	_city.production_stored = _rules.item_cost("monument") - 1
	_gold(_price("granary") + 50)
	_play()
	assert_has(_city.buildings, "granary")


func test_the_larger_city_buys_first() -> void:
	var larger: City = _found(Vector2i(12, 4))
	larger.population = 3
	_gold(_price("monument") + 50)
	_play()
	assert_eq([_city.buildings, larger.buildings], [[], ["monument"]])


func test_a_personality_changes_what_it_holds_back() -> void:
	var thrifty: PersonalityType = PersonalityType.new()
	thrifty.id = "thrifty"
	thrifty.name = "Thrifty"
	thrifty.overrides = {"buy_gold_reserve": 150}
	_rules.personalities["thrifty"] = thrifty
	_state.players[2].personality = "thrifty"
	_gold(_price("monument") + 149)
	_play()
	assert_eq(_city.buildings, [] as Array[String])


func test_buying_numbers_that_make_no_sense_are_reported() -> void:
	_rules.ai.buy_gold_reserve = -1
	_rules.ai.buy_reserve_turns = -1
	_rules.ai.buy_skip_turns = -1
	var problems: String = "\n".join(_rules.check())
	assert_string_contains(problems, "buy_gold_reserve")
	assert_string_contains(problems, "buy_reserve_turns")
	assert_string_contains(problems, "buy_skip_turns")


func _price(building: String) -> int:
	return Economy.price(_rules, building)


func _gold(amount: int) -> void:
	_state.players[2].gold = amount


## A city busy with something that takes a while.
func _found(offset: Vector2i) -> City:
	var city: City = CityRules.found(_state, _rules, 2, Hex.from_offset(offset))
	city.queue.assign(["settler"])
	return city


func _play() -> void:
	Visibility.reveal(_state, _rules, 2)
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _unit(owner: int, type_id: String, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit
