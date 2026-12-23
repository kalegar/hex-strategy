extends GutTest
## Explored tiles out of sight show what was last seen there (issue #50).

const DIR: String = "user://test_fog_saves"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
var _c: int
## A's city, and B's warrior that has seen it.
var _city: City
var _watcher: Unit
## Where the watcher sees the city from, and where it sees none of it.
var _near: Vector2i
var _far: Vector2i


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows,
		"starts": [[0, 0], [15, 8], [15, 0]],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_c = _state.add_player("C").id
	_city = CityRules.found(_state, _rules, _a, _at(3, 4))
	_near = _at(5, 4)
	_far = _at(13, 4)
	_watcher = _add("warrior", _b, _near)
	_look()


func after_all() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_a_city_stays_on_the_map_in_fog() -> void:
	_leave()
	var seen: City = _view(_b).get_entity(_city.id) as City
	assert_not_null(seen)
	assert_eq(
		[seen.name, seen.owner_id, seen.position, seen.population, seen.health, seen.capital_of],
		[_city.name, _a, _city.position, 1, _city.health, _a]
	)


func test_changes_to_a_city_out_of_sight_do_not_appear() -> void:
	var health: int = _city.health
	_leave()
	_city.population = 5
	_city.health = 1
	_city.name = "Renamed"
	_look()
	var seen: City = _view(_b).get_entity(_city.id) as City
	assert_eq([seen.population, seen.health, seen.name], [1, health, "A city 1"])


func test_seeing_a_city_again_updates_it() -> void:
	_leave()
	_city.population = 5
	_look()
	_return()
	_leave()
	assert_eq((_view(_b).get_entity(_city.id) as City).population, 5)


func test_borders_stay_on_the_map_in_fog() -> void:
	var seen: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _b)
	_leave()
	var view: GameState = _view(_b)
	var remembered: int = 0
	for hex: Vector2i in _state.tiles_of_city(_city.id):
		if seen.has(hex):
			remembered += 1
			assert_eq([view.owner_of(hex), view.city_of(hex)], [_a, _city.id], str(hex))
		else:
			assert_eq(view.owner_of(hex), 0, "never seen %s" % hex)
	assert_eq(remembered, 4)


func test_a_border_expansion_appears_only_once_seen() -> void:
	var grown: Vector2i = _city.position + Vector2i(2, 0)
	_leave()
	_state.claim(grown, _a, _city.id)
	_look()
	assert_eq(_view(_b).owner_of(grown), 0, "claimed out of sight")
	_return()
	_leave()
	assert_eq(_view(_b).owner_of(grown), _a)


func test_a_capture_out_of_sight_appears_only_once_seen() -> void:
	_leave()
	_give_city_to(_c)
	_look()
	var view: GameState = _view(_b)
	assert_eq((view.get_entity(_city.id) as City).owner_id, _a)
	assert_eq(view.owner_of(_city.position), _a)
	_return()
	_leave()
	view = _view(_b)
	assert_eq((view.get_entity(_city.id) as City).owner_id, _c)
	assert_eq(view.owner_of(_city.position), _c)


func test_what_is_gone_is_forgotten_when_the_area_is_seen_again() -> void:
	var land: Array[Vector2i] = _state.tiles_of_city(_city.id)
	_leave()
	_state.remove_entity(_city.id)
	for hex: Vector2i in land:
		_state.territory.erase(hex)
	_look()
	assert_not_null(_view(_b).get_entity(_city.id), "not yet known to be gone")
	_return()
	_leave()
	var view: GameState = _view(_b)
	assert_null(view.get_entity(_city.id))
	for hex: Vector2i in land:
		assert_eq(view.owner_of(hex), 0, str(hex))


func test_a_tile_is_remembered_as_it_was_last_seen() -> void:
	var hex: Vector2i = _city.position
	_leave()
	_state.map.tiles[hex] = Tile.new("plains", "forest")
	_look()
	var tile: Tile = _view(_b).map.get_tile(hex)
	assert_eq([tile.terrain_id, tile.features], ["grassland", []])
	_return()
	tile = _view(_b).map.get_tile(hex)
	assert_eq([tile.terrain_id, tile.features], ["plains", ["forest"]])


func test_a_city_is_remembered_from_a_glimpse_on_the_way_past() -> void:
	_leave()
	_city.population = 4
	_watcher.position = _at(8, 4)
	_look()
	# Passing within sight of the city partway through a move.
	_watcher.position = _at(6, 4)
	Movement.follow(_state, _rules, _watcher, [_at(5, 4), _at(6, 4), _at(7, 4)])
	_watcher.position = _far
	assert_eq((_view(_b).get_entity(_city.id) as City).population, 4)


