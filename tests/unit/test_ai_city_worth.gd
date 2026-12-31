extends GutTest
## Peace and deals are priced by what cities are worth (issue #157).

var _rules: Ruleset
var _state: GameState


func before_each() -> void:
	_rules = TestRules.load()
	_rules.units["settler"].cost = 30
	_rules.economy.building_price_multiple = 4
	_rules.ai.set("city_value_per_citizen", 30)
	_rules.ai.set("city_value_strategic", 30)
	_rules.ai.set("city_value_luxury", 20)
	_rules.ai.set("city_value_building_percent", 25)
	_rules.ai.set("peace_price_percent", 25)
	_rules.ai.war_strength_percent = 150
	_rules.buildings["walls"].cost = 40
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(24).strip_edges())
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_state.players[2].gold = 10000


func test_the_games_numbers() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.problems, [] as Array[String])
	var ai: AiSettings = rules.ai
	assert_eq(
		[ai.get("city_value_per_citizen"), ai.get("city_value_strategic"),
			ai.get("city_value_luxury"), ai.get("city_value_building_percent")],
		[30, 30, 20, 25]
	)
	var percents: Array = ["neutral", "aggressive", "defensive", "wary"].map(
		func(id: String) -> int: return rules.for_personality(id).ai.get("peace_price_percent")
	)
	assert_eq(percents, [25, 40, 50, 20])


func test_a_city_is_worth_a_settler_and_so_much_a_citizen() -> void:
	var city: City = _city(1, 12, 4)
	assert_eq(_value(city), 150)
	city.population = 3
	_look(city)
	assert_eq(_value(city), 210)


func test_resources_seen_in_its_land_add_to_it() -> void:
	var city: City = _city(1, 12, 4)
	_resource(city, 13, 4, "iron")
	_resource(city, 11, 4, "wine")
	_look_at_resources()
	assert_eq(_value(city), 150 + 30 + 20)


func test_resources_it_has_not_seen_add_nothing() -> void:
	var city: City = _city(1, 12, 4)
	_resource(city, 13, 4, "wine")
	assert_eq(_value(city), 150, "only the city's own tile has been seen")


func test_buildings_add_a_quarter_of_their_price() -> void:
	var city: City = _city(1, 12, 4)
	city.buildings.append("walls")
	_look(city)
	assert_eq(_value(city), 150 + 40)


func test_its_own_cities_are_valued_the_same_way() -> void:
	var city: City = _city(2, 3, 4)
	city.buildings.append("walls")
	_resource(city, 4, 4, "wine")
	_look_at_resources()
	assert_eq(_value(city), 150 + 40 + 20)


func test_a_city_it_has_never_seen_counts_as_the_smallest() -> void:
	assert_eq(AiPeace.value(_view(), _rules, 2, CityItem.new(999)), 150)


func test_seen_buildings_are_kept_apart_and_saved() -> void:
	var city: City = _city(1, 12, 4)
	city.buildings.append("walls")
	_look(city)
	var seen: City = _view().get_entity(city.id) as City
	assert_eq(seen.buildings, [] as Array[String], "attacks are judged as before")
	assert_eq(seen.get("seen_buildings"), ["walls"] as Array[String])
	var loaded: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_eq(
		(loaded.memory[2] as PlayerMemory).cities[city.id].get("seen_buildings"),
		["walls"] as Array[String]
	)


func test_the_price_of_peace_follows_the_payers_cities() -> void:
	_army()
	var city: City = _city(1, 12, 4)
	assert_eq(_price(), _expected(150))
	city.population = 8
	_look(city)
	assert_eq(_price(), _expected(360))
	_city(1, 20, 4)
	assert_eq(_price(), _expected(360 + 150))


func test_peace_is_not_free_with_no_city_known() -> void:
	_army()
	assert_eq(_price(), _expected(150))


func test_each_personality_asks_its_percent() -> void:
	_army()
	_city(1, 12, 4).population = 8
	_look(_state.cities()[-1])
	var plain: int = _price()
	_rules.ai.set("peace_price_percent", 50)
	assert_almost_eq(_price(), plain * 2, 1)


func test_the_same_answer_after_saving_and_loading() -> void:
	_army()
	var city: City = _city(1, 12, 4)
	city.buildings.append("walls")
	_resource(city, 13, 4, "iron")
	_look(city)
	_look_at_resources()
	var before: int = _price()
	_state = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_eq(_price(), before)


