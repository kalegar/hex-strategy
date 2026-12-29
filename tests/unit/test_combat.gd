extends GutTest

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	# Loaded for each test, because some change a unit's definition.
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_state.diplomacy.declare_war(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_damage_grows_with_the_strength_lead() -> void:
	assert_eq(Combat.damage(_rules, 20.0, 20.0, 1.0), 30)
	assert_gt(Combat.damage(_rules, 30.0, 20.0, 1.0), 40)
	assert_lt(Combat.damage(_rules, 10.0, 20.0, 1.0), 25)


func test_terrain_and_wounds_change_the_forecast() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	var open: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	assert_eq([open.dealt_min, open.dealt_max], [24, 36])
	assert_eq([open.taken_min, open.taken_max], [24, 36])

	_state.map.get_tile(defender.position).features = ["hills"]
	var on_hills: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	assert_lt(on_hills.dealt_max, open.dealt_max)
	assert_gt(on_hills.taken_max, open.taken_max)

	attacker.health = 40
	var wounded: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	assert_lt(wounded.dealt_max, on_hills.dealt_max)


func test_melee_is_struck_back() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	assert_eq(_attack(attacker, defender.position), "")
	assert_between(100 - defender.health, 24, 36)
	assert_between(100 - attacker.health, 24, 36)
	assert_eq(attacker.moves_left, 0.0)
	assert_eq(_attack(attacker, defender.position), "The unit has no movement left")


func test_ranged_is_not_struck_back() -> void:
	var archer: Unit = _add("archer", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, archer.position + Vector2i(2, 0))
	assert_eq(_attack(archer, defender.position), "")
	assert_lt(defender.health, 100)
	assert_eq(archer.health, 100)


func test_the_same_seed_gives_the_same_fight() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	var before: Dictionary = _state.to_dict()
	_attack(attacker, defender.position)
	var replay: GameState = GameState.from_dict(before, GameTypes.entities())
	Simulation.new(replay, GameTypes.commands(), _rules).submit_data(_simulation.command_log[0])
	assert_eq(replay.to_dict(), _state.to_dict())


func test_a_melee_winner_advances() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	var hex: Vector2i = defender.position
	defender.health = 1
	attacker.health = 1
	_attack(attacker, hex)
	assert_null(_state.get_entity(defender.id))
	assert_eq(attacker.position, hex)
	assert_eq(attacker.health, 1, "the winner survives")


func test_an_attacker_can_die() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	attacker.health = 5
	_attack(attacker, defender.position)
	assert_null(_state.get_entity(attacker.id))


func test_a_lone_civilian_is_captured() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var settler: Unit = _add("settler", _b, _east(attacker.position))
	assert_eq(_attack(attacker, settler.position), "")
	assert_eq(settler.owner_id, _a)
	assert_eq(attacker.position, settler.position)
	assert_eq(attacker.health, 100)


func test_illegal_attacks() -> void:
	var warrior: Unit = _add("warrior", _a, _at(4, 4))
	var settler: Unit = _add("settler", _a, warrior.position)
	var archer: Unit = _add("archer", _a, _at(3, 4))
	var enemy: Unit = _add("warrior", _b, warrior.position + Vector2i(2, 0))
	var civilian: Unit = _add("settler", _b, warrior.position + Vector2i(0, 1))
	assert_eq(_attack(settler, enemy.position), "This unit cannot attack")
	assert_eq(_attack(warrior, enemy.position), "Out of range")
	assert_eq(_attack(warrior, _at(4, 3)), "Nothing to attack there")
	assert_eq(_attack(warrior, _at(11, 8)), "Nothing to attack there", "out of sight")
	assert_eq(_attack(archer, civilian.position), "Ranged units cannot attack civilians")


func test_attacking_needs_a_war() -> void:
	var peace: GameState = GameState.from_dict(
		_state.to_dict().merged({"wars": []}, true), GameTypes.entities()
	)
	_state = peace
	_simulation = Simulation.new(peace, GameTypes.commands(), _rules)
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	assert_eq(_attack(attacker, defender.position), "You are not at war with them")


func test_ranged_fire_weakens_a_city_but_cannot_take_it() -> void:
	var city: City = _city(_b, _at(5, 4))
	city.health = 3
	var archer: Unit = _add("archer", _a, city.position - Vector2i(2, 0))
	_attack(archer, city.position)
	assert_eq(city.health, 1)
	assert_eq(city.owner_id, _b)


func test_a_city_strikes_back() -> void:
	var city: City = _city(_b, _at(5, 4))
	var warrior: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))
	_attack(warrior, city.position)
	assert_lt(city.health, _rules.combat.city_health)
	assert_lt(warrior.health, 100)


func test_a_garrison_strengthens_a_city() -> void:
	var city: City = _city(_b, _at(5, 4))
	var empty: float = Combat.city_strength(_state, _rules, city)
	_add("warrior", _b, city.position)
	assert_eq(Combat.city_strength(_state, _rules, city), empty + 10.0)


func test_capturing_a_city() -> void:
	var city: City = _city(_b, _at(5, 4))
	city.health = 1
	city.population = 3
	city.buildings.append("market")
	city.queue.append("warrior")
	var garrison: Unit = _add("warrior", _b, city.position)
	var settler: Unit = _add("settler", _b, city.position)
	var warrior: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))

	_attack(warrior, city.position)

	assert_eq(city.owner_id, _a)
	assert_eq(city.health, _rules.combat.city_health / 2)
	assert_eq([city.population, city.queue.size(), city.buildings.size()], [2, 0, 1])
	assert_null(_state.get_entity(garrison.id))
	assert_eq(settler.owner_id, _a)
	assert_eq(warrior.position, city.position)
	for hex: Vector2i in _state.tiles_of_city(city.id):
		assert_eq(_state.owner_of(hex), _a)


func test_taking_a_city_costs_what_the_preview_says() -> void:
	# The capital is elsewhere, so that taking this city does not end the game.
	_city(_b, _at(10, 7))
	var city: City = _city(_b, _at(5, 4))
	city.health = 1
	var warrior: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))
	var expected: Combat.Forecast = Combat.forecast(_state, _rules, warrior, city.position)

	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_a, warrior.id, city.position)
	)

	assert_eq(city.owner_id, _a)
	assert_gt(expected.taken_min, 0)
	assert_between(100 - warrior.health, expected.taken_min, expected.taken_max)
	assert_eq(result.events[0].data["taken"], 100 - warrior.health)


func test_the_unit_that_takes_a_city_survives_it() -> void:
	# The capital is elsewhere, so that taking this city does not end the game.
	_city(_b, _at(10, 7))
	var city: City = _city(_b, _at(5, 4))
	city.health = 1
	var warrior: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))
	warrior.health = 1
	_attack(warrior, city.position)
	assert_eq(city.owner_id, _a)
	assert_eq([warrior.health, warrior.position], [1, city.position])


func test_a_captured_city_cannot_fire_until_the_next_turn() -> void:
	# The capital is elsewhere, so that taking this city does not end the game.
	_city(_b, _at(10, 7))
	var city: City = _city(_b, _at(5, 4))
	city.health = 1
	var warrior: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))
	var enemy: Unit = _add("warrior", _b, city.position + Vector2i(2, 0))
	_attack(warrior, city.position)

	var shot: CityAttackCommand = CityAttackCommand.create(_a, city.id, enemy.position)
	assert_eq(_simulation.submit(shot).error, "The city has already fired")
	_next_turn()
	assert_eq(_simulation.submit(shot).error, "")


func test_the_message_for_a_capture_tells_what_it_cost() -> void:
	var outcome: Dictionary = {
		"dealt": 1, "taken": 12, "destroyed": false, "lost": false, "captured": true,
	}
	assert_eq(load("res://src/ui/main.gd").describe_combat(outcome), "Captured! Took 12 damage.")
	outcome["taken"] = 0
	assert_eq(load("res://src/ui/main.gd").describe_combat(outcome), "Captured!")


