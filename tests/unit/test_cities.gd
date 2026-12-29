extends GutTest

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_founding_uses_the_settler_and_claims_the_surrounding_tiles() -> void:
	var settler: Unit = _add("settler", _a, _at(3, 4))
	var result: CommandResult = _simulation.submit(FoundCityCommand.create(_a, settler.id))
	assert_eq(result.error, "")
	assert_null(_state.get_entity(settler.id))
	var city: City = _state.city_at(_at(3, 4))
	assert_eq(city.owner_id, _a)
	assert_eq(city.population, 1)
	assert_eq(city.worked.size(), 1)
	assert_eq(_state.tiles_of_city(city.id).size(), 7)
	assert_eq(result.events[0].audience, _a)


func test_only_settlers_with_movement_can_found() -> void:
	var warrior: Unit = _add("warrior", _a, _at(3, 4))
	var settler: Unit = _add("settler", _a, _at(3, 4))
	assert_eq(_found(_a, warrior), "This unit cannot found cities")
	settler.moves_left = 0
	assert_eq(_found(_a, settler), "The unit has no movement left")
	assert_eq(_found(_b, settler), "No such unit")


func test_cities_keep_their_distance() -> void:
	_city(_a, _at(3, 4))
	var near: Unit = _add("settler", _a, _at(6, 4))
	assert_eq(_found(_a, near), "Too close to another city")
	near.position = _at(7, 4)
	assert_eq(_found(_a, near), "")


func test_no_founding_in_another_players_land() -> void:
	_city(_a, _at(3, 4))
	var settler: Unit = _add("settler", _b, _at(4, 4))
	assert_eq(_found(_b, settler), "This land belongs to another player")


func test_an_unseen_city_stops_founding_at_the_cost_of_the_turn() -> void:
	# Mountains hide the city from the settler, three tiles away.
	var city_hex: Vector2i = _at(3, 4)
	var settler_hex: Vector2i = city_hex + Vector2i(3, 0)
	_state.map.tiles[city_hex + Vector2i(2, 0)] = Tile.new("mountain")
	_city(_b, city_hex)
	var settler: Unit = _add("settler", _a, settler_hex)
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(city_hex))

	var result: CommandResult = _simulation.submit(FoundCityCommand.create(_a, settler.id))

	assert_eq(result.error, "")
	assert_eq(result.events[0].type, "city_blocked")
	assert_not_null(_state.get_entity(settler.id))
	assert_eq(settler.moves_left, 0.0)
	assert_eq(_state.cities().size(), 1)


func test_a_remembered_city_stops_founding_without_costing_the_turn() -> void:
	var city: City = _city(_b, _at(3, 4))
	var settler: Unit = _add("settler", _a, city.position + Vector2i(3, 0))
	# The settler saw the city, then it fell out of sight behind mountains.
	_state.memory_of(_a).record(_state, {city.position: true})
	_state.map.tiles[city.position + Vector2i(2, 0)] = Tile.new("mountain")
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(city.position))
	var moves: float = settler.moves_left

	assert_eq(_found(_a, settler), "Too close to another city")
	var result: CommandResult = _simulation.submit(FoundCityCommand.create(_a, settler.id))

	assert_eq(result.error, "Too close to another city")
	assert_eq(settler.moves_left, moves)
	assert_not_null(_state.get_entity(settler.id))


func test_the_button_check_counts_a_remembered_city() -> void:
	var city: City = _city(_b, _at(3, 4))
	var settler: Unit = _add("settler", _a, city.position + Vector2i(3, 0))
	_state.memory_of(_a).record(_state, {city.position: true})
	_state.map.tiles[city.position + Vector2i(2, 0)] = Tile.new("mountain")
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
	assert_eq(FoundCityCommand.check(_state, _rules, settler, visible), "Too close to another city")


func test_the_button_check_ignores_a_city_never_seen() -> void:
	var city: City = _city(_b, _at(3, 4))
	var settler: Unit = _add("settler", _a, city.position + Vector2i(3, 0))
	_state.map.tiles[city.position + Vector2i(2, 0)] = Tile.new("mountain")
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
	assert_eq(FoundCityCommand.check(_state, _rules, settler, visible), "")


