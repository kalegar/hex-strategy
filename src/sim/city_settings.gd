class_name CitySettings
extends Resource
## Numbers for cities, stored in data/rules/city.tres.

@export_group("Land")
## The fewest steps between two cities.
@export var min_distance: int = 4
## How far from its center a city can claim and work tiles.
@export var max_radius: int = 3
@export_group("Growth")
@export var food_per_citizen: int = 2
## Food needed for the second citizen, and how much more each one after needs.
@export var growth_cost_base: int = 10
@export var growth_cost_per_citizen: int = 5
@export_group("Borders")
## A city claims a tile for this much progress, plus some for every tile it
## holds above the free ones.
@export var border_cost_base: int = 10
@export var border_cost_per_tile: int = 3
@export var border_free_tiles: int = 7
## Culture each city makes a turn, before its buildings, and more for each
## citizen. It is what pays for the next tile.
@export var culture_base: int = 1
@export var culture_per_citizen: int = 1
@export_group("Happiness")
## A player's Happiness with nothing raising or lowering it.
@export var happiness_base: int = 5
## Added for each different luxury they have.
@export var happiness_per_luxury: int = 3
## Taken off for each citizen, for each city after the first, and while upkeep
## is unpaid.
@export var happiness_per_citizen: int = 1
@export var happiness_per_city: int = 2
@export var happiness_unpaid: int = 3
## Taken off for each captured city that nothing has settled.
@export var happiness_per_captured: int = 4
@export_group("Resistance")
## A captured city builds nothing for the base number of turns, and one more
## for every this many citizens.
@export var resistance_citizens_per_turn: int = 5
@export var resistance_base_turns: int = 1
## At this much or more a player is very happy, and below 0 unhappy.
@export var very_happy: int = 5
## At this much or less their cities do not grow, and produce less.
@export var very_unhappy: int = -5
## Food needed to grow, as a percent of the usual.
@export var happy_growth_percent: int = 80
@export var unhappy_growth_percent: int = 200
## Culture each city of a very happy player makes on top.
@export var happy_culture: int = 1
@export var very_unhappy_production_penalty: int = 25
@export_group("City center")
## The center tile yields at least this much.
@export var center_food: int = 2
@export var center_production: int = 3
@export var center_gold: int = 1
@export_group("Science")
## Science each city makes a turn, before its buildings.
@export var science: int = 3
@export_group("Production")
@export var max_queue: int = 8
@export_group("Connections")
## Gold a turn a city connected to its owner's capital earns: so much for each of
## its citizens and each of the capital's, plus the base. Never less than 0.
@export var connection_gold_per_citizen: float = 0.0
@export var connection_gold_per_capital_citizen: float = 0.0
@export var connection_gold_base: float = 0.0
@export_group("Production")
## ID of the road a city is founded with.
@export var road: String = "road"
## An item that has not been first in the queue for more than this many turns
## loses some of its saved production each turn.
@export var stale_after_turns: int = 5
@export var stale_loss: int = 1
