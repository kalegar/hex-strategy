class_name BuildCommand
extends Command
## A worker starts on an improvement where it stands, or takes up work left
## there. The work advances at the end of each turn the worker stays at it. A tile
## has one worker at work: another told to start there takes over.

var unit_id: int
var improvement_id: String


static func create(player: int, unit: int, improvement: String) -> BuildCommand:
	var command: BuildCommand = BuildCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.improvement_id = improvement
	return command


## Why this unit cannot start on the improvement, or an empty string if it can.
static func check(state: GameState, rules: Ruleset, unit: Unit, improvement: String) -> String:
	if not rules.units[unit.type_id].builds_improvements:
		return "This unit cannot build"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	return site_problem(state, rules, unit.owner_id, unit.position, improvement)


## Why the player cannot have the improvement on this tile, or an empty string.
static func site_problem(
	state: GameState, rules: Ruleset, player_id: int, hex: Vector2i, improvement: String
) -> String:
	var type: ImprovementType = rules.terrain.improvements.get(improvement)
	if type == null:
		return "There is no such improvement"
	var locked: String = Research.lock_problem(
		state, rules, player_id, type.name, type.requires_technology
	)
	if not locked.is_empty():
		return locked
	var tile: Tile = state.map.get_tile(hex)
	var known: Tile = Resources.known_tile(state, rules, tile, player_id)
	if not rules.terrain.is_passable(tile) or not (_suits(type, known) or _connects(rules, type, known)):
		return "A %s cannot be built on this ground" % type.name.to_lower()
	if state.city_at(hex) != null:
		return "There is a city here"
	var owner: int = state.owner_of(hex)
	if owner != 0 and owner != player_id:
		return "This land belongs to another player"
	if type.own_land_only and owner != player_id:
		return "Only in your own territory"
	if (tile.road_id if type.road else tile.improvement_id) == improvement:
		return "Already built here"
	return ""


## Wakes whoever else of the worker's owner is at work where it stands.
static func relieve(state: GameState, worker: Unit) -> void:
	for other: Unit in state.units_at(worker.position):
		if other != worker and other.owner_id == worker.owner_id \
				and other.order in [Unit.Order.BUILD, Unit.Order.REMOVE_ROAD]:
			other.stir()


## Adds a turn of work for every unit building or removing a road, finishing what
## is done.
static func advance(state: GameState, rules: Ruleset) -> void:
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.order == Unit.Order.REMOVE_ROAD:
			_advance_removal(state, rules, unit)
			continue
		if unit == null or unit.order != Unit.Order.BUILD:
			continue
		var id: String = unit.building
		# The land may have been lost since the work began.
		if not site_problem(state, rules, unit.owner_id, unit.position, id).is_empty():
			unit.stir()
			continue
		var type: ImprovementType = rules.terrain.improvements[id]
		var tile: Tile = state.map.get_tile(unit.position)
		tile.work[id] = tile.work.get(id, 0) + 1
		if tile.work[id] < type.turns:
			continue
		tile.work.erase(id)
		if type.road:
			tile.road_id = id
			tile.road_builder = unit.owner_id
		else:
			tile.improvement_id = id
		unit.stir()


## The work of removing a road is kept under the road's own ID, as none of it can
## be built where it already is.
static func _advance_removal(state: GameState, rules: Ruleset, unit: Unit) -> void:
	if not RemoveRoadCommand.site_problem(state, unit.owner_id, unit.position).is_empty():
		unit.stir()
		return
	var tile: Tile = state.map.get_tile(unit.position)
	var id: String = tile.road_id
	tile.work[id] = tile.work.get(id, 0) + 1
	if tile.work[id] < rules.terrain.improvements[id].removal_turns:
		return
	tile.work.erase(id)
	tile.road_id = ""
	tile.road_builder = 0
	unit.stir()


## Whether the improvement connects the tile's resource, which allows it on any
## ground.
static func _connects(rules: Ruleset, type: ImprovementType, tile: Tile) -> bool:
	var resource: ResourceType = rules.terrain.resources.get(tile.resource_id)
	return resource != null and resource.improvement == type.id


static func _suits(type: ImprovementType, tile: Tile) -> bool:
	if type.anywhere:
		return true
	if tile.features.is_empty():
		return type.terrains.has(tile.terrain_id)
	return tile.features.any(func(id: String) -> bool: return type.features.has(id))


func type_name() -> String:
	return "build"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	return check(state, rules, unit, improvement_id)


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	relieve(state, unit)
	unit.stir()
	unit.order = Unit.Order.BUILD
	unit.building = improvement_id
	return [GameEvent.new("unit_ordered", {"unit_id": unit_id, "order": unit.order}, player_id)]


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id
	data["improvement_id"] = improvement_id


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	var improvement: Variant = PlainData.read_string(data, "improvement_id")
	if unit == null or improvement == null:
		return false
	unit_id = unit
	improvement_id = improvement
	return true
