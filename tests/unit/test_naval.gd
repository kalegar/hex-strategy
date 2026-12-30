extends GutTest
## Naval units: galleys and triremes (issue #77).
##
## The ships are made here, so that tuning the game's ships does not break these
## tests.

const SAVE_PATH: String = "user://test_naval_save.json"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
## A's city, with water to the east of it.
var _port: City


func before_each() -> void:
	_rules = TestRules.load()
	_add_ship("galley", "Galley", 30, 10, 16, 2)
	_add_ship("trireme", "Trireme", 25, 20, 0, 0)
	# Land to the west, water to the east of column 6.
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G W W W W W W W")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_port = CityRules.found(_state, _rules, _a, _hex(6, 4))


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)


# The game's ships

func test_the_games_ships_are_data() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	var expected: Dictionary = {
		# Cost, strength, ranged strength, range: as the archer and warrior.
		"galley": [30, "archer"], "trireme": [25, "warrior"],
	}
	var meshes: ViewMeshes = ViewMeshes.load_default()
	for id: String in expected:
		assert_has(rules.units, id)
		if not rules.units.has(id):
			continue
		var ship: UnitType = rules.units[id]
		var like: UnitType = rules.units[expected[id][1]]
		assert_true(ship.naval, id)
		assert_eq(ship.unit_class, UnitType.UnitClass.MILITARY)
		assert_eq([ship.cost, ship.movement], [expected[id][0], 4], id)
		assert_eq(
			[ship.strength, ship.ranged_strength, ship.attack_range, ship.health],
			[like.strength, like.ranged_strength, like.attack_range, like.health], id
		)
		assert_eq(ship.requires_technology, "navigation" if id == "galley" else "sailing", id)
		assert_ne(meshes.path_of("unit/" + id), "", id + " has a mesh")


# Production

func test_only_a_coastal_city_can_build_ships() -> void:
	var inland: City = CityRules.found(_state, _rules, _a, _hex(1, 4))
	assert_true(CityRules.is_coastal(_state, _rules, _port.position))
	assert_false(CityRules.is_coastal(_state, _rules, inland.position))
	for id: String in ["galley", "trireme"]:
		assert_eq(_set_queue(_port, [id]), "", id)
		assert_string_contains(_set_queue(inland, ["warrior", id]), "coast", id)


func test_the_city_screen_offers_ships_only_on_the_coast() -> void:
	var inland: City = CityRules.found(_state, _rules, _a, _hex(1, 4))
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _port, _rules)
	await wait_process_frames(1)
	assert_not_null(_button(screen, "Galley"))
	screen.show_city(_state, inland, _rules)
	await wait_process_frames(1)
	assert_null(_button(screen, "Galley"))
	assert_null(_button(screen, "Trireme"))


func test_a_new_ship_appears_in_the_city_or_on_the_water_beside_it() -> void:
	var first: Unit = _build("galley")
	assert_eq(first.position, _port.position)
	var second: Unit = _build("trireme")
	assert_eq(second.position, _hex(7, 4))


func test_a_ship_waits_while_there_is_no_room() -> void:
	_add("warrior", _a, _port.position)
	_add("galley", _a, _hex(7, 4))
	_port.queue.assign(["trireme"])
	_port.production_stored = 25
	_next_turn()
	assert_eq(_port.queue, ["trireme"] as Array[String])
	assert_true(CityRules.is_waiting_for_room(_state, _rules, _port))


# Movement

func test_ships_move_on_water_and_cannot_enter_land() -> void:
	# Unexplored tiles count as open, so the shore has to be known.
	var known: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		known[hex] = true
	_state.explored[_a] = known
	var ship: Unit = _add("galley", _a, _hex(8, 4))
	var reach: Array[Vector2i] = Movement.search(_state, _rules, ship).destinations
	assert_has(reach, _hex(12, 4), "four tiles")
	assert_does_not_have(reach, _hex(13, 4))
	for hex: Vector2i in reach:
		assert_true(hex == _port.position or _is_water(hex), str(hex))


func test_land_units_cannot_enter_water() -> void:
	var warrior: Unit = _add("warrior", _a, _hex(6, 3))
	for hex: Vector2i in Movement.search(_state, _rules, warrior).destinations:
		assert_false(_is_water(hex), str(hex))


