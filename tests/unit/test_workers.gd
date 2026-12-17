extends GutTest
## Workers, improvements and roads (issue #48).

const DIR: String = "user://test_worker_saves"
const MODS: String = "user://test_worker_mods/"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
## A's city, and a tile of its land beside it.
var _city: City
var _land: Vector2i


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows,
		"starts": [[0, 0], [15, 8]],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_city = CityRules.found(_state, _rules, _a, _at(3, 4))
	_city.queue.assign(["granary"])
	_land = _city.position + Vector2i(1, 0)


func after_all() -> void:
	for dir: String in [DIR, MODS + "more/improvements", MODS + "more", MODS]:
		if DirAccess.dir_exists_absolute(dir):
			for file: String in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)


func test_the_game_has_a_worker_and_the_improvements() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	var worker: UnitType = rules.units["worker"]
	assert_eq(worker.unit_class, UnitType.UnitClass.CIVILIAN)
	assert_true(worker.builds_improvements)
	var turns: Dictionary[String, int] = {"farm": 3, "mine": 4, "fort": 4, "road": 2}
	for id: String in turns:
		assert_eq(rules.terrain.improvements[id].turns, turns[id], id)


func test_a_farm_takes_three_turns_and_adds_food() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	var before: int = _rules.terrain.yields(_tile(_land)).food
	assert_eq(_build(simulation, worker, "farm").error, "")
	for turn: int in 2:
		_end_turn(simulation)
		assert_eq(_tile(_land).improvement_id, "", "turn %d" % turn)
	_end_turn(simulation)

	assert_eq(_tile(_land).improvement_id, "farm")
	assert_eq(_rules.terrain.yields(_tile(_land)).food, before + 1)
	assert_not_null(_state.get_entity(worker.id), "not used up")
	assert_eq(worker.order, Unit.Order.NONE)


func test_a_building_worker_is_not_waiting_for_orders() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	assert_eq(Orders.waiting_unit(_state, _a), worker)
	_build(simulation, worker, "farm")
	assert_null(Orders.waiting_unit(_state, _a))
	assert_true(simulation.submit(EndTurnCommand.create(_a)).is_ok())


func test_moving_pauses_the_work_which_can_be_resumed() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	_build(simulation, worker, "farm")
	_end_turn(simulation)
	assert_true(simulation.submit(
		MoveUnitCommand.create(_a, worker.id, _city.position)
	).is_ok())
	_end_turn(simulation)
	_end_turn(simulation)
	assert_eq(_tile(_land).improvement_id, "", "paused")

	simulation.submit(MoveUnitCommand.create(_a, worker.id, _land))
	_end_turn(simulation)
	_build(simulation, worker, "farm")
	_end_turn(simulation)
	_end_turn(simulation)

	assert_eq(_tile(_land).improvement_id, "farm", "one turn was already done")


func test_building_can_be_stopped() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	_build(simulation, worker, "farm")
	assert_true(
		simulation.submit(SetOrderCommand.create(_a, worker.id, Unit.Order.NONE)).is_ok()
	)
	for turn: int in 3:
		_end_turn(simulation)
	assert_eq(_tile(_land).improvement_id, "")


func test_only_roads_can_be_built_outside_your_land() -> void:
	var wild: Vector2i = _at(9, 4)
	var worker: Unit = _add("worker", _a, wild)
	for id: String in ["farm", "mine", "fort"]:
		assert_ne(BuildCommand.check(_state, _rules, worker, id), "", id)
	assert_eq(BuildCommand.check(_state, _rules, worker, "road"), "")


func test_nothing_is_built_on_another_players_land() -> void:
	var worker: Unit = _add("worker", _b, _land)
	for id: String in ["farm", "mine", "fort", "road"]:
		assert_ne(BuildCommand.check(_state, _rules, worker, id), "", id)


