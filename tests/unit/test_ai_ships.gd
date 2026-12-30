extends GutTest
## An AI builds ships, fights with them and guards its coasts (#117).

var _rules: Ruleset
var _state: GameState


func before_each() -> void:
	_rules = TestRules.load()
	_rules.ai.explorers = 0
	_rules.embark.enabled = true
	_add_ship("galley", 10, 16, 2)
	_add_ship("trireme", 20, 0, 0)
	_rules.ai.fleet.assign(["galley", "galley", "trireme"])


func test_a_coastal_city_builds_a_galley_against_a_coastal_enemy() -> void:
	var city: City = _coasts()
	_war()

	assert_has(_production(city), "galley")


func test_no_ship_is_built_at_peace() -> void:
	var city: City = _coasts()

	assert_does_not_have(_production(city), "galley")


func test_no_ship_is_built_inland() -> void:
	_coasts()
	var inland: City = _city(2, 2, 2)
	_war()

	assert_does_not_have(_production(inland), "galley")


func test_no_ship_is_built_for_a_coast_it_cannot_sail_to() -> void:
	# Two lakes, with land between.
	_new_map([
		"G G G G G G G G G G G G",
		"G W W W G G G G W W W G",
		"G G G G G G G G G G G G",
	])
	var city: City = _city(2, 2, 2)
	_city(1, 9, 2)
	_war()

	assert_does_not_have(_production(city), "galley")


func test_a_city_builds_a_ship_against_units_off_its_coast() -> void:
	var city: City = _coasts(false)
	_unit(1, "warrior", 5, 5)
	_war()

	assert_has(_production(city), "galley")


func test_it_builds_a_trireme_while_it_cannot_yet_build_a_galley() -> void:
	var later: TechnologyType = TechnologyType.new()
	later.id = "later"
	later.name = "Later"
	later.cost = 60
	_rules.technologies["later"] = later
	_rules.units["galley"].requires_technology = "later"
	var city: City = _coasts()
	_war()

	var wanted: Array[String] = _production(city)
	assert_has(wanted, "trireme")
	assert_does_not_have(wanted, "galley")


func test_a_trireme_follows_two_galleys_and_then_no_more() -> void:
	var city: City = _coasts()
	_war()
	_unit(2, "galley", 3, 5)
	_unit(2, "galley", 4, 5)

	var wanted: Array[String] = _production(city)
	assert_has(wanted, "trireme")
	assert_does_not_have(wanted, "galley")

	_unit(2, "trireme", 5, 5)
	wanted = _production(city)
	assert_does_not_have(wanted, "trireme")


func test_ships_count_toward_what_it_can_pay_for() -> void:
	var city: City = _coasts()
	_war()
	_unit(2, "galley", 3, 5)
	# The guard and the galley are free, and nothing more can be paid for.
	_rules.economy.free_military_units = 2
	_rules.economy.military_upkeep = 1000

	var wanted: Array[String] = _production(city)
	assert_does_not_have(wanted, "galley")
	assert_does_not_have(wanted, "warrior")


func test_a_galley_fires_on_an_enemy_ship() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 4, 5)
	var foe: Unit = _unit(1, "trireme", 6, 5)

	_assert_attacks(galley, foe.position)


func test_a_ship_fires_on_an_embarked_unit() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 4, 5)
	var foe: Unit = _unit(1, "warrior", 6, 5)

	_assert_attacks(galley, foe.position)


func test_a_ship_sails_for_a_coastal_enemy_city() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 4, 4)

	_assert_nearer(galley, _at(16, 3))


func test_a_ship_sails_for_another_city_when_the_nearest_is_out_of_reach() -> void:
	# A lake by the nearer enemy city, and the sea by the farther one.
	_new_map([
		"G G G G G G G G G G G G G G G G",
		"G W W G G G G G G G G G G G G G",
		"G G G G G G G G G G G G G G G G",
		"G G G G G G G G G G G G G G G G",
		"W W W W W W W W W W W W W W W W",
		"W W W W W W W W W W W W W W W W",
	])
	_city(2, 7, 3)
	_city(1, 3, 1)
	_city(1, 14, 3)
	_war()
	var galley: Unit = _unit(2, "galley", 7, 4)

	_assert_nearer(galley, _at(14, 3))


