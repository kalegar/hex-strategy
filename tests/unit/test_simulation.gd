extends GutTest

const RollCommand = preload("res://tests/support/roll_command.gd")
const Token = preload("res://tests/support/token_entity.gd")

const SEED: int = 12345

var _command_types: TypeRegistry
var _entity_types: TypeRegistry


func before_each() -> void:
	_command_types = TypeRegistry.new()
	_command_types.register(RollCommand)
	_entity_types = TypeRegistry.new()
	_entity_types.register(Token)


func test_applying_a_command_changes_state_and_emits_events() -> void:
	var simulation: Simulation = _new_simulation(SEED)
	var result: CommandResult = simulation.submit(_roll(1, 6))
	assert_true(result.is_ok())
	assert_eq(result.events.size(), 1)
	var token_id: int = result.events[0].data["token_id"]
	var token: Token = simulation.state.get_entity(token_id) as Token
	assert_eq(token.owner_id, 1)
	assert_between(token.value, 1, 6)


func test_same_seed_and_log_produce_the_same_state() -> void:
	var original: Simulation = _new_simulation(SEED)
	_play(original, 20)

	var replay: Simulation = _new_simulation(SEED)
	for entry: Dictionary in original.command_log:
		assert_true(replay.submit_data(_through_json(entry)).is_ok())

	assert_eq(_snapshot(replay), _snapshot(original))
	assert_eq(replay.command_log.size(), 20)


func test_different_seeds_produce_different_states() -> void:
	var first: Simulation = _new_simulation(SEED)
	var second: Simulation = _new_simulation(SEED + 1)
	_play(first, 20)
	_play(second, 20)
	assert_ne(_snapshot(first), _snapshot(second))


func test_restored_state_continues_identically() -> void:
	var original: Simulation = _new_simulation(SEED)
	_play(original, 10)
	var restored_state: GameState = GameState.from_dict(
		_through_json(original.state.to_dict()), _entity_types
	)
	assert_not_null(restored_state)
	var restored: Simulation = Simulation.new(restored_state, _command_types, Ruleset.new())
	assert_eq(_snapshot(restored), _snapshot(original))

	_play(original, 10)
	_play(restored, 10)
	assert_eq(_snapshot(restored), _snapshot(original))


func test_large_seed_survives_json() -> void:
	var large_seed: int = -8765432109876543210
	var state: GameState = GameState.new(large_seed)
	var restored: GameState = GameState.from_dict(_through_json(state.to_dict()), _entity_types)
	assert_eq(restored.rng.seed, large_seed)
	assert_eq(restored.rng.state, state.rng.state)


func test_rejected_commands_change_nothing() -> void:
	var simulation: Simulation = _new_simulation(SEED)
	var before: String = _snapshot(simulation)

	assert_eq(simulation.submit(_roll(1, 1)).error, "Too few sides")
	assert_eq(simulation.submit(_roll(99, 6)).error, "Unknown player")

	assert_eq(_snapshot(simulation), before)
	assert_eq(simulation.command_log.size(), 0)


func test_malformed_command_data_is_rejected() -> void:
	var simulation: Simulation = _new_simulation(SEED)
	var good: Dictionary = _roll(1, 6).to_dict()
	var bad_inputs: Array = [
		null,
		"test_roll",
		{},
		good.merged({"type": "no_such_command"}, true),
		good.merged({"player_id": 1.5}, true),
		good.merged({"player_id": "1"}, true),
		good.merged({"data": {}}, true),
		good.merged({"data": {"sides": INF}}, true),
	]
	for input: Variant in bad_inputs:
		assert_false(simulation.submit_data(input).is_ok(), str(input))
	assert_eq(simulation.command_log.size(), 0)


func test_malformed_state_data_is_rejected() -> void:
	var simulation: Simulation = _new_simulation(SEED)
	_play(simulation, 1)
	var good: Dictionary = simulation.state.to_dict()
	var token: Dictionary = good["entities"][0]
	var bad_inputs: Array = [
		null,
		{},
		good.merged({"rng_state": "abc"}, true),
		good.merged({"next_id": 1}, true),
		good.merged({"entities": [token, token]}, true),
		good.merged({"entities": [token.merged({"owner_id": 99}, true)]}, true),
		good.merged({"entities": [token.merged({"type": "no_such_entity"}, true)]}, true),
	]
	for input: Variant in bad_inputs:
		assert_null(GameState.from_dict(input, _entity_types), str(input))


func test_players_are_numbered_from_their_own_counter() -> void:
	var state: GameState = GameState.new()
	assert_eq(state.add_player("A").id, 1)
	assert_eq(state.add_entity(Token.new()).id, 1)
	assert_eq(state.add_entity(Token.new()).id, 2)
	assert_eq(state.add_player("B").id, 2)
	assert_eq(state.add_player("C").id, 3)
	assert_eq(state.add_entity(Token.new()).id, 3)


func test_a_player_and_an_entity_may_share_an_id_when_loading() -> void:
	var simulation: Simulation = _new_simulation(SEED)
	_play(simulation, 1)
	var good: Dictionary = simulation.state.to_dict()
	var player: Dictionary = good["players"][0]
	var token: Dictionary = good["entities"][0].merged({"id": player["id"]}, true)
	var shared: Dictionary = good.merged({"entities": [token]}, true)
	assert_not_null(GameState.from_dict(shared, _entity_types))
	for bad: Dictionary in [
		shared.merged({"entities": [token, token]}, true),
		good.merged({"players": [player, player]}, true),
		good.merged({"players": [player.merged({"id": 0}, true)]}, true),
	]:
		assert_null(GameState.from_dict(bad, _entity_types), str(bad["players"]))


func test_events_round_trip() -> void:
	var event: GameEvent = GameEvent.new("moved", {"to": PlainData.hex_to_data(Vector2i(2, -3))})
	var decoded: GameEvent = GameEvent.from_dict(_through_json(event.to_dict()))
	assert_eq(decoded.type, "moved")
	assert_eq(PlainData.read_hex(decoded.data, "to"), Vector2i(2, -3))


func test_ids_are_unique_and_not_reused() -> void:
	var state: GameState = GameState.new()
	state.add_player("A")
	var first: SimEntity = state.add_entity(Token.new())
	state.remove_entity(first.id)
	var second: SimEntity = state.add_entity(Token.new())
	assert_ne(second.id, first.id)
	assert_null(state.get_entity(first.id))


func test_only_plain_data_is_accepted() -> void:
	assert_true(PlainData.is_plain({"a": [1, 2.5, "b", null, true]}))
	assert_false(PlainData.is_plain(RefCounted.new()))
	assert_false(PlainData.is_plain({"a": [Vector2i.ZERO]}))
	assert_false(PlainData.is_plain({1: "int key"}))
	assert_false(PlainData.is_plain(NAN))


func _new_simulation(rng_seed: int) -> Simulation:
	var state: GameState = GameState.new(rng_seed)
	state.add_player("First")
	state.add_player("Second")
	return Simulation.new(state, _command_types, Ruleset.new())


func _play(simulation: Simulation, count: int) -> void:
	for i: int in count:
		simulation.submit(_roll(1 + i % 2, 1000))


func _roll(player_id: int, sides: int) -> RollCommand:
	var command: RollCommand = RollCommand.new()
	command.player_id = player_id
	command.sides = sides
	return command


func _through_json(data: Dictionary) -> Variant:
	return JSON.parse_string(JSON.stringify(data))


func _snapshot(simulation: Simulation) -> String:
	return JSON.stringify(simulation.state.to_dict())