func test_each_improvement_has_its_terrain() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var allowed: Dictionary[String, Array] = {
		"grassland": ["farm", "fort", "road"],
		"plains": ["farm", "mine", "fort", "road"],
		"desert": ["farm", "mine", "fort", "road"],
		"grassland hills": ["mine", "fort", "road"],
		"plains hills": ["mine", "fort", "road"],
		"desert hills": ["mine", "fort", "road"],
		"grassland forest": ["fort", "road"],
		"plains forest": ["fort", "road"],
		"mountain": [],
		"water": [],
	}
	for ground: String in allowed:
		var parts: PackedStringArray = ground.split(" ")
		_state.map.tiles[_land] = Tile.new(parts[0], parts[1] if parts.size() > 1 else "")
		var built: Array = ["farm", "mine", "fort", "road"].filter(
			func(id: String) -> bool:
				return BuildCommand.check(_state, _rules, worker, id).is_empty()
		)
		assert_eq(built, allowed[ground], ground)


func test_what_cannot_build() -> void:
	var warrior: Unit = _add("warrior", _a, _land)
	assert_ne(BuildCommand.check(_state, _rules, warrior, "farm"), "")
	var worker: Unit = _add("worker", _a, _city.position)
	assert_ne(BuildCommand.check(_state, _rules, worker, "farm"), "", "a city")
	assert_ne(BuildCommand.check(_state, _rules, worker, "road"), "", "a city")
	worker.position = _land
	assert_ne(BuildCommand.check(_state, _rules, worker, "palace"), "")
	worker.moves_left = 0
	assert_ne(BuildCommand.check(_state, _rules, worker, "farm"), "", "no movement")
	worker.moves_left = 2
	_tile(_land).improvement_id = "farm"
	assert_ne(BuildCommand.check(_state, _rules, worker, "farm"), "", "already there")


func test_an_improvement_replaces_another_and_leaves_the_road() -> void:
	_tile(_land).road_id = "road"
	_tile(_land).improvement_id = "farm"
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	_build(simulation, worker, "fort")
	for turn: int in 4:
		_end_turn(simulation)
	assert_eq([_tile(_land).improvement_id, _tile(_land).road_id], ["fort", "road"])


func test_a_mine_gives_more_on_hills() -> void:
	for case: Array in [["plains", "", 1], ["grassland", "hills", 2], ["desert", "hills", 2]]:
		var tile: Tile = Tile.new(case[0], case[1])
		var before: int = _rules.terrain.yields(tile).production
		tile.improvement_id = "mine"
		assert_eq(_rules.terrain.yields(tile).production, before + case[2], str(case))


func test_automatic_assignment_takes_improvements_into_account() -> void:
	CityRules.assign_workers(_state, _rules, _city)
	var other: Vector2i = _city.position + Vector2i(-1, 0)
	if _city.worked.has(other):
		other = _land
	_tile(other).improvement_id = "farm"
	CityRules.assign_workers(_state, _rules, _city)
	assert_eq(_city.worked, [other] as Array[Vector2i])


func test_a_fort_adds_half_again_to_a_military_defender() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var hex: Vector2i = _at(9, 4)
	var attacker: Unit = _add("warrior", _b, hex + Vector2i(1, 0))
	var defender: Unit = _add("warrior", _a, hex)
	defender.fortified = true
	_tile(hex).improvement_id = "fort"
	var forecast: Combat.Forecast = Combat.forecast(_state, _rules, attacker, hex)
	# Fortified 20 and fort 50, added: 20 strength becomes 34.
	assert_eq(forecast.dealt_max, Combat.damage(_rules, 20.0, 34.0, _rules.combat.max_factor))
	assert_eq(_state.owner_of(hex), 0, "whoever owns the land")


func test_a_road_halves_the_cost_between_road_tiles() -> void:
	_pave(1, 2, 8)
	_see(_a, _at(5, 1))
	var warrior: Unit = _add("warrior", _a, _at(2, 1))
	var simulation: Simulation = _simulation()
	var search: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_has(search.destinations, _at(6, 1))
	assert_does_not_have(search.destinations, _at(7, 1))

	simulation.submit(MoveUnitCommand.create(_a, warrior.id, _at(5, 1)))

	assert_eq(warrior.position, _at(5, 1))
	assert_eq(float(warrior.moves_left), 0.5)
	assert_string_contains(UnitPanel.describe(warrior, _rules.units["warrior"]), "Moves 0.5/2")


