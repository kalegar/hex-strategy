class_name CityItem
extends DealItem
## A city and its land. Original capitals never change hands in a deal.

var city_id: int
## So that the city can be named to a player who has never seen it.
var city_name: String = ""


func _init(city: int = 0) -> void:
	city_id = city


func type_name() -> String:
	return "city"


func key() -> String:
	return "city:%d" % city_id


func label(state: GameState) -> String:
	var city: City = state.get_entity(city_id) as City
	return "City: " + (city.name if city != null else city_name)


func fits(state: GameState, _rules: Ruleset) -> bool:
	return state.get_entity(city_id) is City


## A receiver can only name a city they know of, so that guessing IDs tells
## nothing.
func public_problem(state: GameState, _rules: Ruleset, giver: int, _receiver: int) -> String:
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != giver:
		return "No such city"
	if city.capital_of != 0:
		return "An original capital cannot be traded"
	return ""


## Whether the giver has a city left is private. One received in the same deal does
## not count.
func side_problem(state: GameState, giver: int, side: Array[DealItem]) -> String:
	var leaving: Dictionary[int, bool] = {}
	for item: DealItem in side:
		if item is CityItem:
			leaving[(item as CityItem).city_id] = true
	var keeps: bool = state.cities().any(
		func(city: City) -> bool: return city.owner_id == giver and not leaving.has(city.id)
	)
	return "" if keeps else "A last city cannot be traded"


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	var city: City = state.get_entity(city_id) as City
	Capitals.leave(rules, city)
	city.owner_id = receiver
	# Handed over, not taken.
	city.occupied = false
	city.resistance = 0
	# No shot on the turn it changes hands.
	city.has_fired = true
	city.queue.clear()
	city.locked.clear()
	var lost: Dictionary[Vector2i, bool] = {city.position: true}
	for hex: Vector2i in state.tiles_of_city(city.id):
		state.claim(hex, receiver, city.id)
		lost[hex] = true
	Capitals.settle(state, rules, giver)
	Capitals.settle(state, rules, receiver)
	CityRules.assign_workers(state, rules, city)
	TradeRoutes.city_traded(state, rules, city)
	# No unit stays in a city that is no longer its own, open borders or not.
	for unit: Unit in state.units_at(city.position):
		if unit.owner_id == giver and not TradeRoutes.is_trade(rules, unit):
			Borders.move_out(state, rules, unit)
	state.memory_of(giver).record(state, lost)


func options(state: GameState, _rules: Ruleset, giver: int) -> Array[DealItem]:
	var result: Array[DealItem] = []
	for city: City in state.cities():
		if city.owner_id == giver and city.capital_of == 0:
			var item: CityItem = CityItem.new(city.id)
			item.city_name = city.name
			result.append(item)
	return result


func describe_from(state: GameState) -> void:
	var city: City = state.get_entity(city_id) as City
	city_name = city.name


func write_data(data: Dictionary) -> void:
	data["city_id"] = city_id
	data["city_name"] = city_name


func read_data(data: Dictionary) -> bool:
	var city: Variant = PlainData.read_int(data, "city_id")
	var named: Variant = PlainData.read_string(data, "city_name")
	if city == null or named == null:
		return false
	city_id = city
	city_name = named
	return true
