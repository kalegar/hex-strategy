class_name TurnState
extends RefCounted
## Who may act in the current turn.
##
## Players at war act one after another, in player order, every turn. Everyone
## else acts at the same time. Groups are fixed when a turn starts, so a war
## declared during a turn changes the order from the next one.
##
## AI players act after every human has finished, one at a time in player order,
## whether or not they are at war.

## The game's players, shared with its state: who is AI, and who is still in.
var players: Dictionary[int, PlayerState] = {}

## The groups of two or more players, each in acting order.
var _groups: Array[Array] = []
## The players who have ended this turn.
var _finished: Dictionary[int, bool] = {}
## Set in a view whose player waits for someone they have not met.
var _held: bool = false


func has_finished(player_id: int) -> bool:
	return _finished.has(player_id)


## The player who must finish before this one may act, or 0 if none.
func waiting_for(player_id: int) -> int:
	if _is_ai(player_id):
		return _ahead_of_ai(player_id)
	for group: Array in _groups:
		if group.has(player_id):
			for other: int in group:
				if other == player_id:
					return 0
				if not has_finished(other) and not _is_ai(other):
					return other
	return 0


func can_act(player_id: int) -> bool:
	return not _held and not has_finished(player_id) and waiting_for(player_id) == 0


func finish(player_id: int) -> void:
	_finished[player_id] = true


## Starts a turn with these war groups. Each group acts in the order given, which
## is player order, so the sequence is the same every turn.
func start(war_groups: Array[Array]) -> void:
	_finished.clear()
	_groups.clear()
	for members: Array in war_groups:
		if members.size() < 2:
			continue
		_groups.append(members.duplicate())


func to_dict() -> Dictionary:
	var finished: Array[int] = _finished.keys()
	finished.sort()
	return {"groups": _groups.duplicate(true), "finished": finished, "held": _held}


func _is_ai(player_id: int) -> bool:
	return players.has(player_id) and players[player_id].ai


## Any human still playing, or failing that an AI earlier in player order.
func _ahead_of_ai(player_id: int) -> int:
	var ids: Array[int] = players.keys()
	ids.sort()
	for computer: bool in [false, true]:
		for other: int in ids:
			if players[other].ai == computer and (not computer or other < player_id) \
					and not players[other].eliminated and not has_finished(other):
				return other
	return 0


## This turn state with the players not in `known` left out.
func known_to(player_id: int, known: Dictionary[int, PlayerState]) -> TurnState:
	var result: TurnState = TurnState.new()
	result.players = known
	var ahead: int = waiting_for(player_id)
	result._held = ahead != 0 and not known.has(ahead)
	for group: Array in _groups:
		var members: Array = group.filter(func(id: int) -> bool: return known.has(id))
		if members.size() > 1:
			result._groups.append(members)
	for id: int in _finished:
		if known.has(id):
			result.finish(id)
	return result


## The decoded turn state, or null if the input is malformed or names unknown players.
static func from_dict(input: Variant, game_players: Dictionary[int, PlayerState]) -> TurnState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var group_list: Variant = PlainData.read_array(dictionary, "groups")
	var finished_list: Variant = PlainData.read_array(dictionary, "finished")
	var held: Variant = dictionary.get("held")
	if group_list == null or finished_list == null or typeof(held) != TYPE_BOOL:
		return null
	var result: TurnState = TurnState.new()
	result._held = held
	result.players = game_players
	var grouped: Dictionary[int, bool] = {}
	var groups: Array = group_list
	for group_input: Variant in groups:
		if typeof(group_input) != TYPE_ARRAY:
			return null
		var members: Array = group_input
		var group: Array[int] = []
		for member: Variant in members:
			var id: Variant = PlainData.to_int_or_null(member)
			if id == null or not game_players.has(id) or grouped.has(id):
				return null
			var player_id: int = id
			grouped[player_id] = true
			group.append(player_id)
		result._groups.append(group)
	var finished: Array = finished_list
	for member: Variant in finished:
		var id: Variant = PlainData.to_int_or_null(member)
		if id == null or not game_players.has(id):
			return null
		var player_id: int = id
		result.finish(player_id)
	return result
