class_name TerrainCatalog
extends RefCounted
## The definitions of what a tile can be and hold, and the rules that combine
## them for a tile.


var terrains: Dictionary[String, TerrainType] = {}
var features: Dictionary[String, FeatureType] = {}
## What workers can build.
var improvements: Dictionary[String, ImprovementType] = {}


## Loads the terrain, features and improvements, adding anything wrong to `found`.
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
	var improvements_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "improvements", ImprovementType, "improvement", found
	)
	for label: String in improvements_found:
		var improvement: ImprovementType = improvements_found[label] as ImprovementType
		catalog._check_improvement(label, improvement, found)
		catalog.improvements[label.get_file().get_basename()] = improvement
	return catalog


static func load_default() -> TerrainCatalog:
	var found: Array[String] = []
	return load_from("res://data/", found)


## Why the tile is not valid, or an empty string if it is.
func check_tile(tile: Tile) -> String:
	if not terrains.has(tile.terrain_id):
		return "Unknown terrain '%s'" % tile.terrain_id
	var built: ImprovementType = improvements.get(tile.improvement_id)
	if not tile.improvement_id.is_empty() and (built == null or built.road):
		return "Unknown improvement '%s'" % tile.improvement_id
	var road: ImprovementType = improvements.get(tile.road_id)
	if not tile.road_id.is_empty() and (road == null or not road.road):
		return "Unknown road '%s'" % tile.road_id
	for id: String in tile.work:
		if not improvements.has(id):
			return "Unknown improvement '%s'" % id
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
	for id: String in [tile.improvement_id, tile.road_id]:
		var built: ImprovementType = improvements.get(id)
		if built == null:
			continue
		result.food += built.food
		result.production += built.production
		result.gold += built.gold
		for ground: String in [tile.terrain_id, tile.feature_id]:
			var bonus: Dictionary = built.bonuses.get(ground, {})
			result.food += int(bonus.get("food", 0))
			result.production += int(bonus.get("production", 0))
			result.gold += int(bonus.get("gold", 0))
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


## Percentage added to a military defender's strength by what is built here.
func improvement_defence(tile: Tile) -> int:
	var built: ImprovementType = improvements.get(tile.improvement_id)
	return built.defence if built else 0


## Whether the tile hides what is behind it. An unexplored tile does, so that a
## player's view never counts more as visible than the real state does.
func blocks_sight(tile: Tile) -> bool:
	if tile.terrain_id.is_empty():
		return true
	var feature: FeatureType = features.get(tile.feature_id)
	return terrains[tile.terrain_id].blocks_sight or (feature != null and feature.blocks_sight)


func _check_improvement(label: String, type: ImprovementType, found: Array[String]) -> void:
	if type.name.is_empty():
		found.append(label + ": the name is missing")
	if type.turns <= 0:
		found.append(label + ": turns must be more than 0")
	if type.road and type.movement_cost <= 0.0:
		found.append(label + ": movement_cost must be more than 0")
	for id: String in type.terrains:
		if not terrains.has(id):
			found.append("%s: there is no terrain '%s'" % [label, id])
	for id: String in type.features:
		if not features.has(id):
			found.append("%s: there is no feature '%s'" % [label, id])
	for ground: String in type.bonuses:
		if not terrains.has(ground) and not features.has(ground):
			found.append("%s: there is no terrain or feature '%s'" % [label, ground])
		if not _is_yields(type.bonuses[ground]):
			found.append("%s: bonuses must give food, production or gold in whole numbers" % label)


static func _is_yields(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var amounts: Dictionary = value
	return amounts.keys().all(
		func(key: Variant) -> bool:
			return key in ["food", "production", "gold"] \
					and PlainData.to_int_or_null(amounts[key]) != null
	)
