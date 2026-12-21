class_name PlayerState
extends RefCounted
## One player's part of the game state.

var id: int
var name: String
## Shared by all of the player's cities.
var gold: int = 0
## Turns in a row that military upkeep could not be paid. 0 once it is paid again.
var unpaid_turns: int = 0
## Out of the game.
var eliminated: bool = false


func _init(player_id: int = 0, player_name: String = "") -> void:
	id = player_id
	name = player_name


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "gold": gold, "unpaid_turns": unpaid_turns,
		"eliminated": eliminated,
	}


## The decoded player, or null if the input is malformed.
static func from_dict(input: Variant) -> PlayerState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var player_id: Variant = PlainData.read_int(dictionary, "id")
	var player_name: Variant = PlainData.read_string(dictionary, "name")
	var treasury: Variant = PlainData.read_int(dictionary, "gold")
	var unpaid: Variant = PlainData.read_int(dictionary, "unpaid_turns")
	var out: Variant = dictionary.get("eliminated")
	if player_id == null or player_name == null or treasury == null or unpaid == null \
			or typeof(out) != TYPE_BOOL:
		return null
	var id_number: int = player_id
	var name_string: String = player_name
	var player: PlayerState = PlayerState.new(id_number, name_string)
	player.gold = treasury
	player.unpaid_turns = unpaid
	player.eliminated = out
	return player
