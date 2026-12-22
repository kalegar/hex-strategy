class_name UnitType
extends Resource
## Definition of a unit, stored in data/units/<id>.tres.

## A hex holds at most one unit of each class, apart from trade units, of which it
## holds any number, of any players.
enum UnitClass { MILITARY, CIVILIAN, TRADE }

@export var id: String
@export var name: String
## Short label drawn on the map.
@export var symbol: String
@export var unit_class: UnitClass = UnitClass.MILITARY
## Movement points per turn.
@export var movement: int = 2
@export var health: int = 100
## Melee strength, also used when defending.
@export var strength: int
## 0 for units that cannot attack at range.
@export var ranged_strength: int
@export var attack_range: int
@export var sight: int = 2
@export var founds_cities: bool = false
@export var builds_improvements: bool = false
## Production needed to build it.
@export var cost: int
## The ID of the technology needed to build one. Empty for none.
@export var requires_technology: String
## A ship: it moves on water, and into its owner's cities beside it.
@export var naval: bool = false
## Whether it can cross water embarked. Meaningless for a ship.
@export var can_embark: bool = true
## Amounts of strategic resources it uses up, by resource ID. Untyped, so that a
## mod's JSON can set it.
@export var requires_resources: Dictionary = {}
