extends GutTest
## Which tiles an AI's citizens work, going by what the city needs (#118).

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
	_add_terrain("farmland", 3, 0, 0)
	_add_terrain("quarry", 0, 4, 0)
	_add_terrain("goldfield", 0, 0, 4)
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("D D D D D D D D D D D D D D")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"D": "desert"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_unit(1, "settler", Vector2i(13, 8))
	_city = CityRules.found(_state, _rules, 2, Hex.from_offset(Vector2i(4, 4)))


func test_the_games_data_steers_work() -> void:
	assert_eq(Ruleset.load_from("res://data/").ai.work_need_percent, 300)


func test_with_nothing_wanting_it_works_as_usual() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "quarry", "goldfield"])
	_city.queue.assign(["monument"])
	_play()
	assert_eq(_city.worked, [tiles[0]] as Array[Vector2i])
	assert_eq(_city.locked, [] as Array[Vector2i])


func test_a_city_building_a_settler_works_for_production() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "quarry", "goldfield"])
	_city.queue.assign(["settler"])
	_play()
	assert_eq(_city.worked, [tiles[1]] as Array[Vector2i])


func test_a_city_building_a_soldier_works_for_production_only_at_war() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "quarry", "goldfield"])
	_city.queue.assign(["warrior"])
	_play()
	assert_eq(_city.worked, [tiles[0]] as Array[Vector2i])

	_state.diplomacy.declare_war(1, 2)
	_city.queue.assign(["warrior"])
	_play()
	assert_eq(_city.worked, [tiles[1]] as Array[Vector2i])


func test_locks_are_released_once_the_need_has_passed() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "quarry"])
	_city.queue.assign(["settler"])
	_play()
	assert_eq(_city.locked, [tiles[1]] as Array[Vector2i])

	_city.queue.assign(["monument"])
	_play()
	assert_eq(_city.locked, [] as Array[Vector2i])
	assert_eq(_city.worked, [tiles[0]] as Array[Vector2i])


func test_losing_gold_it_works_for_gold_and_stays_there() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "quarry", "goldfield"])
	_lose_gold()
	_city.queue.assign(["settler"])
	for turn: int in 3:
		_play()
		assert_eq(_city.worked, [tiles[2]] as Array[Vector2i])
	# The gold tile covers the upkeep, which must not send it straight back.
	assert_eq(_toggles(), 1)
	assert_eq(_state.turn, 4)
	assert_push_warning_count(0)


func test_it_does_not_starve_a_city_for_what_it_needs() -> void:
	var tiles: Array[Vector2i] = _land(["farmland", "farmland", "quarry", "quarry"])
	_city.population = 2
	CityRules.assign_workers(_state, _rules, _city)
	_city.queue.assign(["settler"])
	_play()
	assert_gte(CityRules.food_surplus(_state, _rules, _city), 0)
	assert_has(_city.worked, tiles[0])
	assert_has(_city.worked, tiles[1])


func test_work_numbers_that_make_no_sense_are_reported() -> void:
	_rules.ai.work_need_percent = -1
	assert_string_contains("\n".join(_rules.check()), "work_need_percent")


## Gives the tiles next to the city these terrains, and returns them in order.
func _land(terrains: Array) -> Array[Vector2i]:
	var around: Array[Vector2i] = _state.map.neighbors(_city.position)
	var result: Array[Vector2i] = []
	for i: int in terrains.size():
		_state.map.get_tile(around[i]).terrain_id = terrains[i]
		result.append(around[i])
	CityRules.assign_workers(_state, _rules, _city)
	return result


## Upkeep that the city's usual tiles cannot pay.
func _lose_gold() -> void:
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 3
	_unit(2, "warrior", Vector2i(4, 4))


func _toggles() -> int:
	return _simulation.command_log.filter(
		func(entry: Dictionary) -> bool: return entry["type"] == "toggle_worked_tile"
	).size()


func _play() -> void:
	Visibility.reveal(_state, _rules, 2)
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _unit(owner: int, type_id: String, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit


func _add_terrain(id: String, food: int, production: int, gold: int) -> void:
	var terrain: TerrainType = _rules.terrain.terrains["grassland"].duplicate(true)
	terrain.id = id
	terrain.food = food
	terrain.production = production
	terrain.gold = gold
	_rules.terrain.terrains[id] = terrain
