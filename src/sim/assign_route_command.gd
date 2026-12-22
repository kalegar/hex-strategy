class_name AssignRouteCommand
extends Command
## Sends a trade unit on a route from the city it is in to another player's.

var unit_id: int
var city_id: int


static func create(player: int, unit: int, city: int) -> AssignRouteCommand:
	var command: AssignRouteCommand = AssignRouteCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.city_id = city
	return command


func type_name() -> String:
	return "assign_route"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	var problem: String = TradeRoutes.idle_problem(state, rules, unit)
	if not problem.is_empty():
		return problem
	if TradeRoutes.used(state, player_id) >= TradeRoutes.limit(state, rules, player_id):
		return "You are running as many trade routes as you can"
	if not TradeRoutes.targets(state, rules, unit).any(
		func(city: City) -> bool: return city.id == city_id
	):
		return "No route can go there"
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	TradeRoutes.assign(state, rules, unit, state.get_entity(city_id) as City)
	return [GameEvent.new("route_assigned", {"unit_id": unit_id}, player_id)]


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