func test_resting_units_and_cities_heal() -> void:
	var city: City = _city(_a, _at(2, 4))
	city.health = 50
	var at_home: Unit = _add("warrior", _a, city.position)
	var away: Unit = _add("warrior", _a, _at(8, 4))
	var active: Unit = _add("warrior", _a, _at(8, 6))
	for unit: Unit in [at_home, away, active]:
		unit.health = 50
	active.moves_left = 0
	_next_turn()
	assert_eq([at_home.health, away.health, active.health], [65, 60, 50])
	assert_eq(city.health, 70)
	assert_eq(active.moves_left, 2.0)


func test_healing_depends_on_whose_territory_the_unit_is_in() -> void:
	var home: City = _city(_a, _at(2, 4))
	var enemy: City = _city(_b, _at(8, 4))
	var friendly: Unit = _add("warrior", _a, home.position + Vector2i(1, 0))
	var hostile: Unit = _add("warrior", _a, enemy.position + Vector2i(1, 0))
	var neutral: Unit = _add("warrior", _a, _at(5, 7))
	assert_eq(_state.owner_of(hostile.position), _b)
	assert_eq(_state.owner_of(neutral.position), 0)
	for unit: Unit in [friendly, hostile, neutral]:
		unit.health = 50
	_next_turn()
	assert_eq([friendly.health, hostile.health, neutral.health], [65, 55, 60])


func test_another_players_territory_at_peace_counts_as_neutral() -> void:
	var enemy: City = _city(_b, _at(8, 4))
	var visitor: Unit = _add("warrior", _a, enemy.position + Vector2i(1, 0))
	visitor.health = 50
	_state.diplomacy.make_peace(_a, _b)
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _b, _a, 0, 30))
	_next_turn()
	assert_eq(visitor.health, 60)


func test_a_unit_that_acted_does_not_heal_anywhere() -> void:
	var home: City = _city(_a, _at(2, 4))
	var enemy: City = _city(_b, _at(8, 4))
	var units: Array[Unit] = [
		_add("warrior", _a, home.position + Vector2i(1, 0)),
		_add("warrior", _a, enemy.position + Vector2i(1, 0)),
		_add("warrior", _a, _at(5, 7)),
	]
	for unit: Unit in units:
		unit.health = 50
		unit.moves_left = 1
	Combat.heal(_state, _rules)
	for unit: Unit in units:
		assert_eq(unit.health, 50)


func test_healing_amounts_come_from_data() -> void:
	_rules.combat.healing_friendly = 3
	_rules.combat.healing_neutral = 2
	_rules.combat.healing_hostile = 1
	var home: City = _city(_a, _at(2, 4))
	var enemy: City = _city(_b, _at(8, 4))
	var friendly: Unit = _add("warrior", _a, home.position + Vector2i(1, 0))
	var hostile: Unit = _add("warrior", _a, enemy.position + Vector2i(1, 0))
	var neutral: Unit = _add("warrior", _a, _at(5, 7))
	for unit: Unit in [friendly, hostile, neutral]:
		unit.health = 50
	Combat.heal(_state, _rules)
	assert_eq([friendly.health, neutral.health, hostile.health], [53, 52, 51])


func test_who_hears_about_an_attack() -> void:
	_shorten_sight("warrior")
	var archer: Unit = _add("archer", _a, _at(4, 4))
	_add("warrior", _a, archer.position + Vector2i(1, 0))
	var defender: Unit = _add("warrior", _b, archer.position + Vector2i(2, 0))
	_shorten_sight("archer")
	var events: Array[GameEvent] = _simulation.submit(
		AttackCommand.create(_a, archer.id, defender.position)
	).events
	var heard: Dictionary = {}
	for event: GameEvent in events:
		heard[event.audience] = event.data
	assert_true(heard[_a].has("from"))
	assert_false(heard[_b].has("from"), "the archer is out of their sight")


