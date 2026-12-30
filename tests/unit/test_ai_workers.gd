extends GutTest
## How an AI uses workers: what it improves, where it lays roads, how it keeps
## them safe, and how it gets and uses resources.

var _rules: Ruleset
var _state: GameState
var _session: LocalSession
var _human: int
var _ai: int


func before_each() -> void:
	_rules = TestRules.load()
	_rules.ai.workers_per_city = 1
	_rules.ai.explorers = 0


func test_a_worker_improves_the_land_of_a_city() -> void:
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	_unit("worker", _ai, Vector2i(5, 5))
	_play(12)
	assert_gt(_improved(city).size(), 0)


func test_a_tile_being_worked_is_improved_first() -> void:
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	var worked: Array[Vector2i] = city.worked.duplicate()
	_unit("worker", _ai, Vector2i(5, 5))
	_play(5)
	assert_has(worked, _improved(city)[0] if not _improved(city).is_empty() else Vector2i.ZERO)


func test_a_hungry_city_gets_a_farm() -> void:
	_rules.city.food_per_citizen = 2
	_rules.ai.worker_food_surplus = 100
	_new_game(_plain(16, 10, "P"))
	var city: City = _city(_ai, Vector2i(5, 5))
	_unit("worker", _ai, Vector2i(5, 5))
	_play(4)
	assert_eq(_built(city), ["farm"])


func test_a_well_fed_city_gets_a_mine() -> void:
	_rules.ai.worker_food_surplus = -100
	_new_game(_plain(16, 10, "P"))
	var city: City = _city(_ai, Vector2i(5, 5))
	_unit("worker", _ai, Vector2i(5, 5))
	_play(7)
	assert_eq(_built(city), ["mine"])


func test_two_workers_take_different_tiles() -> void:
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	city.population = 3
	CityRules.assign_workers(_state, _rules, city)
	var first: Unit = _unit("worker", _ai, Vector2i(5, 5))
	var second: Unit = _unit("worker", _ai, Vector2i(6, 5))
	_play(2)
	assert_eq(first.order, Unit.Order.BUILD)
	assert_eq(second.order, Unit.Order.BUILD)
	assert_ne(first.position, second.position)


func test_a_road_joins_its_cities() -> void:
	_rules.ai.min_cities = 2
	_rules.ai.max_cities = 2
	_new_game(_plain(20, 10))
	var first: City = _city(_ai, Vector2i(4, 5))
	var second: City = _city(_ai, Vector2i(10, 5))
	_unit("worker", _ai, Vector2i(4, 5))
	_play(40)
	assert_true(_joined_by_road(first.position, second.position))


func test_no_road_is_laid_without_the_technology() -> void:
	_add_technology("roads")
	_rules.terrain.improvements["road"].requires_technology = "roads"
	_rules.ai.min_cities = 2
	_rules.ai.max_cities = 2
	_new_game(_plain(20, 10))
	_city(_ai, Vector2i(4, 5))
	_city(_ai, Vector2i(10, 5))
	_unit("worker", _ai, Vector2i(4, 5))
	_state.players[_ai].research_queue.clear()
	_rules.technologies["roads"].cost = 100000
	_play(20)
	# Only the two under the cities.
	assert_eq(_state.map.tiles.values().filter(
		func(tile: Tile) -> bool: return tile.road_id == "road"
	).size(), 2)


func test_a_worker_with_nothing_to_do_is_not_put_to_sleep() -> void:
	_add_technology("farming")
	_rules.technologies["farming"].cost = 100000
	for id: String in _rules.terrain.improvements:
		_rules.terrain.improvements[id].requires_technology = "farming"
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	var worker: Unit = _unit("worker", _ai, Vector2i(5, 5))
	_play(3)
	assert_false(worker.is_resting())
	_state.players[_ai].researched.append("farming")
	_play(8)
	assert_gt(_improved(city).size(), 0)


func test_a_sleeping_worker_is_woken_when_there_is_work() -> void:
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	var worker: Unit = _unit("worker", _ai, Vector2i(5, 5))
	worker.order = Unit.Order.SLEEP
	_play(8)
	assert_gt(_improved(city).size(), 0)


