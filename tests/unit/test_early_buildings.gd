extends GutTest
## More to build early on, and the Forge (#183).

var _rules: Ruleset
var _state: GameState
var _a: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	_add_unit("swordsman", UnitType.UnitClass.MILITARY, false)
	_add_unit("galley", UnitType.UnitClass.MILITARY, true)
	_add_unit("trade_caravan", UnitType.UnitClass.TRADE, false)
	_add_building("forge", {"production": 1, "military_production_percent": 10})
	_add_building("watchtower", {"city_sight": 1})
	var rows: Array[String] = []
	for row: int in 13:
		rows.append("G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(6, 6)))


func test_the_games_new_buildings() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.problems, [] as Array[String])
	var expected: Dictionary = {
		"well": [20, "", "food", 1],
		"hunting_lodge": [20, "", "production", 1],
		"trading_post": [20, "", "gold", 1],
		"palisade": [20, "", "city_health_percent", 25],
		"watchtower": [20, "", "city_sight", 1],
		"forge": [40, "iron_working", "military_production_percent", 10],
	}
	for id: String in expected:
		assert_has(rules.buildings, id)
		if not rules.buildings.has(id):
			continue
		var building: BuildingType = rules.buildings[id]
		var want: Array = expected[id]
		assert_eq(
			[building.cost, building.requires_technology, building.get(want[2])],
			[want[0], want[1], want[3]], id
		)
	assert_eq(rules.buildings["forge"].production, 1)
	assert_eq(rules.buildings["forge"].requires_resources, {})


func test_every_personality_builds_them() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	for id: String in rules.personalities:
		var order: Array[String] = rules.for_personality(id).ai.build_order
		for building: String in [
			"well", "hunting_lodge", "trading_post", "palisade", "watchtower", "forge",
		]:
			assert_has(order, building, id)


func test_a_watchtower_sees_one_tile_further_around_the_citys_land() -> void:
	var before: int = _furthest_seen()
	_city.buildings.append("watchtower")
	assert_eq(_furthest_seen(), before + 1)


func test_a_forge_speeds_land_military_units_and_keeps_the_fractions() -> void:
	_city.buildings.append("forge")
	var production: int = CityRules.yields(_state, _rules, _city).production
	assert_eq(production, 4)
	_city.queue.assign(["swordsman"])
	for turn: int in 5:
		CityRules.process_turn(_state, _rules, _city)
	# 10% of 4 a turn is 2 more over five turns.
	assert_eq(_city.production_stored, 22)


func test_a_forge_does_not_speed_anything_else() -> void:
	_city.buildings.append("forge")
	for item: String in ["settler", "worker", "galley", "trade_caravan", "monument"]:
		_city.queue.assign([item])
		_city.saved_production.clear()
		_city.production_fraction = 0
		for turn: int in 3:
			CityRules.process_turn(_state, _rules, _city)
		assert_eq(_city.production_stored, 12, item)
		_city.population = 1


func test_the_time_to_finish_counts_the_forge() -> void:
	_city.buildings.append("forge")
	_city.queue.assign(["swordsman"])
	_city.production_stored = _rules.item_cost("swordsman") - 13
	# Three turns of 4.4 make 13, where 4 alone would take a fourth.
	assert_eq(CityRules.turns_to_finish(_state, _rules, _city), 3)


func test_the_fraction_is_saved() -> void:
	_city.production_fraction = 40
	var data: Dictionary = {}
	_city.write_data(data)
	var loaded: City = City.new()
	assert_true(loaded.read_data(data))
	assert_eq(loaded.production_fraction, 40)
	data.erase("production_fraction")
	var old: City = City.new()
	assert_true(old.read_data(data))
	assert_eq(old.production_fraction, 0)


func test_the_new_effects_are_described() -> void:
	assert_eq(
		CityScreen.describe_effects(_rules.buildings["forge"]),
		"+1 production, +10% land military production"
	)
	assert_eq(CityScreen.describe_effects(_rules.buildings["watchtower"]), "+1 sight around the city")


func _add_unit(id: String, unit_class: UnitType.UnitClass, naval: bool) -> void:
	var unit: UnitType = UnitType.new()
	unit.id = id
	unit.name = id.capitalize()
	unit.cost = 30
	unit.unit_class = unit_class
	unit.naval = naval
	_rules.units[id] = unit


func _add_building(id: String, effects: Dictionary) -> void:
	var building: BuildingType = BuildingType.new()
	building.id = id
	building.name = id.capitalize()
	building.cost = 40
	for field: String in effects:
		building.set(field, effects[field])
	_rules.buildings[id] = building


func _furthest_seen() -> int:
	var furthest: int = 0
	for hex: Vector2i in Visibility.visible_hexes(_state, _rules, _a):
		furthest = maxi(furthest, _state.map.distance(_city.position, hex))
	return furthest
