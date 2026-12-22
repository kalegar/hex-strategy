class_name City
extends SimEntity
## A city. The owner sees all of it; other players only what public_copy keeps.

var name: String
## The player whose original capital this is, or 0. Kept when the city changes hands.
var capital_of: int = 0
var position: Vector2i
var population: int = 1
var health: int = 0
var food_stored: int = 0
## Grows each turn; at the cost of the next tile, the borders expand.
var border_progress: int = 0
## Tiles the owner has chosen to work, oldest first. Never more than population.
var locked: Array[Vector2i] = []
## Tiles being worked, not counting the center, which is always worked.
var worked: Array[Vector2i] = []
## IDs of the buildings here.
var buildings: Array[String] = []
## IDs of the units and buildings to build, the current one first.
var queue: Array[String] = []
## Production saved toward the current item.
var production_stored: int = 0
## Whether it has fired this turn. Only its owner knows.
var has_fired: bool = false
## In a player's view, the gold another player's city would give a trade route.
## Negative anywhere else.
var trade_gold: int = -1


func type_name() -> String:
	return "city"


## What another player may know about this city.
func public_copy() -> City:
	var copy: City = City.new()
	copy.id = id
	copy.owner_id = owner_id
	copy.name = name
	copy.capital_of = capital_of
	copy.position = position
	copy.population = population
	copy.health = health
	return copy


func write_data(data: Dictionary) -> void:
	data["name"] = name
	data["capital_of"] = capital_of
	data["position"] = PlainData.hex_to_data(position)
	data["population"] = population
	data["health"] = health
	data["food_stored"] = food_stored
	data["border_progress"] = border_progress
	data["locked"] = locked.map(PlainData.hex_to_data)
	data["worked"] = worked.map(PlainData.hex_to_data)
	data["buildings"] = buildings.duplicate()
	data["queue"] = queue.duplicate()
	data["production_stored"] = production_stored
	data["has_fired"] = has_fired
	data["trade_gold"] = trade_gold


func read_data(data: Dictionary) -> bool:
	var city_name: Variant = PlainData.read_string(data, "name")
	var capital: Variant = PlainData.read_int(data, "capital_of")
	var hex: Variant = PlainData.read_hex(data, "position")
	var size: Variant = PlainData.read_int(data, "population")
	var food: Variant = PlainData.read_int(data, "food_stored")
	var progress: Variant = PlainData.read_int(data, "border_progress")
	var saved: Variant = PlainData.read_int(data, "production_stored")
	var hit_points: Variant = PlainData.read_int(data, "health")
	var fired: Variant = data.get("has_fired")
	if city_name == null or hex == null or size == null or food == null or progress == null \
			or saved == null or hit_points == null or capital == null or typeof(fired) != TYPE_BOOL:
		return false
	name = city_name
	capital_of = capital
	position = hex
	population = size
	food_stored = food
	border_progress = progress
	production_stored = saved
	health = hit_points
	has_fired = fired
	var traded: Variant = PlainData.read_int(data, "trade_gold")
	if traded == null:
		return false
	trade_gold = traded
	if not _read_strings(data, "buildings", buildings) or not _read_strings(data, "queue", queue):
		return false
	return _read_hexes(data, "locked", locked) and _read_hexes(data, "worked", worked)


static func _read_hexes(data: Dictionary, key: String, into: Array[Vector2i]) -> bool:
	var list: Variant = PlainData.read_array(data, key)
	if list == null:
		return false
	var inputs: Array = list
	for input: Variant in inputs:
		var hex: Variant = PlainData.read_hex({"hex": input}, "hex")
		if hex == null:
			return false
		var coordinates: Vector2i = hex
		into.append(coordinates)
	return true


static func _read_strings(data: Dictionary, key: String, into: Array[String]) -> bool:
	var list: Variant = PlainData.read_array(data, key)
	if list == null:
		return false
	var inputs: Array = list
	for input: Variant in inputs:
		if typeof(input) != TYPE_STRING:
			return false
		var text: String = input
		into.append(text)
	return true