func test_a_player_who_loses_a_city_knows_it_is_gone() -> void:
	# Keeps A in the game.
	_add("settler", _a, _at(0, 8))
	_city.health = 1
	_watcher.position = _city.position + Vector2i(1, 0)
	_state.diplomacy.declare_war(_a, _b)
	var simulation: Simulation = _simulation()

	var result: CommandResult = simulation.submit(
		AttackCommand.create(_b, _watcher.id, _city.position)
	)

	assert_eq(result.error, "")
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(_city.position))
	var view: GameState = _view(_a)
	assert_eq((view.get_entity(_city.id) as City).owner_id, _b)
	assert_eq(view.owner_of(_city.position), _b)


func test_production_is_never_sent_to_another_player() -> void:
	_city.queue.assign(["granary"])
	_city.production_stored = 7
	_city.buildings.assign(["monument"])
	_look()
	for in_sight: bool in [true, false]:
		if not in_sight:
			_leave()
		var seen: City = _view(_b).get_entity(_city.id) as City
		assert_eq(
			[seen.queue.size(), seen.production_stored, seen.buildings.size(), seen.food_stored],
			[0, 0, 0, 0], "in sight: %s" % in_sight
		)


func test_units_are_not_remembered() -> void:
	var guard: Unit = _add("warrior", _a, _city.position)
	_look()
	assert_not_null(_view(_b).get_entity(guard.id))
	_leave()
	assert_null(_view(_b).get_entity(guard.id))


func test_a_remembered_city_cannot_be_attacked() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_leave()
	var archer: Unit = _add("archer", _b, _city.position + Vector2i(2, 0))
	# Nobody sees the city: a short-sighted archer within range of it.
	var short_sighted: UnitType = _rules.units["archer"].duplicate()
	short_sighted.sight = 1
	_rules.units["archer"] = short_sighted
	var view: GameState = _view(_b)
	assert_not_null(view.get_entity(_city.id))

	assert_does_not_have(
		Combat.targets(view, _rules, view.get_entity(archer.id) as Unit), _city.position
	)
	assert_eq(
		_simulation().submit(AttackCommand.create(_b, archer.id, _city.position)).error,
		"Nothing to attack there"
	)


func test_each_players_memory_is_private() -> void:
	_leave()
	assert_null(_view(_c).get_entity(_city.id), "C has never seen it")
	assert_eq(_view(_c).owner_of(_city.position), 0)
	for player: int in [_a, _b, _c]:
		assert_eq(_view(player).to_dict()["memory"], [], "a view carries no memories")


func test_memory_survives_a_save() -> void:
	_leave()
	_city.population = 5
	_look()
	var path: String = SaveGame.path_for(DIR, "memory")
	assert_eq(SaveGame.write(path, _state), "")

	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())

	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	_state = loaded.state
	var view: GameState = _view(_b)
	assert_eq((view.get_entity(_city.id) as City).population, 1)
	assert_eq(view.owner_of(_city.position), _a)


func test_a_damaged_memory_is_refused() -> void:
	var breakages: Array[Callable] = [
		func(entry: Dictionary) -> void: entry["player_id"] = 999,
		func(entry: Dictionary) -> void: entry["tiles"] = [[0, 0, "lava", ""]],
		func(entry: Dictionary) -> void: entry["tiles"] = [[500, 500, "grassland", ""]],
		func(entry: Dictionary) -> void: entry["territory"] = [[0, 0, 999, 0]],
		func(entry: Dictionary) -> void: entry["cities"] = [{"type": "unit"}],
		func(entry: Dictionary) -> void: entry["cities"] = "none",
	]
	var path: String = SaveGame.path_for(DIR, "bad")
	for i: int in breakages.size():
		var data: Dictionary = _state.to_dict().duplicate(true)
		breakages[i].call(data["memory"][0])
		DirAccess.make_dir_recursive_absolute(DIR)
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(
			{"format": SaveGame.FORMAT, "version": SaveGame.VERSION, "state": data}
		))
		file.close()
		var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())
		assert_eq(loaded.error, "The save is damaged", "breakage %d" % i)


func test_routes_go_around_a_remembered_enemy_city() -> void:
	_approach()
	_state.diplomacy.declare_war(_a, _b)
	var way: Movement.Route = Movement.route(_state, _rules, _watcher, _at(0, 4))
	assert_not_null(way)
	assert_does_not_have(way.path, _city.position)

	_watcher.moves_left = 10
	var search: Movement.Search = Movement.search(_state, _rules, _watcher)
	assert_does_not_have(search.destinations, _city.position)
	for hex: Vector2i in search.destinations:
		assert_does_not_have(search.path_to(hex), _city.position, str(hex))


