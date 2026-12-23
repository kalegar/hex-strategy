extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _c: int


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(3)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_c = _state.add_player("C").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_only_the_first_city_is_a_capital() -> void:
	var first: City = _city(_a, _at(2, 4))
	var second: City = _city(_a, _at(8, 4))
	assert_eq([first.capital_of, second.capital_of], [_a, 0])


func test_taking_every_capital_wins() -> void:
	_city(_a, _at(2, 4))
	var theirs: City = _city(_b, _at(7, 4))
	_city(_b, _at(12, 4))
	var third: City = _city(_c, _at(7, 8))

	var events: Array[GameEvent] = _take(_a, theirs)
	assert_eq(_state.winner, 0, "C still holds its capital")
	assert_false(_state.players[_b].eliminated, "B has another city")
	assert_eq(events.filter(_of_type("game_won")).size(), 0)

	events = _take(_a, third)
	assert_eq(_state.winner, _a)
	assert_eq(events.filter(_of_type("game_won"))[0].audience, 0)


func test_a_player_who_has_not_founded_a_capital_delays_victory() -> void:
	_city(_a, _at(2, 4))
	var theirs: City = _city(_b, _at(7, 4))
	_city(_b, _at(12, 4))
	_add("settler", _c, _at(7, 8))
	_take(_a, theirs)
	assert_eq(_state.winner, 0)


func test_a_player_with_nothing_left_is_eliminated() -> void:
	_city(_a, _at(2, 4))
	var theirs: City = _city(_b, _at(7, 4))
	_city(_c, _at(7, 8))
	var army: Unit = _add("warrior", _b, _at(14, 4))
	var events: Array[GameEvent] = _take(_a, theirs)
	assert_true(_state.players[_b].eliminated)
	assert_null(_state.get_entity(army.id))
	assert_eq(_state.living_player_ids(), [_a, _c] as Array[int])
	assert_eq(events.filter(_of_type("player_eliminated"))[0].data["player_id"], _b)
	assert_eq(TestTurns.end(_simulation, _b).error, "You have been eliminated")
	assert_ne(_simulation.submit(DeclareWarCommand.create(_c, _b)).error, "")


func test_a_city_or_a_settler_keeps_a_player_in() -> void:
	_city(_a, _at(2, 4))
	var theirs: City = _city(_b, _at(7, 4))
	_add("settler", _b, _at(14, 4))
	_city(_c, _at(7, 8))
	_take(_a, theirs)
	assert_false(_state.players[_b].eliminated)


func test_capturing_the_last_settler_eliminates() -> void:
	var settler: Unit = _add("settler", _b, _at(5, 4))
	_add("settler", _c, _at(14, 4))
	var warrior: Unit = _add("warrior", _a, _at(4, 4))
	_war(_a, _b)
	_simulation.submit(AttackCommand.create(_a, warrior.id, settler.position))
	assert_true(_state.players[_b].eliminated)


func test_capturing_an_escorted_last_settler_eliminates() -> void:
	var other: Unit = _add("warrior", _b, _at(14, 4))
	_add("settler", _c, _at(14, 8))
	var events: Array[GameEvent] = _take_escorted_settler()
	assert_true(_state.players[_b].eliminated)
	assert_null(_state.get_entity(other.id))
	assert_eq(events.filter(_of_type("player_eliminated"))[0].data["player_id"], _b)
	assert_eq(_state.winner, 0, "C is still in")


func test_capturing_an_escorted_last_settler_can_win_the_game() -> void:
	_state.players[_c].eliminated = true
	var events: Array[GameEvent] = _take_escorted_settler()
	assert_eq(_state.winner, _a)
	assert_eq(events.filter(_of_type("game_won")).size(), 1)


func test_losing_an_escorted_settler_leaves_a_player_with_a_city_in() -> void:
	_city(_b, _at(12, 4))
	_take_escorted_settler()
	assert_false(_state.players[_b].eliminated)


func test_losing_an_escorted_settler_leaves_a_player_with_another_in() -> void:
	_add("settler", _b, _at(14, 4))
	_take_escorted_settler()
	assert_false(_state.players[_b].eliminated)


func test_shooting_an_escort_leaves_its_settler() -> void:
	var settler: Unit = _add("settler", _b, _at(5, 4))
	var escort: Unit = _add("warrior", _b, settler.position)
	escort.health = 1
	var archer: Unit = _add("archer", _a, _at(3, 4))
	_war(_a, _b)
	_simulation.submit(AttackCommand.create(_a, archer.id, settler.position))
	assert_null(_state.get_entity(escort.id))
	assert_eq(settler.owner_id, _b)
	assert_false(_state.players[_b].eliminated)


