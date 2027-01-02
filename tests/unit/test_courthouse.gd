extends GutTest
## The Courthouse is for captured cities, and needs Code of Laws (issue #251).

var _rules: Ruleset
var _state: GameState
var _own: City
var _taken: City


func before_each() -> void:
	_rules = Ruleset.load_from("res://data/")
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(20).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Ada")
	_own = CityRules.found(_state, _rules, 1, Hex.from_offset(Vector2i(3, 4)))
	_taken = CityRules.found(_state, _rules, 1, Hex.from_offset(Vector2i(12, 4)))
	_taken.founder = 2
	_taken.occupied = true
	_state.players[1].gold = 10000


func test_the_games_data() -> void:
	var courthouse: BuildingType = _rules.buildings["courthouse"]
	assert_eq(courthouse.get("only_captured"), true)
	assert_eq(courthouse.requires_technology, "code_of_laws")
	assert_has(_rules.technologies, "code_of_laws")
	if _rules.technologies.has("code_of_laws"):
		assert_eq(_rules.technologies["code_of_laws"].requires, ["writing"] as Array[String])
	assert_eq(_rules.problems, [] as Array[String])


func test_it_needs_code_of_laws() -> void:
	assert_ne(_queue_problem(_taken), "")
	_state.players[1].researched.assign(["writing", "code_of_laws"])
	assert_eq(_queue_problem(_taken), "")


func test_it_is_only_for_a_city_you_captured() -> void:
	_state.players[1].researched.assign(["writing", "code_of_laws"])
	assert_ne(_queue_problem(_own), "")
	assert_ne(BuyBuildingCommand.create(1, _own.id, "courthouse").validate(_state, _rules), "")
	assert_eq(BuyBuildingCommand.create(1, _taken.id, "courthouse").validate(_state, _rules), "")


func test_a_city_received_in_a_deal_is_not_captured() -> void:
	_state.players[1].researched.assign(["writing", "code_of_laws"])
	_taken.occupied = false
	assert_ne(_queue_problem(_taken), "")


func test_the_ai_researches_it_under_every_personality() -> void:
	for id: String in ["", "aggressive", "defensive", "neutral", "wary"]:
		var order: Array[String] = _rules.for_personality(id).ai.research_order
		assert_has(order, "code_of_laws", id)
		assert_true(order.find("code_of_laws") > order.find("writing"), id)


func _queue_problem(city: City) -> String:
	return SetProductionCommand.create(1, city.id, ["courthouse"] as Array[String]).validate(
		_state, _rules
	)
