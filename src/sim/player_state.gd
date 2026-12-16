class_name PlayerState
extends RefCounted
## One player's part of the game state.

var id: int
var name: String


func _init(player_id: int = 0, player_name: String = "") -> void:
	id = player_id
	name = player_name


func to_dict() -> Dictionary:
	return {"id": id, "name": name}


## The decoded player, or null if the input is malformed.
static func from_dict(input: Variant) -> PlayerState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var player_id: Variant = PlainData.read_int(dictionary, "id")
	var player_name: Variant = PlainData.read_string(dictionary, "name")
	if player_id == null or player_name == null:
		return null
	var id_number: int = player_id
	var name_string: String = player_name
	return PlayerState.new(id_number, name_string)
