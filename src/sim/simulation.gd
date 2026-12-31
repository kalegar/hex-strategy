class_name Simulation
extends RefCounted
## Applies commands to a game state, in the order received, and records them.
##
## The same starting state and the same log always give the same result.

var state: GameState
## Every command applied so far, as plain data.
var command_log: Array[Dictionary] = []

var _command_types: TypeRegistry
var rules: Ruleset


func _init(game_state: GameState, command_types: TypeRegistry, game_rules: Ruleset) -> void:
	state = game_state
	_command_types = command_types
	rules = game_rules
	_reveal_all()


## Validates the command and, if it is allowed, applies it.
func submit(command: Command) -> CommandResult:
	if not state.players.has(command.player_id):
		return CommandResult.new("Unknown player")
	if state.winner != 0:
		return CommandResult.new("The game is over")
	if state.players[command.player_id].eliminated:
		return CommandResult.new("You have been eliminated")
	if not command.allowed_out_of_turn(state):
		if state.turns.has_finished(command.player_id):
			return CommandResult.new("You have ended your turn")
		var ahead: int = state.turns.waiting_for(command.player_id)
		if ahead != 0:
			var who: String = "another player"
			if state.diplomacy.has_met(command.player_id, ahead):
				who = state.players[ahead].called()
			return CommandResult.new("Waiting for %s to finish" % who)
	var error: String = command.validate(state, rules)
	if not error.is_empty():
		return CommandResult.new(error)
	return _apply(command)


## Ends an AI's turn even though something is still waiting for it, so that a
## fault in the AI cannot stall the game. Humans cannot be ended this way.
func force_end_turn(player_id: int) -> CommandResult:
	if state.winner != 0 or not state.players.has(player_id) or not state.players[player_id].ai \
			or not state.turns.can_act(player_id):
		return CommandResult.new("That turn cannot be ended")
	var events: Array[GameEvent] = []
	# A blocked queued move holds the turn once, and is dropped as it does.
	while not state.turns.has_finished(player_id) and state.winner == 0:
		var result: CommandResult = _apply(EndTurnCommand.create(player_id))
		events.append_array(result.events)
		if state.turns.has_finished(player_id) or not result.events.any(
			func(event: GameEvent) -> bool: return event.type == "turn_held"
		):
			break
	return CommandResult.new("", events)


func _apply(command: Command) -> CommandResult:
	# Recorded before applying, in case apply changes the command's own fields.
	command_log.append(command.to_dict())
	var strangers: Array[Vector2i] = _strangers()
	var events: Array[GameEvent] = command.apply(state, rules)
	# Peace, an agreement ending or borders growing can leave a unit inside.
	events.append_array(Borders.expel(state, rules))
	# War declared, or a guard gone, can leave a route beside an enemy.
	events.append_array(TradeRoutes.sweep(state, rules))
	events.append_array(Orders.wake_alerted(state, rules))
	var sight: Dictionary[int, Dictionary] = _reveal_all()
	for pair: Vector2i in strangers:
		if state.diplomacy.has_met(pair.x, pair.y):
			events.append(GameEvent.new("players_met", {"other_id": pair.y}, pair.x))
			events.append(GameEvent.new("players_met", {"other_id": pair.x}, pair.y))
	var result: CommandResult = CommandResult.new("", events)
	result.sight = sight
	return result


## Decodes and submits a command received as plain data.
func submit_data(input: Variant) -> CommandResult:
	var command: Command = Command.from_dict(input, _command_types)
	if command == null:
		return CommandResult.new("Malformed or unknown command")
	return submit(command)


## Returns what each player can see.
func _reveal_all() -> Dictionary[int, Dictionary]:
	var sight: Dictionary[int, Dictionary] = {}
	for player_id: int in state.players:
		sight[player_id] = Visibility.reveal(state, rules, player_id)
	return sight


## The pairs of players who have not met.
func _strangers() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for a: int in state.players:
		for b: int in state.players:
			if a < b and not state.diplomacy.has_met(a, b):
				result.append(Vector2i(a, b))
	return result