func test_the_road_cost_comes_from_data() -> void:
	_rules.terrain.improvements["road"] = _rules.terrain.improvements["road"].duplicate()
	_rules.terrain.improvements["road"].movement_cost = 0.25
	_pave(1, 2, 12)
	_see(_a, _at(6, 1))
	_see(_a, _at(10, 1))
	var warrior: Unit = _add("warrior", _a, _at(2, 1))
	var search: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_has(search.destinations, _at(10, 1))
	assert_does_not_have(search.destinations, _at(11, 1))


func test_the_discount_needs_a_road_at_both_ends() -> void:
	_pave(1, 3, 8)
	var warrior: Unit = _add("warrior", _a, _at(2, 1))
	_simulation().submit(MoveUnitCommand.create(_a, warrior.id, _at(3, 1)))
	assert_eq(float(warrior.moves_left), 1.0)


func test_a_city_counts_as_road_and_enemies_may_use_roads() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_tile(_land).road_id = "road"
	var mine: Unit = _add("warrior", _a, _city.position)
	_simulation().submit(MoveUnitCommand.create(_a, mine.id, _land))
	assert_eq(float(mine.moves_left), 1.5)

	_pave(1, 2, 3)
	var theirs: Unit = _add("warrior", _b, _at(2, 1))
	_state.claim(_at(2, 1), _a, _city.id)
	_state.claim(_at(3, 1), _a, _city.id)
	_simulation().submit(MoveUnitCommand.create(_b, theirs.id, _at(3, 1)))
	assert_eq(float(theirs.moves_left), 1.5)


func test_a_city_is_founded_with_a_road() -> void:
	assert_eq(_tile(_city.position).road_id, "road")
	var tile_text: String = TilePanel.describe(_tile(_city.position), _rules.terrain)
	assert_string_contains(tile_text, "Road")


func test_cities_in_older_saves_get_their_road() -> void:
	# B has seen the city, then left.
	var scout: Unit = _add("warrior", _b, _city.position + Vector2i(2, 0))
	_simulation()
	scout.position = _at(15, 8)
	_simulation()
	_tile(_city.position).road_id = ""
	_state.memory[_a].tiles[_city.position].road_id = ""
	_state.memory[_b].tiles[_city.position].road_id = ""
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = SaveGame.path_for(DIR, "old")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(
		{"format": SaveGame.FORMAT, "version": 2, "state": _state.to_dict()}
	))
	file.close()

	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())

	assert_eq(loaded.error, "")
	_state = loaded.state
	assert_eq(_tile(_city.position).road_id, "road")
	assert_eq(_view(_b).map.get_tile(_city.position).road_id, "road", "remembered")


func test_the_city_road_comes_from_data() -> void:
	_rules.city = _rules.city.duplicate()
	_rules.city.road = "farm"
	assert_string_contains("\n".join(_rules.check()), "city.tres")


func test_changes_out_of_sight_are_not_learned() -> void:
	var hex: Vector2i = _at(9, 1)
	var scout: Unit = _add("warrior", _b, hex)
	_simulation()
	scout.position = _at(15, 8)
	_simulation()
	_tile(hex).improvement_id = "fort"
	_tile(hex).road_id = "road"
	var seen: Tile = _view(_b).map.get_tile(hex)
	assert_eq([seen.improvement_id, seen.road_id], ["", ""])


func test_an_unseen_road_does_not_show_in_the_reachable_tiles() -> void:
	_see(_a, _at(5, 1))
	_pave(1, 2, 8)
	# Built after A last saw the far end.
	var warrior: Unit = _add("warrior", _a, _at(2, 1))
	var short_sighted: UnitType = _rules.units["warrior"].duplicate()
	short_sighted.sight = 1
	_rules.units["warrior"] = short_sighted
	var search: Movement.Search = Movement.search(_state, _rules, warrior)
	assert_does_not_have(search.destinations, _at(6, 1))


