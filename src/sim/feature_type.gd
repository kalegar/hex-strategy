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
## As for TerrainType. A tile takes the highest of its terrain's and features'.
@export var height: int = 0
@export var elevation: int = 0
@export var decoration: TerrainType.Decoration = TerrainType.Decoration.NONE
@export var decoration_color: Color = Color.BLACK
