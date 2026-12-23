extends GutTest
## Land units crossing water (issue #78).

const SAVE_PATH: String = "user://test_embark_save.json"
const SETTINGS_PATH: String = "user://test_embark.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	_rules.embark.enabled = true
	_add_ship("galley", 30, 10, 16, 2)
	_add_ship("trireme", 25, 20, 0, 0)
	# Land, four tiles of water from column 4, then land.
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G W W W W G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_know_the_map()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	DirAccess.remove_absolute(SETTINGS_PATH)


# Data

func test_the_numbers_are_data() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_true(rules.embark.enabled)
	assert_eq(rules.embark.requires_technology, "sailing")
	assert_eq([rules.embark.movement, rules.embark.strength, rules.embark.landing_penalty], [2, 5, 30])
	for id: String in ["galley", "trireme"]:
		assert_lt(rules.embark.movement, rules.units[id].movement, "slower than " + id)
	assert_has(Research.unlocks(rules, "sailing"), "Embarking")


func test_embarking_needs_its_technology() -> void:
	var sailing: TechnologyType = TechnologyType.new()
	sailing.id = "sailing"
	sailing.name = "Sailing"
	sailing.cost = 30
	_rules.technologies["sailing"] = sailing
	_rules.embark.requires_technology = "sailing"
	var warrior: Unit = _add("warrior", _a, _hex(3, 4))
	assert_ne(_move(warrior, _hex(4, 4)), "")
	_state.players[_a].researched.append("sailing")
	assert_eq(_move(warrior, _hex(4, 4)), "")


# Moving

func test_land_units_of_both_classes_can_go_to_sea_and_come_back() -> void:
	for type_id: String in ["warrior", "worker"]:
		var unit: Unit = _add(type_id, _a, _hex(3, 4))
		assert_eq(_move(unit, _hex(4, 4)), "", type_id)
		assert_true(Embarking.is_embarked(_state, _rules, unit))
		_next_turn()
		assert_eq(_move(unit, _hex(3, 4)), "", type_id)
		assert_false(Embarking.is_embarked(_state, _rules, unit))
		_state.remove_entity(unit.id)


func test_embarking_and_disembarking_use_up_the_movement() -> void:
	var scout: Unit = _add("scout", _a, _hex(3, 4))
	var reach: Array[Vector2i] = Movement.search(_state, _rules, scout).destinations
	assert_has(reach, _hex(4, 4))
	assert_does_not_have(reach, _hex(5, 4), "nothing left after embarking")
	_move(scout, _hex(4, 4))
	assert_eq(scout.moves_left, 0.0)
	_next_turn()
	assert_eq(_move(scout, _hex(3, 4)), "")
	assert_eq(scout.moves_left, 0.0)


func test_embarked_units_move_at_their_own_speed() -> void:
	var scout: Unit = _add("scout", _a, _hex(4, 4))
	_next_turn()
	assert_eq(scout.moves_left, 2.0, "not the scout's four")
	var reach: Array[Vector2i] = Movement.search(_state, _rules, scout).destinations
	assert_has(reach, _hex(6, 4))
	assert_does_not_have(reach, _hex(7, 4))


func test_pathfinding_and_queued_moves_cross_water() -> void:
	var warrior: Unit = _add("warrior", _a, _hex(3, 4))
	assert_eq(Movement.turns_to(_state, _rules, warrior, _hex(8, 4)), 3)
	assert_eq(
		_simulation.submit(QueueMoveCommand.create(_a, warrior.id, _hex(8, 4))).error, ""
	)
	_next_turn()
	_next_turn()
	_next_turn()
	assert_eq(warrior.position, _hex(8, 4))


func test_a_unit_does_not_embark_onto_water_it_did_not_know_about() -> void:
	var warrior: Unit = _add("warrior", _a, _hex(3, 4))
	_state.explored[_a].erase(_hex(4, 4))
	var path: Array[Vector2i] = [_hex(4, 4)]
	assert_eq(Movement.follow(_state, _rules, warrior, path), [] as Array[Vector2i])
	assert_eq(warrior.position, _hex(3, 4))


