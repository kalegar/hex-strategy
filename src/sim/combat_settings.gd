class_name CombatSettings
extends Resource
## Numbers for fighting and healing, stored in data/rules/combat.tres.

@export_group("Damage")
## Damage dealt between equal fighters.
@export var base_damage: float = 30.0
## A strength lead of this much multiplies damage by about 2.7.
@export var strength_scale: float = 25.0
## Damage is multiplied by a random number between these.
@export var min_factor: float = 0.8
@export var max_factor: float = 1.2
@export_group("Cities")
@export var city_health: int = 150
@export var city_strength: int = 15
@export var city_strength_per_citizen: int = 2
@export var city_healing: int = 20
## How far a city can fire, once a turn, on an enemy unit it can see.
@export var city_range: int = 2
@export var city_ranged_strength: int = 15
@export_group("War score")
## The gold that a point of war score stands for.
@export var war_score_gold_per_point: int = 10
## No war score goes further than this either way.
@export var war_score_max: int = 100
## The points that a turn of spending more gold than comes in takes from one.
@export var war_score_losing_gold: int = 1
## After a war has gone on this many turns, each score in it moves this much
## further from nothing each turn.
@export var war_score_attrition_after: int = 15
@export var war_score_attrition: int = 1
## The percent of the attrition of a player's wars that comes off their Happiness.
@export var war_weariness_percent: int = 25
@export_group("Units")
## Health regained each turn by a unit that does nothing, by whose territory it
## stands in. Hostile is a player at war with the unit's owner; neutral is
## everything else, including other players at peace.
@export var healing_friendly: int = 15
@export var healing_neutral: int = 10
@export var healing_hostile: int = 5
## Percent added to a fortified unit's defence.
@export var fortify_bonus: int = 20
## The same for a ship, outside its own territory.
@export var naval_healing_neutral: int = 0
@export var naval_healing_hostile: int = 0
