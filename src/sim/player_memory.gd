class_name PlayerMemory
extends RefCounted
## What one player last saw on each tile: the ground, who held it, and any city
## there. Units are not remembered.

var tiles: Dictionary[Vector2i, Tile] = {}
## Claimed hexes, each as (owning player, city), as in GameState.
var territory: Dictionary[Vector2i, Vector2i] = {}
## Public copies, by city ID.
var cities: Dictionary[int, City] = {}


## Replaces what is remembered about these hexes with what is there now.
func record(state: GameState, hexes: Dictionary[Vector2i, bool]) -> void:
	for hex: Vector2i in hexes:
		var tile: Tile = state.map.get_tile(hex)
		if tile == null:
			continue
		tiles[hex] = Tile.new(tile.terrain_id, tile.feature_id)
		if state.territory.has(hex):
			territory[hex] = state.territory[hex]
		else:
			territory.erase(hex)
	for id: int in cities.keys():
		if hexes.has(cities[id].position):
			cities.erase(id)
	for city: City in state.cities():
		if hexes.has(city.position):
			cities[city.id] = city.public_copy()


func to_dict() -> Dictionary:
	var tile_list: Array[Array] = []
	var tile_hexes: Array[Vector2i] = tiles.keys()
	tile_hexes.sort()
	for hex: Vector2i in tile_hexes:
		tile_list.append([hex.x, hex.y, tiles[hex].terrain_id, tiles[hex].feature_id])
	var city_list: Array[Dictionary] = []
	var city_ids: Array[int] = cities.keys()
	city_ids.sort()
	for id: int in city_ids:
		city_list.append(cities[id].to_dict())
	return {
		"tiles": tile_list,
		"territory": GameState.territory_to_data(territory),
		"cities": city_list,
	}


## The decoded memory, or null if the input is malformed or names unknown players.
static func from_dict(
	input: Dictionary, players: Dictionary[int, PlayerState], entity_types: TypeRegistry
) -> PlayerMemory:
	var tile_list: Variant = PlainData.read_array(input, "tiles")
	var city_list: Variant = PlainData.read_array(input, "cities")
	var held: Variant = GameState.territory_from_data(input.get("territory"), players)
	if tile_list == null or city_list == null or held == null:
		return null
	var memory: PlayerMemory = PlayerMemory.new()
	memory.territory = held
	var tile_inputs: Array = tile_list
	for tile_input: Variant in tile_inputs:
		if typeof(tile_input) != TYPE_ARRAY:
			return null
		var entry: Array = tile_input
		if entry.size() != 4 or typeof(entry[2]) != TYPE_STRING or typeof(entry[3]) != TYPE_STRING:
			return null
		var hex: Variant = PlainData.read_hex({"hex": entry.slice(0, 2)}, "hex")
		if hex == null:
			return null
		var coordinates: Vector2i = hex
		var terrain: String = entry[2]
		var feature: String = entry[3]
		memory.tiles[coordinates] = Tile.new(terrain, feature)
	var city_inputs: Array = city_list
	for city_input: Variant in city_inputs:
		var city: City = SimEntity.from_dict(city_input, entity_types) as City
		if city == null or not players.has(city.owner_id):
			return null
		# Nothing private may come back from an edited file.
		memory.cities[city.id] = city.public_copy()
	return memory
