class_name TilePanel
extends PanelContainer
## Describes one tile.

@onready var _label: Label = $Margin/Label


func show_tile(tile: Tile, catalog: TerrainCatalog) -> void:
	visible = tile != null
	if tile != null:
		_label.text = describe(tile, catalog)


static func describe(tile: Tile, catalog: TerrainCatalog) -> String:
	var title: String = catalog.terrains[tile.terrain_id].name
	if not tile.feature_id.is_empty():
		title += ", " + catalog.features[tile.feature_id].name
	var yields: Yields = catalog.yields(tile)
	var movement: String = "Impassable"
	if catalog.is_passable(tile):
		movement = "Movement cost %d\nDefence +%d%%" % [
			catalog.movement_cost(tile), catalog.defence(tile)
		]
	return "%s\nFood %d\nProduction %d\nGold %d\n%s" % [
		title, yields.food, yields.production, yields.gold, movement
	]
