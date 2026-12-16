class_name Ruleset
extends RefCounted
## The game's definitions, shared by every player. Not part of the saved state.

const UNIT_DIR: String = "res://data/units/"

var terrain: TerrainCatalog = TerrainCatalog.new()
var units: Dictionary[String, UnitType] = {}


## Loads every definition. Only ever loads from the game's own files, because a
## resource from anywhere else could run code.
static func load_default() -> Ruleset:
	var rules: Ruleset = Ruleset.new()
	rules.terrain = TerrainCatalog.load_default()
	for file: String in ResourceLoader.list_directory(UNIT_DIR):
		var unit: UnitType = load(UNIT_DIR + file) as UnitType
		assert(unit != null and unit.id == file.get_basename(), "Bad unit: " + file)
		rules.units[unit.id] = unit
	return rules
