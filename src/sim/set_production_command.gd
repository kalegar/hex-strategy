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
	for i: int in queue.size():
		var item: String = queue[i]
		if not rules.is_item(item):
			return "Nothing called '%s' can be built" % item
		# It is never finished, so nothing behind it would ever be started.
		if rules.projects.has(item) and i < queue.size() - 1:
			return "%s can only be last" % rules.item_name(item)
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
	return resource_problem(state, rules, city, queue)


## An item cannot be made current without the resources it needs. One may still
## come to the front as the item before it is removed, and wait there.
static func resource_problem(
	state: GameState, rules: Ruleset, city: City, items: Array[String]
) -> String:
	if items.is_empty() or items == city.queue.slice(1) \
			or (not city.queue.is_empty() and city.queue[0] == items[0]):
		return ""
	if Resources.lacking(state, rules, city, items[0]).is_empty():
		return ""
	return "%s needs %s" % [rules.item_name(items[0]), Resources.describe_needs(rules, items[0])]


## Each item keeps what was saved toward it, queued or not.
func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var city: City = state.get_entity(city_id) as City
	if city.queue.is_empty() or queue.is_empty() or city.queue[0] != queue[0]:
		city.holding = ""
	city.queue.assign(queue)
	Resources.claim(state, rules, city)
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
