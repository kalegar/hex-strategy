class_name LocalSession
extends GameSession
## A game run on this machine. Every human player is local (hotseat), and the AI
## players are played here too.
##
## Commands and events are copied through their plain-data form, as they would be
## over a network, so that nothing works only because objects are shared.

## An AI turn that runs longer than this is taken to be going round in circles.
const MAX_AI_COMMANDS: int = 1000

## Decides for the AI players. Replaced by tests.
var ai: AiPlayer = AiPlayer.new()

var _simulation: Simulation
var _entity_types: TypeRegistry
var _pending: Array[Dictionary] = []
var _processing: bool = false
## Commands of the AI turn under way that were refused, so as not to try again.
var _refused: Dictionary[String, bool] = {}
var _ai_commands: int = 0
## The view each local player last asked for, as plain data.
var _told: Dictionary[int, Dictionary] = {}
## The view of a player being told of an AI command, so that it is not worked out
## again when they ask for it.
var _fresh: Dictionary[int, Dictionary] = {}
## What each player can see, as worked out by the command they are being told of.
var _sight: Dictionary[int, Dictionary] = {}


func _init(simulation: Simulation, entity_types: TypeRegistry) -> void:
	_simulation = simulation
	# Nothing in a game being played changes the ground.
	_simulation.state.map.keeps_sights = true
	_entity_types = entity_types


## The human players. AI players are not local: nothing they see is shown.
func local_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _simulation.state.players:
		if not _simulation.state.players[id].ai:
			ids.append(id)
	ids.sort()
	return ids


func acting_player_ids() -> Array[int]:
	var state: GameState = _simulation.state
	return local_player_ids().filter(
		func(id: int) -> bool: return not state.players[id].eliminated and state.turns.can_act(id)
	)


## Commands are applied in the order received. One submitted from a signal
## handler waits until every player has been told about the current one.
##
## AI players answer offers as soon as they are made. They take their turns once
## every human has finished: before this returns, unless the session is paced.
func submit(command: Command) -> void:
	_pending.append(command.to_dict().duplicate(true))
	if _processing:
		return
	_processing = true
	_settle()
	while not paced and is_ai_playing() and _step_ai():
		_settle()
	_processing = false


func is_ai_playing() -> bool:
	var state: GameState = _simulation.state
	return state.winner == 0 and _human_is_playing() and state.living_player_ids().any(
		func(id: int) -> bool: return state.players[id].ai and state.turns.can_act(id)
	)


func advance(budget_msec: int) -> void:
	if _processing:
		return
	_processing = true
	var until: int = Time.get_ticks_msec() + budget_msec
	while is_ai_playing() and _step_ai():
		_settle()
		if Time.get_ticks_msec() >= until:
			break
	_processing = false


func suggest_deal(
	player_id: int, other_id: int, gives: Array[DealItem], asks: Array[DealItem],
	original: Deal = null
) -> Deal:
	var state: GameState = _simulation.state
	if state.winner != 0 or not state.players.has(player_id) or state.players[player_id].ai \
			or not state.players.has(other_id) or not state.players[other_id].ai \
			or state.players[other_id].eliminated \
			or not state.diplomacy.has_met(player_id, other_id):
		return null
	var draft: Deal = Deal.new(player_id, other_id)
	draft.gives = gives
	draft.asks = asks
	return ai.suggest(
		_view_of(other_id), _view_of(player_id), _simulation.rules, draft, original
	)


## Applies the commands waiting, and has the AI answer the offers they leave.
func _settle() -> void:
	while true:
		if not _pending.is_empty():
			_process(_pending.pop_front())
		elif not _answer_offers():
			return


## Plays AI turns until the turn number changes or a human has to act. Only needed
## in a game without humans, which submit() leaves alone so that it can return.
func play_ai_turn() -> void:
	var state: GameState = _simulation.state
	var turn: int = state.turn
	_processing = true
	while state.turn == turn and (_answer_offers() or _step_ai()):
		pass
	_processing = false


func get_view(player_id: int) -> GameState:
	var state: GameState = _simulation.state
	if not state.players.has(player_id) or state.players[player_id].ai:
		return null
	var data: Dictionary = _fresh[player_id] if _fresh.has(player_id) \
			else _view_data(player_id)
	_told[player_id] = data
	return _snapshot(data)


