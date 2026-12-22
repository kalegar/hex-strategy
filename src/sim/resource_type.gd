class_name ResourceType
extends Resource
## Something found on a map tile, stored in data/resources/<id>.tres.

## Strategic resources come in amounts, which units and buildings use up.
enum Kind { STRATEGIC, LUXURY }

@export var id: String
@export var name: String
## Short label drawn on the map.
@export var symbol: String
@export var color: Color = Color.WHITE
@export var kind: Kind = Kind.STRATEGIC
## Added to what the tile yields, built on or not.
@export var food: int
@export var production: int
@export var gold: int
## The ID of the improvement that connects it.
@export var improvement: String
## The ID of the technology needed to see and use it. Empty for none.
@export var revealed_by: String
## A strategic resource's tile holds from this much to this much.
@export var amount_min: int = 1
@export var amount_max: int = 1
