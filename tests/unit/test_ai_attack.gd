extends GutTest
## How an AI goes to war, gathers an army and takes cities (#111).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _theirs: City
var _home: City


func before_each() -> void:
	_rules = TestRules.load()


## A game between a human, with a city in the east, and an AI, with one in the
## west, that has met them and knows the whole map. `water` is a column that is
## sea from top to bottom, or -1 for none.
func _new_game(water: int = -1) -> void:
	var rows: Array[String] = []
	for row: int in 9:
		var tiles: Array[String] = []
		for column: int in 24:
			tiles.append("W" if column == water else "G")
		rows.append(" ".join(tiles))
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_state.turn = _rules.ai.war_turn
	_theirs = CityRules.found(_state, _rules, 1, _at(18, 4))
	_home = CityRules.found(_state, _rules, 2, _at(4, 4))
	_home.queue.append("warrior")
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	var seen: Dictionary = _state.explored.get_or_add(2, {})
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true
	_state.memory_of(2).record(_state, seen)


func test_the_games_data_steers_attacks() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(
		[ai.war_turn, ai.war_strength_percent, ai.war_min_soldiers], [30, 150, 4]
	)
	assert_eq([ai.muster_soldiers, ai.muster_radius, ai.siege_soldiers], [3, 3, 3])
	assert_eq([ai.war_ranged, ai.retreat_health], [4, 50])


func test_it_declares_war_when_much_the_stronger() -> void:
	_new_game()
	_army(5)
	_play()
	assert_true(_state.diplomacy.at_war(1, 2))


func test_it_does_not_declare_war_early() -> void:
	_new_game()
	_state.turn = _rules.ai.war_turn - 1
	_army(5)
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_it_does_not_declare_war_with_a_small_army() -> void:
	_new_game()
	# Three beyond the guard, counting the explorer.
	_army(2)
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_it_does_not_declare_war_on_a_large_army_it_remembers() -> void:
	_new_game()
	_army(5)
	for i: int in 5:
		_state.sightings_of(2)[100 + i] = Sighting.new(
			100 + i, 1, "warrior", 100, _at(20, i), _state.turn
		)
		_state.sightings_of(2)[100 + i].in_sight = false
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_it_keeps_a_peace_still_in_force() -> void:
	_new_game()
	_army(5)
	_state.diplomacy.make_peace(1, 2, 10)
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_it_needs_to_know_of_a_city_or_their_land() -> void:
	_new_game()
	_army(5)
	_state.memory_of(2).cities.clear()
	_state.memory_of(2).territory.clear()
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_knowing_their_land_is_enough_to_declare_war() -> void:
	_new_game()
	_army(5)
	_state.memory_of(2).cities.clear()
	_play()
	assert_true(_state.diplomacy.at_war(1, 2))


func test_at_war_it_searches_for_a_city_it_has_not_found() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_state.memory_of(2).cities.clear()
	# Nothing east of the middle has been seen.
	for hex: Vector2i in _state.map.tiles:
		if Hex.to_offset(hex).x > 10:
			_state.explored[2].erase(hex)
	_army(0)
	var resting: Unit = _unit(2, "warrior", 5, 4)
	resting.order = Unit.Order.FORTIFY
	_play()
	assert_ne(resting.position, _at(5, 4))


func test_a_wounded_soldier_falls_back() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_army(0)
	var wounded: Unit = _unit(2, "warrior", 14, 4)
	wounded.health = 30
	for row: int in [2, 6]:
		_unit(2, "warrior", 14, row)
	_play()
	assert_gt(_distance(wounded.position, _theirs.position), _distance(_at(14, 4), _theirs.position))


func test_with_a_core_of_melee_soldiers_it_builds_ranged_ones() -> void:
	_new_game()
	_home.queue.clear()
	_army(3)
	_play()
	assert_eq(_home.queue, ["archer"] as Array[String])


