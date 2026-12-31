class_name RemoveRoadCommand
extends Command
## A worker starts to remove the road where it stands: one on its owner's land,
## or one its owner built on unowned land. Never the road under a city.

var unit_id: int


static func create(player: int, unit: int) -> RemoveRoadCommand:
	var command: RemoveRoadCommand = RemoveRoadCommand.new()
	command.player_id = player
	command.unit_id = unit
	return command


## Why this unit cannot start to remove the road, or an empty string if it can.
static func check(state: GameState, rules: Ruleset, unit: Unit) -> String:
	if not rules.units[unit.type_id].builds_improvements:
		return "This unit cannot remove roads"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	return site_problem(state, unit.owner_id, unit.position)


## Why the player cannot remove the road on this tile, or an empty string.
static func site_problem(state: GameState, player_id: int, hex: Vector2i) -> String:
	var tile: Tile = state.map.get_tile(hex)
	if tile.road_id.is_empty():
		return "There is no road here"
	if state.city_at(hex) != null:
		return "There is a city here"
	var owner: int = state.owner_of(hex)
	if owner != 0 and owner != player_id:
		return "This land belongs to another player"
	if owner == 0 and tile.road_builder != player_id:
		return "Another player built this road"
	return ""


func type_name() -> String:
	return "remove_road"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	return check(state, rules, unit)


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	BuildCommand.relieve(state, unit)
	unit.stir()
	unit.order = Unit.Order.REMOVE_ROAD
	return [GameEvent.new("unit_ordered", {"unit_id": unit_id, "order": unit.order}, player_id)]


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	if unit == null:
		return false
	unit_id = unit
	return true