func test_embarked_units_cannot_build_or_found_cities() -> void:
	var worker: Unit = _add("worker", _a, _hex(4, 2))
	var settler: Unit = _add("settler", _a, _hex(5, 6))
	assert_ne(_simulation.submit(BuildCommand.create(_a, worker.id, "road")).error, "")
	assert_ne(_simulation.submit(FoundCityCommand.create(_a, settler.id)).error, "")


func test_new_units_do_not_appear_on_the_water() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _hex(3, 4))
	var land: Array[Vector2i] = [city.position]
	land.append_array(Hex.neighbors(city.position))
	for hex: Vector2i in land:
		if not _is_water(hex):
			_add("warrior", _a, hex)
	assert_null(Placement.free_hex(_state, _rules, _rules.units["warrior"], _a, city.position))


# Stacking and escorts

func test_a_water_tile_holds_a_ship_and_an_embarked_unit() -> void:
	_add("trireme", _a, _hex(5, 4))
	var warrior: Unit = _add("warrior", _a, _hex(4, 4))
	assert_eq(_move(warrior, _hex(5, 4)), "")
	var other: Unit = _add("warrior", _a, _hex(4, 5))
	assert_does_not_have(Movement.search(_state, _rules, other).destinations, _hex(5, 4))
	var ship: Unit = _add("galley", _a, _hex(6, 4))
	assert_does_not_have(Movement.search(_state, _rules, ship).destinations, _hex(5, 4))


func test_a_port_still_holds_only_one_military_unit() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _hex(3, 4))
	_add("warrior", _a, city.position)
	var ship: Unit = _add("galley", _a, _hex(4, 4))
	assert_does_not_have(Movement.search(_state, _rules, ship).destinations, city.position)


func test_a_ship_shields_the_unit_it_shares_a_tile_with() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var warrior: Unit = _add("warrior", _a, _hex(5, 4))
	var ship: Unit = _add("galley", _a, _hex(5, 4))
	var enemy: Unit = _add("trireme", _b, _hex(6, 4))
	assert_eq(Combat.target_at(_state, _rules, _hex(5, 4)), ship)
	ship.health = 1
	assert_eq(_attack(enemy, _hex(5, 4)), "")
	assert_null(_state.get_entity(ship.id))
	assert_not_null(_state.get_entity(warrior.id))
	assert_eq(enemy.position, _hex(6, 4), "the tile is still held")
	assert_eq(Combat.target_at(_state, _rules, _hex(5, 4)), warrior)


func test_a_ship_captures_an_embarked_civilian() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var worker: Unit = _add("worker", _a, _hex(5, 4))
	var enemy: Unit = _add("trireme", _b, _hex(6, 4))
	assert_eq(_attack(enemy, _hex(5, 4)), "")
	assert_eq(worker.owner_id, _b)


# Combat

func test_embarked_units_cannot_attack_at_sea() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var warrior: Unit = _add("warrior", _a, _hex(5, 4))
	var archer: Unit = _add("archer", _a, _hex(4, 2))
	_add("galley", _b, _hex(6, 4))
	_add("warrior", _b, _hex(3, 2))
	assert_ne(_attack_problem(warrior, _hex(6, 4)), "")
	assert_ne(_attack_problem(archer, _hex(3, 2)), "", "no landing attack for ranged units")


func test_who_can_attack_an_embarked_unit() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var city: City = CityRules.found(_state, _rules, _a, _hex(3, 4))
	var target: Vector2i = _hex(4, 4)
	_add("warrior", _b, target)
	assert_ne(_attack_problem(_add("warrior", _a, _hex(3, 5)), target), "", "land melee")
	assert_eq(_attack_problem(_add("archer", _a, _hex(3, 3)), target), "")
	assert_eq(_attack_problem(_add("trireme", _a, _hex(5, 4)), target), "")
	assert_eq(_attack_problem(_add("galley", _a, _hex(5, 3)), target), "")
	assert_has(Combat.city_targets(_state, _rules, city), target)


func test_an_embarked_unit_defends_weakly_and_does_not_hit_back() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var trireme: Unit = _add("trireme", _a, _hex(5, 4))
	var victim: Unit = _add("warrior", _b, _hex(6, 4))
	var forecast: Combat.Forecast = Combat.forecast(_state, _rules, trireme, victim.position)
	assert_eq(forecast.taken_max, 0)
	assert_eq(forecast.dealt_max, Combat.damage(_rules, 20.0, 5.0, _rules.combat.max_factor))
	_attack(trireme, victim.position)
	assert_eq(trireme.health, 100)


