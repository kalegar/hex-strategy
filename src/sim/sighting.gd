class_name Sighting
extends RefCounted
## A soldier of another player as an AI last saw it.

var unit_id: int
var owner_id: int
var type_id: String
var health: int
var position: Vector2i
## The turn it was last seen.
var turn: int
## Whether it was in sight when the AI last looked.
var in_sight: bool = true


func _init(
	id: int = 0, owner: int = 0, type: String = "", hp: int = 0, at: Vector2i = Vector2i.ZERO,
	when: int = 0
) -> void:
	unit_id = id
	owner_id = owner
	type_id = type
	health = hp
	position = at
	turn = when


func to_data() -> Array:
	return [unit_id, owner_id, type_id, health, position.x, position.y, turn, in_sight]


## The decoded sighting, or null if the input is malformed.
static func from_data(input: Variant) -> Sighting:
	if typeof(input) != TYPE_ARRAY or (input as Array).size() != 8:
		return null
	var entry: Array = input
	var numbers: Array[int] = []
	for i: int in [0, 1, 3, 6]:
		var number: Variant = PlainData.to_int_or_null(entry[i])
		if number == null:
			return null
		numbers.append(number)
	var hex: Variant = PlainData.read_hex({"hex": entry.slice(4, 6)}, "hex")
	if hex == null or typeof(entry[2]) != TYPE_STRING or typeof(entry[7]) != TYPE_BOOL:
		return null
	var result: Sighting = Sighting.new(
		numbers[0], numbers[1], entry[2], numbers[2], hex, numbers[3]
	)
	result.in_sight = entry[7]
	return result