func test_at_peace_it_pays_up_to_what_a_city_is_worth() -> void:
	var city: City = _city(1, 12, 4)
	city.population = 3
	_look(city)
	var view: GameState = _view()
	var item: Array[DealItem] = [CityItem.new(city.id)]
	for case: Array in [[210, true], [211, false]]:
		var paid: Array[DealItem] = [GoldItem.new(case[0])]
		assert_eq(AiDeals.agrees(view, _rules, 2, 1, item, paid), case[1], "%d gold" % case[0])


func test_the_games_turns_of_distance_upkeep() -> void:
	assert_eq(Ruleset.load_from("res://data/").ai.get("city_value_upkeep_turns"), 15)


func test_what_its_distance_would_cost_is_taken_off() -> void:
	_distance_costs(15)
	# 11 tiles from the AI's capital, so 2 gold a turn.
	assert_eq(_value(_city(1, 13, 4)), 150 - 2 * 15)
	assert_eq(_value(_city(1, 8, 4)), 150, "6 tiles off costs nothing")


func test_its_own_far_city_is_worth_less_to_it_too() -> void:
	_distance_costs(15)
	assert_eq(_value(_city(2, 13, 4)), 150 - 2 * 15)


func test_no_city_is_worth_less_than_nothing() -> void:
	_distance_costs(1000)
	assert_eq(_value(_city(1, 13, 4)), 0)


func test_at_peace_it_pays_less_for_a_far_city() -> void:
	_distance_costs(15)
	var city: City = _city(1, 13, 4)
	var item: Array[DealItem] = [CityItem.new(city.id)]
	for case: Array in [[120, true], [121, false]]:
		var paid: Array[DealItem] = [GoldItem.new(case[0])]
		assert_eq(AiDeals.agrees(_view(), _rules, 2, 1, item, paid), case[1], "%d gold" % case[0])


## The price of peace goes by what the cities are worth to whoever pays.
func test_distance_from_its_capital_does_not_change_the_price_of_peace() -> void:
	_army()
	_city(1, 13, 4)
	var before: int = _price()
	_distance_costs(15)
	assert_eq(_price(), before)


## Gives the AI a capital, and distance a price counted for so many turns.
func _distance_costs(turns: int) -> void:
	_rules.economy.capital_free_distance = 6
	_rules.economy.distance_per_gold = 4
	_rules.ai.set("city_value_upkeep_turns", turns)
	if Capitals.of(_state, 2) == null:
		_city(2, 2, 4)


# Helpers


func _city(owner: int, column: int, row: int) -> City:
	var city: City = CityRules.found(_state, _rules, owner, _at(column, row))
	_look(city)
	return city


## The AI sees the city's own tile.
func _look(city: City) -> void:
	var seen: Dictionary[Vector2i, bool] = {city.position: true}
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {})[city.position] = true


func _resource(city: City, column: int, row: int, id: String) -> void:
	var hex: Vector2i = _at(column, row)
	_state.claim(hex, city.owner_id, city.id)
	_state.map.get_tile(hex).resource_id = id
	_state.map.get_tile(hex).amount = 2


## The AI sees every tile with a resource.
func _look_at_resources() -> void:
	for hex: Vector2i in _state.map.tiles:
		if not _state.map.get_tile(hex).resource_id.is_empty():
			var seen: Dictionary[Vector2i, bool] = {hex: true}
			_state.memory_of(2).record(_state, seen)
			_state.explored.get_or_add(2, {})[hex] = true


func _view() -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


func _value(city: City) -> int:
	return AiPeace.value(_view(), _rules, 2, CityItem.new(city.id))


## Gives the AI an army far stronger than it reckons the human's, so that it is
## never outmatched.
func _army() -> void:
	_state.diplomacy.declare_war(1, 2)
	_city(2, 2, 4)
	for i: int in 8:
		_state.add_entity(Unit.create(_rules.units["warrior"], 2, _at(1, i)))


## The least gold the AI takes for peace.
func _price() -> int:
	var view: GameState = _view()
	for gold: int in 5000:
		var deal: Deal = Deal.new(1, 2)
		deal.gives = [PeaceItem.new(), GoldItem.new(gold)] as Array[DealItem]
		deal.asks = [PeaceItem.new()] as Array[DealItem]
		if AiPeace.accepts(view, _rules, 2, deal):
			return gold
	return -1


## What it should ask of a payer whose cities are worth this much.
func _expected(worth: int) -> int:
	var view: GameState = _view()
	var percent: float = AiWar.strength(view, _rules, 2) * 100.0 \
			/ AiWar.reckoned(view, _rules, 2, 1)
	return ceili(worth * _rules.ai.get("peace_price_percent") * percent / (100.0 * 150))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
