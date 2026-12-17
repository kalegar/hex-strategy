class_name Tile
extends RefCounted
## One hex of the map. Definitions are referred to by ID.

var terrain_id: String
## Empty for no feature.
var feature_id: String
## What workers have built. Empty for none.
var improvement_id: String = ""
var road_id: String = ""
## Turns of work done on what is not finished, by improvement ID.
var work: Dictionary[String, int] = {}


func _init(terrain: String = "", feature: String = "") -> void:
	terrain_id = terrain
	feature_id = feature


func copy() -> Tile:
	var result: Tile = Tile.new(terrain_id, feature_id)
	result.improvement_id = improvement_id
	result.road_id = road_id
	result.work = work.duplicate()
	return result


## [terrain, feature], followed by [improvement, road, work] if workers have been.
func to_data() -> Array:
	if improvement_id.is_empty() and road_id.is_empty() and work.is_empty():
		return [terrain_id, feature_id]
	return [terrain_id, feature_id, improvement_id, road_id, work.duplicate()]


## The decoded tile, or null if the input is malformed.
static func from_data(input: Variant) -> Tile:
	if typeof(input) != TYPE_ARRAY:
		return null
	var data: Array = input
	if data.size() != 2 and data.size() != 5:
		return null
	for i: int in mini(data.size(), 4):
		if typeof(data[i]) != TYPE_STRING:
			return null
	var terrain: String = data[0]
	var feature: String = data[1]
	var tile: Tile = Tile.new(terrain, feature)
	if data.size() == 2:
		return tile
	tile.improvement_id = data[2]
	tile.road_id = data[3]
	if typeof(data[4]) != TYPE_DICTIONARY:
		return null
	var done: Dictionary = data[4]
	for id: Variant in done:
		var turns: Variant = PlainData.to_int_or_null(done[id])
		if typeof(id) != TYPE_STRING or turns == null:
			return null
		var key: String = id
		tile.work[key] = turns
	return tile
