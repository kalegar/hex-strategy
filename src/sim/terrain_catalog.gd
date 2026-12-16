class_name TerrainCatalog
extends RefCounted
## The terrain and feature definitions shipped with the game, and the rules that
## combine them for a tile.

const TERRAIN_DIR: String = "res://data/terrain/"
const FEATURE_DIR: String = "res://data/features/"

var terrains: Dictionary[String, TerrainType] = {}
var features: Dictionary[String, FeatureType] = {}


## Loads every definition. Only ever loads from the game's own files, because a
## resource from anywhere else could run code.
static func load_default() -> TerrainCatalog:
	var catalog: TerrainCatalog = TerrainCatalog.new()
	for file: String in ResourceLoader.list_directory(TERRAIN_DIR):
		var terrain: TerrainType = load(TERRAIN_DIR + file) as TerrainType
		assert(terrain != null and terrain.id == file.get_basename(), "Bad terrain: " + file)
		catalog.terrains[terrain.id] = terrain
	for file: String in ResourceLoader.list_directory(FEATURE_DIR):
		var feature: FeatureType = load(FEATURE_DIR + file) as FeatureType
		assert(feature != null and feature.id == file.get_basename(), "Bad feature: " + file)
		catalog.features[feature.id] = feature
	return catalog


## Why the tile is not valid, or an empty string if it is.
func check_tile(tile: Tile) -> String:
	if not terrains.has(tile.terrain_id):
		return "Unknown terrain '%s'" % tile.terrain_id
	if tile.feature_id.is_empty():
		return ""
	if not features.has(tile.feature_id):
		return "Unknown feature '%s'" % tile.feature_id
	if not features[tile.feature_id].allowed_terrain.has(tile.terrain_id):
		return "Feature '%s' cannot be on '%s'" % [tile.feature_id, tile.terrain_id]
	return ""


func yields(tile: Tile) -> Yields:
	var terrain: TerrainType = terrains[tile.terrain_id]
	var result: Yields = Yields.new(terrain.food, terrain.production, terrain.gold)
	var feature: FeatureType = features.get(tile.feature_id)
	if feature != null:
		result.food = maxi(0, result.food + feature.food)
		result.production = maxi(0, result.production + feature.production)
		result.gold = maxi(0, result.gold + feature.gold)
	return result


func is_passable(tile: Tile) -> bool:
	return terrains[tile.terrain_id].passable


## Movement points needed to enter. Meaningless if the tile is not passable.
func movement_cost(tile: Tile) -> int:
	var feature: FeatureType = features.get(tile.feature_id)
	return terrains[tile.terrain_id].movement_cost + (feature.movement_cost if feature else 0)


## Percentage added to a defender's strength.
func defence(tile: Tile) -> int:
	var feature: FeatureType = features.get(tile.feature_id)
	return terrains[tile.terrain_id].defence + (feature.defence if feature else 0)


## Whether the tile hides what is behind it. An unexplored tile does, so that a
## player's view never counts more as visible than the real state does.
func blocks_sight(tile: Tile) -> bool:
	if tile.terrain_id.is_empty():
		return true
	var feature: FeatureType = features.get(tile.feature_id)
	return terrains[tile.terrain_id].blocks_sight or (feature != null and feature.blocks_sight)
