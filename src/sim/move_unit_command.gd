class_name MoveUnitCommand
extends Command
## Moves a unit to a hex it can reach this turn.

var unit_id: int
var destination: Vector2i


static func create(player: int, unit: int, hex: Vector2i) -> MoveUnitCommand:
	var command: MoveUnitCommand = MoveUnitCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.destination = hex
	return command


func type_name() -> String:
	return "move_unit"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null:
		return "No such unit"
	if unit.owner_id != player_id:
		return "That unit belongs to another player"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	if Movement.search(state, rules, unit).path_to(destination).is_empty():
		return "The unit cannot move there"
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	var search: Movement.Search = Movement.search(state, rules, unit)
	var path: Array[Array] = []
	for hex: Vector2i in search.path_to(destination):
		path.append(PlainData.hex_to_data(hex))
	unit.position = destination
	unit.moves_left = search.remaining[destination]
	return [GameEvent.new("unit_moved", {
		"unit_id": unit_id, "path": path, "moves_left": unit.moves_left
	})]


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