func test_the_last_player_left_wins_and_the_game_stops() -> void:
	_state.players[_c].eliminated = true
	var settler: Unit = _add("settler", _b, _at(5, 4))
	var warrior: Unit = _add("warrior", _a, _at(4, 4))
	_war(_a, _b)
	_simulation.submit(AttackCommand.create(_a, warrior.id, settler.position))
	assert_eq(_state.winner, _a)
	assert_eq(TestTurns.end(_simulation, _a).error, "The game is over")


func test_nobody_waits_for_an_eliminated_player() -> void:
	_city(_a, _at(2, 4))
	var theirs: City = _city(_c, _at(7, 4))
	_city(_b, _at(12, 4))
	_war(_a, _c)
	_war(_b, _c)
	_next_turn()
	# A moves first in the group A, B, C.
	_take(_a, theirs)
	var turn: int = _state.turn
	TestTurns.end(_simulation, _a)
	assert_eq(TestTurns.end(_simulation, _b).error, "")
	assert_eq(_state.turn, turn + 1)


func test_outcomes_survive_plain_data_and_views() -> void:
	var city: City = _city(_a, _at(2, 4))
	_state.players[_c].eliminated = true
	_state.winner = _a
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())
	_add("warrior", _b, city.position + Vector2i(2, 0))
	var view: GameState = LocalSession.new(_simulation, GameTypes.entities()).get_view(_b)
	assert_eq(view.winner, _a)
	assert_true(view.players[_c].eliminated)
	assert_eq((view.get_entity(city.id) as City).capital_of, _a)


func test_the_main_screen_announces_the_winner() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	var session: LocalSession = main.get("_session")
	var state: GameState = session.get("_simulation").state
	var ids: Array[int] = state.living_player_ids()
	# Leaves the second player with a lone settler beside the first player's warrior.
	for entity: SimEntity in state.entities.values():
		if entity.owner_id == ids[1]:
			state.remove_entity(entity.id)
	var hex: Vector2i = Hex.neighbor(Hex.from_offset(Vector2i(3, 3)), 5)
	var settler: Unit = Unit.create(_rules.units["settler"], ids[1], hex)
	state.add_entity(settler)
	var warrior: Unit = null
	for unit: Unit in state.units_at(Hex.from_offset(Vector2i(3, 3))):
		if unit.type_id == "warrior":
			warrior = unit
	var outcome: OutcomeScreen = main.get_node("Hud/Outcome")
	assert_false(outcome.visible)

	state.diplomacy.meet(ids[0], ids[1])
	session.submit(DeclareWarCommand.create(ids[0], ids[1]))
	session.submit(AttackCommand.create(ids[0], warrior.id, hex))

	assert_true(outcome.visible)


func test_the_main_screen_announces_a_defeat() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	var outcome: OutcomeScreen = main.get_node("Hud/Outcome")
	var session: LocalSession = main.get("_session")
	(session.get("_simulation") as Simulation).state.diplomacy.meet(1, 2)
	main.call("_refresh")
	var view: GameState = main.get("_view")
	main.call("_announce", [
		GameEvent.new("player_eliminated", {"player_id": view.living_player_ids()[1]})
	] as Array[GameEvent])
	assert_true(outcome.visible)
	var texts: Array = outcome.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)
	assert_has(texts, "Player 2 has been defeated")


## Has a warrior of this player capture the city.
func _take(player: int, city: City) -> Array[GameEvent]:
	var warrior: Unit = _add("warrior", player, city.position - Vector2i(1, 0))
	_war(player, city.owner_id)
	city.health = 1
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(player, warrior.id, city.position)
	)
	assert_eq(result.error, "")
	_state.remove_entity(warrior.id)
	return result.events


## Has a warrior of A destroy the escort of B's settler, and take the settler.
func _take_escorted_settler() -> Array[GameEvent]:
	var settler: Unit = _add("settler", _b, _at(5, 4))
	var escort: Unit = _add("warrior", _b, settler.position)
	escort.health = 1
	var warrior: Unit = _add("warrior", _a, _at(4, 4))
	_war(_a, _b)
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_a, warrior.id, settler.position)
	)
	assert_eq(result.error, "")
	assert_eq(settler.owner_id, _a, "captured")
	return result.events


func _of_type(type: String) -> Callable:
	return func(event: GameEvent) -> bool: return event.type == type


func _war(player: int, target: int) -> void:
	_state.diplomacy.declare_war(player, target)


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player: int in [_a, _b, _c]:
			TestTurns.end(_simulation, player)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _city(owner: int, hex: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, hex)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
