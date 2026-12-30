class_name TradeRoute
extends RefCounted
## The route a trade unit is on. All of it is fixed when assigned, apart from how
## far along the unit is.

var home_id: int
var target_id: int
## The hexes from the home city to the target, both included.
var path: Array[Vector2i] = []
## Where on the path the unit is, and which way it is heading: 1 out, -1 back.
var step: int = 0
var heading: int = 1
## Whether it has reached the target yet.
var been_out: bool = false
## Turns the route lasts, and how many are left.
var turns: int
var turns_left: int
## Gold a turn, in hundredths.
var rate: int
## Food and production a turn for the target, on a route between the owner's cities.
var food: int
var production: int


func is_domestic() -> bool:
	return food > 0 or production > 0


func copy() -> TradeRoute:
	return TradeRoute.from_dict(to_dict())


func to_dict() -> Dictionary:
	return {
		"home_id": home_id, "target_id": target_id, "path": path.map(PlainData.hex_to_data),
		"step": step, "heading": heading, "turns": turns, "turns_left": turns_left, "rate": rate,
		"food": food, "production": production, "been_out": been_out,
	}


## The decoded route, or null if the input is malformed.
static func from_dict(input: Variant) -> TradeRoute:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var data: Dictionary = input
	var route: TradeRoute = TradeRoute.new()
	for field: String in ["home_id", "target_id", "step", "heading", "turns", "turns_left", "rate"]:
		var number: Variant = PlainData.read_int(data, field)
		if number == null:
			return null
		route.set(field, number)
	# Routes saved before there were domestic ones carry nothing.
	for field: String in ["food", "production"]:
		if data.has(field):
			var cargo: Variant = PlainData.read_int(data, field)
			if cargo == null:
				return null
			route.set(field, cargo)
	route.been_out = data.get("been_out") == true
	var hexes: Variant = PlainData.read_array(data, "path")
	if hexes == null:
		return null
	var inputs: Array = hexes
	for entry: Variant in inputs:
		var hex: Variant = PlainData.read_hex({"hex": entry}, "hex")
		if hex == null:
			return null
		var coordinates: Vector2i = hex
		route.path.append(coordinates)
	if route.path.size() < 2 or route.step < 0 or route.step >= route.path.size() \
			or absi(route.heading) != 1:
		return null
	return route
