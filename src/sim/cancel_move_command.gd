class_name CancelMoveCommand
extends Command
## Drops a unit's queued move, and changes nothing else.

var unit_id: int


static func create(player: int, unit: int) -> CancelMoveCommand:
	var command: CancelMoveCommand = CancelMoveCommand.new()
	command.player_id = player
	command.unit_id = unit
	return command


func type_name() -> String:
	return "cancel_move"


func validate(state: GameState, _rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	return "" if unit.goal != null else "The unit has no queued move"


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	(state.get_entity(unit_id) as Unit).goal = null
	return [GameEvent.new("queue_cancelled", {"unit_id": unit_id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	if unit == null:
		return false
	unit_id = unit
	return true
