extends GutTest

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 5:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [[0, 0], [11, 4]],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id


func test_sight_surrounds_a_unit() -> void:
	_add("warrior", _a, _at(5, 2))
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
	assert_eq(visible.size(), 19)
	assert_eq(Visibility.visible_hexes(_state, _rules, _b).size(), 0)


func test_hexes_stay_explored_after_the_unit_leaves() -> void:
	var unit: Unit = _add("warrior", _a, _at(2, 2))
	var simulation: Simulation = _simulation()
	var behind: Vector2i = _at(0, 2)
	_move(simulation, unit, _at(4, 2))
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(behind))
	assert_true(_state.explored[_a].has(behind))
	assert_true(_state.explored[_a].has(_at(6, 2)), "seen from the new position")


func test_view_holds_only_what_the_player_knows() -> void:
	var mine: Unit = _add("warrior", _a, _at(1, 2))
	var near: Unit = _add("settler", _b, _at(3, 2))
	var far: Unit = _add("warrior", _b, _at(10, 2))
	_simulation()
	var view: GameState = _view(_a)

	assert_not_null(view.get_entity(mine.id))
	assert_not_null(view.get_entity(near.id))
	assert_null(view.get_entity(far.id))
	assert_eq(view.map.get_tile(_at(1, 2)).terrain_id, "grassland")
	assert_eq(view.map.get_tile(_at(10, 2)).terrain_id, "", "unexplored")
	assert_eq(view.map.starts.size(), 0)
	assert_eq(view.explored.keys(), [_a])
	assert_eq(view.to_dict()["next_id"], near.id + 1, "does not reveal the hidden unit")
	assert_eq(view.rng.seed, 0)


func test_a_views_next_id_counts_entities_only() -> void:
	var mine: Unit = _add("warrior", _a, _at(1, 2))
	_state.add_player("C")
	_state.add_player("D")
	_simulation()
	var view: GameState = _view(_a)

	assert_eq(view.to_dict()["next_id"], mine.id + 1)
	assert_eq(view.players.size(), 1, "nobody else has been met")
	assert_not_null(view.get_entity(mine.id))


func test_an_enemy_out_of_sight_is_not_in_the_view_even_on_explored_ground() -> void:
	var mine: Unit = _add("warrior", _a, _at(3, 2))
	var theirs: Unit = _add("warrior", _b, _at(1, 2))
	var simulation: Simulation = _simulation()
	_move(simulation, mine, _at(5, 2))
	var view: GameState = _view(_a)
	assert_eq(view.map.get_tile(theirs.position).terrain_id, "grassland")
	assert_null(view.get_entity(theirs.id))


func test_movement_events_reach_others_only_as_far_as_they_can_see() -> void:
	var mover: Unit = _add("warrior", _a, _at(5, 2))
	_add("warrior", _b, _at(9, 2))
	var session: LocalSession = LocalSession.new(_simulation(), GameTypes.entities())
	_state.diplomacy.meet(_a, _b)
	var received: Dictionary[int, Array] = {}
	session.events_received.connect(
		func(player_id: int, events: Array[GameEvent]) -> void: received[player_id] = events
	)

	session.submit(MoveUnitCommand.create(_a, mover.id, _at(7, 2)))

	var own: GameEvent = received[_a][0]
	assert_eq(received[_a].size(), 1)
	assert_eq(own.data["path"], [_data(6, 2), _data(7, 2)])
	var seen: GameEvent = received[_b][0]
	assert_eq(received[_b].size(), 1)
	assert_eq(seen.data["path"], [_data(7, 2)], "the first step is out of their sight")
	assert_false(seen.data.has("moves_left"))


func test_movement_out_of_sight_sends_others_nothing() -> void:
	var mover: Unit = _add("warrior", _a, _at(1, 2))
	_add("warrior", _b, _at(10, 2))
	var result: CommandResult = _simulation().submit(
		MoveUnitCommand.create(_a, mover.id, _at(2, 2))
	)
	assert_eq(result.events.filter(func(e: GameEvent) -> bool: return e.audience != _a), [])


func test_hidden_units_do_not_affect_which_moves_are_accepted() -> void:
	_shorten_sight("warrior")
	var mover: Unit = _add("warrior", _a, _at(3, 2))
	_add("warrior", _b, _at(5, 2))
	_state.diplomacy.declare_war(_a, _b)
	var search: Movement.Search = Movement.search(_state, _rules, mover)
	assert_has(search.destinations, _at(5, 2), "nothing is known to be there")


func test_a_unit_stops_before_an_unseen_enemy_and_loses_its_movement() -> void:
	_shorten_sight("warrior")
	var mover: Unit = _add("warrior", _a, _at(3, 2))
	var hidden: Unit = _add("warrior", _b, _at(5, 2))
	_state.diplomacy.declare_war(_a, _b)
	var simulation: Simulation = _simulation()

	var result: CommandResult = _move(simulation, mover, _at(5, 2))

	assert_eq(result.error, "")
	assert_eq(mover.position, _at(4, 2))
	assert_eq(mover.moves_left, 0.0, "it stopped next to the enemy")
	assert_true(result.events[0].data["blocked"])
	assert_not_null(_view(_a).get_entity(hidden.id), "the blocker is now in sight")


