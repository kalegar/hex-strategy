class_name LocalSession
extends GameSession
## A game run on this machine, with every player local (hotseat).
##
## Commands and events are copied through their plain-data form, as they would be
## over a network, so that nothing works only because objects are shared.

var _simulation: Simulation
var _entity_types: TypeRegistry
var _pending: Array[Dictionary] = []
var _processing: bool = false


func _init(simulation: Simulation, entity_types: TypeRegistry) -> void:
	_simulation = simulation
	_entity_types = entity_types


func local_player_ids() -> Array[int]:
	var ids: Array[int] = _simulation.state.players.keys()
	ids.sort()
	return ids


func acting_player_ids() -> Array[int]:
	var state: GameState = _simulation.state
	return local_player_ids().filter(
		func(id: int) -> bool: return not state.players[id].eliminated and state.turns.can_act(id)
	)


## Commands are applied in the order received. One submitted from a signal
## handler waits until every player has been told about the current one.
func submit(command: Command) -> void:
	_pending.append(command.to_dict().duplicate(true))
	if _processing:
		return
	_processing = true
	while not _pending.is_empty():
		_process(_pending.pop_front())
	_processing = false


func get_view(player_id: int) -> GameState:
	if not _simulation.state.players.has(player_id):
		return null
	var data: Dictionary = Visibility.view_data(_simulation.state, _simulation.rules, player_id)
	return GameState.from_dict(data, _entity_types)


func save_game(path: String) -> String:
	return SaveGame.write(path, _simulation.state)


func _process(command_data: Dictionary) -> void:
	var result: CommandResult = _simulation.submit_data(command_data)
	if not result.is_ok():
		var sender: int = command_data["player_id"]
		command_rejected.emit(sender, result.error)
		return
	for player_id: int in local_player_ids():
		var copies: Array[GameEvent] = []
		for event: GameEvent in result.events:
			if event.audience == 0 or event.audience == player_id:
				copies.append(GameEvent.from_dict(event.to_dict()))
		events_received.emit(player_id, copies)