func test_it_does_not_declare_war_on_a_city_it_cannot_reach() -> void:
	_rules.embark.enabled = false
	_new_game(11)
	_army(5)
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_it_fights_one_war_at_a_time() -> void:
	_new_game()
	_state.add_player("Third")
	CityRules.found(_state, _rules, 3, _at(4, 8))
	_state.diplomacy.declare_war(2, 3)
	_army(5)
	_play()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_preparing_for_war_it_builds_soldiers_before_settlers() -> void:
	_new_game()
	_home.queue.clear()
	_army(1)
	_play()
	assert_eq(_home.queue, ["warrior"] as Array[String])


func test_its_army_attacks_a_unit_far_from_home() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_army(1)
	var attacker: Unit = _unit(2, "warrior", 14, 1)
	var enemy: Unit = _unit(1, "warrior", 15, 1)
	enemy.health = 20
	_play()
	assert_null(_state.get_entity(enemy.id))
	assert_not_null(_state.get_entity(attacker.id))


func test_it_waits_to_gather_before_advancing() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_army(0)
	var lone: Unit = _unit(2, "warrior", 6, 4)
	_play()
	_play()
	assert_lt(_distance(lone.position, _home.position), 4, "it stays near home")


func test_a_gathered_army_advances() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	var army: Array[Unit] = _army(3)
	var before: int = _distance(army[0].position, _theirs.position)
	_play()
	_play()
	for unit: Unit in army:
		assert_lt(_distance(unit.position, _theirs.position), before)


func test_a_garrison_near_its_city_does_not_hold_the_army_back() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	CityRules.found(_state, _rules, 2, _at(14, 4)).queue.append("warrior")
	_unit(1, "warrior", 18, 4)
	_army(0)
	_unit(2, "warrior", 14, 4)
	var army: Array[Unit] = []
	for row: int in [3, 4, 5]:
		army.append(_unit(2, "warrior", 16, row))
	_play()
	_play()
	assert_true(army.any(
		func(unit: Unit) -> bool: return _distance(unit.position, _theirs.position) == 1
	))


func test_it_takes_a_city() -> void:
	_new_game()
	_army(5)
	_play_until_won(40)
	assert_eq(_theirs.owner_id, 2)
	assert_eq(_state.winner, 2)


func test_it_crosses_water_to_take_a_city() -> void:
	_rules.embark.enabled = true
	_new_game(11)
	_army(6)
	_play_until_won(60)
	assert_eq(_theirs.owner_id, 2)


func test_one_soldier_does_not_throw_itself_at_a_strong_city() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_theirs.population = 6
	_army(0)
	var lone: Unit = _unit(2, "warrior", 17, 4)
	_play()
	assert_eq([_theirs.health, lone.health], [Combat.max_health(_rules, _theirs), 100])


func test_several_soldiers_press_a_strong_city() -> void:
	_new_game()
	_state.diplomacy.declare_war(1, 2)
	_theirs.population = 6
	_army(0)
	_unit(2, "warrior", 17, 4)
	_unit(2, "warrior", 17, 3)
	_unit(2, "warrior", 19, 4)
	_play()
	assert_lt(_theirs.health, Combat.max_health(_rules, _theirs))


## Gives the AI a guard at home, the explorer, and this many soldiers besides.
func _army(free: int) -> Array[Unit]:
	var explorer: Unit = _unit(2, "warrior", 1, 0)
	_unit(2, "warrior", 4, 4)
	var result: Array[Unit] = []
	for hex: Vector2i in _state.map.hexes_in_range(_home.position, 2):
		if result.size() < free and hex != _home.position:
			var offset: Vector2i = Hex.to_offset(hex)
			result.append(_unit(2, "warrior", offset.x, offset.y))
	assert_not_null(explorer)
	return result


## The human ends a turn and the AI takes its own.
func _play() -> void:
	for player: int in _state.players:
		Visibility.reveal(_state, _rules, player)
	if _state.turns.can_act(1):
		assert_eq(TestTurns.end(_simulation, 1).error, "")
	if _state.players.has(3) and _state.turns.can_act(3):
		TestTurns.end(_simulation, 3)
	_session.play_ai_turn()


func _play_until_won(turns: int) -> void:
	for i: int in turns:
		if _state.winner != 0:
			return
		_play()


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _distance(a: Vector2i, b: Vector2i) -> int:
	return _state.map.distance(a, b)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
