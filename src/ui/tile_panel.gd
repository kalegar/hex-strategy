class_name TilePanel
extends PanelContainer
## Describes one tile and the units on it.

@onready var _label: Label = $Margin/Label


## Hides the panel if the hex is null or off the map.
func show_hex(state: GameState, hex: Variant, rules: Ruleset) -> void:
	var tile: Tile = null
	if hex != null:
		var coordinates: Vector2i = hex
		tile = state.map.get_tile(coordinates)
	visible = tile != null
	if tile == null:
		return
	var position_hex: Vector2i = hex
	var connected: bool = Resources.connected(state, rules, position_hex)
	var lines: PackedStringArray = [describe(tile, rules.terrain, connected)]
	var upkeep: String = upkeep_line(state, rules, position_hex)
	if not upkeep.is_empty():
		lines.append(upkeep)
	# Units alike in every way share an entry, as any number of trade units may.
	var counts: Dictionary[String, int] = {}
	for unit: Unit in state.units_at(position_hex):
		var text: String = describe_unit(unit, state, rules)
		counts[text] = counts.get(text, 0) + 1
	for text: String in counts:
		lines.append(text if counts[text] == 1 else "%s\nx%d" % [text, counts[text]])
	_label.text = "\n\n".join(lines)


## What the road on the hex costs and who pays, or an empty string.
static func upkeep_line(state: GameState, rules: Ruleset, hex: Vector2i) -> String:
	var payer: int = Economy.road_payer(state, hex)
	if not state.players.has(payer):
		return ""
	var cost: int = rules.terrain.improvements[state.map.get_tile(hex).road_id].upkeep
	if cost == 0:
		return ""
	return "Road upkeep %d gold a turn, paid by %s" % [cost, state.players[payer].called()]


static func describe(tile: Tile, catalog: TerrainCatalog, connected: bool = false) -> String:
	if tile.terrain_id.is_empty():
		return "Unexplored"
	var title: String = catalog.terrains[tile.terrain_id].name
	for id: String in tile.features:
		title += ", " + catalog.features[id].name
	var built: PackedStringArray = []
	for id: String in [tile.improvement_id, tile.road_id]:
		if catalog.improvements.has(id):
			built.append(catalog.improvements[id].name)
	if not built.is_empty():
		title += "\n" + ", ".join(built)
	var resource: ResourceType = catalog.resources.get(tile.resource_id)
	if resource != null:
		title += "\n" + resource.name
		if tile.amount > 0:
			title += " %d" % tile.amount
		if connected:
			title += ", connected"
	var yields: Yields = catalog.yields(tile)
	var movement: String = "Impassable"
	if catalog.is_passable(tile):
		movement = "Movement cost %d\nDefence +%d%%" % [
			catalog.movement_cost(tile), catalog.defence(tile) + catalog.improvement_defence(tile)
		]
	return "%s\nFood %d\nProduction %d\nGold %d\n%s" % [
		title, yields.food, yields.production, yields.gold, movement
	]


static func describe_unit(unit: Unit, state: GameState, rules: Ruleset) -> String:
	var unit_type: UnitType = rules.units[unit.type_id]
	var embarked: String = ", embarked" if Embarking.is_embarked(state, rules, unit) else ""
	return "%s%s (%s)\nMoves %s/%d\nHealth %d/%d" % [
		unit_type.name, embarked, state.players[unit.owner_id].name,
		UnitPanel.points(unit.moves_left), Embarking.movement(state, rules, unit),
		unit.health, unit_type.health
	]
