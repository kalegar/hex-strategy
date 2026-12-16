class_name GameEvent
extends RefCounted
## Something that happened as a result of a command, for views and clients.
##
## Events describe changes; they do not make them.

var type: String
## Plain data only (see PlainData).
var data: Dictionary


func _init(event_type: String, event_data: Dictionary = {}) -> void:
	assert(PlainData.is_plain(event_data), "Event data must be plain: " + event_type)
	type = event_type
	data = event_data


func to_dict() -> Dictionary:
	return {"type": type, "data": data.duplicate(true)}


## The decoded event, or null if the input is malformed.
static func from_dict(input: Variant) -> GameEvent:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var event_type: Variant = PlainData.read_string(dictionary, "type")
	var event_data: Variant = PlainData.read_dictionary(dictionary, "data")
	if event_type == null or event_data == null or not PlainData.is_plain(event_data):
		return null
	var type_string: String = event_type
	var data_dictionary: Dictionary = event_data
	return GameEvent.new(type_string, data_dictionary.duplicate(true))
