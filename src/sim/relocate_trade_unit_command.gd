class_name RelocateTradeUnitCommand
extends Command
## Bases an idle trade unit in another of its owner's cities, at once. It uses the
## unit's turn.

var unit_id: int
var city_id: int


static func create(player: int, unit: int, city: int) -> RelocateTradeUnitCommand:
	var command: RelocateTradeUnitCommand = RelocateTradeUnitCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.city_id = city
	return command


func type_name() -> String:
	return "relocate_trade_unit"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	var problem: String = TradeRoutes.idle_problem(state, rules, unit)
	if not problem.is_empty():
		return problem
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != player_id:
		return "No such city"
	if city.position == unit.position:
		return "It is already there"
	return CityRules.coast_problem(state, rules, city, unit.type_id)


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	unit.stir()
	unit.position = (state.get_entity(city_id) as City).position
	unit.moves_left = 0
	return [GameEvent.new("unit_relocated", {"unit_id": unit_id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id
	data["city_id"] = city_id


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	var city: Variant = PlainData.read_int(data, "city_id")
	if unit == null or city == null:
		return false
	unit_id = unit
	city_id = city
	return true
