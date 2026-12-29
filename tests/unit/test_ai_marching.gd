extends GutTest
## An AI's soldiers do not get stuck on their way (#179).

var _rules: Ruleset
var _state: GameState


func before_each() -> void:
	_rules = TestRules.load()


func test_a_path_does_not_go_through_an_enemy_city() -> void:
	# A corridor with a long way round it.
	_new_map([
		"G G G G G G G G G G G G",
		"G M M M M M M M M M M G",
		"G G G G G G G G G G G G",
		"M M M M M M M M M M M M",
	])
	var city: City = _city(1, 5, 2)
	var soldier: Unit = _unit(2, "warrior", 3, 2)
	_state.diplomacy.declare_war(1, 2)
	var view: GameState = _view()

	var way: Array[Vector2i] = AiUnits.path(view, _rules, 2, view.get_entity(soldier.id) as Unit,
		func(hex: Vector2i) -> bool: return hex == _at(8, 2)
	)

	assert_false(way.is_empty(), "there is a way round")
	assert_does_not_have(way, city.position)


func test_a_soldier_goes_round_one_of_its_own_that_it_cannot_get_past() -> void:
	_new_map(_grass(12, 5))
	# One step a turn, so it cannot pass the one in front.
	_rules.units["warrior"].movement = 1
	var soldier: Unit = _unit(2, "warrior", 3, 2)
	_unit(2, "warrior", 4, 2)
	var view: GameState = _view()

	var moves: Array[Command] = AiUnits.go(view, _rules, 2, view.get_entity(soldier.id) as Unit,
		func(hex: Vector2i) -> bool: return hex == _at(8, 2)
	)

	assert_eq(moves.size(), 1)
	if moves.size() == 1:
		assert_eq(moves[0].validate(view, _rules), "")


func test_an_archer_in_range_on_water_comes_ashore() -> void:
	var archer: Unit = _besieger("archer", 9, 2)
	assert_eq(_state.map.distance(archer.position, _at(11, 2)), 2, "already in range")
	_assert_lands(archer)


func test_a_wounded_soldier_on_water_comes_ashore_to_heal() -> void:
	# Within the gathering distance of its own city, where it would wait.
	var soldier: Unit = _besieger("warrior", 6, 2)
	soldier.health = 30
	_assert_lands(soldier)


## A coast with the AI's city and an enemy's, at war, and one soldier of the AI's
## at sea with no city to guard.
func _besieger(type_id: String, column: int, row: int) -> Unit:
	var rows: Array[String] = []
	for i: int in 3:
		rows.append("G G G G G G G G G G G G G G")
	for i: int in 3:
		rows.append("W W W W W W W W W W W W W W")
	# The sea comes up to row 2, between the two cities.
	rows[2] = "G G G G G W W W W W G G G G"
	_new_map(rows)
	_rules.ai.muster_soldiers = 1
	_city(2, 3, 1)
	_city(1, 11, 2)
	# The oldest explores, and the one in the city guards it.
	_unit(2, "warrior", 0, 0)
	_unit(2, "warrior", 3, 1)
	_state.diplomacy.declare_war(1, 2)
	return _unit(2, type_id, column, row)


func _assert_lands(soldier: Unit) -> void:
	var view: GameState = _view()
	# Only this one is free to move.
	for entity: SimEntity in view.entities.values():
		if entity is Unit and entity.id != soldier.id:
			(entity as Unit).moves_left = 0
	var moves: Array[Command] = AiWar.march(view, _rules, 2)
	assert_eq(moves.size(), 1, "it moves")
	if moves.size() != 1:
		return
	var move: MoveUnitCommand = moves[0] as MoveUnitCommand
	assert_eq(move.unit_id, soldier.id)
	assert_false(_rules.terrain.is_water(_state.map.get_tile(move.destination)), "onto land")


func _new_map(rows: Array) -> void:
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain", "W": "water"}, "features": {},
		"rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)


func _grass(width: int, height: int) -> Array:
	var rows: Array = []
	for i: int in height:
		rows.append(" ".join(range(width).map(func(_column: int) -> String: return "G")))
	return rows


## The AI's view, having explored the whole map.
func _view() -> GameState:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.memory_of(2).record(_state, all)
	_state.explored.get_or_add(2, {}).merge(all)
	Visibility.reveal(_state, _rules, 2)
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