func test_a_unit_does_not_end_on_an_unseen_peaceful_unit() -> void:
	_shorten_sight("warrior")
	var mover: Unit = _add("warrior", _a, _at(3, 2))
	_add("warrior", _b, _at(5, 2))
	var result: CommandResult = _move(_simulation(), mover, _at(5, 2))
	assert_eq(mover.position, _at(4, 2))
	assert_eq(mover.moves_left, 1.0)
	assert_true(result.events[0].data["blocked"])


func test_unexplored_terrain_can_stop_a_unit() -> void:
	_shorten_sight("warrior")
	var mover: Unit = _add("warrior", _a, _at(3, 2))
	_state.map.get_tile(_at(5, 2)).terrain_id = "water"
	_move(_simulation(), mover, _at(5, 2))
	assert_eq(mover.position, _at(4, 2))
	assert_eq(mover.moves_left, 1.0)


func test_another_players_unit_looks_like_no_unit() -> void:
	var theirs: Unit = _add("warrior", _b, _at(10, 2))
	var simulation: Simulation = _simulation()
	assert_eq(simulation.submit(MoveUnitCommand.create(_a, theirs.id, _at(9, 2))).error,
			"No such unit")


func test_explored_hexes_survive_plain_data() -> void:
	_add("warrior", _a, _at(3, 2))
	_simulation()
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())
	assert_eq(restored.explored[_a].size(), 19)


func test_blocking_terrain_can_be_seen_but_not_seen_past() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 2))
	var near: Vector2i = Hex.neighbor(unit.position, 0)
	var behind: Vector2i = Hex.neighbor(near, 0)
	for cover: Array in [["mountain", ""], ["grassland", "hills"], ["grassland", "forest"]]:
		_set_tile(near, cover[0], cover[1])
		var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
		assert_true(visible.has(near), str(cover))
		assert_false(visible.has(behind), str(cover))
	_set_tile(near, "water", "")
	assert_true(Visibility.visible_hexes(_state, _rules, _a).has(behind), "water is open")


func test_one_clear_side_is_enough_along_an_edge() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 2))
	# This hex lies between the east and south-east neighbours.
	var target: Vector2i = unit.position + Vector2i(1, 1)
	_set_tile(Hex.neighbor(unit.position, 0), "mountain", "")
	assert_true(Visibility.visible_hexes(_state, _rules, _a).has(target))
	_set_tile(Hex.neighbor(unit.position, 5), "mountain", "")
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(target))


func test_a_view_computes_the_same_visible_hexes_as_the_real_state() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 2))
	_rules.units["warrior"] = _rules.units["warrior"].duplicate()
	_rules.units["warrior"].sight = 4
	for hex: Vector2i in Hex.ring(unit.position, 2):
		if _state.map.get_tile(hex) != null and hex.x % 2 == 0:
			_set_tile(hex, "grassland", "forest")
	_set_tile(Hex.neighbor(unit.position, 0), "mountain", "")
	_simulation()
	assert_eq(
		Visibility.visible_hexes(_view(_a), _rules, _a),
		Visibility.visible_hexes(_state, _rules, _a)
	)


func test_a_scout_can_be_stopped_by_what_it_could_not_see() -> void:
	var scout: Unit = _add("scout", _a, _at(2, 2))
	var hidden: Unit = _add("warrior", _b, _at(5, 2))
	_state.diplomacy.declare_war(_a, _b)
	var simulation: Simulation = _simulation()
	assert_null(_view(_a).get_entity(hidden.id), "three tiles away, beyond its sight")

	var result: CommandResult = _move(simulation, scout, _at(5, 2))

	assert_eq(result.error, "")
	assert_eq(scout.position, _at(4, 2))
	assert_eq(scout.moves_left, 0.0, "it stopped next to the enemy")
	assert_true(result.events[0].data["blocked"])
	assert_not_null(_view(_a).get_entity(hidden.id))


func test_hidden_rough_ground_can_use_up_a_scouts_movement() -> void:
	var scout: Unit = _add("scout", _a, _at(2, 2))
	for column: int in [3, 4, 5]:
		_set_tile(_at(column, 2), "grassland", "forest")
	# Forest on the first tile hides the ones behind it.
	var simulation: Simulation = _simulation()
	_move(simulation, scout, _at(6, 2))
	assert_ne(scout.position, _at(6, 2))


func test_unexplored_tiles_are_described_as_such() -> void:
	assert_eq(TilePanel.describe(Tile.new(), _rules.terrain), "Unexplored")


## Most units can see as far as they can move, so little can surprise them.
## A shorter sight shows what happens when something does.
func _shorten_sight(type_id: String) -> void:
	var short_sighted: UnitType = _rules.units[type_id].duplicate()
	short_sighted.sight = 1
	_rules.units[type_id] = short_sighted


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _move(simulation: Simulation, unit: Unit, to: Vector2i) -> CommandResult:
	return simulation.submit(MoveUnitCommand.create(unit.owner_id, unit.id, to))


func _view(player_id: int) -> GameState:
	return LocalSession.new(_simulation(), GameTypes.entities()).get_view(player_id)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _data(column: int, row: int) -> Array[int]:
	return PlainData.hex_to_data(_at(column, row))


func _simulation() -> Simulation:
	return Simulation.new(_state, GameTypes.commands(), _rules)


func _set_tile(hex: Vector2i, terrain: String, feature: String) -> void:
	_state.map.tiles[hex] = Tile.new(terrain, feature)
