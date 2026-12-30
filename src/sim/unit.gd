class_name Unit
extends SimEntity
## A unit on the map.

## What the owner has told the unit to do. Anything but NONE means it is not
## waiting for a decision.
enum Order {
	NONE,
	## Left out for this turn only.
	SKIP,
	## Civilians: left out until woken.
	SLEEP,
	## Military: asleep and dug in.
	FORTIFY,
	## Asleep, and dug in if military, until an enemy comes into its sight.
	ALERT,
	## Workers: at work on an improvement.
	BUILD,
	## Workers: taking up the road where they are.
	REMOVE_ROAD,
}

var type_id: String
var position: Vector2i
## Fractional after travelling by road.
var moves_left: float
var health: int
var order: Order = Order.NONE
## The improvement being built, while the order is BUILD.
var building: String = ""
## The hex a queued move leads to, as a Vector2i, or null.
var goal: Variant = null
## Dug in, with better defence, until it moves or attacks. Unlike the order, this
## can be seen by others.
var fortified: bool = false
## The enemy units already in sight of a unit on alert, so only new ones wake it.
var watched: Array[int] = []
## The route a trade unit is on, or null. Only its owner knows it.
var route: TradeRoute = null


## Whether the order keeps the unit out of the way until something wakes it.
func is_resting() -> bool:
	return order in [Order.SLEEP, Order.FORTIFY, Order.ALERT]


## The unit is doing something, which ends any order and breaks its defences.
func stir() -> void:
	order = Order.NONE
	building = ""
	goal = null
	fortified = false
	watched.clear()


## What another player who can see the unit may know.
func public_copy() -> Unit:
	var copy: Unit = Unit.new()
	copy.id = id
	copy.owner_id = owner_id
	copy.type_id = type_id
	copy.position = position
	copy.moves_left = moves_left
	copy.health = health
	copy.fortified = fortified
	return copy


## A new unit at full health and movement, not yet added to a state.
static func create(unit_type: UnitType, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.new()
	unit.type_id = unit_type.id
	unit.owner_id = owner
	unit.position = hex
	unit.moves_left = unit_type.movement
	unit.health = unit_type.health
	return unit


func type_name() -> String:
	return "unit"


func write_data(data: Dictionary) -> void:
	data["type_id"] = type_id
	data["position"] = PlainData.hex_to_data(position)
	data["moves_left"] = moves_left
	data["health"] = health
	data["order"] = order
	data["building"] = building
	var queued: Array = []
	if goal != null:
		var hex_goal: Vector2i = goal
		queued = PlainData.hex_to_data(hex_goal)
	data["goal"] = queued
	data["fortified"] = fortified
	data["watched"] = watched.duplicate()
	data["route"] = {} if route == null else route.to_dict()


func read_data(data: Dictionary) -> bool:
	var unit_type: Variant = PlainData.read_string(data, "type_id")
	var hex: Variant = PlainData.read_hex(data, "position")
	var moves: Variant = PlainData.read_number(data, "moves_left")
	var hit_points: Variant = PlainData.read_int(data, "health")
	var given: Variant = PlainData.read_int(data, "order")
	var dug_in: Variant = data.get("fortified")
	var seen: Variant = data.get("watched")
	var work: Variant = data.get("building")
	if unit_type == null or hex == null or moves == null or hit_points == null \
			or given == null or given < 0 or given >= Order.size() \
			or typeof(dug_in) != TYPE_BOOL or typeof(seen) != TYPE_ARRAY \
			or typeof(work) != TYPE_STRING:
		return false
	type_id = unit_type
	position = hex
	moves_left = moves
	health = hit_points
	order = given
	building = work
	var queued: Variant = data.get("goal")
	if typeof(queued) != TYPE_ARRAY:
		return false
	var queued_list: Array = queued
	if not queued_list.is_empty():
		goal = PlainData.read_hex(data, "goal")
		if goal == null:
			return false
	var travel: Variant = data.get("route")
	if typeof(travel) != TYPE_DICTIONARY:
		return false
	var travel_data: Dictionary = travel
	if not travel_data.is_empty():
		route = TradeRoute.from_dict(travel_data)
		if route == null:
			return false
	fortified = dug_in
	watched.clear()
	for entry: Variant in seen:
		if typeof(entry) != TYPE_INT and typeof(entry) != TYPE_FLOAT:
			return false
		watched.append(int(entry))
	return true