func test_the_controller_attacks_and_forecasts() -> void:
	var warrior: Unit = _add("warrior", _a, _at(4, 4))
	var enemy: Unit = _add("warrior", _b, _east(warrior.position))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	watch_signals(controller)
	controller.show_state(session.get_view(_a), _a)
	controller.click(warrior.position)
	map_view.hovered = enemy.position
	map_view.hover_changed.emit(enemy.position)
	assert_eq(get_signal_parameters(controller, "forecast_changed")[0],
			"Right-click to attack: deal 24-36, take 24-36")
	controller.order(enemy.position)
	assert_lt(enemy.health, 100)


func _shorten_sight(type_id: String) -> void:
	var short_sighted: UnitType = _rules.units[type_id].duplicate()
	short_sighted.sight = 1
	_rules.units[type_id] = short_sighted
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_a_winner_attacking_from_its_city_stays() -> void:
	var city: City = _city(_a, _at(4, 4))
	var attacker: Unit = _add("warrior", _a, city.position)
	var defender: Unit = _add("warrior", _b, _east(city.position))
	defender.health = 1
	assert_eq(_attack(attacker, defender.position), "")
	assert_null(_state.get_entity(defender.id))
	assert_eq(attacker.position, city.position)


func test_a_winner_attacking_from_a_fort_stays_whoever_owns_the_land() -> void:
	var land: City = _city(_b, _at(4, 4))
	var attacker: Unit = _add("warrior", _a, _east(land.position))
	_state.map.get_tile(attacker.position).improvement_id = "fort"
	var post: Vector2i = attacker.position
	var defender: Unit = _add("warrior", _b, _east(post))
	defender.health = 1
	_attack(attacker, defender.position)
	assert_null(_state.get_entity(defender.id))
	assert_eq(attacker.position, post)


func test_holding_a_post_applies_to_every_player() -> void:
	var attacker: Unit = _add("warrior", _b, _at(4, 4))
	_state.map.get_tile(attacker.position).improvement_id = "fort"
	var defender: Unit = _add("warrior", _a, _east(attacker.position))
	defender.health = 1
	TestTurns.end(_simulation, _a)
	assert_eq(_attack(attacker, defender.position), "")
	assert_null(_state.get_entity(defender.id))
	assert_eq(attacker.position, _at(4, 4))


func test_a_winner_attacking_from_an_ordinary_improvement_advances() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	_state.map.get_tile(attacker.position).improvement_id = "farm"
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	var hex: Vector2i = defender.position
	defender.health = 1
	_attack(attacker, hex)
	assert_eq(attacker.position, hex)


func test_a_civilian_left_on_a_won_hex_is_not_captured_from_a_post() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	_state.map.get_tile(attacker.position).improvement_id = "fort"
	var defender: Unit = _add("warrior", _b, _east(attacker.position))
	var settler: Unit = _add("settler", _b, defender.position)
	defender.health = 1
	_attack(attacker, defender.position)
	assert_null(_state.get_entity(defender.id))
	assert_eq(settler.owner_id, _b)


func test_a_lone_civilian_is_captured_without_leaving_the_post() -> void:
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	_state.map.get_tile(attacker.position).improvement_id = "fort"
	var settler: Unit = _add("settler", _b, _east(attacker.position))
	assert_eq(_attack(attacker, settler.position), "")
	assert_eq(settler.owner_id, _a)
	assert_eq(settler.position, _east(attacker.position))
	assert_eq(attacker.position, _at(4, 4))


func test_taking_a_city_from_a_post_moves_in() -> void:
	var city: City = _city(_b, _at(6, 4))
	var attacker: Unit = _add("warrior", _a, city.position - Vector2i(1, 0))
	_state.map.get_tile(attacker.position).improvement_id = "fort"
	city.health = 1
	_attack(attacker, city.position)
	assert_eq(city.owner_id, _a)
	assert_eq(attacker.position, city.position)


func _attack(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(AttackCommand.create(unit.owner_id, unit.id, hex)).error


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in [_a, _b]:
			TestTurns.end(_simulation, player_id)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _city(owner: int, hex: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, hex)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _east(hex: Vector2i) -> Vector2i:
	return Hex.neighbor(hex, 0)