func test_a_claimed_tile_is_not_claimed_again() -> void:
	var first: City = _city(_a, _at(3, 4))
	var second: City = _city(_b, _at(7, 4))
	for i: int in 60:
		_next_turn()
	for hex: Vector2i in _state.territory:
		assert_eq(_state.owner_of(hex), (_state.get_entity(_state.city_of(hex)) as City).owner_id)
		assert_between(
			Hex.distance((_state.get_entity(_state.city_of(hex)) as City).position, hex),
			0, _rules.city.max_radius
		)
	assert_eq(_state.city_of(first.position), first.id)
	assert_eq(_state.city_of(second.position), second.id)


func test_workers_take_the_best_tiles() -> void:
	var city_hex: Vector2i = _at(3, 4)
	_state.map.tiles[city_hex + Vector2i(1, 0)] = Tile.new("desert")
	_state.map.tiles[city_hex + Vector2i(0, 1)] = Tile.new("plains", "hills")
	var city: City = _city(_a, city_hex)
	city.population = 5
	CityRules.assign_workers(_state, _rules, city)
	assert_eq(city.worked.size(), 5)
	assert_does_not_have(city.worked, city_hex + Vector2i(1, 0))
	assert_does_not_have(city.worked, city.position)


func test_locking_and_releasing_a_tile() -> void:
	var city: City = _city(_a, _at(3, 4))
	var desert: Vector2i = city.position + Vector2i(1, 0)
	_state.map.tiles[desert] = Tile.new("desert", "hills")
	assert_does_not_have(city.worked, desert)

	assert_eq(_toggle(_a, city, desert), "")
	assert_eq(city.worked, [desert] as Array[Vector2i])
	assert_eq(_toggle(_a, city, desert), "")
	assert_does_not_have(city.worked, desert)


func test_the_oldest_lock_gives_way() -> void:
	var city: City = _city(_a, _at(3, 4))
	_toggle(_a, city, city.position + Vector2i(1, 0))
	_toggle(_a, city, city.position + Vector2i(0, 1))
	assert_eq(city.locked, [city.position + Vector2i(0, 1)] as Array[Vector2i])


func test_tiles_that_cannot_be_worked() -> void:
	var city: City = _city(_a, _at(3, 4))
	assert_ne(_toggle(_a, city, city.position), "")
	assert_ne(_toggle(_a, city, _at(10, 4)), "")
	assert_eq(_toggle(_b, city, city.position + Vector2i(1, 0)), "No such city")


func test_a_city_with_spare_food_grows() -> void:
	var city: City = _city(_a, _at(3, 4))
	# Center and worker give 2 food each, and one citizen eats 2.
	assert_eq(CityRules.food_surplus(_state, _rules, city), 2)
	for i: int in 4:
		_next_turn()
	assert_eq(city.population, 1)
	_next_turn()
	assert_eq(city.population, 2)
	assert_eq(city.worked.size(), 2)


func test_a_starving_city_shrinks() -> void:
	var city: City = _city(_a, _at(3, 4))
	for hex: Vector2i in _state.tiles_of_city(city.id):
		if hex != city.position:
			_state.map.tiles[hex] = Tile.new("desert", "hills")
	city.population = 3
	CityRules.assign_workers(_state, _rules, city)
	_next_turn()
	assert_eq(city.population, 2)
	assert_eq(city.food_stored, 0)


func test_borders_expand_over_time() -> void:
	var city: City = _city(_a, _at(3, 4))
	for i: int in 5:
		_next_turn()
	assert_eq(_state.tiles_of_city(city.id).size(), 8)


func test_territory_and_its_edge_are_visible() -> void:
	var city: City = _city(_a, _at(5, 4))
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
	assert_eq(visible.size(), 19)
	assert_has(visible, city.position + Vector2i(2, 0))


func test_other_players_learn_only_the_public_facts() -> void:
	var city: City = _city(_a, _at(3, 4))
	_toggle(_a, city, city.position + Vector2i(1, 0))
	city.food_stored = 7
	_add("warrior", _b, _at(5, 4))
	var view: GameState = _view(_b)

	var seen: City = view.get_entity(city.id) as City
	assert_eq([seen.name, seen.population], [city.name, 1])
	assert_eq([seen.food_stored, seen.worked.size(), seen.locked.size()], [0, 0, 0])
	assert_eq(view.owner_of(city.position), _a)


