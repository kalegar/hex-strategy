class_name SetProductionCommand
extends Command
## Replaces a city's production queue. Adding, removing and reordering items are
## all done this way.

var city_id: int
var queue: Array[String] = []


static func create(player: int, city: int, items: Array[String]) -> SetProductionCommand:
	var command: SetProductionCommand = SetProductionCommand.new()
	command.player_id = player
	command.city_id = city
	command.queue.assign(items)
	return command


func type_name() -> String:
	return "set_production"


func validate(state: GameState, rules: Ruleset) -> String:
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != player_id:
		return "No such city"
	if queue.size() > rules.city.max_queue:
		return "The queue is full"
	var planned: Dictionary[String, bool] = {}
	for item: String in queue:
		if not rules.is_item(item):
			return "Nothing called '%s' can be built" % item
		var inland: String = CityRules.coast_problem(state, rules, city, item)
		if not inland.is_empty():
			return inland
		var locked: String = Research.item_lock_problem(state, rules, player_id, item)
		if not locked.is_empty():
			return locked
		if rules.buildings.has(item):
			if city.buildings.has(item) or planned.has(item):
				return "A city can have only one " + rules.item_name(item)
			planned[item] = true
			var missing: String = CityRules.requirement_problem(rules, city, item)
			if not missing.is_empty():
				return missing
	return ""


## Saved production stays with the city, whatever is now first in the queue.
func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var city: City = state.get_entity(city_id) as City
	city.queue.assign(queue)
	return [GameEvent.new("city_changed", {"city_id": city_id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["city_id"] = city_id
	data["queue"] = queue.duplicate()


func read_data(data: Dictionary) -> bool:
	var city: Variant = PlainData.read_int(data, "city_id")
	var items: Variant = PlainData.read_array(data, "queue")
	if city == null or items == null:
		return false
	city_id = city
	var inputs: Array = items
	for input: Variant in inputs:
		if typeof(input) != TYPE_STRING:
			return false
		var item: String = input
		queue.append(item)
	return true
