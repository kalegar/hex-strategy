class_name TerrainCatalog
extends RefCounted
## The definitions of what a tile can be and hold, and the rules that combine
## them for a tile.

## Higher than anything can look from.
const UNKNOWN_HEIGHT: int = 1000


var terrains: Dictionary[String, TerrainType] = {}
var features: Dictionary[String, FeatureType] = {}
## What workers can build.
var improvements: Dictionary[String, ImprovementType] = {}
var resources: Dictionary[String, ResourceType] = {}


## Loads the terrain, features, improvements and resources, adding anything wrong to `found`.
static func load_from(dir: String, found: Array[String], mods_dir: String = "") -> TerrainCatalog:
	var catalog: TerrainCatalog = TerrainCatalog.new()
	var terrains_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "terrain", TerrainType, "terrain", found
	)
	for label: String in terrains_found:
		var terrain: TerrainType = terrains_found[label] as TerrainType
		if terrain.passable and terrain.movement_cost <= 0:
			found.append(label + ": movement_cost must be more than 0")
		if terrain.height < 0 or terrain.elevation < 0:
			found.append(label + ": height and elevation cannot be negative")
		catalog.terrains[label.get_file().get_basename()] = terrain
	var features_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "features", FeatureType, "feature", found
	)
	for label: String in features_found:
		var feature: FeatureType = features_found[label] as FeatureType
		for id: String in feature.allowed_terrain:
			if not catalog.terrains.has(id):
				found.append("%s: there is no terrain '%s'" % [label, id])
		if feature.height < 0 or feature.elevation < 0:
			found.append(label + ": height and elevation cannot be negative")
		catalog.features[label.get_file().get_basename()] = feature
	var improvements_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "improvements", ImprovementType, "improvement", found
	)
	for label: String in improvements_found:
		var improvement: ImprovementType = improvements_found[label] as ImprovementType
		catalog._check_improvement(label, improvement, found)
		catalog.improvements[label.get_file().get_basename()] = improvement
	var resources_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "resources", ResourceType, "resource", found
	)
	for label: String in resources_found:
		var resource: ResourceType = resources_found[label] as ResourceType
		catalog.resources[label.get_file().get_basename()] = resource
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
	if not tile.resource_id.is_empty():
		if not resources.has(tile.resource_id):
			return "Unknown resource '%s'" % tile.resource_id
		if not terrains[tile.terrain_id].passable or terrains[tile.terrain_id].water:
			return "A resource must be on land that units can enter"
	if tile.amount < 0:
		return "A resource cannot have less than nothing"
	for i: int in tile.features.size():
		var id: String = tile.features[i]
		if not features.has(id):
			return "Unknown feature '%s'" % id
		if not features[id].allowed_terrain.has(tile.terrain_id):
			return "Feature '%s' cannot be on '%s'" % [id, tile.terrain_id]
		if tile.features.find(id) != i:
			return "Feature '%s' is listed twice" % id
	return ""


func yields(tile: Tile) -> Yields:
	var terrain: TerrainType = terrains[tile.terrain_id]
	var result: Yields = Yields.new(terrain.food, terrain.production, terrain.gold)
	for feature: FeatureType in _features_of(tile):
		result.food += feature.food
		result.production += feature.production
		result.gold += feature.gold
	result.food = maxi(0, result.food)
	result.production = maxi(0, result.production)
	result.gold = maxi(0, result.gold)
	var resource: ResourceType = resources.get(tile.resource_id)
	if resource != null:
		result.food += resource.food
		result.production += resource.production
		result.gold += resource.gold
	for id: String in [tile.improvement_id, tile.road_id]:
		var built: ImprovementType = improvements.get(id)
		if built == null:
			continue
		result.food += built.food
		result.production += built.production
		result.gold += built.gold
		for ground: String in [tile.terrain_id] + tile.features:
			var bonus: Dictionary = built.bonuses.get(ground, {})
			result.food += int(bonus.get("food", 0))
			result.production += int(bonus.get("production", 0))
			result.gold += int(bonus.get("gold", 0))
	return result


func is_passable(tile: Tile) -> bool:
	return terrains[tile.terrain_id].passable


## False for an unexplored tile.
func is_water(tile: Tile) -> bool:
	return terrains.has(tile.terrain_id) and terrains[tile.terrain_id].water


## Movement points needed to enter. Meaningless if the tile is not passable.
func movement_cost(tile: Tile) -> int:
	var cost: int = terrains[tile.terrain_id].movement_cost
	for feature: FeatureType in _features_of(tile):
		cost += feature.movement_cost
	return cost


## Percentage added to a defender's strength.
func defence(tile: Tile) -> int:
	var total: int = terrains[tile.terrain_id].defence
	for feature: FeatureType in _features_of(tile):
		total += feature.defence
	return total


## Percentage added to a military defender's strength by what is built here.
func improvement_defence(tile: Tile) -> int:
	var built: ImprovementType = improvements.get(tile.improvement_id)
	return built.defence if built else 0


## The level the tile hides up to: nothing behind it is seen from there or lower
## unless this is 0. An unexplored tile hides everything, so that a player's view
## never counts more as visible than the real state does.
func cover_height(tile: Tile) -> int:
	if tile.terrain_id.is_empty():
		return UNKNOWN_HEIGHT
	var height: int = terrains[tile.terrain_id].height
	for feature: FeatureType in _features_of(tile):
		height = maxi(height, feature.height)
	return height


## The level a unit standing on the tile looks from.
func elevation(tile: Tile) -> int:
	if tile.terrain_id.is_empty():
		return 0
	var level: int = terrains[tile.terrain_id].elevation
	for feature: FeatureType in _features_of(tile):
		level = maxi(level, feature.elevation)
	return level


func _features_of(tile: Tile) -> Array[FeatureType]:
	var result: Array[FeatureType] = []
	for id: String in tile.features:
		if features.has(id):
			result.append(features[id])
	return result


func _check_improvement(label: String, type: ImprovementType, found: Array[String]) -> void:
	if type.name.is_empty():
		found.append(label + ": the name is missing")
	if type.turns <= 0:
		found.append(label + ": turns must be more than 0")
	if type.road and type.movement_cost <= 0.0:
		found.append(label + ": movement_cost must be more than 0")
	if type.road and type.neutral_movement_cost < 0.0:
		found.append(label + ": neutral_movement_cost cannot be negative")
	if type.road and type.enemy_movement_cost < 0.0:
		found.append(label + ": enemy_movement_cost cannot be negative")
	if type.upkeep < 0:
		found.append(label + ": upkeep cannot be negative")
	if type.road and type.removal_turns <= 0:
		found.append(label + ": removal_turns must be more than 0")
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