func test_a_move_cannot_be_queued_onto_a_remembered_enemy_city() -> void:
	_approach()
	_state.diplomacy.declare_war(_a, _b)
	var result: CommandResult = _simulation().submit(
		QueueMoveCommand.create(_b, _watcher.id, _city.position)
	)
	assert_eq(result.error, "There is no known way there")


func test_a_queued_move_onto_a_remembered_enemy_city_is_dropped() -> void:
	_approach()
	_state.diplomacy.declare_war(_a, _b)
	_watcher.goal = _city.position
	var events: Array[GameEvent] = QueuedMoves.run(_state, _rules, _b)
	assert_eq([_watcher.position, _watcher.goal], [_at(6, 4), null])
	assert_eq(events.filter(
		func(event: GameEvent) -> bool: return event.type == "queue_blocked"
	).size(), 1)


func test_a_remembered_city_still_blocks_after_changing_hands_unseen() -> void:
	_approach()
	_state.diplomacy.declare_war(_a, _b)
	_give_city_to(_c)
	_look()
	assert_null(Movement.route(_state, _rules, _watcher, _city.position))


func test_a_capture_unseen_by_an_enemy_does_not_block_the_way() -> void:
	_approach()
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _a, _b, 0, 30))
	_state.diplomacy.declare_war(_b, _c)
	_give_city_to(_c)
	_look()
	assert_not_null(Movement.route(_state, _rules, _watcher, _city.position))


func test_the_preview_and_the_rules_agree_about_remembered_cities() -> void:
	_approach()
	_state.diplomacy.declare_war(_a, _b)
	_watcher.moves_left = 10
	for captured: bool in [false, true]:
		if captured:
			_give_city_to(_c)
			_look()
		var view: GameState = _view(_b)
		var seen: Unit = view.get_entity(_watcher.id) as Unit
		var real: Array[Vector2i] = Movement.search(_state, _rules, _watcher).destinations
		var shown: Array[Vector2i] = Movement.search(view, _rules, seen).destinations
		real.sort()
		shown.sort()
		assert_eq(shown, real, "captured: %s" % captured)
		for hex: Vector2i in _state.map.tiles:
			var way: Movement.Route = Movement.route(_state, _rules, _watcher, hex)
			var preview: Movement.Route = Movement.route(view, _rules, seen, hex)
			assert_eq(
				preview.path if preview != null else [],
				way.path if way != null else [],
				"%s, captured: %s" % [hex, captured]
			)


func test_an_enemy_city_never_seen_only_stops_the_unit_when_it_gets_there() -> void:
	var hidden: City = CityRules.found(_state, _rules, _c, _at(10, 4))
	var short_sighted: UnitType = _rules.units["warrior"].duplicate()
	short_sighted.sight = 1
	_rules.units["warrior"] = short_sighted
	_watcher.position = _far
	_state.diplomacy.declare_war(_b, _c)
	_watcher.moves_left = 10
	var result: CommandResult = _simulation().submit(
		QueueMoveCommand.create(_b, _watcher.id, _at(7, 4))
	)
	assert_eq(result.error, "")
	assert_eq(_watcher.position, hidden.position + Vector2i(1, 0))


func test_remembered_things_are_drawn_fogged() -> void:
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation(), GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_b), _b)
	assert_false(map_view.cities.is_fogged(_city.position), "in sight")

	_leave()
	controller.show_state(session.get_view(_b), _b)

	assert_true(map_view.cities.is_fogged(_city.position))
	var color: Color = Color.WHITE
	assert_lt(map_view.cities.shade(color, _city.position).v, color.v)


## Records what everyone can see of the state as it is now.
func _look() -> void:
	_simulation()


func _leave() -> void:
	_watcher.position = _far
	_look()


func _return() -> void:
	_watcher.position = _near
	_look()


## The watcher, having seen the city, stands just out of sight of it.
func _approach() -> void:
	_leave()
	_watcher.position = _at(6, 4)
	_look()
	assert_false(Visibility.visible_hexes(_state, _rules, _b).has(_city.position))


func _give_city_to(player: int) -> void:
	_city.owner_id = player
	for hex: Vector2i in _state.tiles_of_city(_city.id):
		_state.claim(hex, player, _city.id)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _simulation() -> Simulation:
	return Simulation.new(_state, GameTypes.commands(), _rules)


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation(), GameTypes.entities()).get_view(player_id)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
