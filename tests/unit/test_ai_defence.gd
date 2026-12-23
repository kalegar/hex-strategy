extends GutTest
## How an AI at war guards its cities and keeps its settlers safe (#111).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.declare_war(1, 2)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	# The human has somewhere to be, well out of the way.
	_unit(1, "settler", 0, 0)


func test_the_games_data_steers_defence() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(
		[ai.threat_radius, ai.war_soldiers, ai.settler_danger, ai.attack_trade_percent],
		[4, 4, 3, 75]
	)


func test_a_city_fires_on_an_enemy_in_range() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	var enemy: Unit = _unit(1, "warrior", 12, 4)
	_play()
	assert_lt(enemy.health, 100)


func test_a_city_finishes_off_what_it_can() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	var strong: Unit = _unit(1, "warrior", 12, 4)
	var wounded: Unit = _unit(1, "warrior", 8, 4)
	wounded.health = 5
	_play()
	assert_null(_state.get_entity(wounded.id))
	assert_eq(strong.health, 100)


func test_a_fortified_guard_attacks_a_weak_enemy_beside_its_city() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	city.has_fired = true
	_explorer_out_of_the_way()
	var guard: Unit = _unit(2, "warrior", 10, 4)
	guard.order = Unit.Order.FORTIFY
	var enemy: Unit = _unit(1, "warrior", 11, 4)
	enemy.health = 20
	_play()
	assert_null(_state.get_entity(enemy.id))


func test_a_fight_it_would_lose_is_left_alone() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	_explorer_out_of_the_way()
	var guard: Unit = _unit(2, "warrior", 10, 4)
	guard.health = 10
	_unit(1, "warrior", 11, 4)
	_play()
	assert_not_null(_state.get_entity(guard.id))
	assert_eq(guard.position, city.position)


func test_a_spare_soldier_comes_to_a_threatened_city() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	var spare: Unit = _unit(2, "warrior", 3, 4)
	var guard: Unit = _unit(2, "warrior", 10, 4)
	_unit(1, "warrior", 12, 4)
	_know_everything()
	var before: int = _distance(spare.position, city.position)
	_play()
	assert_lt(_distance(spare.position, city.position), before)
	assert_eq(guard.position, city.position, "the guard stays")


func test_a_helper_goes_back_to_exploring_once_the_threat_is_gone() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	city.has_fired = true
	var spare: Unit = _unit(2, "warrior", 9, 4)
	_unit(2, "warrior", 10, 4)
	var enemy: Unit = _unit(1, "warrior", 12, 4)
	_play()
	assert_eq(spare.position, _at(9, 4), "it waits by the city")
	_state.remove_entity(enemy.id)
	_play()
	assert_ne(spare.position, _at(9, 4))


func test_an_enemy_it_cannot_see_draws_nobody() -> void:
	var city: City = _city(10, 4)
	city.queue.append("warrior")
	var spare: Unit = _unit(2, "warrior", 3, 4)
	_unit(2, "warrior", 10, 4)
	_unit(1, "warrior", 17, 4)
	_know_everything()
	var before: Vector2i = spare.position
	_play()
	assert_eq(spare.position, before)


func test_a_settler_falls_back_from_an_enemy() -> void:
	var city: City = _city(3, 4)
	city.queue.append("warrior")
	var settler: Unit = _unit(2, "settler", 10, 4)
	var enemy: Unit = _unit(1, "warrior", 12, 4)
	_know_everything()
	var before: int = _distance(settler.position, city.position)
	_play()
	assert_lt(_distance(settler.position, city.position), before)
	assert_gt(_distance(settler.position, enemy.position), 2)


func test_a_first_city_is_founded_even_with_an_enemy_near() -> void:
	_unit(2, "settler", 10, 4)
	_unit(1, "warrior", 12, 4)
	_play()
	assert_eq(_state.cities().size(), 1)


func test_at_war_soldiers_are_built_before_settlers() -> void:
	var city: City = _city(10, 4)
	_explorer_out_of_the_way()
	_unit(2, "warrior", 10, 4)
	_play()
	assert_eq(city.queue, ["warrior"] as Array[String])


func test_two_ais_at_war_keep_finishing_their_turns() -> void:
	_state.players[1].ai = true
	for id: int in _state.entities.keys():
		_state.remove_entity(id)
	CityRules.found(_state, _rules, 1, _at(5, 4))
	_city(10, 4)
	for row: int in [3, 5]:
		_unit(1, "warrior", 6, row)
		_unit(2, "warrior", 9, row)
	_know_everything()
	for i: int in 30:
		_session.play_ai_turn()
	assert_eq(_state.turn, 31)


## Ends the human's turn, and lets the AI take its own.
func _play() -> void:
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _know_everything() -> void:
	var seen: Dictionary = _state.explored.get_or_add(2, {})
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true


## The oldest soldier explores, so this one keeps the next from being it.
func _explorer_out_of_the_way() -> void:
	_unit(2, "warrior", 1, 8).order = Unit.Order.SKIP


func _city(column: int, row: int) -> City:
	return CityRules.found(_state, _rules, 2, _at(column, row))


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _distance(a: Vector2i, b: Vector2i) -> int:
	return _state.map.distance(a, b)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
