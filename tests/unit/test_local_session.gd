extends GutTest

const RollCommand = preload("res://tests/support/roll_command.gd")
const Token = preload("res://tests/support/token_entity.gd")

var _simulation: Simulation
var _session: LocalSession
var _received: Array[Dictionary]
var _rejected: Array[Dictionary]


func before_each() -> void:
	var command_types: TypeRegistry = TypeRegistry.new()
	command_types.register(RollCommand)
	var entity_types: TypeRegistry = TypeRegistry.new()
	entity_types.register(Token)

	var state: GameState = GameState.new(12345)
	state.add_player("First")
	state.add_player("Second")
	_simulation = Simulation.new(state, command_types, Ruleset.new())
	_session = LocalSession.new(_simulation, entity_types)

	_received = []
	_rejected = []
	_session.events_received.connect(_on_events_received)
	_session.command_rejected.connect(_on_command_rejected)


func test_every_player_is_local() -> void:
	assert_eq(_session.local_player_ids(), [1, 2] as Array[int])


func test_each_local_player_receives_their_own_copy_of_events() -> void:
	_session.submit(_roll(1, 6))
	assert_eq(_received.size(), 2)
	assert_eq(_received[0]["player_id"], 1)
	assert_eq(_received[1]["player_id"], 2)
	var first: GameEvent = _received[0]["events"][0]
	var second: GameEvent = _received[1]["events"][0]
	assert_eq(first.to_dict(), second.to_dict())
	assert_ne(first, second)


func test_players_can_act_in_any_order() -> void:
	for player_id: int in [2, 2, 1, 2]:
		_session.submit(_roll(player_id, 6))
	assert_eq(_logged_players(), [2, 2, 1, 2])


func test_rejection_is_reported_and_changes_nothing() -> void:
	_session.submit(_roll(1, 1))
	_session.submit(_roll(99, 6))
	assert_eq(_rejected, [
		{"player_id": 1, "reason": "Too few sides"},
		{"player_id": 99, "reason": "Unknown player"},
	] as Array[Dictionary])
	assert_eq(_received.size(), 0)
	assert_eq(_simulation.command_log.size(), 0)


func test_reusing_a_command_object_does_not_change_history() -> void:
	var command: RollCommand = _roll(1, 6)
	_session.submit(command)
	command.sides = 20
	assert_eq(_simulation.command_log[0]["data"]["sides"], 6)


func test_command_submitted_by_a_handler_waits_its_turn() -> void:
	var reply: Callable = func(player_id: int, _events: Array[GameEvent]) -> void:
		if player_id == 1 and _simulation.command_log.size() == 1:
			_session.submit(_roll(2, 6))
	_session.events_received.connect(reply)
	_session.submit(_roll(1, 6))

	var token_ids: Array[int] = []
	for entry: Dictionary in _received:
		token_ids.append(entry["events"][0].data["token_id"])
	# Both players hear about the first roll before either hears about the reply.
	assert_eq(token_ids, [1, 1, 2, 2] as Array[int])


func test_view_shows_the_game_without_the_random_generator() -> void:
	_session.submit(_roll(1, 6))
	var view: GameState = _session.get_view(1)
	assert_eq(view.players.size(), 1, "the other has not been met")
	assert_eq(view.entities.size(), 1)
	assert_ne(view.rng.seed, _simulation.state.rng.seed)
	assert_ne(view.rng.state, _simulation.state.rng.state)


func test_changing_a_view_does_not_change_the_game() -> void:
	_session.submit(_roll(1, 6))
	var before: Dictionary = _simulation.state.to_dict()
	var view: GameState = _session.get_view(1)
	view.turn = 50
	view.players[1].name = "Changed"
	view.entities.clear()
	assert_eq(_simulation.state.to_dict(), before)


func test_no_view_for_an_unknown_player() -> void:
	assert_null(_session.get_view(99))


func _roll(player_id: int, sides: int) -> RollCommand:
	var command: RollCommand = RollCommand.new()
	command.player_id = player_id
	command.sides = sides
	return command


func _logged_players() -> Array:
	return _simulation.command_log.map(
		func(entry: Dictionary) -> int: return entry["player_id"]
	)


func _on_events_received(player_id: int, events: Array[GameEvent]) -> void:
	_received.append({"player_id": player_id, "events": events})


func _on_command_rejected(player_id: int, reason: String) -> void:
	_rejected.append({"player_id": player_id, "reason": reason})
