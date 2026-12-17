class_name GameEvent
extends RefCounted
## Something that happened as a result of a command, for views and clients.
##
## Events describe changes; they do not make them.

var type: String
## Plain data only (see PlainData).
var data: Dictionary
## The only player who may receive this, or 0 for everyone. A command must set
## this for anything not every player may know.
var audience: int


func _init(event_type: String, event_data: Dictionary = {}, only_for: int = 0) -> void:
	assert(PlainData.is_plain(event_data), "Event data must be plain: " + event_type)
	type = event_type
	data = event_data
	audience = only_for


func to_dict() -> Dictionary:
	return {"type": type, "data": data.duplicate(true), "audience": audience}


## The same event once for each of these players.
static func for_each(players: Array, event_type: String, event_data: Dictionary) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in players:
		events.append(GameEvent.new(event_type, event_data.duplicate(true), player_id))
	return events


## The decoded event, or null if the input is malformed.
static func from_dict(input: Variant) -> GameEvent:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var event_type: Variant = PlainData.read_string(dictionary, "type")
	var event_data: Variant = PlainData.read_dictionary(dictionary, "data")
	var only_for: Variant = PlainData.read_int(dictionary, "audience")
	if event_type == null or event_data == null or only_for == null \
			or not PlainData.is_plain(event_data):
		return null
	var type_string: String = event_type
	var data_dictionary: Dictionary = event_data
	var audience_id: int = only_for
	return GameEvent.new(type_string, data_dictionary.duplicate(true), audience_id)
