extends GutTest
## An AI remembers the enemy soldiers it has seen (#111).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _human: int
var _ai: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_human = _state.add_player("Human").id
	var computer: PlayerState = _state.add_player("Computer")
	computer.ai = true
	_ai = computer.id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_unit(_ai, "warrior", 5, 4)


func test_the_games_data_says_how_long_units_are_remembered() -> void:
	assert_eq(Ruleset.load_from("res://data/").ai.memory_turns, 20)


func test_an_enemy_soldier_in_sight_is_noted() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	enemy.health = 60
	_state.turn = 3
	_look()
	var noted: Sighting = _noted(enemy.id)
	assert_not_null(noted)
	if noted == null:
		return
	assert_eq(
		[noted.owner_id, noted.type_id, noted.health, noted.position, noted.turn],
		[_human, "warrior", 60, enemy.position, 3]
	)


func test_civilians_its_own_units_and_the_unseen_are_not_noted() -> void:
	_unit(_human, "settler", 6, 4)
	_unit(_human, "warrior", 20, 4)
	_look()
	assert_eq(_state.sightings_of(_ai).size(), 0)


func test_humans_keep_no_such_memory() -> void:
	_unit(_human, "warrior", 6, 4)
	_look()
	assert_eq(_state.sightings_of(_human).size(), 0)


func test_a_unit_seen_again_is_noted_once_where_it_now_is() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	enemy.position = _at(5, 5)
	_state.turn = 2
	_look()
	assert_eq(_state.sightings_of(_ai).size(), 1)
	assert_eq([_noted(enemy.id).position, _noted(enemy.id).turn], [_at(5, 5), 2])


func test_a_unit_gone_from_sight_is_remembered_for_so_many_turns() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	enemy.position = _at(20, 4)
	_state.turn = 1 + _rules.ai.memory_turns
	_look()
	assert_not_null(_noted(enemy.id))
	assert_eq(_noted(enemy.id).position, _at(6, 4), "where it was last seen")
	_state.turn += 1
	_look()
	assert_null(_noted(enemy.id))


func test_a_unit_destroyed_in_sight_is_forgotten() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	_state.remove_entity(enemy.id)
	_look()
	assert_null(_noted(enemy.id))


func test_a_unit_destroyed_out_of_sight_is_still_remembered() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	enemy.position = _at(20, 4)
	_look()
	_state.remove_entity(enemy.id)
	_look()
	assert_not_null(_noted(enemy.id), "it has no way to know")


func test_a_move_into_sight_is_noted() -> void:
	var enemy: Unit = _unit(_human, "warrior", 9, 4)
	_look()
	assert_null(_noted(enemy.id))
	var move: MoveUnitCommand = MoveUnitCommand.create(_human, enemy.id, _at(7, 4))
	assert_eq(_simulation.submit(move).error, "")
	assert_not_null(_noted(enemy.id))


func test_only_the_ai_itself_is_shown_what_it_remembers() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	var mine: GameState = GameState.from_dict(
		Visibility.view_data(_state, _rules, _ai), GameTypes.entities()
	)
	var theirs: GameState = GameState.from_dict(
		Visibility.view_data(_state, _rules, _human), GameTypes.entities()
	)
	assert_true(mine.sightings_of(_ai).has(enemy.id))
	assert_eq(theirs.sightings.size(), 0)


func test_it_is_kept_in_a_save() -> void:
	var enemy: Unit = _unit(_human, "warrior", 6, 4)
	_look()
	var copy: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	var noted: Sighting = copy.sightings_of(_ai).get(enemy.id)
	assert_not_null(noted)
	if noted != null:
		assert_eq([noted.type_id, noted.position, noted.turn], ["warrior", enemy.position, 1])


func test_a_save_from_before_it_still_loads() -> void:
	var data: Dictionary = _state.to_dict()
	data.erase("sightings")
	var copy: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_not_null(copy)


func _look() -> void:
	Visibility.reveal(_state, _rules, _ai)


func _noted(unit_id: int) -> Sighting:
	return _state.sightings_of(_ai).get(unit_id)


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