func test_a_landing_attack_does_less_damage() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var defender: Unit = _add("warrior", _b, _hex(3, 4))
	var ashore: Unit = _add("warrior", _a, _hex(2, 4))
	var aboard: Unit = _add("warrior", _a, _hex(4, 4))
	var usual: Combat.Forecast = Combat.forecast(_state, _rules, ashore, defender.position)
	var landing: Combat.Forecast = Combat.forecast(_state, _rules, aboard, defender.position)
	assert_eq(landing.dealt_max, roundi(usual.dealt_max * 0.7))
	assert_eq(landing.taken_max, usual.taken_max, "the defender strikes back as ever")
	assert_string_contains(SelectionController.describe_forecast(landing), "30%")
	assert_false(SelectionController.describe_forecast(usual).contains("%"))


func test_a_landing_attack_that_fails_stays_at_sea() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var defender: Unit = _add("warrior", _b, _hex(3, 4))
	var aboard: Unit = _add("warrior", _a, _hex(4, 4))
	assert_eq(_attack(aboard, defender.position), "")
	assert_eq(aboard.position, _hex(4, 4))
	assert_eq(aboard.moves_left, 0.0)


func test_a_landing_attack_that_wins_goes_ashore() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var defender: Unit = _add("warrior", _b, _hex(3, 4))
	defender.health = 1
	var aboard: Unit = _add("warrior", _a, _hex(4, 4))
	assert_eq(_attack(aboard, defender.position), "")
	assert_eq(aboard.position, _hex(3, 4))
	assert_eq(aboard.moves_left, 0.0)


func test_a_landing_attack_can_take_a_city() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var city: City = CityRules.found(_state, _rules, _b, _hex(3, 4))
	city.health = 1
	var aboard: Unit = _add("warrior", _a, _hex(4, 4))
	assert_eq(_attack(aboard, city.position), "")
	assert_eq(city.owner_id, _a)
	assert_eq(aboard.position, city.position)


func test_embarked_units_exert_no_control() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("warrior", _b, _hex(4, 4))
	var scout: Unit = _add("scout", _a, _hex(3, 2))
	assert_gt(Movement.search(_state, _rules, scout).remaining.get(_hex(3, 3), 0.0), 0.0)


# Healing and orders

func test_embarked_units_heal_only_in_their_own_waters() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _hex(3, 4))
	var home: Unit = _add("warrior", _a, _hex(4, 4))
	var away: Unit = _add("warrior", _a, _hex(6, 1))
	assert_eq(_state.owner_of(home.position), city.owner_id)
	home.health = 50
	away.health = 50
	_next_turn()
	assert_eq(home.health, 50 + _rules.combat.healing_friendly)
	assert_eq(away.health, 50)


func test_embarked_units_sleep_and_watch_but_do_not_dig_in() -> void:
	var warrior: Unit = _add("warrior", _a, _hex(5, 4))
	assert_ne(_order(warrior, Unit.Order.FORTIFY), "")
	assert_eq(_order(warrior, Unit.Order.SLEEP), "")
	assert_eq(_order(warrior, Unit.Order.ALERT), "")
	assert_false(warrior.fortified)


# What is shown

func test_embarked_units_are_marked_in_the_panels() -> void:
	var scout: Unit = _add("scout", _a, _hex(5, 4))
	scout.moves_left = 2.0
	assert_string_contains(TilePanel.describe_unit(scout, _state, _rules), "embarked")
	assert_string_contains(TilePanel.describe_unit(scout, _state, _rules), "Moves 2/2")
	var panel: UnitPanel = add_child_autofree(UnitPanel.new())
	panel.show_unit(scout, _rules, null, {}, _state.map.get_tile(scout.position))
	var labels: PackedStringArray = []
	for node: Node in panel.find_children("*", "Label", true, false):
		labels.append((node as Label).text)
	assert_string_contains("\n".join(labels), "embarked")
	assert_string_contains("\n".join(labels), "Moves 2/2")