func test_a_ship_goes_first_for_an_enemy_off_its_own_coast() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 9, 6)
	var foe: Unit = _unit(1, "galley", 3, 6)

	_assert_nearer(galley, foe.position)


func test_a_badly_damaged_ship_returns_to_home_waters() -> void:
	var city: City = _coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 10, 5)
	galley.health = 30

	_assert_nearer(galley, city.position)


func test_a_ship_in_home_waters_rests_until_it_is_well() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 3, 4)
	galley.health = 79

	assert_eq(AiShips.sail(_view(), _rules, 2), [] as Array[Command])


func test_a_ship_with_no_enemy_to_sail_for_comes_home() -> void:
	var city: City = _coasts()
	var galley: Unit = _unit(2, "galley", 10, 5)

	_assert_nearer(galley, city.position)


func test_a_ship_covers_an_embarked_settler() -> void:
	_coasts()
	_war()
	_unit(2, "galley", 6, 5)
	var settler: Unit = _unit(2, "settler", 8, 6)

	_assert_sails_to(settler.position)


func test_a_ship_makes_its_way_to_a_unit_far_off() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 11, 4)
	var soldier: Unit = _unit(2, "warrior", 3, 8)

	_assert_nearer(galley, soldier.position)


func test_a_settler_is_escorted_before_a_soldier() -> void:
	_coasts()
	_war()
	_unit(2, "galley", 7, 5)
	_unit(2, "warrior", 6, 5)
	var settler: Unit = _unit(2, "settler", 9, 6)

	_assert_sails_to(settler.position)


func test_each_embarked_unit_gets_a_ship_of_its_own() -> void:
	_coasts()
	_war()
	_unit(2, "galley", 7, 5)
	_unit(2, "galley", 8, 5)
	var first: Unit = _unit(2, "warrior", 6, 6)
	var second: Unit = _unit(2, "warrior", 9, 6)

	var covered: Array[Vector2i] = []
	var view: GameState = _view()
	for i: int in 2:
		for command: Command in AiShips.sail(view, _rules, 2):
			var move: MoveUnitCommand = command as MoveUnitCommand
			covered.append(move.destination)
			var ship: Unit = view.get_entity(move.unit_id) as Unit
			ship.position = move.destination
			ship.moves_left = 0
	covered.sort()
	var expected: Array[Vector2i] = [first.position, second.position]
	expected.sort()
	assert_eq(covered, expected)


func test_an_escort_stays_with_its_unit() -> void:
	_coasts()
	_war()
	_unit(2, "galley", 8, 6)
	_unit(2, "warrior", 8, 6)

	assert_eq(AiShips.sail(_view(), _rules, 2), [] as Array[Command])


func test_no_ship_escorts_at_peace() -> void:
	var city: City = _coasts()
	var galley: Unit = _unit(2, "galley", 8, 5)
	_unit(2, "settler", 12, 7)

	_assert_nearer(galley, city.position)


func test_raiders_come_before_escorting() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 8, 6)
	var foe: Unit = _unit(1, "galley", 3, 6)
	_unit(2, "warrior", 12, 7)

	_assert_nearer(galley, foe.position)


func test_a_badly_damaged_ship_does_not_escort() -> void:
	var city: City = _coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 9, 5)
	galley.health = 30
	_unit(2, "warrior", 12, 7)

	_assert_nearer(galley, city.position)


func test_an_escort_keeps_up_over_a_turn() -> void:
	_coasts()
	_war()
	var galley: Unit = _unit(2, "galley", 7, 7)
	var settler: Unit = _unit(2, "settler", 9, 8)
	var from: Vector2i = settler.position

	_play_turn()

	assert_ne(settler.position, from, "the settler has moved on")
	assert_eq(galley.position, settler.position, "and the ship with it")


