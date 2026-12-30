class_name BuyBuildingCommand
extends Command
## A city gets a building at once, for gold. Units cannot be bought.

var city_id: int
var building_id: String


static func create(player: int, city: int, building: String) -> BuyBuildingCommand:
	var command: BuyBuildingCommand = BuyBuildingCommand.new()
	command.player_id = player
	command.city_id = city
	command.building_id = building
	return command


func type_name() -> String:
	return "buy_building"


func validate(state: GameState, rules: Ruleset) -> String:
	var problem: String = problem_apart_from_gold(state, rules)
	if not problem.is_empty():
		return problem
	if state.players[player_id].gold < Economy.price(rules, building_id):
		return "Not enough gold"
	return ""


## Why the city could not be given the building however much gold there was, or an
## empty string.
func problem_apart_from_gold(state: GameState, rules: Ruleset) -> String:
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != player_id:
		return "No such city"
	if city.resistance > 0:
		return "The city is in resistance"
	if not rules.buildings.has(building_id):
		return "Only buildings can be bought"
	if rules.buildings[building_id].cannot_be_bought:
		return "A %s cannot be bought" % rules.item_name(building_id)
	if city.buildings.has(building_id):
		return "The city already has a " + rules.item_name(building_id)
	var inland: String = CityRules.coast_problem(state, rules, city, building_id)
	if not inland.is_empty():
		return inland
	var locked: String = Research.item_lock_problem(state, rules, player_id, building_id)
	if not locked.is_empty():
		return locked
	var missing: String = CityRules.requirement_problem(rules, city, building_id)
	if not missing.is_empty():
		return missing
	if not Resources.lacking(state, rules, city, building_id).is_empty():
		return "%s needs %s" % [
			rules.item_name(building_id), Resources.describe_needs(rules, building_id)
		]
	return ""


## What was saved toward the building is lost. Other items keep theirs.
func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var city: City = state.get_entity(city_id) as City
	state.players[player_id].gold -= Economy.price(rules, building_id)
	city.buildings.append(building_id)
	if not city.queue.is_empty() and city.queue[0] == building_id:
		city.holding = ""
	city.queue.erase(building_id)
	Resources.claim(state, rules, city)
	city.forget_production(building_id)
	return [GameEvent.new(
		"building_bought", {"city_id": city_id, "item": building_id}, player_id
	)]


func write_data(data: Dictionary) -> void:
	data["city_id"] = city_id
	data["building_id"] = building_id


func read_data(data: Dictionary) -> bool:
	var city: Variant = PlainData.read_int(data, "city_id")
	var building: Variant = PlainData.read_string(data, "building_id")
	if city == null or building == null:
		return false
	city_id = city
	building_id = building
	return true