func test_every_unit_on_a_water_tile_can_be_selected() -> void:
	var here: Vector2i = _hex(5, 4)
	var ids: Array[int] = []
	for type_id: String in ["worker", "warrior", "galley"]:
		ids.append(_add(type_id, _a, here).id)
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)
	var picked: Array[int] = []
	for i: int in 3:
		controller.click(here)
		picked.append(controller.selected_id)
	assert_eq(picked, [ids[2], ids[1], ids[0]] as Array[int], "ship, embarked unit, civilian")


func test_units_sharing_a_tile_are_drawn_apart() -> void:
	var here: Vector2i = _hex(5, 4)
	for type_id: String in ["worker", "warrior", "galley"]:
		_add(type_id, _a, here)
	var order: Array = UnitLayer.stack(_state, _rules, here).map(
		func(unit: Unit) -> String: return unit.type_id
	)
	assert_eq(order, ["galley", "warrior", "worker"])


func test_both_views_show_a_unit_as_embarked() -> void:
	assert_ne(ViewMeshes.load_default().path_of("embarked"), "")
	var aboard: Unit = _add("warrior", _a, _hex(5, 4))
	var ashore: Unit = _add("warrior", _a, _hex(2, 4))
	assert_true(UnitLayer.looks_embarked(_state, _rules, aboard))
	assert_false(UnitLayer.looks_embarked(_state, _rules, ashore))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.catalog = _rules.terrain
	map_view.show_map(_state.map)
	map_view.units.show_units(_state, _rules, map_view.layout)
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	solid.follow(map_view, camera)
	solid.set_active(true)
	map_view.announce_world()
	await wait_process_frames(2)
	assert_not_null(solid.unit_node(aboard.id).get_node_or_null("Embarked"))
	assert_null(solid.unit_node(ashore.id).get_node_or_null("Embarked"))


func test_an_embarked_unit_is_saved_and_loaded() -> void:
	var warrior: Unit = _add("warrior", _a, _hex(5, 4))
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var result: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(result.error, "")
	if result.state != null:
		var loaded: Unit = result.state.get_entity(warrior.id) as Unit
		assert_true(Embarking.is_embarked(result.state, _rules, loaded))


func test_capturing_the_last_settler_under_a_ship_eliminates_its_owner() -> void:
	var ship: Unit = _add("galley", _b, _hex(5, 4))
	ship.health = 1
	var settler: Unit = _add("settler", _b, ship.position)
	var army: Unit = _add("warrior", _b, _hex(10, 4))
	var raider: Unit = _add("trireme", _a, _hex(4, 4))
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_attack(raider, ship.position), "")
	assert_eq(settler.owner_id, _a, "captured")
	assert_true(_state.players[_b].eliminated)
	assert_null(_state.get_entity(army.id))
	assert_eq(_state.winner, _a)


# Helpers

func _add_ship(id: String, cost: int, strength: int, ranged: int, reach: int) -> void:
	var ship: UnitType = UnitType.new()
	ship.id = id
	ship.name = id.capitalize()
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


## Both players have explored everything, so that shores are known.
func _know_the_map() -> void:
	for id: int in _state.players:
		var known: Dictionary[Vector2i, bool] = {}
		for hex: Vector2i in _state.map.tiles:
			known[hex] = true
		_state.explored[id] = known
		_state.memory_of(id).record(_state, known)


func _add(type_id: String, player_id: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], player_id, hex)
	_state.add_entity(unit)
	for id: int in _state.players:
		Visibility.reveal(_state, _rules, id)
	return unit


func _move(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(MoveUnitCommand.create(unit.owner_id, unit.id, hex)).error


func _attack(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(AttackCommand.create(unit.owner_id, unit.id, hex)).error


func _attack_problem(unit: Unit, hex: Vector2i) -> String:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, unit.owner_id)
	visible[hex] = true
	return Combat.check(_state, _rules, unit, hex, visible)


func _order(unit: Unit, order: Unit.Order) -> String:
	return _simulation.submit(SetOrderCommand.create(unit.owner_id, unit.id, order)).error


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			var result: CommandResult = TestTurns.end(_simulation, player_id)
			assert_eq(result.error, "")
			if not result.is_ok():
				return
