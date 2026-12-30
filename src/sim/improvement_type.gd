class_name ImprovementType
extends Resource
## Something a worker builds on a tile, stored in data/improvements/<id>.tres.
## A tile holds one improvement, and a road besides.

@export var id: String
@export var name: String
## Short label drawn on the map.
@export var symbol: String
@export var color: Color = Color.WHITE
## Turns of work needed.
@export var turns: int = 1
## A road shares its tile with another improvement, and cities count as one.
@export var road: bool = false
## For a road: the movement points a step from road to road costs into the mover's
## own land.
@export var movement_cost: float = 0.5
## The same into unowned land, or that of a player the mover is at peace with,
## and into the land of one it is at war with. 0 means the road is no help there.
@export var neutral_movement_cost: float = 0.5
@export var enemy_movement_cost: float = 0.0
## For a road: gold a turn to keep each tile of it, and the turns a worker takes to
## remove one.
@export var upkeep: int = 0
@export var removal_turns: int = 1
## Added to what the tile yields.
@export var food: int
@export var production: int
@export var gold: int
## More yields on some ground, by terrain or feature ID, as in
## {"hills": {"production": 1}}.
@export var bonuses: Dictionary
## Percentage added to the strength of a military unit defending here.
@export var defence: int
## Only in the builder's own territory. Otherwise unowned land will do too.
## Nothing is ever built in another player's.
@export var own_land_only: bool = true
## Any passable land. Otherwise only what the two lists below allow.
@export var anywhere: bool = false
## IDs of the terrains it can be on when there is no feature.
@export var terrains: Array[String]
## IDs of the features it can be on, whatever the terrain.
@export var features: Array[String]
## The ID of the technology needed to build one. Empty for none.
@export var requires_technology: String
