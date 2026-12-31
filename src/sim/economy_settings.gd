class_name EconomySettings
extends Resource
## Numbers for what gold is spent on, stored in data/rules/economy.tres.

@export_group("Upkeep")
## How many military units a player keeps for nothing.
@export var free_military_units: int = 10
## Gold a turn for each military unit beyond that.
@export var military_upkeep: int = 1
## A city this many tiles from its owner's capital, or nearer, costs nothing.
@export var capital_free_distance: int = 6
## Beyond that, a gold a turn for every this many tiles, or part of them. 0 for
## no such cost.
@export var distance_per_gold: int = 4
@export_group("Buying")
## A building costs this many times its production cost in gold.
@export var building_price_multiple: int = 4
@export_group("Unpaid upkeep")
## While upkeep goes unpaid, a player's military units deal this many percent less
## damage for each turn in a row, up to the limit.
@export var unpaid_damage_penalty: int = 5
@export var unpaid_damage_penalty_max: int = 40
## Unpaid turns before the cities start to lose production.
@export var unpaid_production_grace: int = 3
## Percent of production lost for each unpaid turn after that, up to the limit.
@export var unpaid_production_penalty: int = 10
@export var unpaid_production_penalty_max: int = 50
