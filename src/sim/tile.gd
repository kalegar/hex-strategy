class_name Tile
extends RefCounted
## One hex of the map. Definitions are referred to by ID.

var terrain_id: String
## In ID order, so that the same features always compare and save the same.
var features: Array[String] = []
## What workers have built. Empty for none.
var improvement_id: String = ""
var road_id: String = ""
## Who built the road, who pays for it on unowned land. 0 for none.
var road_builder: int = 0
## The resource here, or empty.
var resource_id: String = ""
## How much of a strategic resource. 0 until rolled, and for a luxury.
var amount: int = 0
## Turns of work done on what is not finished, by improvement ID.
var work: Dictionary[String, int] = {}


## `feature` names any number of features, joined with "+".
func _init(terrain: String = "", feature: String = "") -> void:
	terrain_id = terrain
	features.assign(feature.split("+", false))
	features.sort()


func copy() -> Tile:
	var result: Tile = Tile.new(terrain_id, "+".join(features))
	result.improvement_id = improvement_id
	result.road_id = road_id
	result.road_builder = road_builder
	result.work = work.duplicate()
	result.resource_id = resource_id
	result.amount = amount
	return result


## [terrain, features joined with "+"], followed by [improvement, road, work] if
## workers have been or there is a resource, then [resource, amount] if so, and
## last the road's builder if there is one.
func to_data() -> Array:
	var feature: String = "+".join(features)
	if resource_id.is_empty() and improvement_id.is_empty() and road_id.is_empty() \
			and work.is_empty():
		return [terrain_id, feature]
	var result: Array = [terrain_id, feature, improvement_id, road_id, work.duplicate()]
	if not resource_id.is_empty():
		result.append_array([resource_id, amount])
	if road_builder != 0:
		result.append(road_builder)
	return result


## The decoded tile, or null if the input is malformed.
static func from_data(input: Variant) -> Tile:
	if typeof(input) != TYPE_ARRAY:
		return null
	var data: Array = input
	if not data.size() in [2, 5, 6, 7, 8]:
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
	if data.size() in [6, 8]:
		var builder: Variant = PlainData.to_int_or_null(data[data.size() - 1])
		if builder == null:
			return null
		tile.road_builder = builder
	if data.size() < 7:
		return tile
	var held: Variant = PlainData.to_int_or_null(data[6])
	if typeof(data[5]) != TYPE_STRING or held == null:
		return null
	tile.resource_id = data[5]
	tile.amount = held
	return tile
