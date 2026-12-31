extends GutTest
## The AI moves its capital with a Palace to save on distance (issue #214).

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
## The capital, then cities 11 and 15 tiles from it. A Palace in the middle one
## saves 3 gold a turn, and one in the far one saves 2.
var _capital: City
var _middle: City
var _far: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.economy.capital_free_distance = 6
	_rules.economy.distance_per_gold = 4
	_rules.ai.set("palace_min_gain", 2)
	_rules.ai.explorers = 0
	_rules.ai.defenders_per_city = 0
	_rules.ai.min_cities = 1
	_rules.ai.workers_per_city = 0
	_rules.ai.spare_military = 0
	_rules.city.connection_gold_per_citizen = 1.1
	_rules.city.connection_gold_per_capital_citizen = 0.15
	_rules.city.connection_gold_base = -1.0
	var palace: BuildingType = BuildingType.new()
	palace.id = "palace"
	palace.name = "Palace"
	palace.cost = 80
	palace.moves_capital = true
	palace.cannot_be_bought = true
	_rules.buildings["palace"] = palace
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(32).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_capital = _found(_a, 2)
	_middle = _found(_a, 13)
	_far = _found(_a, 17)
	_see_all()


func test_the_games_number() -> void:
	assert_eq(Ruleset.load_from("res://data/").ai.get("palace_min_gain"), 2)


func test_it_is_queued_where_it_saves_most() -> void:
	assert_eq(_first_choice(_middle), "palace")
	for city: City in [_capital, _far]:
		assert_does_not_have(_offered(city), "palace", city.name)


func test_it_takes_a_gain_of_at_least_the_number_in_the_data() -> void:
	_rules.ai.set("palace_min_gain", 3)
	assert_has(_offered(_middle), "palace")
	_rules.ai.set("palace_min_gain", 4)
	assert_does_not_have(_offered(_middle), "palace")


func test_it_waits_for_the_technology() -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = "masonry"
	technology.name = "Masonry"
	_rules.technologies[technology.id] = technology
	_rules.buildings["palace"].requires_technology = technology.id
	assert_does_not_have(_offered(_middle), "palace")
	_state.players[_a].researched.append(technology.id)
	assert_has(_offered(_middle), "palace")


func test_there_are_never_two_on_the_way() -> void:
	for city: City in [_capital, _far]:
		city.queue.assign(["monument", "palace"])
		assert_does_not_have(_offered(_middle), "palace", "queued in " + city.name)
		city.queue.clear()


func test_none_is_started_in_a_threatened_city() -> void:
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.declare_war(_a, _b)
	var hex: Vector2i = Hex.from_offset(Vector2i(13, 6))
	_state.add_entity(Unit.create(_rules.units["warrior"], _b, hex))
	for city: City in [_capital, _middle, _far]:
		assert_does_not_have(_offered(city), "palace", city.name)


func test_connection_gold_it_would_lose_counts_against_it() -> void:
	var near: City = _found(_a, 6)
	near.population = 4
	_see_all()
	assert_has(_offered(_middle), "palace", "no road, so nothing to lose")
	_road(3, 5)
	assert_true(Connections.gold(_state, _rules, near) > 300, "worth more than the saving")
	assert_does_not_have(_offered(_middle), "palace")


func test_connection_gold_it_would_bring_counts_for_it() -> void:
	_rules.ai.set("palace_min_gain", 4)
	_far.population = 4
	_road(14, 16)
	assert_has(_offered(_middle), "palace")


func test_a_coastal_capital_is_a_port_wherever_it_is() -> void:
	# A lake touching the middle city and a fourth one with a Lighthouse, which
	# only a capital or another port can be joined to.
	var port: City = _found(_a, 19)
	port.population = 4
	port.position = Hex.from_offset(Vector2i(15, 1))
	_middle.position = Hex.from_offset(Vector2i(13, 1))
	_state.map.get_tile(Hex.from_offset(Vector2i(14, 1))).terrain_id = "water"
	var lighthouse: BuildingType = BuildingType.new()
	lighthouse.id = "lighthouse"
	lighthouse.sea_link = true
	_rules.buildings["lighthouse"] = lighthouse
	_see_all()
	# More than distance alone saves, by less than the port would earn.
	var before: int = Economy.distance_upkeep(_state, _rules, _a)
	Capitals.move_to(_state, _rules, _middle)
	var saving: int = before - Economy.distance_upkeep(_state, _rules, _a)
	Capitals.move_to(_state, _rules, _capital)
	_rules.ai.set("palace_min_gain", saving + 2)
	assert_does_not_have(_offered(_middle), "palace", "no port to join yet")
	port.buildings.append("lighthouse")
	assert_has(_offered(_middle), "palace")


func _found(owner: int, column: int) -> City:
	return CityRules.found(_state, _rules, owner, Hex.from_offset(Vector2i(column, 4)))


func _road(from: int, to: int) -> void:
	for column: int in range(from, to + 1):
		_state.map.get_tile(Hex.from_offset(Vector2i(column, 4))).road_id = "road"


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored[_a] = all
	_state.memory_of(_a).record(_state, all)


## What the AI would queue in the city, best first.
func _offered(city: City) -> Array:
	return AiCities.production(_state, _rules, _a, city).map(
		func(command: SetProductionCommand) -> String: return command.queue[0]
	)


func _first_choice(city: City) -> String:
	var offered: Array = _offered(city)
	return offered[0] if not offered.is_empty() else ""