func test_a_worker_leaves_its_work_when_an_enemy_comes_near() -> void:
	_new_game(_plain(24, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	var worker: Unit = _unit("worker", _ai, Vector2i(6, 5))
	worker.order = Unit.Order.BUILD
	worker.building = "farm"
	_at_war_with_a_warrior_at(Vector2i(8, 5))
	_play(1)
	assert_eq(worker.position, city.position)


func test_no_work_is_taken_up_near_an_enemy() -> void:
	_rules.ai.settler_danger = 3
	# Far enough to see the enemy from the city.
	_rules.units["worker"].sight = 5
	_new_game(_plain(24, 10))
	_city(_ai, Vector2i(5, 5))
	var worker: Unit = _unit("worker", _ai, Vector2i(5, 5))
	var warrior: Unit = _at_war_with_a_warrior_at(Vector2i(9, 5))
	_play(10)
	for hex: Vector2i in _state.map.tiles:
		var tile: Tile = _state.map.tiles[hex]
		if not tile.improvement_id.is_empty() or not tile.work.is_empty():
			assert_gt(_state.map.distance(hex, warrior.position), _rules.ai.settler_danger)
	assert_eq(worker.owner_id, _ai)


func test_iron_is_connected_first_and_then_used() -> void:
	_add_swordsman()
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	city.buildings.assign(_rules.buildings.keys())
	var deposit: Vector2i = Vector2i.ZERO
	# A tile of the city's that is not being worked.
	for hex: Vector2i in _state.map.neighbors(city.position):
		if not city.worked.has(hex):
			deposit = hex
			break
	_state.map.get_tile(deposit).resource_id = "iron"
	_state.map.get_tile(deposit).amount = 3
	CityRules.assign_workers(_state, _rules, city)
	_unit("warrior", _ai, Vector2i(5, 5))
	_unit("worker", _ai, Vector2i(5, 5))
	_play(5)
	assert_eq(_state.map.get_tile(deposit).improvement_id, "mine")
	_play(20)
	assert_gt(_units("swordsman").size(), 0)


func test_a_mine_on_iron_is_left_alone() -> void:
	_rules.ai.worker_food_surplus = 100
	_new_game(_plain(16, 10, "P"))
	var city: City = _city(_ai, Vector2i(5, 5))
	var deposit: Vector2i = _state.map.neighbors(city.position)[0]
	var tile: Tile = _state.map.get_tile(deposit)
	tile.resource_id = "iron"
	tile.amount = 2
	tile.improvement_id = "mine"
	_unit("worker", _ai, Vector2i(5, 5))
	_play(40)
	assert_eq(tile.improvement_id, "mine")


func test_a_city_builds_a_worker_when_there_is_work() -> void:
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(1)
	assert_eq(city.queue, ["worker"] as Array[String])


func test_no_more_workers_are_built_than_wanted() -> void:
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_new_game(_plain(16, 10))
	_city(_ai, Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(80)
	assert_eq(_units("worker").size(), 1)


func test_no_worker_is_built_with_nothing_for_it_to_do() -> void:
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.terrain.improvements.clear()
	_rules.city.road = ""
	_new_game(_plain(16, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	_unit("warrior", _ai, Vector2i(5, 5))
	_play(1)
	assert_eq(city.queue, ["monument"] as Array[String])


func test_worker_numbers_that_make_no_sense_are_reported() -> void:
	_rules.ai.workers_per_city = -1
	_rules.ai.max_workers = -1
	_rules.ai.worker_distance_penalty = -1
	var problems: String = "\n".join(_rules.check())
	assert_string_contains(problems, "workers_per_city")
	assert_string_contains(problems, "max_workers")
	assert_string_contains(problems, "worker_distance_penalty")


func test_a_border_city_gets_one_fort_on_the_enemys_side() -> void:
	var city: City = _border_city(Vector2i(13, 5))
	var other: Vector2i = Hex.from_offset(Vector2i(13, 5))
	var worked: Array[Vector2i] = city.worked.duplicate()
	_play(20)
	var forts: Array[Vector2i] = _forts()
	assert_eq(forts.size(), 1)
	if forts.size() == 1:
		assert_eq(_state.city_of(forts[0]), city.id)
		assert_lte(_state.map.distance(forts[0], city.position), 2)
		assert_lt(_state.map.distance(forts[0], other), _state.map.distance(city.position, other))
		assert_does_not_have(worked, forts[0])


func test_a_city_far_from_the_others_gets_no_fort() -> void:
	_border_city(Vector2i(20, 5))
	_play(20)
	assert_eq(_forts(), [] as Array[Vector2i])


func test_a_fort_is_not_put_on_a_resource() -> void:
	var city: City = _border_city(Vector2i(13, 5))
	var other: Vector2i = Hex.from_offset(Vector2i(13, 5))
	var near: Array = _state.tiles_of_city(city.id).filter(func(hex: Vector2i) -> bool:
		return not city.worked.has(hex) and hex != city.position \
				and _state.map.distance(hex, other) < _state.map.distance(city.position, other)
	)
	assert_gt(near.size(), 1)
	for hex: Vector2i in near.slice(1):
		_state.map.get_tile(hex).resource_id = "wine"
	_play(8)
	assert_eq(_forts(), [near[0]] as Array[Vector2i])


## An AI city with a worker that can only build Forts, and a human city that the
## AI knows of.
func _border_city(other: Vector2i) -> City:
	for id: String in _rules.terrain.improvements.keys():
		if id != "fort":
			_rules.terrain.improvements.erase(id)
	_rules.city.road = ""
	_new_game(_plain(24, 10))
	var city: City = _city(_ai, Vector2i(5, 5))
	# Room for a choice of site.
	for hex: Vector2i in _state.map.hexes_in_range(city.position, 2):
		_state.claim(hex, _ai, city.id)
	_city(_human, other).queue.append("granary")
	_state.diplomacy.meet(_human, _ai)
	var seen: Dictionary = _state.explored.get_or_add(_ai, {})
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true
	_state.memory_of(_ai).record(_state, seen)
	_unit("worker", _ai, Vector2i(5, 5))
	return city


func _forts() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(_state.map.tiles.keys().filter(
		func(hex: Vector2i) -> bool: return _state.map.get_tile(hex).improvement_id == "fort"
	))
	return result


## A game between a human with nothing and an AI, on a map drawn with G for
## grassland and P for plains.
func _new_game(rows: Array[String]) -> void:
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland", "P": "plains"},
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
	_session = LocalSession.new(
		Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities()
	)


func _plain(width: int, height: int, letter: String = "G") -> Array[String]:
	var cells: PackedStringArray = []
	for column: int in width:
		cells.append(letter)
	var rows: Array[String] = []
	for row: int in height:
		rows.append(" ".join(cells))
	return rows


## Ends the human's turn this many times, each followed by the AI's.
func _play(turns: int) -> void:
	for i: int in turns:
		for city: City in _state.cities():
			if city.owner_id == _human and city.queue.is_empty():
				city.queue.append("granary")
		TestTurns.skip_units(_state, _human)
		_session.submit(EndTurnCommand.create(_human))


func _unit(type_id: String, owner: int, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit


func _city(owner: int, offset: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, Hex.from_offset(offset))


func _at_war_with_a_warrior_at(offset: Vector2i) -> Unit:
	var warrior: Unit = _unit("warrior", _human, offset)
	warrior.order = Unit.Order.FORTIFY
	_state.diplomacy.meet(_human, _ai)
	_state.diplomacy.declare_war(_human, _ai)
	return warrior


## The city's tiles that workers have improved, roads aside.
func _improved(city: City) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(_state.tiles_of_city(city.id).filter(
		func(hex: Vector2i) -> bool: return not _state.map.get_tile(hex).improvement_id.is_empty()
	))
	return result


func _built(city: City) -> Array:
	return _improved(city).map(
		func(hex: Vector2i) -> String: return _state.map.get_tile(hex).improvement_id
	)


func _joined_by_road(from: Vector2i, to: Vector2i) -> bool:
	var frontier: Array[Vector2i] = [from]
	var found: Dictionary[Vector2i, bool] = {from: true}
	while not frontier.is_empty():
		var at: Vector2i = frontier.pop_back()
		for hex: Vector2i in _state.map.neighbors(at):
			var tile: Tile = _state.map.get_tile(hex)
			if tile != null and not tile.road_id.is_empty() and not found.has(hex):
				found[hex] = true
				frontier.append(hex)
	return found.has(to)


func _units(type_id: String) -> Array:
	return _state.entities.values().filter(
		func(entity: SimEntity) -> bool:
			return entity is Unit and entity.owner_id == _ai and entity.type_id == type_id
	)


func _add_technology(id: String) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 10
	_rules.technologies[id] = technology


func _add_swordsman() -> void:
	var swordsman: UnitType = _rules.units["warrior"].duplicate(true)
	swordsman.id = "swordsman"
	swordsman.name = "Swordsman"
	swordsman.strength = 40
	swordsman.requires_resources = {"iron": 1}
	_rules.units["swordsman"] = swordsman
