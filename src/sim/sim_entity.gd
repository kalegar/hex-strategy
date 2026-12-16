@abstract
class_name SimEntity
extends RefCounted
## Base for things in the game that have an ID, such as units and cities.
##
## Entities refer to each other by ID, never by object reference.

## Assigned by GameState.add_entity.
var id: int = 0
## The owning player's ID, or 0 for no owner.
var owner_id: int = 0


## Stable name used in saved and transmitted data.
@abstract func type_name() -> String


## Adds this entity's fields to data, as plain data.
func write_data(_data: Dictionary) -> void:
	pass


## Reads this entity's fields. Returns false if any are missing or malformed.
func read_data(_data: Dictionary) -> bool:
	return true


func to_dict() -> Dictionary:
	var data: Dictionary = {}
	write_data(data)
	assert(PlainData.is_plain(data), "Entity data must be plain: " + type_name())
	return {"type": type_name(), "id": id, "owner_id": owner_id, "data": data}


## The decoded entity, or null if the input is malformed or its type unknown.
static func from_dict(input: Variant, types: TypeRegistry) -> SimEntity:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var entity_type: Variant = PlainData.read_string(dictionary, "type")
	var entity_id: Variant = PlainData.read_int(dictionary, "id")
	var entity_owner: Variant = PlainData.read_int(dictionary, "owner_id")
	var data: Variant = PlainData.read_dictionary(dictionary, "data")
	if entity_type == null or entity_id == null or entity_owner == null or data == null:
		return null
	var type_string: String = entity_type
	var entity: SimEntity = types.create(type_string) as SimEntity
	if entity == null:
		return null
	entity.id = entity_id
	entity.owner_id = entity_owner
	var data_dictionary: Dictionary = data
	return entity if entity.read_data(data_dictionary) else null