func test_work_stops_if_the_land_is_lost() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	_build(simulation, worker, "farm")
	_state.claim(_land, _b, 0)
	_end_turn(simulation)
	assert_eq(worker.order, Unit.Order.NONE)
	assert_eq(_tile(_land).work.get("farm", 0), 0)


func test_a_new_city_removes_the_improvement() -> void:
	_tile(_at(9, 4)).improvement_id = "fort"
	CityRules.found(_state, _rules, _a, _at(9, 4))
	assert_eq(_tile(_at(9, 4)).improvement_id, "")


func test_improvements_and_work_survive_a_save() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var simulation: Simulation = _simulation()
	_tile(_land).road_id = "road"
	_build(simulation, worker, "farm")
	_end_turn(simulation)
	_tile(_city.position + Vector2i(-1, 0)).improvement_id = "farm"
	_simulation()
	var path: String = SaveGame.path_for(DIR, "one")
	assert_eq(SaveGame.write(path, _state), "")

	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())

	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	var tile: Tile = loaded.state.map.get_tile(_land)
	assert_eq([tile.road_id, tile.work.get("farm")], ["road", 1])
	var unit: Unit = loaded.state.get_entity(worker.id) as Unit
	assert_eq([unit.order, unit.building], [Unit.Order.BUILD, "farm"])


func test_a_save_naming_an_unknown_improvement_is_refused() -> void:
	_tile(_land).improvement_id = "palace"
	var path: String = SaveGame.path_for(DIR, "bad")
	SaveGame.write(path, _state)
	assert_eq(
		SaveGame.read(path, _rules, GameTypes.entities()).error, "The save is damaged"
	)


func test_a_mod_adds_an_improvement() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "more/improvements")
	var file: FileAccess = FileAccess.open(
		MODS + "more/improvements/orchard.json", FileAccess.WRITE
	)
	file.store_string(JSON.stringify({
		"id": "orchard", "name": "Orchard", "symbol": "O", "turns": 2, "food": 2,
		"terrains": ["grassland"], "bonuses": {"grassland": {"gold": 1}},
	}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	var tile: Tile = Tile.new("grassland")
	tile.improvement_id = "orchard"
	var yields: Yields = rules.terrain.yields(tile)
	assert_eq([yields.food, yields.gold], [4, 1])


func test_the_tile_panel_names_what_is_built() -> void:
	var tile: Tile = Tile.new("grassland")
	tile.improvement_id = "farm"
	tile.road_id = "road"
	var text: String = TilePanel.describe(tile, _rules.terrain)
	assert_string_contains(text, "Farm")
	assert_string_contains(text, "Road")


func test_the_unit_panel_offers_to_build() -> void:
	var worker: Unit = _add("worker", _a, _land)
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation(), GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)
	controller.click(_land)

	var choices: Dictionary = controller.build_choices()
	assert_eq(choices["farm"], "", "can be built here")
	assert_ne(choices["mine"], "", "bare grassland")
	controller.build("farm")

	controller.show_state(session.get_view(_a), _a)
	var unit: Unit = controller.selected_unit()
	assert_eq([unit.id, unit.order], [worker.id, Unit.Order.BUILD])


## Lays road along a row, from one column to another.
func _pave(row: int, from: int, to: int) -> void:
	for column: int in range(from, to + 1):
		_tile(_at(column, row)).road_id = "road"


## Lets the player see around a hex, and remember it.
func _see(player: int, hex: Vector2i) -> void:
	var lookout: Unit = _add("warrior", player, hex)
	_simulation()
	_state.remove_entity(lookout.id)


func _build(simulation: Simulation, unit: Unit, id: String) -> CommandResult:
	return simulation.submit(BuildCommand.create(unit.owner_id, unit.id, id))


func _end_turn(simulation: Simulation) -> void:
	for player: int in _state.living_player_ids():
		TestTurns.end(simulation, player)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _tile(hex: Vector2i) -> Tile:
	return _state.map.get_tile(hex)


func _simulation() -> Simulation:
	return Simulation.new(_state, GameTypes.commands(), _rules)


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation(), GameTypes.entities()).get_view(player_id)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