## As with what to research, so that a mod may leave a ship out.
func test_a_fleet_entry_that_is_no_ship_is_passed_over() -> void:
	var city: City = _coasts()
	_war()
	_rules.ai.fleet.assign(["warrior", "no_such_ship", "galley"])

	assert_has(_production(city), "galley")
	assert_eq(_rules.check(), [] as Array[String])


func test_the_game_has_a_fleet() -> void:
	assert_false(Ruleset.load_from("res://data/").ai.fleet.is_empty())


## One sea with the AI's city on its north shore, guarded, and, if asked for, an
## enemy city there too, far along.
func _coasts(with_enemy: bool = true) -> City:
	var rows: Array[String] = []
	for row: int in 9:
		var letter: String = "G" if row < 4 else "W"
		rows.append(" ".join(range(20).map(func(_column: int) -> String: return letter)))
	_new_map(rows)
	var city: City = _city(2, 3, 3)
	_unit(2, "warrior", 3, 3)
	if with_enemy:
		_city(1, 16, 3)
	return city


func _new_map(rows: Array) -> void:
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)


func _war() -> void:
	_state.diplomacy.declare_war(1, 2)


func _add_ship(id: String, strength: int, ranged: int, reach: int) -> void:
	var ship: UnitType = _rules.units["warrior"].duplicate(true)
	ship.id = id
	ship.name = id.capitalize()
	ship.naval = true
	ship.movement = 4
	ship.strength = strength
	ship.ranged_strength = ranged
	ship.attack_range = reach
	ship.requires_technology = ""
	_rules.units[id] = ship


## The AI's view, having explored the whole map and seeing all on it.
func _view() -> GameState:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.memory_of(2).record(_state, all)
	_state.explored.get_or_add(2, {}).merge(all)
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2, all), GameTypes.entities())


func _production(city: City) -> Array[String]:
	var view: GameState = _view()
	var result: Array[String] = []
	for command: Command in AiCities.production(view, _rules, 2, view.get_entity(city.id) as City):
		result.append((command as SetProductionCommand).queue[0])
	return result


func _assert_attacks(ship: Unit, hex: Vector2i) -> void:
	var attacks: Array[Command] = AiWar.attacks(_view(), _rules, 2)
	var found: bool = attacks.any(func(command: Command) -> bool:
		var attack: AttackCommand = command as AttackCommand
		return attack.unit_id == ship.id and attack.target == hex
	)
	assert_true(found, "the ship attacks")


func _assert_nearer(ship: Unit, goal: Vector2i) -> void:
	var view: GameState = _view()
	var moves: Array[Command] = AiShips.sail(view, _rules, 2)
	assert_eq(moves.size(), 1, "it sails")
	if moves.size() != 1:
		return
	var move: MoveUnitCommand = moves[0] as MoveUnitCommand
	assert_eq(move.unit_id, ship.id)
	assert_eq(move.validate(view, _rules), "")
	assert_lt(_state.map.distance(move.destination, goal), _state.map.distance(ship.position, goal))


## Carries out the AI's turn, as a session would.
func _play_turn() -> void:
	var simulation: Simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	TestTurns.end(simulation, 1)
	Visibility.reveal(_state, _rules, 2)
	var ai: AiPlayer = AiPlayer.new()
	var turn: int = _state.turn
	for i: int in 50:
		var done: bool = true
		for command: Command in ai.commands(_view(), _rules, 2):
			if simulation.submit(command).is_ok():
				done = command is EndTurnCommand
				break
		if done or _state.turn != turn:
			return


func _assert_sails_to(hex: Vector2i) -> void:
	var moves: Array[Command] = AiShips.sail(_view(), _rules, 2)
	assert_eq(moves.size(), 1, "it sails")
	if moves.size() == 1:
		assert_eq((moves[0] as MoveUnitCommand).destination, hex)


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
