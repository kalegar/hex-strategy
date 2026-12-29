class_name CommandResult
extends RefCounted
## The outcome of submitting a command.

## Why the command was rejected, or an empty string if it was applied.
var error: String
var events: Array[GameEvent]


## What each player can see once it is applied, by player.
var sight: Dictionary[int, Dictionary] = {}


func _init(result_error: String = "", result_events: Array[GameEvent] = []) -> void:
	error = result_error
	events = result_events


func is_ok() -> bool:
	return error.is_empty()