func test_a_ship_can_enter_its_owners_city_but_no_others() -> void:
	var ship: Unit = _add("galley", _a, _hex(8, 4))
	assert_eq(_move(ship, _port.position), "")
	assert_eq(ship.position, _port.position)
	var theirs: Unit = _add("galley", _b, _hex(8, 4))
	assert_does_not_have(Movement.search(_state, _rules, theirs).destinations, _port.position)


func test_a_ship_can_leave_port() -> void:
	var ship: Unit = _add("galley", _a, _port.position)
	assert_eq(_move(ship, _hex(9, 4)), "")


func test_one_military_unit_to_a_water_tile() -> void:
	var ship: Unit = _add("galley", _a, _hex(8, 4))
	_add("trireme", _a, _hex(10, 4))
	var reach: Array[Vector2i] = Movement.search(_state, _rules, ship).destinations
	assert_does_not_have(reach, _hex(10, 4))
	assert_has(reach, _hex(11, 4), "but can pass")


func test_a_queued_move_crosses_water() -> void:
	var ship: Unit = _add("galley", _a, _hex(7, 0))
	assert_eq(Movement.turns_to(_state, _rules, ship, _hex(13, 8)), 3)


# Zone of control

func test_an_enemy_ship_stops_a_ship_beside_it() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("trireme", _b, _hex(9, 3))
	var ship: Unit = _add("galley", _a, _hex(8, 4))
	var search: Movement.Search = Movement.search(_state, _rules, ship)
	assert_eq(search.remaining.get(_hex(9, 4)), 0.0)


func test_a_ship_in_port_exerts_control_on_the_water() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("trireme", _a, _port.position)
	var ship: Unit = _add("galley", _b, _hex(8, 4))
	assert_eq(Movement.search(_state, _rules, ship).remaining.get(_hex(7, 4)), 0.0)


func test_ships_do_not_control_land_and_land_units_do_not_control_water() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("trireme", _b, _hex(7, 1))
	var walker: Unit = _add("warrior", _a, _hex(5, 1))
	assert_eq(Movement.search(_state, _rules, walker).remaining.get(_hex(6, 1)), 1.0)
	_add("warrior", _b, _hex(6, 7))
	var ship: Unit = _add("galley", _a, _hex(9, 7))
	assert_eq(Movement.search(_state, _rules, ship).remaining.get(_hex(7, 7)), 2.0)


# Combat

func test_a_galley_fires_on_land_units_and_cities() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var galley: Unit = _add("galley", _b, _hex(7, 3))
	_add("warrior", _a, _hex(6, 2))
	assert_eq(_attack_problem(galley, _hex(6, 2)), "")
	assert_eq(_attack_problem(galley, _port.position), "")


func test_land_ranged_units_and_cities_fire_on_ships() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("galley", _b, _hex(7, 4))
	var archer: Unit = _add("archer", _a, _hex(6, 3))
	assert_eq(_attack_problem(archer, _hex(7, 4)), "")
	assert_has(Combat.city_targets(_state, _rules, _port), _hex(7, 4))


func test_melee_does_not_cross_the_shore() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var trireme: Unit = _add("trireme", _b, _hex(7, 3))
	var warrior: Unit = _add("warrior", _a, _hex(6, 3))
	assert_ne(_attack_problem(trireme, warrior.position), "")
	assert_ne(_attack_problem(warrior, trireme.position), "")
	assert_does_not_have(Combat.targets(_state, _rules, warrior), trireme.position)


func test_triremes_fight_ships() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var mine: Unit = _add("trireme", _a, _hex(9, 4))
	var theirs: Unit = _add("galley", _b, _hex(10, 4))
	theirs.health = 1
	assert_eq(_simulation.submit(AttackCommand.create(_a, mine.id, theirs.position)).error, "")
	assert_null(_state.get_entity(theirs.id))
	assert_eq(mine.position, _hex(10, 4))


func test_a_trireme_captures_a_coastal_city_from_the_water() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var trireme: Unit = _add("trireme", _b, _hex(7, 4))
	_port.health = 1
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_b, trireme.id, _port.position)
	)
	assert_eq(result.error, "")
	assert_eq(_port.owner_id, _b)
	assert_eq(trireme.position, _port.position)


