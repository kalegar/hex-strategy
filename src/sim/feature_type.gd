class_name FeatureType
extends Resource
## Definition of a feature on top of a terrain, stored in data/features/<id>.tres.
## Its numbers are added to the terrain's.

@export var id: String
@export var name: String
@export var food: int
@export var production: int
@export var gold: int
@export var movement_cost: int
@export var defence: int
## IDs of the terrains this feature can be on.
@export var allowed_terrain: Array[String]
## Hides whatever is behind it.
@export var blocks_sight: bool = false
@export var decoration: TerrainType.Decoration = TerrainType.Decoration.NONE
@export var decoration_color: Color = Color.BLACK
