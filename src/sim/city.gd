class_name City
extends SimEntity
## A city. The owner sees all of it; other players only what public_copy keeps.

var name: String
## The player whose original capital this is, or 0. Kept when the city changes hands.
var capital_of: int = 0
## Its owner's capital now. See Capitals.
var capital: bool = false
## The player who founded it.
var founder: int = 0
## Taken by force by someone else, so its people are unhappy without a
## Courthouse.
var occupied: bool = false
## Turns its people still resist their captor, and nothing is built.
var resistance: int = 0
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
## In another player's view, the buildings last seen here. Kept apart from
## `buildings`, so that only what asks for them goes by them. Empty otherwise.
var seen_buildings: Array[String] = []
## IDs of the units and buildings to build, the current one first.
var queue: Array[String] = []
## Production saved toward each item, by ID, whether or not it is queued.
var saved_production: Dictionary[String, int] = {}
## Turns each of those has gone without being first in the queue.
var idle_turns: Dictionary[String, int] = {}
## The item the city has taken strategic resources for. It counts only while that
## item is first in the queue.
var holding: String = ""
## Hundredths of a production that bonuses have made, not yet enough for one.
var production_fraction: int = 0
## Production left over from a finished item with nothing queued after it.
var overflow: int = 0
## Production saved toward the first item in the queue. Nothing while it is empty.
var production_stored: int:
	get:
		return 0 if queue.is_empty() else saved_production.get(queue[0], 0)
	set(value):
		if not queue.is_empty():
			saved_production[queue[0]] = value
## Whether it has fired this turn. Only its owner knows.
var has_fired: bool = false
## In a player's view, the gold another player's city would give a trade route.
## Negative anywhere else.
var trade_gold: int = -1
## With it, what its connection to the capital adds, in hundredths.
var link_gold: int = 0


func type_name() -> String:
	return "city"


## What another player may know about this city.
func public_copy() -> City:
	var copy: City = City.new()
	copy.id = id
	copy.owner_id = owner_id
	copy.name = name
	copy.capital_of = capital_of
	copy.capital = capital
	copy.position = position
	copy.population = population
	copy.health = health
	# A copy of a copy keeps what was seen.
	copy.seen_buildings = buildings + seen_buildings
	return copy


func write_data(data: Dictionary) -> void:
	data["name"] = name
	data["capital_of"] = capital_of
	data["capital"] = capital
	data["founder"] = founder
	data["occupied"] = occupied
	data["resistance"] = resistance
	data["position"] = PlainData.hex_to_data(position)
	data["population"] = population
	data["health"] = health
	data["food_stored"] = food_stored
	data["border_progress"] = border_progress
	data["locked"] = locked.map(PlainData.hex_to_data)
	data["worked"] = worked.map(PlainData.hex_to_data)
	data["buildings"] = buildings.duplicate()
	data["seen_buildings"] = seen_buildings.duplicate()
	data["queue"] = queue.duplicate()
	data["saved_production"] = saved_production.duplicate()
	data["idle_turns"] = idle_turns.duplicate()
	data["overflow"] = overflow
	data["production_fraction"] = production_fraction
	data["holding"] = holding
	data["has_fired"] = has_fired
	data["trade_gold"] = trade_gold
	data["link_gold"] = link_gold


func read_data(data: Dictionary) -> bool:
	var city_name: Variant = PlainData.read_string(data, "name")
	var original: Variant = PlainData.read_int(data, "capital_of")
	var hex: Variant = PlainData.read_hex(data, "position")
	var size: Variant = PlainData.read_int(data, "population")
	var food: Variant = PlainData.read_int(data, "food_stored")
	var progress: Variant = PlainData.read_int(data, "border_progress")
	var hit_points: Variant = PlainData.read_int(data, "health")
	var fired: Variant = data.get("has_fired")
	if city_name == null or hex == null or size == null or food == null or progress == null \
			or hit_points == null or original == null or typeof(fired) != TYPE_BOOL:
		return false
	name = city_name
	capital_of = original
	position = hex
	population = size
	food_stored = food
	border_progress = progress
	health = hit_points
	has_fired = fired
	# Saves from before cities could be occupied say neither. An original capital
	# was founded by whose it is.
	var first: Variant = PlainData.to_int_or_null(
		data.get("founder", capital_of if capital_of != 0 else owner_id)
	)
	var taken: Variant = data.get("occupied", false)
	if first == null or typeof(taken) != TYPE_BOOL:
		return false
	founder = first
	occupied = taken
	# Saves from before capitals could move have the original ones.
	var seat: Variant = data.get("capital", capital_of != 0 and capital_of == owner_id)
	if typeof(seat) != TYPE_BOOL:
		return false
	capital = seat
	var resisting: Variant = PlainData.to_int_or_null(data.get("resistance", 0))
	if resisting == null or resisting < 0:
		return false
	resistance = resisting
	var traded: Variant = PlainData.read_int(data, "trade_gold")
	if traded == null:
		return false
	trade_gold = traded
	var linked: Variant = PlainData.to_int_or_null(data.get("link_gold", 0))
	if linked == null:
		return false
	link_gold = linked
	if not _read_strings(data, "buildings", buildings) or not _read_strings(data, "queue", queue):
		return false
	# Missing from saves made before they were seen.
	if data.has("seen_buildings") and not _read_strings(data, "seen_buildings", seen_buildings):
		return false
	if not _read_production(data):
		return false
	# Saves from before nothing needed resources have none.
	var held: Variant = data.get("holding", "")
	if typeof(held) != TYPE_STRING:
		return false
	holding = held
	# Missing from saves made before anything gave a fraction.
	var fraction: Variant = PlainData.to_int_or_null(data.get("production_fraction", 0))
	if fraction == null or fraction < 0:
		return false
	production_fraction = fraction
	return _read_hexes(data, "locked", locked) and _read_hexes(data, "worked", worked)


## Forgets what was saved toward an item.
func forget_production(item: String) -> void:
	saved_production.erase(item)
	idle_turns.erase(item)


## Needs the queue read first: older saves had one amount, for whatever was first.
func _read_production(data: Dictionary) -> bool:
	if not data.has("saved_production"):
		var old: Variant = PlainData.read_int(data, "production_stored")
		if old == null or old < 0:
			return false
		if queue.is_empty():
			overflow = old
		elif old > 0:
			production_stored = old
		return true
	var spare: Variant = PlainData.read_int(data, "overflow")
	if spare == null or spare < 0:
		return false
	overflow = spare
	return _read_amounts(data, "saved_production", saved_production) \
			and _read_amounts(data, "idle_turns", idle_turns)


static func _read_amounts(data: Dictionary, key: String, into: Dictionary[String, int]) -> bool:
	var input: Variant = data.get(key)
	if typeof(input) != TYPE_DICTIONARY:
		return false
	var amounts: Dictionary = input
	for item: Variant in amounts:
		var amount: Variant = PlainData.to_int_or_null(amounts[item])
		if typeof(item) != TYPE_STRING or amount == null or amount < 0:
			return false
		into[item] = amount
	return true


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
