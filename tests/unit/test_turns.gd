extends GutTest

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _c: int
var _d: int


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	var rows: Array[String] = []
	for row: int in 5:
		rows.append("G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_c = _state.add_player("C").id
	_d = _state.add_player("D").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	# These tests are about players who already know each other.
	for first: int in [_a, _b, _c, _d]:
		for second: int in [_a, _b, _c, _d]:
			if first < second:
				_state.diplomacy.meet(first, second)


func test_turn_advances_when_everyone_has_finished_in_any_order() -> void:
	for player: int in [_c, _a, _d]:
		assert_eq(_end(player), "")
		assert_eq(_state.turn, 1)
	assert_eq(_end(_b), "")
	assert_eq(_state.turn, 2)
	assert_true(_state.turns.can_act(_c))


func test_a_finished_player_cannot_act() -> void:
	_end(_a)
	assert_eq(_end(_a), "You have ended your turn")
	assert_eq(_war(_a, _b), "You have ended your turn")


func test_war_takes_effect_at_once_and_the_rest_of_the_turn_stays_live() -> void:
	assert_eq(_war(_a, _b), "")
	assert_true(_state.diplomacy.at_war(_b, _a))
	assert_true(_state.turns.can_act(_a))
	assert_true(_state.turns.can_act(_b))


func test_players_at_war_take_turns_from_the_next_turn() -> void:
	_war(_a, _b)
	_next_turn()
	assert_false(_state.turns.can_act(_b))
	assert_eq(_end(_b), "Waiting for A to finish")
	assert_true(_state.turns.can_act(_a))
	assert_true(_state.turns.can_act(_c), "peaceful players carry on")
	assert_true(_state.turns.can_act(_d))
	_end(_a)
	assert_true(_state.turns.can_act(_b))


func test_the_order_within_a_war_is_the_same_every_turn() -> void:
	_war(_b, _a)
	for i: int in 4:
		_next_turn()
		assert_eq(_acting(), [_a, _c, _d] as Array[int], "the lower ID moves first, whoever declared")


func test_a_war_chain_forms_one_group_and_separate_wars_run_in_parallel() -> void:
	_war(_a, _b)
	_war(_c, _b)
	assert_eq(_state.diplomacy.groups([_a, _b, _c, _d] as Array[int]), [[_a, _b, _c], [_d]])
	_next_turn()
	assert_eq(_acting(), [_a, _d] as Array[int])
	_end(_a)
	assert_eq(_acting(), [_b, _d] as Array[int], "B waits for A, C waits for B")
	_end(_b)
	assert_eq(_acting(), [_c, _d] as Array[int])


func test_two_wars_run_side_by_side() -> void:
	_war(_a, _b)
	_war(_c, _d)
	_next_turn()
	assert_eq(_acting(), [_a, _c] as Array[int])


func test_a_turn_with_a_war_group_can_be_completed() -> void:
	_war(_a, _b)
	_war(_b, _c)
	for i: int in 5:
		var turn: int = _state.turn
		_next_turn()
		assert_eq(_state.turn, turn + 1)


func test_war_commands_that_make_no_sense_are_rejected() -> void:
	assert_ne(_war(_a, _a), "")
	assert_ne(_war(_a, 999), "")
	_war(_a, _b)
	assert_eq(_war(_b, _a), "You are already at war")


func test_movement_refreshes_each_turn() -> void:
	var unit: Unit = _add("warrior", _a, Vector2i(2, 2))
	_simulation.submit(MoveUnitCommand.create(_a, unit.id, Vector2i(4, 2)))
	assert_eq(unit.moves_left, 0.0)
	_end(_a)
	assert_eq(unit.moves_left, 0.0, "not until the turn advances")
	_next_turn()
	assert_eq(unit.moves_left, 2.0)


func test_units_pass_through_others_at_peace_but_not_at_war() -> void:
	var unit: Unit = _add("warrior", _a, Vector2i(1, 2))
	var other: Vector2i = Vector2i(2, 2)
	var beyond: Vector2i = Vector2i(3, 2)
	_add("settler", _b, other)

	var peace: Movement.Search = Movement.search(_state, _rules, unit)
	assert_has(peace.destinations, beyond)
	assert_has(peace.path_to(beyond), other)
	assert_does_not_have(peace.destinations, other, "cannot end on another player's unit")

	_war(_a, _b)
	var war: Movement.Search = Movement.search(_state, _rules, unit)
	assert_false(war.remaining.has(other))


func test_turns_and_wars_survive_plain_data() -> void:
	_war(_a, _b)
	_next_turn()
	_end(_a)
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())
	assert_true(restored.diplomacy.at_war(_a, _b))
	assert_true(restored.turns.has_finished(_a))
	assert_true(restored.turns.can_act(_b))


func test_bad_turn_and_war_data_is_rejected() -> void:
	var good: Dictionary = _state.to_dict()
	var changes: Array[Dictionary] = [
		{"wars": [[_a, _a]]},
		{"wars": [[_a, 999]]},
		{"wars": "none"},
		{"turns": {"groups": [[_a, 999]], "finished": []}},
		{"turns": {"groups": [[_a], [_a]], "finished": []}},
		{"turns": {"groups": [], "finished": [999]}},
	]
	for change: Dictionary in changes:
		assert_null(
			GameState.from_dict(good.merged(change, true), GameTypes.entities()), str(change)
		)


func _end(player: int) -> String:
	return TestTurns.end(_simulation, player).error


func _war(player: int, target: int) -> String:
	return _simulation.submit(DeclareWarCommand.create(player, target)).error


func _acting() -> Array[int]:
	return _state.living_player_ids().filter(_state.turns.can_act)


## Ends the turn for everyone, in whatever order the wars require.
func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		_end(_acting()[0])


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit
