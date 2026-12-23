@abstract
class_name Command
extends RefCounted
## A request by one player to change the game. The only way state changes.
##
## To add a command, implement type_name, validate and apply, plus write_data and
## read_data if it has fields, then register it in a TypeRegistry.

## The acting player. The session must check that this matches the sender.
var player_id: int = 0


## Stable name used in saved and transmitted data.
@abstract func type_name() -> String


## Why the command is not allowed, or an empty string if it is.
## Must not change the state or draw random numbers.
@abstract func validate(state: GameState, rules: Ruleset) -> String


## Whether this player may send it while waiting for others to finish.
func allowed_out_of_turn(_state: GameState) -> bool:
	return false


## Changes the state and reports what happened. Only called after validate passes.
## All randomness must come from state.rng.
@abstract func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]


## Adds this command's fields to data, as plain data.
func write_data(_data: Dictionary) -> void:
	pass


## Reads this command's fields. Returns false if any are missing or malformed.
func read_data(_data: Dictionary) -> bool:
	return true


func to_dict() -> Dictionary:
	var data: Dictionary = {}
	write_data(data)
	assert(PlainData.is_plain(data), "Command data must be plain: " + type_name())
	return {"type": type_name(), "player_id": player_id, "data": data}


## The decoded command, or null if the input is malformed or its type unknown.
static func from_dict(input: Variant, types: TypeRegistry) -> Command:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var command_type: Variant = PlainData.read_string(dictionary, "type")
	var sender: Variant = PlainData.read_int(dictionary, "player_id")
	var data: Variant = PlainData.read_dictionary(dictionary, "data")
	if command_type == null or sender == null or data == null:
		return null
	var type_string: String = command_type
	var command: Command = types.create(type_string) as Command
	if command == null:
		return null
	command.player_id = sender
	var data_dictionary: Dictionary = data
	return command if command.read_data(data_dictionary) else null
