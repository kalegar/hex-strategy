extends GutTest
## How an AI's soldiers fight together, use the ground, rest and dig in (#118).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession


func before_each() -> void:
	_rules = TestRules.load()
	# Soldiers are free to move about unless a test says otherwise.
	_rules.ai.explorers = 0
	_rules.ai.defenders_per_city = 0
	_rules.ai.muster_soldiers = 1
	_rules.combat.city_range = 0
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_state.diplomacy.declare_war(1, 2)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	# The human has somewhere to be, well out of the way.
	_unit(1, "settler", 0, 0)


func test_the_games_data_steers_tactics() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(
		[ai.retreat_health, ai.return_health, ai.forts_per_city, ai.fort_enemy_range,
				ai.worker_fort_value],
		[50, 80, 1, 10, 22]
	)


func test_tactics_numbers_that_make_no_sense_are_reported() -> void:
	_rules.ai.return_health = _rules.ai.retreat_health - 1
	_rules.ai.forts_per_city = -1
	_rules.ai.fort_enemy_range = -1
	_rules.ai.worker_fort_value = -1
	var problems: String = "\n".join(_rules.check())
	assert_string_contains(problems, "return_health")
	assert_string_contains(problems, "forts_per_city")
	assert_string_contains(problems, "fort_enemy_range")
	assert_string_contains(problems, "worker_fort_value")


# Focused attacks.

func test_weak_attackers_together_finish_a_target_none_would_take_on_alone() -> void:
	var target: Unit = _dug_in_on_a_wooded_hill(50)
	for hex: Vector2i in _state.map.neighbors(target.position).slice(0, 3):
		_unit_at(2, "warrior", hex)
	_play()
	assert_null(_state.get_entity(target.id))


func test_one_attacker_leaves_that_target_alone() -> void:
	var target: Unit = _dug_in_on_a_wooded_hill(50)
	var alone: Unit = _unit_at(2, "warrior", _state.map.neighbors(target.position)[0])
	_play()
	# It heals as the turn ends, which a blow would have outdone.
	assert_gte(target.health, 50)
	assert_eq(alone.health, 100)


func test_attackers_stay_on_the_weakened_target() -> void:
	var fresh: Unit = _unit(1, "warrior", 10, 4)
	var hurt: Unit = _unit(1, "warrior", 11, 4)
	hurt.health = 60
	_state.map.get_tile(hurt.position).features.assign(["hills"])
	for hex: Vector2i in _common_neighbors(fresh.position, hurt.position):
		_unit_at(2, "warrior", hex)
	_play()
	assert_eq(fresh.health, 100)
	assert_lt(hurt.health, 30, "both attacked it")


# Ranged positioning.

func test_an_archer_steps_up_and_fires() -> void:
	var archer: Unit = _unit(2, "archer", 7, 4)
	_unit(2, "warrior", 8, 3)
	var enemy: Unit = _unit(1, "warrior", 10, 4)
	_know_everything()
	_play()
	assert_lt(enemy.health, 100)
	assert_eq(_distance(archer.position, enemy.position), 2)


func test_an_archer_does_not_go_forward_alone() -> void:
	var archer: Unit = _unit(2, "archer", 7, 4)
	# It only shows the archer where the enemy is.
	_unit(2, "worker", 8, 3)
	var enemy: Unit = _unit(1, "warrior", 10, 4)
	_know_everything()
	_play()
	assert_eq([archer.position, enemy.health], [_at(7, 4), 100])


func test_an_archer_goes_alone_for_a_sure_kill() -> void:
	_unit(2, "archer", 7, 4)
	_unit(2, "worker", 8, 3)
	var enemy: Unit = _unit(1, "warrior", 10, 4)
	enemy.health = 10
	_know_everything()
	_play()
	assert_null(_state.get_entity(enemy.id))


func test_an_archer_keeps_out_of_zones_of_control_even_for_cover() -> void:
	_rules.units["archer"].movement = 4
	var archer: Unit = _unit(2, "archer", 7, 4)
	_unit(2, "warrior", 8, 3)
	var enemy: Unit = _unit(1, "warrior", 10, 4)
	_state.map.get_tile(_at(9, 4)).features.assign(["hills"])
	_know_everything()
	_play()
	assert_lt(enemy.health, 100)
	assert_eq(_distance(archer.position, enemy.position), 2)


