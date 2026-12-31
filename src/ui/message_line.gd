class_name MessageLine
extends RefCounted
## One line of the messages, and the places on the map it is about.

var text: String
var places: Array[Vector2i] = []
## Which place the next click goes to.
var _next: int = 0


func _init(line: String) -> void:
	text = line


## Where an event happened, as a Vector2i, or null. It goes by what the event
## says, or else by where its unit or city is in the view. Where an attack was
## fired from is never used.
static func place_of(data: Dictionary, view: GameState) -> Variant:
	for key: String in ["to", "at"]:
		if data.has(key):
			return PlainData.read_hex(data, key)
	if view == null:
		return null
	var entity: SimEntity = view.get_entity(data.get("unit_id", data.get("city_id", 0)))
	if entity is Unit:
		return (entity as Unit).position
	if entity is City:
		return (entity as City).position
	return null


func add_place(place: Variant) -> void:
	if place != null and not places.has(place):
		places.append(place)


## Each in turn, and then from the first again. Only for a line with places.
func next_place() -> Vector2i:
	var place: Vector2i = places[_next % places.size()]
	_next += 1
	return place
