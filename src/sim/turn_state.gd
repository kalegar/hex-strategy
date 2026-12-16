class_name TurnState
extends RefCounted
## Who may act in the current turn.
##
## Players at war act one after another, in player order, every turn. Everyone
## else acts at the same time. Groups are fixed when a turn starts, so a war
## declared during a turn changes the order from the next one.

## The groups of two or more players, each in acting order.
var _groups: Array[Array] = []
## The players who have ended this turn.
var _finished: Dictionary[int, bool] = {}


func has_finished(player_id: int) -> bool:
	return _finished.has(player_id)


## The player who must finish before this one may act, or 0 if none.
func waiting_for(player_id: int) -> int:
	for group: Array in _groups:
		if group.has(player_id):
			for other: int in group:
				if other == player_id:
					return 0
				if not has_finished(other):
					return other
	return 0


func can_act(player_id: int) -> bool:
	return not has_finished(player_id) and waiting_for(player_id) == 0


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
	return {"groups": _groups.duplicate(true), "finished": finished}


## The decoded turn state, or null if the input is malformed or names unknown players.
static func from_dict(input: Variant, players: Dictionary[int, PlayerState]) -> TurnState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var group_list: Variant = PlainData.read_array(dictionary, "groups")
	var finished_list: Variant = PlainData.read_array(dictionary, "finished")
	if group_list == null or finished_list == null:
		return null
	var result: TurnState = TurnState.new()
	var grouped: Dictionary[int, bool] = {}
	var groups: Array = group_list
	for group_input: Variant in groups:
		if typeof(group_input) != TYPE_ARRAY:
			return null
		var members: Array = group_input
		var group: Array[int] = []
		for member: Variant in members:
			var id: Variant = PlainData.to_int_or_null(member)
			if id == null or not players.has(id) or grouped.has(id):
				return null
			var player_id: int = id
			grouped[player_id] = true
			group.append(player_id)
		result._groups.append(group)
	var finished: Array = finished_list
	for member: Variant in finished:
		var id: Variant = PlainData.to_int_or_null(member)
		if id == null or not players.has(id):
			return null
		var player_id: int = id
		result.finish(player_id)
	return result