func test_an_archer_does_not_move_to_where_its_target_is_hidden() -> void:
	var archer: Unit = _unit(2, "archer", 7, 4)
	_unit(2, "warrior", 8, 3)
	var enemy: Unit = _unit(1, "warrior", 10, 4)
	_state.map.get_tile(_at(9, 4)).features.assign(["forest"])
	_know_everything()
	_play()
	assert_eq([archer.position, enemy.health], [_at(7, 4), 100])


# Standing on good ground.

func test_a_soldier_near_an_enemy_stops_on_a_hill_without_losing_time() -> void:
	_rules.units["warrior"].movement = 3
	var city: City = _city(2, 10, 7)
	var soldier: Unit = _unit(2, "warrior", 6, 4)
	_unit(1, "warrior", 11, 6)
	_know_everything()
	var view: GameState = _view()
	var seen: Unit = view.get_entity(soldier.id) as Unit
	var way: Array[Vector2i] = AiUnits.path(view, _rules, 2, seen, func(hex: Vector2i) -> bool:
		return _distance(hex, city.position) <= 1
	)
	var reach: Array[Vector2i] = Movement.search(view, _rules, seen).destinations
	var last: int = -1
	for i: int in way.size():
		if reach.has(way[i]):
			last = i
	assert_between(last, 0, way.size() - 2, "it takes more than a turn to get there")
	var beside: Array = reach.filter(func(hex: Vector2i) -> bool:
		return hex != way[last] and _distance(hex, way[last + 1]) == 1
	)
	assert_false(beside.is_empty())
	var hill: Vector2i = beside[0]
	_state.map.get_tile(hill).features.assign(["hills"])
	_know_everything()
	_play()
	assert_eq(soldier.position, hill)


# Withdrawing.

func test_a_badly_wounded_soldier_withdraws() -> void:
	var soldier: Unit = _besieging(49)
	_play()
	assert_lt(_distance(soldier.position, _at(3, 4)), _distance(_at(12, 4), _at(3, 4)))


func test_a_soldier_at_the_limit_carries_on() -> void:
	var soldier: Unit = _besieging(50)
	_play()
	assert_lt(_distance(soldier.position, _at(18, 4)), _distance(_at(12, 4), _at(18, 4)))


func test_at_home_it_rests_until_it_is_well() -> void:
	var soldier: Unit = _besieging(79, Vector2i(4, 4))
	_play()
	assert_eq(soldier.position, _at(4, 4))


func test_well_again_it_goes_back() -> void:
	var soldier: Unit = _besieging(80, Vector2i(4, 4))
	_play()
	assert_ne(soldier.position, _at(4, 4))


func test_a_personality_changes_when_it_withdraws_and_returns() -> void:
	var careful: PersonalityType = PersonalityType.new()
	careful.id = "careful"
	careful.name = "Careful"
	careful.overrides = {"retreat_health": 70, "return_health": 90}
	_rules.personalities["careful"] = careful
	_state.players[2].personality = "careful"
	var away: Unit = _besieging(69)
	var home: Unit = _unit(2, "warrior", 4, 4)
	home.health = 85
	_play()
	assert_lt(_distance(away.position, _at(3, 4)), _distance(_at(12, 4), _at(3, 4)))
	assert_eq(home.position, _at(4, 4))


func test_a_wounded_soldier_still_takes_a_sure_kill() -> void:
	_city(2, 3, 4)
	var soldier: Unit = _unit(2, "warrior", 10, 4)
	soldier.health = 40
	var enemy: Unit = _unit(1, "warrior", 11, 4)
	enemy.health = 5
	_play()
	assert_null(_state.get_entity(enemy.id))


