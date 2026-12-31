class_name MoveUnitCommand
extends Command
## Moves a unit toward a hex it can reach this turn. Something its owner could
## not see may stop it short. Onto one of the owner's military units, the two swap
## places, or if that one cannot make the trip this one stops short of it.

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
	# The same answer for both, so that guessing IDs reveals nothing.
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	var partner: Unit = Swap.partner_at(state, rules, unit, destination)
	var path: Array[Vector2i] = Movement.search(state, rules, unit, partner).path_to(destination)
	if path.is_empty():
		return "The unit cannot move there"
	if partner != null and Swap.path(state, rules, unit, partner).is_empty():
		var stops: Array[Vector2i] = Movement.search(state, rules, unit).destinations
		if not path.any(stops.has):
			return "The other unit cannot make the trip to swap places"
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	var partner: Unit = Swap.partner_at(state, rules, unit, destination)
	if partner != null:
		var swapped: Array[GameEvent] = Swap.perform(state, rules, unit, partner)
		if not swapped.is_empty():
			swapped[0].data["blocked"] = false
			return swapped
	var path: Array[Vector2i] = Movement.search(state, rules, unit, partner).path_to(destination)
	unit.stir()
	var walked: Array[Vector2i] = Movement.follow(state, rules, unit, path)
	var events: Array[GameEvent] = movement_events(state, rules, unit, walked)
	events[0].data["blocked"] = unit.position != destination
	return events


## What is told about a unit having walked these hexes, the owner's event first.
static func movement_events(
	state: GameState, rules: Ruleset, unit: Unit, walked: Array[Vector2i]
) -> Array[GameEvent]:
	var events: Array[GameEvent] = [GameEvent.new("unit_moved", {
		"unit_id": unit.id,
		"path": walked.map(PlainData.hex_to_data),
		"moves_left": unit.moves_left,
	}, unit.owner_id)]
	# Other players hear only about the steps they can see.
	for other: int in state.living_player_ids():
		if other == unit.owner_id:
			continue
		var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, other)
		var seen: Array = walked.filter(
			func(hex: Vector2i) -> bool: return visible.has(hex)
		).map(PlainData.hex_to_data)
		if not seen.is_empty():
			events.append(GameEvent.new("unit_moved", {"unit_id": unit.id, "path": seen}, other))
	events.append_array(Orders.wake_passed(state, rules, unit, walked))
	events.append_array(TradeRoutes.raid(state, rules, unit, walked))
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