func save_game(path: String) -> String:
	return SaveGame.write(path, _simulation.state)


func _view_of(player_id: int) -> GameState:
	return _snapshot(_view_data(player_id))


func _view_data(player_id: int) -> Dictionary:
	var seen: Dictionary[Vector2i, bool] = {}
	if _sight.has(player_id):
		seen = _sight[player_id]
	return Visibility.view_data(_simulation.state, _simulation.rules, player_id, seen)


## A view is never changed, so what it shows its player is worked out only once,
## and tiles that are alike can be one.
func _snapshot(data: Dictionary) -> GameState:
	var view: GameState = GameState.from_dict(data, _entity_types, true)
	view.keeps_sight = true
	view.water_bodies = _simulation.state.water_bodies
	return view


func _process(command_data: Dictionary) -> void:
	var result: CommandResult = _simulation.submit_data(command_data)
	if not result.is_ok():
		var sender: int = command_data["player_id"]
		command_rejected.emit(sender, result.error)
		return
	_sight = result.sight
	_publish(result.events, command_data["player_id"])
	_sight = {}


## Tells each local player of a command, unless it was an AI's and they cannot
## tell that anything happened: no events for them, and the same view as before.
## Events alone would not do, as a unit that steps out of sight sends none.
func _publish(events: Array[GameEvent], sender: int) -> void:
	for player_id: int in local_player_ids():
		var copies: Array[GameEvent] = []
		for event: GameEvent in events:
			if event.audience == 0 or event.audience == player_id:
				copies.append(GameEvent.from_dict(event.to_dict()))
		if _simulation.state.players[sender].ai:
			var data: Dictionary = _view_data(player_id)
			if copies.is_empty() and data == _told.get(player_id, {}):
				continue
			_fresh[player_id] = data
		else:
			# Not worked out here, so only asking for the view tells what it is.
			_told.erase(player_id)
		events_received.emit(player_id, copies)
		_fresh.erase(player_id)


func _human_is_playing() -> bool:
	return local_player_ids().any(
		func(id: int) -> bool: return not _simulation.state.players[id].eliminated
	)


## Has one AI answer one offer made to it. Returns false if none is waiting.
func _answer_offers() -> bool:
	var state: GameState = _simulation.state
	if state.winner != 0:
		return false
	for player_id: int in state.living_player_ids():
		if not state.players[player_id].ai:
			continue
		for other: int in state.living_player_ids():
			var offer: Deal = state.diplomacy.offer_between(player_id, other)
			if offer == null or offer.from != other:
				continue
			var chosen: Command = ai.answer(_view_of(player_id), _simulation.rules, player_id, other)
			var fallback: Command = AnswerDealCommand.create(player_id, other, offer.id, false)
			if _submit_first([chosen, fallback]):
				return true
	return false


## Has the AI whose turn it is do one thing. Returns false if it is no AI's turn.
func _step_ai() -> bool:
	var state: GameState = _simulation.state
	if state.winner != 0:
		return false
	for player_id: int in state.living_player_ids():
		if not state.players[player_id].ai or not state.turns.can_act(player_id):
			continue
		_ai_commands += 1
		var choices: Array[Command] = []
		if _ai_commands <= MAX_AI_COMMANDS:
			choices = ai.commands(_view_of(player_id), _simulation.rules, player_id)
		if not _submit_first(choices):
			push_warning("The AI could not finish its turn, which has been ended for it")
			_publish(_simulation.force_end_turn(player_id).events, player_id)
		if state.turns.has_finished(player_id) or not state.turns.can_act(player_id):
			_refused.clear()
			_ai_commands = 0
		return true
	return false


## Submits the first command that is not refused. Refusals are not reported, as
## they are the AI's own business.
func _submit_first(choices: Array) -> bool:
	for command: Command in choices:
		var data: Dictionary = command.to_dict().duplicate(true)
		var key: String = var_to_str(data)
		if _refused.has(key):
			continue
		var result: CommandResult = _simulation.submit_data(data)
		if result.is_ok():
			_sight = result.sight
			_publish(result.events, data["player_id"])
			_sight = {}
			return true
		_refused[key] = true
	return false