func test_a_ship_in_a_city_defends_it_and_falls_with_it() -> void:
	var empty: float = Combat.city_strength(_state, _rules, _port)
	var ship: Unit = _add("trireme", _a, _port.position)
	assert_gt(Combat.city_strength(_state, _rules, _port), empty)
	_state.diplomacy.declare_war(_a, _b)
	var warrior: Unit = _add("warrior", _b, _hex(5, 4))
	_port.health = 1
	assert_eq(_simulation.submit(AttackCommand.create(_b, warrior.id, _port.position)).error, "")
	assert_eq(_port.owner_id, _b)
	assert_null(_state.get_entity(ship.id))


# Upkeep, healing and saving

func test_ships_count_toward_upkeep() -> void:
	_add("galley", _a, _hex(9, 4))
	_add("trireme", _a, _hex(10, 4))
	assert_eq(Economy.military_units(_state, _rules, _a).size(), 2)


func test_ships_heal_only_in_their_owners_territory() -> void:
	var home: Unit = _add("galley", _a, _hex(7, 4))
	var away: Unit = _add("trireme", _a, _hex(12, 1))
	var visitor: Unit = _add("trireme", _b, _hex(7, 3))
	assert_eq(_state.owner_of(home.position), _a)
	assert_eq(_state.owner_of(away.position), 0)
	for ship: Unit in [home, away, visitor]:
		ship.health = 50
	_next_turn()
	assert_eq(home.health, 50 + _rules.combat.healing_friendly)
	assert_eq(away.health, 50, "not in neutral water")
	_state.claim(visitor.position, _a, _port.id)
	assert_eq(visitor.health, 50, "not in another player's water")
	_state.diplomacy.declare_war(_a, _b)
	_next_turn()
	assert_eq(visitor.health, 50, "nor in an enemy's")


func test_ships_are_saved_and_loaded() -> void:
	var ship: Unit = _add("galley", _a, _hex(9, 4))
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var result: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(result.error, "")
	if result.state != null:
		var loaded: Unit = result.state.get_entity(ship.id) as Unit
		assert_eq([loaded.type_id, loaded.position], ["galley", ship.position])


# Helpers

func _add_ship(
	id: String, title: String, cost: int, strength: int, ranged: int, reach: int
) -> void:
	var ship: UnitType = UnitType.new()
	ship.id = id
	ship.name = title
	ship.symbol = title.left(2)
	ship.naval = true
	ship.cost = cost
	ship.movement = 4
	ship.strength = strength
	ship.ranged_strength = ranged
	ship.attack_range = reach
	_rules.units[id] = ship


func _hex(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _is_water(hex: Vector2i) -> bool:
	return _state.map.get_tile(hex).terrain_id == "water"


## Adds a unit, and lets everyone see what that changes.
func _add(type_id: String, player_id: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], player_id, hex)
	_state.add_entity(unit)
	for id: int in _state.players:
		Visibility.reveal(_state, _rules, id)
	return unit


func _move(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(MoveUnitCommand.create(unit.owner_id, unit.id, hex)).error


func _attack_problem(unit: Unit, hex: Vector2i) -> String:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, unit.owner_id)
	# What is being tested is who can hit what, not who can see it.
	visible[hex] = true
	return Combat.check(_state, _rules, unit, hex, visible)


func _set_queue(city: City, items: Array[String]) -> String:
	return _simulation.submit(SetProductionCommand.create(city.owner_id, city.id, items)).error


## Finishes one unit in the port and returns it.
func _build(type_id: String) -> Unit:
	_port.queue.assign([type_id])
	_port.production_stored = _rules.units[type_id].cost
	var before: Array = _state.entities.keys()
	_next_turn()
	for id: int in _state.entities:
		if not before.has(id) and _state.entities[id] is Unit:
			return _state.entities[id]
	fail_test("no %s was built" % type_id)
	return Unit.new()


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			var result: CommandResult = TestTurns.end(_simulation, player_id)
			assert_eq(result.error, "")
			if not result.is_ok():
				return


func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null
