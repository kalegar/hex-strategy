class_name QueueMoveCommand
extends Command
## Sends a unit toward a hex that may take several turns to reach. It sets off at
## once with the movement it has, and after that moves when its owner ends the
## turn. A new destination is a new queue, so it sets off at once too.

var unit_id: int
var destination: Vector2i


static func create(player: int, unit: int, hex: Vector2i) -> QueueMoveCommand:
	var command: QueueMoveCommand = QueueMoveCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.destination = hex
	return command


func type_name() -> String:
	return "queue_move"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	if Movement.route(state, rules, unit, destination) == null:
		return "There is no known way there"
	return ""


## Ends any order. Defences last until the unit actually moves.
func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	unit.order = Unit.Order.NONE
	unit.building = ""
	unit.watched.clear()
	unit.goal = destination
	var events: Array[GameEvent] = [GameEvent.new("unit_queued", {"unit_id": unit_id}, player_id)]
	events.append_array(QueuedMoves.start(state, rules, unit))
	return events


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id
	data["destination"] = PlainData.hex_to_data(destination)


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	var hex: Variant = PlainData.read_hex(data, "destination")
	if unit == null or hex == null:
		return false
	unit_id = unit
	destination = hex
	return true
