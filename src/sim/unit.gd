class_name Unit
extends SimEntity
## A unit on the map.

var type_id: String
var position: Vector2i
var moves_left: int
var health: int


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


func read_data(data: Dictionary) -> bool:
	var unit_type: Variant = PlainData.read_string(data, "type_id")
	var hex: Variant = PlainData.read_hex(data, "position")
	var moves: Variant = PlainData.read_int(data, "moves_left")
	var hit_points: Variant = PlainData.read_int(data, "health")
	if unit_type == null or hex == null or moves == null or hit_points == null:
		return false
	type_id = unit_type
	position = hex
	moves_left = moves
	health = hit_points
	return true
