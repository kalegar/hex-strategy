class_name Ruleset
extends RefCounted
## The game's definitions, shared by every player. Not part of the saved state.

const UNIT_DIR: String = "res://data/units/"
const BUILDING_DIR: String = "res://data/buildings/"

var terrain: TerrainCatalog = TerrainCatalog.new()
## Unit and building IDs are all different, so an ID names one thing to build.
var units: Dictionary[String, UnitType] = {}
var buildings: Dictionary[String, BuildingType] = {}
## Whether a turn can only end once every city and unit has orders.
var require_orders: bool = true


## Loads every definition. Only ever loads from the game's own files, because a
## resource from anywhere else could run code.
static func load_default() -> Ruleset:
	var rules: Ruleset = Ruleset.new()
	rules.terrain = TerrainCatalog.load_default()
	for file: String in ResourceLoader.list_directory(UNIT_DIR):
		var unit: UnitType = load(UNIT_DIR + file) as UnitType
		assert(unit != null and unit.id == file.get_basename(), "Bad unit: " + file)
		rules.units[unit.id] = unit
	for file: String in ResourceLoader.list_directory(BUILDING_DIR):
		var building: BuildingType = load(BUILDING_DIR + file) as BuildingType
		assert(building != null and building.id == file.get_basename(), "Bad building: " + file)
		assert(not rules.units.has(building.id), "ID used twice: " + building.id)
		rules.buildings[building.id] = building
	return rules


## Whether cities can build this unit or building ID.
func is_item(id: String) -> bool:
	return units.has(id) or buildings.has(id)


func item_name(id: String) -> String:
	return units[id].name if units.has(id) else buildings[id].name


## Production needed to build a unit or building.
func item_cost(id: String) -> int:
	return units[id].cost if units.has(id) else buildings[id].cost