func test_borders_show_without_revealing_an_unseen_city() -> void:
	var city: City = _city(_a, _at(3, 4))
	# Sees the city's eastern tiles, but the city itself is out of range.
	_add("warrior", _b, city.position + Vector2i(3, 0))
	var view: GameState = _view(_b)
	var edge: Vector2i = city.position + Vector2i(1, 0)
	assert_eq(view.owner_of(edge), _a)
	assert_null(view.city_at(city.position))
	assert_eq(view.city_of(edge), 0)
	assert_eq(view.owner_of(city.position), 0, "unseen land")


func test_cities_block_enemies_and_cannot_be_shared() -> void:
	var city: City = _city(_a, _at(3, 4))
	var warrior: Unit = _add("warrior", _b, city.position + Vector2i(1, 0))
	var peace: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_does_not_have(peace.destinations, city.position)
	_state.diplomacy.declare_war(_a, _b)
	assert_false(Movement.search(_state, _rules, warrior).remaining.has(city.position))


func test_cities_and_territory_survive_plain_data() -> void:
	var city: City = _city(_a, _at(3, 4))
	_toggle(_a, city, city.position + Vector2i(1, 0))
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())


func test_controller_founds_a_city_and_locks_tiles() -> void:
	var settler: Unit = _add("settler", _a, _at(3, 4))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)

	controller.click(settler.position)
	assert_eq(controller.founding_problem(), "")
	controller.found_city()
	controller.show_state(session.get_view(_a), _a)
	var city: City = _state.city_at(_at(3, 4))
	assert_null(controller.founding_problem())

	controller.click(city.position)
	assert_null(controller.selected_city(), "a tile click does not open the city")
	controller.open_city(city.id)
	assert_eq(controller.selected_city().id, city.id)
	var tile: Vector2i = city.position + Vector2i(1, 0)
	controller.click(tile)
	assert_eq(city.locked, [tile] as Array[Vector2i])


func test_a_new_city_does_not_reuse_the_name_of_a_lost_one() -> void:
	var first: City = _city(_a, _at(1, 1))
	var second: City = _city(_a, _at(6, 1))
	var third: City = _city(_a, _at(11, 1))
	second.owner_id = _b
	var fourth: City = _city(_a, _at(1, 6))
	assert_eq(
		[first.name, second.name, third.name, fourth.name],
		["A city 1", "A city 2", "A city 3", "A city 4"]
	)


func test_a_name_says_nothing_of_other_players_cities() -> void:
	_city(_a, _at(1, 1))
	_city(_a, _at(6, 1))
	assert_eq(_city(_b, _at(11, 1)).name, "B city 1")


func test_players_with_the_same_name_do_not_share_city_names() -> void:
	_state.players[_b].name = "A"
	var first: City = _city(_a, _at(1, 1))
	var second: City = _city(_b, _at(6, 1))
	assert_ne(second.name, first.name)


func test_a_saved_game_keeps_its_names_and_goes_on_numbering() -> void:
	_city(_a, _at(1, 1))
	_city(_a, _at(6, 1)).owner_id = _b
	var path: String = "user://test_city_names.json"
	assert_eq(SaveGame.write(path, _state), "")
	_state = SaveGame.read(path, _rules, GameTypes.entities()).state
	DirAccess.remove_absolute(path)
	assert_eq(_state.city_at(_at(6, 1)).name, "A city 2")
	assert_eq(_city(_a, _at(11, 1)).name, "A city 3")


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _city(owner: int, hex: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, hex)


func _found(player: int, unit: Unit) -> String:
	return FoundCityCommand.create(player, unit.id).validate(_state, _rules)


func _toggle(player: int, city: City, hex: Vector2i) -> String:
	return _simulation.submit(ToggleWorkedTileCommand.create(player, city.id, hex)).error


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation, GameTypes.entities()).get_view(player_id)


func _next_turn() -> void:
	for player_id: int in [_a, _b]:
		assert_eq(TestTurns.end(_simulation, player_id).error, "")


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
