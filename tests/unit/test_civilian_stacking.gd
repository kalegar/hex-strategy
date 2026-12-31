extends GutTest
## Civilian units sharing a tile (issue #144).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	_rules.terrain.improvements["road"].requires_technology = ""
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(("W " if row >= 6 else "G ").repeat(16).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_a_civilian_can_move_onto_another() -> void:
	var worker: Unit = _add("worker", _a, _at(3, 2))
	for type_id: String in ["settler", "worker"]:
		var other: Unit = _add(type_id, _a, _at(2, 2))
		assert_eq(_submit(MoveUnitCommand.create(_a, other.id, _at(3, 2))), "")
		assert_eq(other.position, worker.position)
	assert_eq(_state.units_at(_at(3, 2)).size(), 3, "there is no limit")


func test_a_queued_move_ends_on_another_civilian() -> void:
	var worker: Unit = _add("worker", _a, _at(9, 2))
	var settler: Unit = _add("settler", _a, _at(2, 2))
	assert_eq(_submit(QueueMoveCommand.create(_a, settler.id, _at(9, 2))), "")
	for turn: int in 6:
		settler.moves_left = 2
		QueuedMoves.run(_state, _rules, _a)
	assert_eq(settler.position, worker.position)


func test_a_new_civilian_appears_beside_another() -> void:
	_add("worker", _a, _at(3, 2))
	assert_eq(Placement.free_hex(_state, _rules, _rules.units["settler"], _a, _at(3, 2)), _at(3, 2))


func test_a_civilian_moved_out_of_closed_land_may_join_another() -> void:
	var city: City = CityRules.found(_state, _rules, _b, _at(9, 2))
	_state.diplomacy.meet(_a, _b)
	var inside: Unit = _add("worker", _a, _at(8, 2))
	# Waiting on every free tile it could be put.
	for hex: Vector2i in _state.map.hexes_in_range(_at(8, 2), 2):
		if _state.owner_of(hex) == 0:
			_add("settler", _a, hex)
	var before: Vector2i = inside.position
	Borders.expel(_state, _rules)
	assert_ne(inside.position, before)
	assert_eq(_state.map.distance(inside.position, before), 1)
	assert_not_null(city)


func test_embarked_civilians_share_water() -> void:
	_rules.embark.enabled = true
	_rules.embark.requires_technology = ""
	var worker: Unit = _add("worker", _a, _at(3, 6))
	var settler: Unit = _add("settler", _a, _at(2, 6))
	assert_eq(_submit(MoveUnitCommand.create(_a, settler.id, _at(3, 6))), "")
	assert_eq(settler.position, worker.position)


func test_military_units_still_cannot_share() -> void:
	# With no movement, so that they cannot swap places either.
	_add("warrior", _a, _at(3, 2)).moves_left = 0
	var other: Unit = _add("warrior", _a, _at(2, 2))
	assert_ne(_submit(MoveUnitCommand.create(_a, other.id, _at(3, 2))), "")


func test_different_owners_still_cannot_share() -> void:
	_add("worker", _b, _at(3, 2))
	var worker: Unit = _add("worker", _a, _at(2, 2))
	assert_ne(_submit(MoveUnitCommand.create(_a, worker.id, _at(3, 2))), "")


func test_capturing_a_tile_takes_every_civilian() -> void:
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.declare_war(_a, _b)
	var theirs: Array[Unit] = [
		_add("worker", _b, _at(3, 2)), _add("worker", _b, _at(3, 2)),
		_add("settler", _b, _at(3, 2)),
	]
	var warrior: Unit = _add("warrior", _a, _at(2, 2))
	assert_eq(_submit(AttackCommand.create(_a, warrior.id, _at(3, 2))), "")
	for unit: Unit in theirs:
		assert_eq(unit.owner_id, _a)


func test_a_second_worker_takes_over_the_same_job() -> void:
	var first: Unit = _add("worker", _a, _at(3, 2))
	var second: Unit = _add("worker", _a, _at(3, 2))
	assert_eq(_submit(BuildCommand.create(_a, first.id, "road")), "")
	BuildCommand.advance(_state, _rules)
	assert_eq(_submit(BuildCommand.create(_a, second.id, "road")), "")
	assert_eq([first.order, first.building], [Unit.Order.NONE, ""], "active again")
	assert_eq(second.order, Unit.Order.BUILD)
	assert_eq(_state.map.get_tile(_at(3, 2)).work["road"], 1, "the work stays")


func test_a_second_worker_on_another_job_takes_over_too() -> void:
	var first: Unit = _add("worker", _a, _at(3, 2))
	var second: Unit = _add("worker", _a, _at(3, 2))
	CityRules.found(_state, _rules, _a, _at(4, 2))
	assert_eq(_submit(BuildCommand.create(_a, first.id, "road")), "")
	assert_eq(_submit(BuildCommand.create(_a, second.id, "farm")), "")
	assert_eq([first.order, second.order], [Unit.Order.NONE, Unit.Order.BUILD])


func test_building_and_removing_a_road_take_over_from_each_other() -> void:
	var tile: Tile = _state.map.get_tile(_at(3, 2))
	tile.road_id = "road"
	tile.road_builder = _a
	CityRules.found(_state, _rules, _a, _at(4, 2))
	var first: Unit = _add("worker", _a, _at(3, 2))
	var second: Unit = _add("worker", _a, _at(3, 2))
	assert_eq(_submit(BuildCommand.create(_a, first.id, "farm")), "")
	assert_eq(_submit(RemoveRoadCommand.create(_a, second.id)), "")
	assert_eq([first.order, second.order], [Unit.Order.NONE, Unit.Order.REMOVE_ROAD])
	assert_eq(_submit(BuildCommand.create(_a, first.id, "farm")), "")
	assert_eq([first.order, second.order], [Unit.Order.BUILD, Unit.Order.NONE])


func test_a_second_worker_takes_over_removing_a_road() -> void:
	var tile: Tile = _state.map.get_tile(_at(3, 2))
	tile.road_id = "road"
	tile.road_builder = _a
	var first: Unit = _add("worker", _a, _at(3, 2))
	var second: Unit = _add("worker", _a, _at(3, 2))
	_submit(RemoveRoadCommand.create(_a, first.id))
	_submit(RemoveRoadCommand.create(_a, second.id))
	assert_eq(first.order, Unit.Order.NONE)
	assert_eq(second.order, Unit.Order.REMOVE_ROAD)


func test_each_civilian_sharing_a_tile_is_drawn_apart_and_can_be_selected() -> void:
	var ids: Array[int] = []
	for type_id: String in ["worker", "worker", "settler"]:
		ids.append(_add(type_id, _a, _at(3, 2)).id)
	var layer: UnitLayer = autofree(UnitLayer.new())
	layer.show_units(_state, _rules, HexLayout.new(40.0))
	var places: Dictionary[Vector2, bool] = {}
	for id: int in ids:
		places[layer.place_of(id)] = true
	assert_eq(places.size(), 3)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var view: MapView = autofree(MapView.new())
	var selection: SelectionController = SelectionController.new(session, _rules, view)
	selection.player_id = _a
	selection.set("_state", _state)
	var seen: Dictionary[int, bool] = {}
	for click: int in 3:
		selection.click(_at(3, 2))
		seen[selection.selected_id] = true
	assert_eq(seen.size(), 3)


# Helpers


func _submit(command: Command) -> String:
	return _simulation.submit(command).error


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
