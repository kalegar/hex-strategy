class_name BuildingType
extends Resource
## Definition of a building, stored in data/buildings/<id>.tres. Each city can
## have one of each. The effects are per turn.

@export var id: String
@export var name: String
## Production needed to build it.
@export var cost: int
@export var food: int
@export var production: int
@export var gold: int
## Extra progress toward the next border tile.
@export var border_growth: int
