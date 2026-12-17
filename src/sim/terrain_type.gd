class_name TerrainType
extends Resource

## A shape drawn on the tile.
enum Decoration { NONE, PEAK, HILLS, TREES }
## Definition of a terrain, stored in data/terrain/<id>.tres.

@export var id: String
@export var name: String
@export var food: int
@export var production: int
@export var gold: int
## Movement points needed to enter.
@export var movement_cost: int = 1
## Percentage added to a defender's strength.
@export var defence: int
@export var passable: bool = true
## Hides whatever is behind it.
@export var blocks_sight: bool = false
## Fill color on the map.
@export var color: Color = Color.MAGENTA
@export var decoration: Decoration = Decoration.NONE
@export var decoration_color: Color = Color.BLACK