func test_a_wounded_soldier_does_not_stay_for_a_fight_it_may_not_finish() -> void:
	_city(2, 3, 4)
	var soldier: Unit = _unit(2, "warrior", 10, 4)
	soldier.health = 45
	var enemy: Unit = _unit(1, "warrior", 11, 4)
	enemy.health = 40
	_know_everything()
	_play()
	# It may heal as the turn ends, but has taken no blow.
	assert_gte(enemy.health, 40)
	assert_lt(_distance(soldier.position, _at(3, 4)), _distance(_at(10, 4), _at(3, 4)))


# Alert.

func test_a_soldier_waiting_for_others_goes_on_alert_and_digs_in() -> void:
	_rules.ai.muster_soldiers = 3
	_city(2, 3, 4)
	_city(1, 18, 4)
	var soldier: Unit = _unit(2, "warrior", 4, 4)
	_know_everything()
	_play()
	assert_eq([soldier.order, soldier.fortified], [Unit.Order.ALERT, true])


func test_with_nothing_to_wait_for_it_is_woken() -> void:
	_city(2, 3, 4)
	var soldier: Unit = _unit(2, "warrior", 4, 4)
	soldier.order = Unit.Order.ALERT
	soldier.fortified = true
	_state.diplomacy.make_peace(1, 2, 10)
	_play()
	assert_ne(soldier.order, Unit.Order.ALERT)
	assert_ne(soldier.position, _at(4, 4), "it goes exploring")


# Forts and guards.

func test_a_spare_soldier_waits_in_a_fort_by_a_threatened_city() -> void:
	var city: City = _city(2, 10, 4)
	var fort: Vector2i = _at(9, 2)
	assert_eq(_distance(fort, city.position), 2)
	_state.map.get_tile(fort).improvement_id = "fort"
	var soldier: Unit = _unit(2, "warrior", 9, 0)
	_unit(1, "warrior", 12, 4)
	_know_everything()
	_play()
	assert_eq(soldier.position, fort)


func test_a_soldier_in_a_fort_wins_a_fight_without_leaving() -> void:
	_city(2, 10, 4)
	var fort: Vector2i = _at(12, 4)
	_state.map.get_tile(fort).improvement_id = "fort"
	var soldier: Unit = _unit_at(2, "warrior", fort)
	var enemy: Unit = _unit(1, "warrior", 13, 4)
	enemy.health = 10
	_play()
	assert_null(_state.get_entity(enemy.id))
	assert_eq(soldier.position, fort)


## The AI's city in the west and the human's in the east, with a soldier of the
## AI's out between them, or where it is put.
func _besieging(health: int, at: Vector2i = Vector2i(12, 4)) -> Unit:
	_city(2, 3, 4)
	_city(1, 18, 4)
	var soldier: Unit = _unit(2, "warrior", at.x, at.y)
	soldier.health = health
	_know_everything()
	return soldier


## An enemy warrior that no single warrior attacks at a fair trade.
func _dug_in_on_a_wooded_hill(health: int) -> Unit:
	var target: Unit = _unit(1, "warrior", 10, 4)
	_state.map.get_tile(target.position).features.assign(["forest", "hills"])
	target.health = health
	target.fortified = true
	return target


func _common_neighbors(a: Vector2i, b: Vector2i) -> Array:
	return _state.map.neighbors(a).filter(
		func(hex: Vector2i) -> bool: return _state.map.neighbors(b).has(hex)
	)


## Ends the human's turn, and lets the AI take its own.
func _play() -> void:
	for city: City in _state.cities():
		if city.owner_id == 2 and city.queue.is_empty():
			city.queue.append("warrior")
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _view() -> GameState:
	Visibility.reveal(_state, _rules, 2)
	return GameState.from_dict(
		Visibility.view_data(_state, _rules, 2), GameTypes.entities(), true
	)


func _know_everything() -> void:
	var seen: Dictionary = _state.explored.get_or_add(2, {})
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true
	_state.memory_of(2).record(_state, seen)


func _city(owner: int, column: int, row: int) -> City:
	var city: City = CityRules.found(_state, _rules, owner, _at(column, row))
	city.queue.append("warrior")
	return city


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	return _unit_at(owner, type_id, _at(column, row))


func _unit_at(owner: int, type_id: String, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _distance(a: Vector2i, b: Vector2i) -> int:
	return _state.map.distance(a, b)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
