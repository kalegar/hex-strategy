class_name TerrainCatalog
extends RefCounted
## The terrain and feature definitions shipped with the game, and the rules that
## combine them for a tile.


var terrains: Dictionary[String, TerrainType] = {}
var features: Dictionary[String, FeatureType] = {}


## Loads the terrain and features, adding anything wrong to `found`.
static func load_from(dir: String, found: Array[String], mods_dir: String = "") -> TerrainCatalog:
	var catalog: TerrainCatalog = TerrainCatalog.new()
	var terrains_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "terrain", TerrainType, "terrain", found
	)
	for label: String in terrains_found:
		var terrain: TerrainType = terrains_found[label] as TerrainType
		if terrain.passable and terrain.movement_cost <= 0:
			found.append(label + ": movement_cost must be more than 0")
		catalog.terrains[label.get_file().get_basename()] = terrain
	var features_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "features", FeatureType, "feature", found
	)
	for label: String in features_found:
		var feature: FeatureType = features_found[label] as FeatureType
		for id: String in feature.allowed_terrain:
			if not catalog.terrains.has(id):
				found.append("%s: there is no terrain '%s'" % [label, id])
		catalog.features[label.get_file().get_basename()] = feature
	return catalog


static func load_default() -> TerrainCatalog:
	var found: Array[String] = []
	return load_from("res://data/", found)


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
