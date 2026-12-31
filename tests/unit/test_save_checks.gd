extends GutTest
## Saves too large to load, and files with values the game could not play
## (issue #134).

const DIR: String = "user://test_save_checks"

var _rules: Ruleset
var _state: GameState
var _path: String = SaveGame.path_for(DIR, "one")
var _a: int
var _b: int
var _city: City
var _unit: Unit


func before_each() -> void:
	_rules = TestRules.load()
	var caravan: UnitType = _rules.units["warrior"].duplicate(true)
	caravan.id = "trade_caravan"
	caravan.unit_class = UnitType.UnitClass.TRADE
	_rules.units[caravan.id] = caravan
	_state = _new_state(12, 2)
	_a = 1
	_b = 2
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 3)))
	_unit = _state.add_entity(
		Unit.create(_rules.units["warrior"], _a, Hex.from_offset(Vector2i(6, 6)))
	) as Unit


func after_each() -> void:
	DirAccess.remove_absolute(_path)


func test_the_largest_map_with_eight_players_saves_and_loads() -> void:
	_state = _new_state(GameMap.MAX_SIDE, 8)
	for id: int in _state.players:
		var seen: Dictionary[Vector2i, bool] = {}
		for hex: Vector2i in _state.map.tiles:
			seen[hex] = true
		_state.explored[id] = seen
		_state.memory_of(id).record(_state, seen)
	assert_eq(SaveGame.write(_path, _state), "")
	assert_eq(SaveGame.read(_path, _rules, GameTypes.entities()).error, "")


func test_a_save_too_large_to_load_is_refused_and_the_earlier_one_kept() -> void:
	assert_eq(SaveGame.write(_path, _state), "")
	var before: String = FileAccess.get_file_as_string(_path)
	_state.turn = 9
	assert_string_contains(SaveGame.write(_path, _state, 100), "too large")
	assert_eq(FileAccess.get_file_as_string(_path), before)
	assert_false(FileAccess.file_exists(_path + ".tmp"))


func test_a_full_game_of_references_and_amounts_still_loads() -> void:
	_fill()
	assert_eq(_load(), "")


func test_a_route_must_join_cities_that_exist() -> void:
	for end: String in ["home_id", "target_id"]:
		for wrong: int in [999, _unit.id]:
			before_each()
			_fill()
			_trader().route.set(end, wrong)
			assert_eq(_load(), "The save is damaged", "%s %d" % [end, wrong])


func test_impossible_amounts_are_refused() -> void:
	var breakages: Dictionary[String, Callable] = {
		"population": func() -> void: _city.population = 0,
		"negative population": func() -> void: _city.population = -3,
		"city health": func() -> void: _city.health = 0,
		"food": func() -> void: _city.food_stored = -1,
		"border": func() -> void: _city.border_progress = -1,
		"founder": func() -> void: _city.founder = 9,
		"capital of": func() -> void: _city.capital_of = 9,
		"holding": func() -> void: _city.holding = "lava",
		"unit health": func() -> void: _unit.health = 0,
		"moves": func() -> void: _unit.moves_left = -1,
		"gold": func() -> void: _state.players[_a].gold = -1,
		"trade fraction": func() -> void: _state.players[_a].trade_fraction = -1,
		"unpaid": func() -> void: _state.players[_a].unpaid_turns = -1,
		"culture": func() -> void: _state.players[_a].culture = -1,
		"faith": func() -> void: _state.players[_a].faith = -1,
		"science": func() -> void: _state.players[_a].science_stored = -1,
		"research": func() -> void: _state.players[_a].research_points["sailing"] = -1,
		"turn": func() -> void: _state.turn = 0,
		"route turns": func() -> void: _trader().route.turns_left = 0,
		"route rate": func() -> void: _trader().route.rate = -1,
		"route food": func() -> void: _trader().route.food = -1,
		"agreed resource": func() -> void: _agree(Agreement.RESOURCE_PREFIX + "lava", 1, 5),
		"agreed amount": func() -> void: _agree(Agreement.GOLD_PER_TURN, -1, 5),
		"agreed turns": func() -> void: _agree(Agreement.GOLD_PER_TURN, 1, 0),
		"offered resource": func() -> void: _offer(ResourceItem.new("lava")),
		"offered luxury": func() -> void: _offer(LuxuryItem.new("iron")),
		"offered count": func() -> void: _offer(ResourceItem.new("iron", 0)),
		"offered gold": func() -> void: _offer(GoldItem.new(-5)),
		"offered income": func() -> void: _offer(GoldPerTurnItem.new(0)),
		"offered city": func() -> void: _offer(CityItem.new(999)),
	}
	for broken: String in breakages:
		before_each()
		_fill()
		breakages[broken].call()
		assert_eq(_load(), "The save is damaged", broken)


# Helpers


func _new_state(side: int, players: int) -> GameState:
	var rows: Array[String] = []
	for row: int in side:
		rows.append("G ".repeat(side).strip_edges())
	var state: GameState = GameState.new(1)
	state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	for i: int in players:
		state.add_player("Player %d" % (i + 1))
	return state


## One of each thing that refers to something else.
func _fill() -> void:
	var other: City = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 3)))
	var trader: Unit = _state.add_entity(
		Unit.create(_rules.units["trade_caravan"], _a, _city.position)
	) as Unit
	trader.route = TradeRoute.new()
	trader.route.home_id = _city.id
	trader.route.target_id = other.id
	trader.route.path = [_city.position, other.position]
	trader.route.turns = 10
	trader.route.turns_left = 10
	_state.diplomacy.meet(_a, _b)
	_agree(Agreement.RESOURCE_PREFIX + "iron", 1, 5)
	_offer(CityItem.new(other.id))


func _trader() -> Unit:
	for entity: SimEntity in _state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.route != null:
			return unit
	return null


func _agree(kind: String, amount: int, turns: int) -> void:
	_state.diplomacy.add_agreement(Agreement.new(kind, _a, _b, amount, turns))


func _offer(item: DealItem) -> void:
	var deal: Deal = Deal.new(_a, _b)
	deal.gives = [item]
	_state.diplomacy.set_offer(deal)


func _load() -> String:
	assert_eq(SaveGame.write(_path, _state), "")
	return SaveGame.read(_path, _rules, GameTypes.entities()).error
